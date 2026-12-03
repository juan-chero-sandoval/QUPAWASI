-- C06: additive catalog administration, using the existing profiles.role.
-- Apply after C05. Does not modify users, balances or existing web policies.
begin;

alter table public.recycle_points add column mobile_revision bigint not null default 1;
alter table public.rewards add column mobile_revision bigint not null default 1;

create function public.mobile_catalog_revision() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.mobile_revision := old.mobile_revision + 1;
  return new;
end;
$$;
create trigger mobile_point_revision before update on public.recycle_points
for each row execute function public.mobile_catalog_revision();
create trigger mobile_reward_revision before update on public.rewards
for each row execute function public.mobile_catalog_revision();

create function public.mobile_is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
    and coalesce(auth.jwt()->>'email', '') ~* '^[^@[:space:]]+@alumnos[.]unp[.]edu[.]pe$'
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin');
$$;
revoke all on function public.mobile_is_admin() from public, anon;
grant execute on function public.mobile_is_admin() to authenticated;

-- Preserve ordinary web profile edits while preventing clients from assigning
-- themselves roles or balances. Trusted SECURITY DEFINER business functions
-- run as the database owner and retain their existing accounting behavior.
create function public.mobile_protect_profile() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user in ('anon','authenticated') then
    if new.id is distinct from old.id
      or row(new.points,new.lifetime_points,new.totals,new.streak_days)
        is distinct from row(old.points,old.lifetime_points,old.totals,old.streak_days) then
      raise exception 'Los saldos solo cambian mediante operaciones verificadas.' using errcode='42501';
    end if;
    if new.role is distinct from old.role and not public.mobile_is_admin() then
      raise exception 'No puedes cambiar el rol de tu cuenta.' using errcode='42501';
    end if;
  end if;
  return new;
end;
$$;
create trigger mobile_protect_profile before update on public.profiles
for each row execute function public.mobile_protect_profile();

-- Existing student/public catalog policies remain in place. These policies
-- additionally let institutional administrators see disabled catalog entries.
create policy "mobile catalog admin points" on public.recycle_points for select
to authenticated using (public.mobile_is_admin());
create policy "mobile catalog admin rewards" on public.rewards for select
to authenticated using (public.mobile_is_admin());

create function public.mobile_admin_save_point(
  p_id text, p_expected_revision bigint, p_document jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_row public.recycle_points;
  v_lat double precision;
  v_lng double precision;
begin
  if not public.mobile_is_admin() then raise exception 'Solo administradores institucionales.' using errcode='42501'; end if;
  if p_id is null or length(p_id) not between 1 and 100
    or jsonb_typeof(p_document) is distinct from 'object'
    or p_document - array['name','note','hours','lat','lng','enabled'] <> '{}'::jsonb
    or jsonb_typeof(p_document->'name') is distinct from 'string'
    or length(btrim(p_document->>'name')) not between 1 and 100
    or jsonb_typeof(p_document->'enabled') is distinct from 'boolean'
    or coalesce(jsonb_typeof(p_document->'note'), 'null') not in ('string','null')
    or coalesce(jsonb_typeof(p_document->'hours'), 'null') not in ('string','null')
    or length(coalesce(p_document->>'note','')) > 500
    or length(coalesce(p_document->>'hours','')) > 500
    or coalesce(jsonb_typeof(p_document->'lat'), 'null') not in ('number','null')
    or coalesce(jsonb_typeof(p_document->'lng'), 'null') not in ('number','null') then
    raise exception 'Datos del tacho inválidos.';
  end if;
  v_lat := (p_document->>'lat')::double precision;
  v_lng := (p_document->>'lng')::double precision;
  if (v_lat is null) <> (v_lng is null)
    or (v_lat is not null and (v_lat not between -90 and 90 or v_lng not between -180 and 180)) then
    raise exception 'Coordenadas inválidas.';
  end if;
  -- Serialize repeated creates with the same client-generated identifier.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('mobile-point:' || p_id, 0));
  select * into v_row from public.recycle_points where id=p_id for update;
  if p_expected_revision is null then
    if v_row.id is not null then
      if v_row.mobile_revision=1 and to_jsonb(v_row) @> p_document then return to_jsonb(v_row); end if;
      raise exception 'El identificador ya existe. Actualiza el catálogo.';
    end if;
    insert into public.recycle_points(id,name,note,hours,lat,lng,enabled,capacity,status)
    values(p_id,btrim(p_document->>'name'),coalesce(p_document->>'note',''),coalesce(p_document->>'hours',''),v_lat,v_lng,(p_document->>'enabled')::boolean,100,'ok')
    returning * into v_row;
  else
    if v_row.id is null then raise exception 'El tacho ya no existe.'; end if;
    if v_row.mobile_revision <> p_expected_revision then raise exception 'El tacho cambió. Vuelve a abrirlo antes de guardar.'; end if;
    update public.recycle_points set name=btrim(p_document->>'name'),note=coalesce(p_document->>'note',''),
      hours=coalesce(p_document->>'hours',''),lat=v_lat,lng=v_lng,enabled=(p_document->>'enabled')::boolean
      where id=p_id returning * into v_row;
  end if;
  return to_jsonb(v_row);
end;
$$;

