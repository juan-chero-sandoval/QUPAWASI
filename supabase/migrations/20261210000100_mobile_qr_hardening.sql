-- OBS-07, OBS-08, OBS-09, OBS-10 (Integrante 1):
-- Endurecimiento de capturas QR moviles:
-- 1. Normalizacion canonica de materiales (aluminum/aluminio/lata -> can) en
--    submit_device_capture, preview_mobile_capture y claim_device_capture (ERR-001).
-- 2. Columna already_claimed en preview_mobile_capture para evitar el falso aviso
--    "Deposito registrado" al reescanear un QR ya acreditado (ERR-002).
-- 3. Mensajes diferenciados para QR inexistente, usado por otro usuario y
--    caducado (I2-17).
-- 4. Reporte de segundos restantes cuando el servidor aplica cooldown (ERR-003),
--    preservando compatibilidad con register_recycling de la web.
begin;

create or replace function public._normalize_mobile_items(p_items jsonb)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $function$
declare
  v_elem jsonb;
  v_raw_material text;
  v_material text;
  v_qty integer;
  v_has_materials_table boolean;
  v_material_enabled boolean;
  v_result jsonb := '[]'::jsonb;
begin
  if jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'Envío de materiales inválido';
  end if;
  if jsonb_array_length(p_items) not between 1 and 20 then
    raise exception 'Envío de materiales inválido';
  end if;

  v_has_materials_table := to_regclass('public.materials') is not null;

  for v_elem in select * from jsonb_array_elements(p_items) loop
    if jsonb_typeof(v_elem) is distinct from 'object' then
      raise exception 'Envío de materiales inválido';
    end if;

    v_raw_material := lower(btrim(coalesce(v_elem->>'material', '')));
    if v_raw_material = '' then
      raise exception 'Material desconocido o inhabilitado.';
    end if;

    -- Normalizacion de alias conocidos hacia el identificador canonico del catalogo.
    v_material := case v_raw_material
      when 'aluminum' then 'can'
      when 'aluminium' then 'can'
      when 'aluminio' then 'can'
      when 'lata' then 'can'
      when 'latas' then 'can'
      when 'botella' then 'pet'
      when 'botellas' then 'pet'
      when 'botella_pet' then 'pet'
      else v_raw_material
    end;

    begin
      v_qty := (v_elem->>'qty')::integer;
    exception when others then
      raise exception 'Cantidad de material inválida.';
    end;
    if v_qty is null or v_qty <= 0 or v_qty > 100 then
      raise exception 'Cantidad de material inválida.';
    end if;

    if v_has_materials_table then
      execute
        'select exists(
           select 1 from public.materials
           where lower(id) = $1 and coalesce(enabled, true)
         )'
      into v_material_enabled
      using v_material;

      if not v_material_enabled then
        raise exception 'Material desconocido o inhabilitado: %', v_raw_material;
      end if;
    end if;

    v_result := v_result || jsonb_build_array(
      jsonb_set(v_elem, '{material}', to_jsonb(v_material), true)
    );
  end loop;

  return v_result;
end;
$function$;
revoke all on function public._normalize_mobile_items(jsonb) from public, anon, authenticated;

create or replace function public.submit_device_capture(
  p_point_id text, p_device_secret text, p_items jsonb, p_raw_label text default null
) returns public.device_captures
language plpgsql security definer set search_path = ''
as $function$
declare
  v_secret text;
  v_items jsonb;
  v_capture public.device_captures;
begin
  select s.secret into v_secret from public.device_secrets s
  join public.recycle_points p on p.id = s.point_id and p.enabled
  where s.point_id = p_point_id;

  if v_secret is null or p_device_secret is distinct from v_secret then
    raise exception 'Punto o secreto de dispositivo inválido' using errcode = '42501';
  end if;

  v_items := public._normalize_mobile_items(p_items);

  insert into public.device_captures (point_id, items, raw_label)
  values (p_point_id, v_items, p_raw_label)
  returning * into v_capture;
  return v_capture;
end;
$function$;

drop function if exists public.preview_mobile_capture(uuid);

create function public.preview_mobile_capture(p_capture_id uuid)
returns table(
  id uuid,
  point_id text,
  point_name text,
  items jsonb,
  created_at timestamptz,
  requires_location boolean,
  already_claimed boolean
)
language plpgsql stable security definer set search_path = ''
as $function$
declare
  v_user uuid := public.mobile_user_id();
  v_capture public.device_captures;
  v_point public.recycle_points;
  v_already_claimed boolean;
  v_expiry_minutes integer;
