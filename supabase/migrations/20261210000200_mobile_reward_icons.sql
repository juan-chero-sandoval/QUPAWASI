-- Add optional reward icon editing. Existing clients and access controls preserved.
begin;
create or replace function public.mobile_admin_save_reward(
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
    or p_document - array['title','detail','partner','cost','stock','category_id','enabled','icon'] <> '{}'::jsonb
    or jsonb_typeof(p_document->'title') is distinct from 'string'
    or length(btrim(p_document->>'title')) not between 1 and 100
    or jsonb_typeof(p_document->'enabled') is distinct from 'boolean'
    or coalesce(p_document->>'cost','') !~ '^[0-9]{1,7}$'
    or (p_document->>'stock' is not null and p_document->>'stock' !~ '^[0-9]{1,7}$')
    or coalesce(jsonb_typeof(p_document->'detail'), 'null') not in ('string','null')
    or coalesce(jsonb_typeof(p_document->'partner'), 'null') not in ('string','null')
    or length(coalesce(p_document->>'detail','')) > 500
    or length(coalesce(p_document->>'partner','')) > 500 then raise exception 'Datos de recompensa inválidos.'; end if;
  if p_document ? 'icon' and (jsonb_typeof(p_document->'icon') is distinct from 'string' or (p_document->>'icon') !~ '^[a-z][a-z0-9_]{0,49}$') then
    raise exception 'Icono inválido.';
  end if;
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
    values(p_id,btrim(p_document->>'title'),coalesce(p_document->>'detail',''),coalesce(p_document->>'partner',''),v_cost,v_stock,p_document->>'category_id',(p_document->>'enabled')::boolean,coalesce(p_document->>'icon','gift'))
    returning * into v_row;
  else
    if v_row.id is null then raise exception 'La recompensa ya no existe.'; end if;
    if v_row.mobile_revision <> p_expected_revision then raise exception 'La recompensa cambió. Vuelve a abrirla antes de guardar.'; end if;
    update public.rewards set title=btrim(p_document->>'title'),detail=coalesce(p_document->>'detail',''),
      partner=coalesce(p_document->>'partner',''),cost=v_cost,stock=v_stock,category_id=p_document->>'category_id',
      icon=coalesce(p_document->>'icon',icon),enabled=(p_document->>'enabled')::boolean,updated_at=now() where id=p_id returning * into v_row;
  end if;
  return to_jsonb(v_row);
end;
$$;

notify pgrst, 'reload schema';
commit;