create function public.mobile_admin_save_reward(
  p_id text, p_expected_revision bigint, p_document jsonb
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_row public.rewards;
  v_cost integer;
  v_stock integer;
begin
  if not public.mobile_is_admin() then raise exception 'Solo administradores institucionales.' using errcode='42501'; end if;
  if p_id is null or length(p_id) not between 1 and 100
    or jsonb_typeof(p_document) is distinct from 'object'
    or p_document - array['title','detail','partner','cost','stock','category_id','enabled'] <> '{}'::jsonb
    or jsonb_typeof(p_document->'title') is distinct from 'string'
    or length(btrim(p_document->>'title')) not between 1 and 100
    or jsonb_typeof(p_document->'enabled') is distinct from 'boolean'
    or coalesce(p_document->>'cost','') !~ '^[0-9]{1,7}$'
    or (p_document->>'stock' is not null and p_document->>'stock' !~ '^[0-9]{1,7}$')
    or coalesce(jsonb_typeof(p_document->'detail'), 'null') not in ('string','null')
    or coalesce(jsonb_typeof(p_document->'partner'), 'null') not in ('string','null')
    or length(coalesce(p_document->>'detail','')) > 500
    or length(coalesce(p_document->>'partner','')) > 500 then raise exception 'Datos de recompensa inválidos.'; end if;
  v_cost := (p_document->>'cost')::integer;
  v_stock := (p_document->>'stock')::integer;
  if v_cost not between 1 and 1000000 or v_stock not between 0 and 1000000 then raise exception 'Costo o stock inválido.'; end if;
  if p_document->>'category_id' is not null and not exists(select 1 from public.categories where id=p_document->>'category_id') then
    raise exception 'La categoría ya no está disponible.';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('mobile-reward:' || p_id, 0));
  select * into v_row from public.rewards where id=p_id for update;
  if p_expected_revision is null then
    if v_row.id is not null then
      if v_row.mobile_revision=1 and to_jsonb(v_row) @> p_document then return to_jsonb(v_row); end if;
      raise exception 'El identificador ya existe. Actualiza el catálogo.';
    end if;
    insert into public.rewards(id,title,detail,partner,cost,stock,category_id,enabled,icon)
    values(p_id,btrim(p_document->>'title'),coalesce(p_document->>'detail',''),coalesce(p_document->>'partner',''),v_cost,v_stock,p_document->>'category_id',(p_document->>'enabled')::boolean,'gift')
    returning * into v_row;
  else
    if v_row.id is null then raise exception 'La recompensa ya no existe.'; end if;
    if v_row.mobile_revision <> p_expected_revision then raise exception 'La recompensa cambió. Vuelve a abrirla antes de guardar.'; end if;
    update public.rewards set title=btrim(p_document->>'title'),detail=coalesce(p_document->>'detail',''),
      partner=coalesce(p_document->>'partner',''),cost=v_cost,stock=v_stock,category_id=p_document->>'category_id',
      enabled=(p_document->>'enabled')::boolean,updated_at=now() where id=p_id returning * into v_row;
  end if;
  return to_jsonb(v_row);
end;
$$;

create function public.mobile_admin_delete_catalog(p_kind text,p_id text,p_expected_revision bigint)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_revision bigint;
  v_used boolean;
begin
  if not public.mobile_is_admin() then raise exception 'Solo administradores institucionales.' using errcode='42501'; end if;
  if p_expected_revision is null then raise exception 'Falta la versión del elemento.'; end if;
  if p_kind='points' then
    select mobile_revision into v_revision from public.recycle_points where id=p_id for update;
    if not found then return 'deleted'; end if;
    if v_revision <> p_expected_revision then raise exception 'El tacho cambió. Vuelve a abrirlo.'; end if;
    select exists(select 1 from public.activity where point_id=p_id)
      or exists(select 1 from public.device_captures where point_id=p_id)
      or exists(select 1 from public.device_secrets where point_id=p_id) into v_used;
    if v_used then update public.recycle_points set enabled=false where id=p_id; return 'disabled'; end if;
    delete from public.recycle_points where id=p_id;
  elsif p_kind='rewards' then
    select mobile_revision into v_revision from public.rewards where id=p_id for update;
    if not found then return 'deleted'; end if;
    if v_revision <> p_expected_revision then raise exception 'La recompensa cambió. Vuelve a abrirla.'; end if;
    select exists(select 1 from public.redemptions where reward_id=p_id)
      or exists(select 1 from public.activity where reward_id=p_id) into v_used;
    if v_used then update public.rewards set enabled=false where id=p_id; return 'disabled'; end if;
    delete from public.rewards where id=p_id;
  else raise exception 'Catálogo desconocido.';
  end if;
  return 'deleted';
end;
$$;

revoke all on function public.mobile_admin_save_point(text,bigint,jsonb),
  public.mobile_admin_save_reward(text,bigint,jsonb), public.mobile_admin_delete_catalog(text,text,bigint)
  from public,anon;
grant execute on function public.mobile_admin_save_point(text,bigint,jsonb),
  public.mobile_admin_save_reward(text,bigint,jsonb), public.mobile_admin_delete_catalog(text,text,bigint)
  to authenticated;
notify pgrst, 'reload schema';
commit;
