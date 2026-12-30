-- Run as migration owner on a disposable local database after migrations + seed.
-- No fixtures survive; this is deliberately not a production smoke test.
begin;

create function pg_temp.assert_true(ok boolean, message text) returns void
language plpgsql as $$ begin
  if ok is distinct from true then raise exception 'Assertion failed: %', message; end if;
end; $$;

create function pg_temp.expect_error(statement text, expected_state text) returns void
language plpgsql as $$
declare actual_state text;
begin
  begin
    execute statement;
  exception when others then
    get stacked diagnostics actual_state = returned_sqlstate;
  end;
  if actual_state is distinct from expected_state then
    raise exception 'Expected SQLSTATE %, got % for %', expected_state, actual_state, statement;
  end if;
end; $$;

select pg_temp.assert_true((select count(*) = 22 from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity), '22 business tables have RLS');
select pg_temp.assert_true(not exists (select 1 from information_schema.role_table_grants
  where table_schema = 'public' and grantee in ('anon','authenticated','PUBLIC')), 'No browser table grants');
select pg_temp.assert_true(not has_function_privilege('anon','public.create_public_request(text,text,uuid,uuid,text)','EXECUTE')
  and not has_function_privilege('authenticated','public.submit_review(text,integer,text,text)','EXECUTE'), 'RPCs are server-only');
select pg_temp.assert_true(has_function_privilege('service_role','public.create_public_request(text,text,uuid,uuid,text)','EXECUTE')
  and has_table_privilege('service_role','public.requests','INSERT'), 'Explicit server privileges');
select pg_temp.assert_true((select count(*) = 5 from storage.buckets)
  and (select count(*) = 1 from storage.buckets where public), 'Only approved media bucket is public');
select pg_temp.assert_true(not has_table_privilege('authenticated','storage.objects','SELECT')
  and not has_table_privilege('anon','storage.objects','INSERT'), 'No browser storage grants');
select pg_temp.assert_true(not has_table_privilege('service_role','public.audit_logs','UPDATE'), 'Audit append-only for server');
select pg_temp.assert_true((select count(*) = 0 from public.artisans), 'Seed contains no fake artisans');

set local role anon;
select pg_temp.expect_error('select * from public.artisans', '42501');
select pg_temp.expect_error('select * from public.artisan_documents', '42501');
select pg_temp.expect_error($q$select public.submit_review(repeat('a',64),5,'Client','Not allowed')$q$, '42501');
reset role;
set local role authenticated;
select pg_temp.expect_error('select * from public.artisan_documents', '42501');
select pg_temp.expect_error($q$insert into public.admin_memberships(user_id,role)
  values ('90000000-0000-4000-8000-000000000001','OWNER')$q$, '42501');
reset role;

insert into public.service_settings(weekly_hours,exceptional_closures)
values ('{"mon":[{"opens":"08:00","closes":"18:00"}]}', '[{"date":"2027-01-01","reason":"Closed"}]');
select pg_temp.expect_error($q$update public.service_settings set weekly_hours = '{"mon":[{"opens":"18:00","closes":"08:00"}]}'$q$, '23514');
select pg_temp.expect_error($q$update public.service_settings set exceptional_closures = '[{"date":"2027-02-30","reason":"Invalid"}]'$q$, '23514');

insert into auth.users(id) values ('90000000-0000-4000-8000-000000000001');
select pg_temp.expect_error($q$update public.neighborhoods set city_id = '10000000-0000-4000-8000-000000000002'
  where id = '20000000-0000-4000-8000-000000000001'$q$, '23514');
select pg_temp.expect_error($q$select public.create_public_request('Client','+237600000001',
  '30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','A leaking pipe needs repair')$q$, '23514');
update public.cities set accepts_requests = true where slug = 'yaounde';

set local role service_role;
select public.create_public_request('Client','+237600000001','30000000-0000-4000-8000-000000000001',
  '20000000-0000-4000-8000-000000000001','A leaking pipe needs repair');
reset role;
select pg_temp.assert_true((select count(*) = 1 from public.requests), 'Server RPC creates request');
select pg_temp.expect_error($q$select public.create_public_request('Client','not-a-phone',
  '30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','A leaking pipe needs repair')$q$, '23514');
update public.categories set is_active = false where slug = 'plomberie';
select pg_temp.expect_error($q$select public.create_public_request('Client','+237600000001',
  '30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','A leaking pipe needs repair')$q$, '23514');
update public.categories set is_active = true where slug = 'plomberie';

insert into public.artisans(id,slug,public_name,whatsapp_phone,primary_category_id,primary_neighborhood_id,is_active)
values ('50000000-0000-4000-8000-000000000001','test-artisan','Test Artisan','+237600000002',
  '30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001',true);
select pg_temp.assert_true((select count(*) = 1 from public.artisan_neighborhoods), 'Primary coverage created');
select pg_temp.expect_error($q$delete from public.artisan_neighborhoods$q$, '23514');
select pg_temp.expect_error($q$insert into public.artisan_categories(artisan_id,category_id)
  values ('50000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001')$q$, '23514');
select pg_temp.expect_error($q$update public.artisans set status = 'APPROVED'$q$, '23514');

insert into public.artisan_verifications(id,artisan_id,type)
values ('60000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','IDENTITY');
select pg_temp.expect_error($q$update public.artisan_verifications set status = 'APPROVED',legal_name = 'Private Legal Name',
  confirmed_phone = '+237600000002',phone_confirmed_at = now(),reviewed_at = now(),
  reviewed_by = '90000000-0000-4000-8000-000000000001'$q$, '23514');
