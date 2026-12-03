-- Read-only metadata checks after applying the mobile package. No account,
-- balance, personal profile or activity rows are selected.
select c.table_name,c.column_name,c.data_type
from information_schema.columns c where c.table_schema='public' and (
 (c.table_name='activity' and c.column_name in('capture_id','point_id','note')) or
 (c.table_name='redemptions' and c.column_name in('operation_id','stock_reserved','canceled_at')) or
 (c.table_name in('recycle_points','rewards') and c.column_name='mobile_revision'))
order by c.table_name,c.column_name;

select p.oid::regprocedure as signature,p.prosecdef as security_definer,
 has_function_privilege('anon',p.oid,'execute') as anon_execute,
 has_function_privilege('authenticated',p.oid,'execute') as account_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname in('preview_mobile_capture','claim_device_capture',
 'update_recycling_note','redeem_reward','cancel_mobile_redemption',
 'mobile_admin_save_point','mobile_admin_save_reward','mobile_admin_delete_catalog')
order by p.oid::regprocedure::text;

select tablename,policyname,cmd from pg_policies
where schemaname='public' and tablename in('profiles','activity','redemptions','device_captures','recycle_points','rewards')
order by tablename,policyname;

select event_object_table,trigger_name from information_schema.triggers
where trigger_schema='public' and trigger_name in('mobile_protect_profile','mobile_point_revision','mobile_reward_revision')
order by event_object_table;
