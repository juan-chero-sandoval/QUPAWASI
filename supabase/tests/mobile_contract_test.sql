\echo 'Student contracts: isolation, receipts, rewards and web compatibility'
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('request.jwt.claim.email','qa@alumnos.unp.edu.pe',false);
select public.test_reject($q$update public.profiles set role='admin' where id=auth.uid()$q$,'42501');
select public.test_reject($q$update public.profiles set points=999999 where id=auth.uid()$q$,'42501');
update public.profiles set full_name='QA sintético' where id=auth.uid();
select public.test_assert((select full_name from public.profiles where id=auth.uid())='QA sintético','web profile fields remain editable');
select public.test_assert(has_function_privilege('authenticated',
 'public.register_recycling(jsonb,text,public.activity_source,double precision,double precision)','execute'),'web register permission preserved');
select public.test_assert(exists(select 1 from pg_policies where policyname='device_captures: select pending'),'web pending policy preserved');
select public.test_assert((select count(*) from public.device_captures where not consumed)=1,'web pending capture query');
select public.test_assert((select already_claimed from public.preview_mobile_capture('20000000-0000-4000-8000-000000000001'))=false,'fresh receipt reports already_claimed=false');
select public.claim_device_capture('20000000-0000-4000-8000-000000000001',null,null);
select public.claim_device_capture('20000000-0000-4000-8000-000000000001',null,null);
select public.test_assert((select points from public.profiles where id=auth.uid())=1010,'one credit for repeated receipt');
select public.test_assert((select already_claimed from public.preview_mobile_capture('20000000-0000-4000-8000-000000000001'))=true,'owner preview marks already_claimed=true (ERR-002)');
select public.update_recycling_note((select id from public.activity where capture_id is not null),'nota sintética');
select public.redeem_reward('test-reward','30000000-0000-4000-8000-000000000001');
select public.redeem_reward('test-reward','30000000-0000-4000-8000-000000000001');
select public.test_assert((select points from public.profiles where id=auth.uid())=960,'one debit per operation');
select public.cancel_mobile_redemption((select id from public.redemptions where operation_id='30000000-0000-4000-8000-000000000001'));
select public.cancel_mobile_redemption((select id from public.redemptions where operation_id='30000000-0000-4000-8000-000000000001'));
select public.test_assert((select points from public.profiles where id=auth.uid())=1010,'one refund per cancellation');
select public.test_assert((select stock from public.rewards where id='test-reward')=5,'stock restored once');
select public.register_recycling('[{"material":"pet","qty":1}]','test-point','manual',null,null);
select public.test_assert((select points from public.profiles where id=auth.uid())=1020,'web register remains callable');
select public.redeem_reward('test-reward');
select public.test_assert((select points from public.profiles where id=auth.uid())=970,'one-argument web redemption preserved');
select public.test_reject($q$select public.mobile_admin_save_point('forbidden',null,'{"name":"x","enabled":true}')$q$,'42501');

select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',false);
select public.test_assert((select count(*) from public.activity)=0,'second account cannot read first activity');
select public.test_assert((select count(*) from public.redemptions)=0,'second account cannot read first rewards');
select public.test_reject($q$select * from public.preview_mobile_capture('20000000-0000-4000-8000-000000000001')$q$,'P0001');
select public.test_reject($q$select public.claim_device_capture('20000000-0000-4000-8000-000000000001',null,null)$q$,'P0001');
select set_config('request.jwt.claim.email','qa@example.invalid',false);
select public.test_reject($q$select * from public.preview_mobile_capture('20000000-0000-4000-8000-000000000001')$q$,'42501');
select public.test_reject($q$select public.redeem_reward('test-reward')$q$,'42501');

\echo 'OBS-07/OBS-09/OBS-10: material alias (aluminum->can), consecutive claims and expired QR'
reset role;
insert into public.device_captures(id,point_id,items,created_at,consumed) values
 ('20000000-0000-4000-8000-000000000006','test-point','[{"material":"aluminum","qty":1}]',now(),false),
 ('20000000-0000-4000-8000-000000000007','test-point','[{"material":"pet","qty":2}]',now(),false),
 ('20000000-0000-4000-8000-000000000008','test-point','[{"material":"aluminum","qty":3}]',now(),false),
 ('20000000-0000-4000-8000-000000000009','test-point','[{"material":"pet","qty":4}]',now(),false),
 ('20000000-0000-4000-8000-000000000010','test-point','[{"material":"can","qty":5}]',now(),false),
 ('20000000-0000-4000-8000-000000000017','test-point','[{"material":"pet","qty":1}]',now() - interval '10 minutes',false);
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',false);
select set_config('request.jwt.claim.email','qa2@alumnos.unp.edu.pe',false);
select public.test_assert((select items->0->>'material' from public.preview_mobile_capture('20000000-0000-4000-8000-000000000006'))='can','aluminum preview normalized to can (ERR-001)');
select public.claim_device_capture('20000000-0000-4000-8000-000000000006',null,null);
select public.claim_device_capture('20000000-0000-4000-8000-000000000007',null,null);
select public.claim_device_capture('20000000-0000-4000-8000-000000000008',null,null);
select public.claim_device_capture('20000000-0000-4000-8000-000000000009',null,null);
select public.claim_device_capture('20000000-0000-4000-8000-000000000010',null,null);
select public.test_assert((select count(*) from public.activity where user_id=auth.uid() and type='recycle')=5,'consecutive PET and aluminum/can captures credited (I2-14/I2-16)');
select public.test_reject($q$select * from public.preview_mobile_capture('20000000-0000-4000-8000-000000000017')$q$,'P0001');
select public.test_reject($q$select public.claim_device_capture('20000000-0000-4000-8000-000000000017',null,null)$q$,'P0001');
select public.test_reject($q$select * from public.preview_mobile_capture('20000000-0000-4000-8000-000000000099')$q$,'P0001');

