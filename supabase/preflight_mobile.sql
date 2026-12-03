-- Metadata-only preflight: aborts before any migration changes if the target
-- lacks prerequisites or has already/partially applied these migrations.
do $$
declare
  v_table text;
begin
  foreach v_table in array array['profiles','activity','redemptions','device_captures','recycle_points','rewards'] loop
    if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public' and c.relname=v_table and c.relrowsecurity) then
      raise exception 'Preflight: falta la tabla public.% con RLS habilitado.',v_table;
    end if;
  end loop;
  if to_regprocedure('public._apply_recycling_credit(uuid,text,jsonb,public.activity_source,double precision,double precision)') is null
    or to_regprocedure('public.register_recycling(jsonb,text,public.activity_source,double precision,double precision)') is null
    or to_regprocedure('public.consume_device_capture(uuid)') is null then
    raise exception 'Preflight: no coincide el contrato de captura/acreditación esperado.';
  end if;
  if not exists(select 1 from pg_proc where oid=to_regprocedure('public.register_recycling(jsonb,text,public.activity_source,double precision,double precision)') and prosecdef) then
    raise exception 'Preflight: revisar register_recycling y sus permisos antes de migrar.';
  end if;
  if exists(select 1 from information_schema.columns where table_schema='public' and
    ((table_name='activity' and column_name in('point_id','capture_id','note')) or
     (table_name='redemptions' and column_name in('operation_id','stock_reserved','canceled_at')) or
     (table_name in('recycle_points','rewards') and column_name='mobile_revision'))) then
    raise exception 'Preflight: migración ya aplicada o estado parcial; revisar historial antes de continuar.';
  end if;
end;
$$;