begin
  if v_user is null then
    raise exception 'Inicia sesión' using errcode = '42501';
  end if;

  select c.* into v_capture
  from public.device_captures c
  where c.id = p_capture_id;

  if v_capture.id is null then
    raise exception 'Código QR no válido o no reconocido.';
  end if;

  select p.* into v_point
  from public.recycle_points p
  where p.id = v_capture.point_id and p.enabled;

  if v_point.id is null then
    raise exception 'El tacho de este código QR no está disponible.';
  end if;

  v_already_claimed := exists (
    select 1 from public.activity a
    where a.capture_id = v_capture.id and a.user_id = v_user
  );

  if v_already_claimed then
    return query
      select
        v_capture.id,
        v_capture.point_id,
        v_point.name,
        public._normalize_mobile_items(v_capture.items),
        v_capture.created_at,
        (v_point.lat is not null and v_point.lng is not null),
        true;
    return;
  end if;

  if v_capture.consumed then
    raise exception 'Este código QR ya fue utilizado.';
  end if;

  v_expiry_minutes := public._setting_number('capture_expiry_minutes', 3)::integer;
  if v_capture.created_at < now() - make_interval(mins => v_expiry_minutes) then
    raise exception 'Este código QR ha caducado. Solicita un nuevo código en el tacho.';
  end if;

  return query
    select
      v_capture.id,
      v_capture.point_id,
      v_point.name,
      public._normalize_mobile_items(v_capture.items),
      v_capture.created_at,
      (v_point.lat is not null and v_point.lng is not null),
      false;
end;
$function$;

create or replace function public.claim_device_capture(
  p_capture_id uuid, p_lat double precision default null, p_lng double precision default null
) returns public.activity
language plpgsql security definer set search_path = ''
as $function$
declare
  v_user uuid := public.mobile_user_id();
  v_capture public.device_captures;
  v_entry public.activity;
  v_items jsonb;
  v_expiry_minutes integer;
  v_last_recycle timestamptz;
  v_cooldown_secs integer;
  v_remaining_secs integer;
  v_err_message text;
begin
  if v_user is null then
    raise exception 'Inicia sesión' using errcode = '42501';
  end if;

  select * into v_capture from public.device_captures where id = p_capture_id for update;
  select * into v_entry from public.activity where capture_id = p_capture_id and user_id = v_user;
  if found then
    return v_entry;
  end if;

  if v_capture.id is null then
    raise exception 'Código QR no válido o no reconocido.';
  end if;

  if v_capture.consumed then
    raise exception 'Este código QR ya fue utilizado.';
  end if;

  v_expiry_minutes := public._setting_number('capture_expiry_minutes', 3)::integer;
  if v_capture.created_at < now() - make_interval(mins => v_expiry_minutes) then
    raise exception 'Este código QR ha caducado. Solicita un nuevo código en el tacho.';
  end if;

  if (p_lat is null) <> (p_lng is null)
      or (p_lat is not null and (p_lat not between -90 and 90 or p_lng not between -180 and 180)) then
    raise exception 'La ubicación es inválida.';
  end if;

  -- Serializa cooldown, tope diario, totales y racha de este usuario.
  perform 1 from public.profiles where id = v_user for update;
  if not found then
    raise exception 'Tu cuenta todavía no tiene un perfil.';
  end if;

  -- Normalizar materiales antes de invocar el helper contable para admitir tanto
  -- 'can' como el alias historico 'aluminum' (ERR-001).
  v_items := public._normalize_mobile_items(v_capture.items);

  begin
    v_entry := public._apply_recycling_credit(
      v_user, v_capture.point_id, v_items, 'esp32', p_lat, p_lng
    );
  exception when raise_exception then
    get stacked diagnostics v_err_message = message_text;
    -- Si _apply_recycling_credit dispara un cooldown generico sin segundos exactos,
    -- enriquecer el mensaje con los segundos restantes para el contador movil (ERR-003).
    if v_err_message ilike '%espera%segundos%' and v_err_message !~ '[0-9]+' then
      select max(created_at) into v_last_recycle
      from public.activity
      where user_id = v_user and type = 'recycle';

      v_cooldown_secs := greatest(
        public._setting_number('recycle_cooldown_seconds', 30)::integer,
        public._setting_number('cooldown_seconds', 30)::integer
      );
      if v_last_recycle is not null then
        v_remaining_secs := greatest(
          1,
          ceil(extract(epoch from (v_last_recycle + make_interval(secs => v_cooldown_secs) - now())))::integer
        );
        raise exception 'Espera % segundos antes de registrar otro reciclaje.', v_remaining_secs;
      end if;
    end if;
    raise;
  end;

  update public.activity set point_id = v_capture.point_id, capture_id = v_capture.id
    where id = v_entry.id returning * into v_entry;
  update public.device_captures set consumed = true where id = v_capture.id;
  return v_entry;
end;
$function$;

revoke execute on function public.preview_mobile_capture(uuid),
  public.claim_device_capture(uuid, double precision, double precision)
  from public, anon;

grant execute on function public.preview_mobile_capture(uuid),
  public.claim_device_capture(uuid, double precision, double precision)
  to authenticated;

notify pgrst, 'reload schema';

commit;