insert into public.artisan_documents(artisan_id,verification_id,type,object_path,mime_type,size_bytes)
select '50000000-0000-4000-8000-000000000001','60000000-0000-4000-8000-000000000001',kind,
  'test/' || kind || '.jpg','image/jpeg',100 from unnest(array['CNI_FRONT','CNI_BACK','SELFIE']) kind;
update public.artisan_verifications set status = 'APPROVED',legal_name = 'Private Legal Name',
  confirmed_phone = '+237600000002',phone_confirmed_at = now(),reviewed_at = now(),
  reviewed_by = '90000000-0000-4000-8000-000000000001';
update public.artisans set status = 'APPROVED';

select pg_temp.expect_error($q$insert into public.review_invitations(request_id,artisan_id,token_hash)
  select id,'50000000-0000-4000-8000-000000000001',repeat('a',64) from public.requests$q$, '23514');
insert into public.request_assignments(request_id,artisan_id,status,answered_at,created_by)
select id,'50000000-0000-4000-8000-000000000001','ACCEPTED',now(),'90000000-0000-4000-8000-000000000001' from public.requests;
update public.requests set status = 'ASSIGNED',assigned_artisan_id = '50000000-0000-4000-8000-000000000001',assigned_at = now();
set constraints all immediate;
set constraints all deferred;
update public.requests set status = 'COMPLETED',completed_at = now(),client_confirmed_at = now(),confirmation_method = 'WHATSAPP';
insert into public.review_invitations(request_id,artisan_id,token_hash,created_at,expires_at)
select id,assigned_artisan_id,repeat('b',64),now() - interval '2 days',now() - interval '1 day' from public.requests;
select pg_temp.expect_error($q$select public.submit_review(repeat('b',64),5,'Client','Expired')$q$, '22023');
update public.review_invitations set token_hash = repeat('c',64),expires_at = now() + interval '14 days';
select pg_temp.expect_error($q$select public.submit_review(repeat('b',64),5,'Client','Old hash')$q$, '22023');
update public.review_invitations set revoked_at = now();
select pg_temp.expect_error($q$select public.submit_review(repeat('c',64),5,'Client','Revoked')$q$, '22023');
select pg_temp.expect_error($q$update public.review_invitations set revoked_at = null$q$, '23514');
update public.review_invitations set token_hash = repeat('a',64),revoked_at = null;
select pg_temp.expect_error($q$select public.submit_review(repeat('a',64),6,'Client','Great repair')$q$, '23514');
select pg_temp.assert_true((select used_at is null from public.review_invitations), 'Invalid review rolls back token consumption');
set local role service_role;
select public.submit_review(repeat('a',64),5,'Client','Great repair');
reset role;
select pg_temp.assert_true((select used_at is not null from public.review_invitations), 'Review consumes invitation');
select pg_temp.assert_true((select status = 'PENDING' and published_comment is null from public.reviews), 'Review not auto-published');
select pg_temp.expect_error($q$select public.submit_review(repeat('a',64),5,'Client','Duplicate')$q$, '22023');
select pg_temp.expect_error($q$update public.requests set client_confirmed_at = null$q$, '23514');

update public.subscription_plans set is_active = true;
insert into public.payments(id,artisan_id,amount_fcfa,payment_method,receiving_account_code,payment_ref)
values ('70000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001',3000,'MTN_MOMO','TEST','TEST-1');
select pg_temp.expect_error($q$insert into public.subscriptions(artisan_id,plan_id,payment_id,activated_by)
  values ('50000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',
  '70000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000001')$q$, '23514');
update public.payments set status = 'CONFIRMED',received_at = now(),validated_at = now(),validated_by = '90000000-0000-4000-8000-000000000001';
insert into public.subscriptions(artisan_id,plan_id,payment_id,activated_by)
values ('50000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',
  '70000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000001');
select pg_temp.assert_true((select sold_amount_fcfa = 3000 and ends_at - starts_at = interval '720 hours' from public.subscriptions), 'Sold snapshot and fixed duration');
select pg_temp.expect_error($q$insert into public.subscriptions(artisan_id,plan_id,payment_id,activated_by)
  values ('50000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',
  '70000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000001')$q$, '23505');
update public.subscription_plans set amount_fcfa = 4000;
select pg_temp.assert_true((select sold_amount_fcfa = 3000 from public.subscriptions), 'Plan change preserves acquired terms');
update public.subscription_plans set amount_fcfa = 3000;
insert into public.payments(id,artisan_id,amount_fcfa,payment_method,receiving_account_code,payment_ref,
  status,received_at,validated_at,validated_by)
values ('70000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000001',3000,'MTN_MOMO','TEST','TEST-2',
  'CONFIRMED',now(),now(),'90000000-0000-4000-8000-000000000001');
insert into public.subscriptions(artisan_id,plan_id,payment_id,activated_by)
values ('50000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001',
  '70000000-0000-4000-8000-000000000002','90000000-0000-4000-8000-000000000001');
select pg_temp.assert_true((select first.ends_at = second.starts_at from public.subscriptions first
  join public.subscriptions second on first.payment_id = '70000000-0000-4000-8000-000000000001'
    and second.payment_id = '70000000-0000-4000-8000-000000000002'), 'Early renewal starts at acquired expiry');
update public.payments set status = 'REFUNDED',refunded_at = now(),refund_reference = 'REFUND-1';
select pg_temp.assert_true((select bool_and(cancelled_at is not null) from public.subscriptions), 'Refund cancels paid rights');

update public.artisans set whatsapp_phone = '+237600000003';
select pg_temp.assert_true((select status = 'NEEDS_INFORMATION' from public.artisans), 'Phone change removes approval');
select pg_temp.assert_true((select superseded_at is not null from public.artisan_verifications), 'Phone change retires old identity');
set constraints all immediate;
rollback;