\echo 'Admin contracts: authorization, idempotence, validation and history'
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',false);
select set_config('request.jwt.claim.email','qa@example.invalid',false);
select public.test_assert(not public.mobile_is_admin(),'non-institutional admin denied');
select set_config('request.jwt.claim.email','admin-qa@alumnos.unp.edu.pe',false);
select public.test_assert(public.mobile_is_admin(),'institutional admin allowed');
select public.mobile_admin_save_point('new-point',null,'{"name":"Nuevo tacho","note":"","hours":"","lat":null,"lng":null,"enabled":true}');
select public.mobile_admin_save_point('new-point',null,'{"name":"Nuevo tacho","note":"","hours":"","lat":null,"lng":null,"enabled":true}');
select public.test_assert((select mobile_revision from public.recycle_points where id='new-point')=1,'create retry does not update or duplicate');
select public.test_reject($q$select public.mobile_admin_save_point('bad-point',null,'{"name":"x","enabled":true,"lat":91,"lng":1}')$q$,'P0001');
select public.test_reject($q$select public.mobile_admin_save_point('bad-point',null,'{"name":"x","enabled":true,"role":"admin"}')$q$,'P0001');
select public.test_reject($q$select public.mobile_admin_save_point('new-point',0,'{"name":"x","enabled":true}')$q$,'P0001');
select public.mobile_admin_save_point('new-point',1,'{"name":"Tacho actualizado","enabled":false}');
select public.test_assert((select count(*) from public.recycle_points where id='new-point' and not enabled)=1,'admin sees disabled points');
select public.mobile_admin_save_reward('new-reward',null,'{"title":"Premio","detail":"","partner":"","cost":20,"stock":0,"category_id":"test-category","enabled":true}');
select public.mobile_admin_save_reward('new-reward',null,'{"title":"Premio","detail":"","partner":"","cost":20,"stock":0,"category_id":"test-category","enabled":true}');
select public.test_assert((select mobile_revision from public.rewards where id='new-reward')=1,'reward create retry');
select public.test_reject($q$select public.mobile_admin_save_reward('bad-reward',null,'{"title":"x","enabled":true,"cost":0}')$q$,'P0001');
select public.test_reject($q$select public.mobile_admin_save_reward('bad-reward',null,'{"title":"x","enabled":true,"cost":10,"stock":-1}')$q$,'P0001');
select public.test_reject($q$select public.mobile_admin_save_reward('bad-reward',null,'{"title":"x","enabled":true,"cost":10,"category_id":"missing"}')$q$,'P0001');
select public.mobile_admin_save_reward('icon-reward',null,'{"title":"Icono","enabled":true,"cost":10,"icon":"leaf"}');
select public.test_assert((select icon from public.rewards where id='icon-reward')='leaf','admin saves reward icon');
select public.mobile_admin_save_reward('icon-reward',1,'{"title":"Icono actualizado","enabled":true,"cost":10}');
select public.test_assert((select icon from public.rewards where id='icon-reward')='leaf','legacy update preserves icon');
select public.test_reject($q$select public.mobile_admin_save_reward('invalid-icon',null,'{"title":"Icono","enabled":true,"cost":10,"icon":"../invalid"}')$q$,'P0001');
select public.test_assert(public.mobile_admin_delete_catalog('rewards','new-reward',1)='deleted','unused reward deleted');
select public.test_assert(public.mobile_admin_delete_catalog('points','new-point',2)='deleted','unused point deleted');
select public.test_assert(public.mobile_admin_delete_catalog('points','test-point',1)='disabled','used point keeps history');
select public.test_assert(public.mobile_admin_delete_catalog('rewards','test-reward',4)='disabled','used reward keeps history');
reset role;
update public.rewards set title='Cambio web' where id='test-reward';
set role authenticated;
select public.test_reject($q$select public.mobile_admin_save_reward('test-reward',5,'{"title":"Edición vieja","enabled":true,"cost":10}')$q$,'P0001');
select public.test_assert((select count(*) from public.redemptions)=0,'admin catalog does not reveal other account redemptions');
set role anon;
select public.test_reject($q$select public.mobile_admin_save_point('anon-point',null,'{"name":"x","enabled":true}')$q$,'42501');
reset role;
select public.test_assert((select count(*) from public.recycle_points where id in('new-point','bad-point','forbidden','anon-point'))=0,'rejections have no side effects');
\echo 'PASS: student/admin contracts and deployed web signatures'
