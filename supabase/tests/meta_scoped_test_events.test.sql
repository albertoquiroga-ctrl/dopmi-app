begin;
set local search_path=public,extensions;
create extension if not exists pgtap with schema extensions;
select no_plan();

insert into auth.users(id,email,raw_user_meta_data,email_confirmed_at)
select ('81280000-0000-4000-8000-00000000000'||n)::uuid,'meta-test-'||n||'@example.test',
  '{"display_name":"Prueba local","terms_version":"development-2026-09-13","terms_accepted":true}',now()
from generate_series(1,2) n;

insert into private.dopmi_meta_ads_test_scope(event_name,actor_id,app_build,starts_at,expires_at)
select kind,'81280000-0000-4000-8000-000000000001',999,clock_timestamp()-interval '1 minute',clock_timestamp()+interval '40 minutes'
from unnest(array['first_adoption_message','first_adoption_submission']) kind;
select ok(not has_table_privilege('authenticated','private.dopmi_meta_ads_test_scope','insert,update,select'),'users cannot select or assign test scopes');
select ok(not has_function_privilege('authenticated','public.dopmi_claim_meta_ads_test_events(uuid[])','execute'),'app cannot run test dispatch');
select throws_ok($$select dopmi_set_meta_ads_gate(true)$$,'55000',null,'normal gate cannot open during a test');
select is((select enabled from private.dopmi_meta_ads_gate),false,'normal gate stays closed');

insert into public.dopmi_adoptions(id,owner_id,pet_name,status,published_at)
values('81281000-0000-4000-8000-000000000001','81280000-0000-4000-8000-000000000002','Luna local','published',now());
insert into public.dopmi_adoptions(
  id,owner_id,pet_name,city,region,story,publisher_name,photos,personality,approximate_latitude,approximate_longitude
) values(
  '81281000-0000-4000-8000-000000000002','81280000-0000-4000-8000-000000000001','Sol local','Monterrey',
  'Nuevo León','Sol es un ejemplo de prueba para el entorno local.','Prueba local',
  array['81280000-0000-4000-8000-000000000001/81281000-0000-4000-8000-000000000002/81284000-0000-4000-8000-000000000002.jpg'],
  array['affectionate','calm'],25.69,-100.32
);
insert into storage.objects(bucket_id,name)
values('dopmi-adoption-photos','81280000-0000-4000-8000-000000000001/81281000-0000-4000-8000-000000000002/81284000-0000-4000-8000-000000000002.jpg');
select set_config('test.ctx','{"advertising_id":"81285000-0000-4000-8000-000000000001","os_version":"16","app_version":"2.3.5","app_build":999}',true);

-- One fixture per event. Even a well-formed context cannot cross the assigned pair.
update private.dopmi_meta_ads_test_scope set actor_id='81280000-0000-4000-8000-000000000002'
where event_name='first_adoption_submission';
set local role authenticated;
select set_config('request.jwt.claim.sub','81280000-0000-4000-8000-000000000001',true);
select dopmi_set_meta_ads_preference(true);
select is(dopmi_meta_ads_action_eligible('first_adoption_submission','81281000-0000-4000-8000-000000000002'),false,'message-only actor cannot preflight own valid submission');
select set_config('request.jwt.claim.sub','81280000-0000-4000-8000-000000000002',true);
select dopmi_set_meta_ads_preference(true);
reset role;
select private.dopmi_enqueue_meta_ads_event('81280000-0000-4000-8000-000000000001','first_adoption_submission',clock_timestamp(),current_setting('test.ctx')::jsonb);
select private.dopmi_enqueue_meta_ads_event('81280000-0000-4000-8000-000000000002','first_adoption_message',clock_timestamp(),current_setting('test.ctx')::jsonb);
select is((select count(*) from private.dopmi_meta_ads_outbox),0::bigint,'neither actor can enqueue the other assigned action');
select private.dopmi_enqueue_meta_ads_event('81280000-0000-4000-8000-000000000002','first_adoption_submission',clock_timestamp(),current_setting('test.ctx')::jsonb);
select set_config('test.revoked_id',(select event_id::text from private.dopmi_meta_ads_outbox),true);
set local role service_role;
select set_config('test.revoked_claim',dopmi_claim_meta_ads_test_events(array[current_setting('test.revoked_id')::uuid])::text,true);
select is(jsonb_array_length(current_setting('test.revoked_claim')::jsonb),1,'matching pair is claimable');
set local role authenticated;
select is(dopmi_set_meta_ads_preference(false),false,'fixture revokes consent after claim');
set local role service_role;
select is(dopmi_meta_ads_event_allowed(current_setting('test.revoked_id')::uuid,(current_setting('test.revoked_claim')::jsonb->0->>'lease_token')::uuid),false,'revocation blocks QA dispatch with a current lease');
reset role;
select is((select advertising_id is null from private.dopmi_meta_ads_outbox where event_id=current_setting('test.revoked_id')::uuid),true,'revocation scrubs the leased identifier');
-- Reset the two local fixtures for the independent canonical product-route case.
delete from private.dopmi_meta_ads_outbox where event_id=current_setting('test.revoked_id')::uuid;
delete from private.dopmi_meta_ads_preferences where is_test;
update private.dopmi_meta_ads_test_scope set actor_id='81280000-0000-4000-8000-000000000001'
where event_name='first_adoption_submission';
set local role authenticated;
select set_config('request.jwt.claim.sub','81280000-0000-4000-8000-000000000002',true);
select is(dopmi_set_meta_ads_preference(true),false,'unlisted account cannot enable consent');
select set_config('request.jwt.claim.sub','81280000-0000-4000-8000-000000000001',true);
select is(dopmi_meta_ads_preference(),false,'a scoped fixture still needs fresh explicit consent');
select set_config('test.thread',dopmi_start_adoption_contact('81281000-0000-4000-8000-000000000001')::text,true);
select is(dopmi_meta_ads_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),false,'no consent prevents native lookup');
select is(dopmi_set_meta_ads_preference(true),true,'fixture can opt in');
select is(dopmi_meta_ads_preference(),true,'current test consent readback');
select is(dopmi_meta_ads_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),true,'scoped real thread passes preflight');
select is(dopmi_meta_ads_action_eligible('first_adoption_submission','81281000-0000-4000-8000-000000000002'),true,'scoped valid draft passes preflight');
select dopmi_send_message_meta_v2(current_setting('test.thread')::uuid,'81282000-0000-4000-8000-000000000001','Build distinto',null,
  current_setting('test.ctx')::jsonb||'{"app_build":998}'::jsonb);
reset role;
select is((select count(*) from private.dopmi_meta_ads_outbox),0::bigint,'wrong build generates no test row');
set local role authenticated;
select dopmi_send_message_meta_v2(current_setting('test.thread')::uuid,'81282000-0000-4000-8000-000000000002','Mensaje local',null,current_setting('test.ctx')::jsonb);
select is(dopmi_transition_adoption_meta('81281000-0000-4000-8000-000000000002',1,'submit',current_setting('test.ctx')::jsonb)->>'status',
  'submitted','real product submission succeeds');
reset role;
select is((select count(*) from private.dopmi_meta_ads_outbox where is_test),2::bigint,'both product RPCs produced test rows');
select set_config('test.contact',(select event_id::text from private.dopmi_meta_ads_outbox where event_name='first_adoption_message'),true);
select set_config('test.submission',(select event_id::text from private.dopmi_meta_ads_outbox where event_name='first_adoption_submission'),true);
set local role service_role;
select is(dopmi_claim_meta_ads_events(10),'[]'::jsonb,'normal worker cannot take any output');
select is(dopmi_purge_expired_meta_ads_events(),0::bigint,'scheduled retention preserves authorized pending rows');
select is(dopmi_claim_meta_ads_test_events(null),'[]'::jsonb,'null test selection cannot fall back to normal claim');
select is(dopmi_claim_meta_ads_test_events(array[gen_random_uuid()]),'[]'::jsonb,'unknown test IDs do not claim other rows');
select throws_ok($$select dopmi_claim_meta_ads_test_events(array[]::uuid[])$$,'22023',null,'empty selection rejected');
select throws_ok($$select dopmi_claim_meta_ads_test_events(array[current_setting('test.contact')::uuid,current_setting('test.contact')::uuid])$$,'22023',null,'duplicate selection rejected');
select set_config('test.claim',dopmi_claim_meta_ads_test_events(array[current_setting('test.contact')::uuid])::text,true);
select is(jsonb_array_length(current_setting('test.claim')::jsonb),1,'only requested row is leased');
select is(current_setting('test.claim')::jsonb->0->>'event_name','Contact','identical standard event for message');
select is(dopmi_complete_meta_ads_event(current_setting('test.contact')::uuid,true,(current_setting('test.claim')::jsonb->0->>'lease_token')::uuid),true,'normal completion can settle a scoped test');
select set_config('test.claim',dopmi_claim_meta_ads_test_events(array[current_setting('test.submission')::uuid])::text,true);
select is(current_setting('test.claim')::jsonb->0->>'event_name','SubmitApplication','identical standard event for submission');
reset role;
select is((select advertising_id is null from private.dopmi_meta_ads_outbox where event_id=current_setting('test.contact')::uuid),true,'completion scrubs identifier');
update private.dopmi_meta_ads_test_scope set starts_at=clock_timestamp()-interval '1 hour', expires_at=clock_timestamp()-interval '30 seconds';
set local role service_role;
select is(dopmi_meta_ads_event_allowed(current_setting('test.submission')::uuid,(current_setting('test.claim')::jsonb->0->>'lease_token')::uuid),false,'expiry denies live lease');
select is(dopmi_purge_expired_meta_ads_events(),1::bigint,'expiry scrubs remaining context');
select is(dopmi_set_meta_ads_gate(true),true,'normal operation available after test ends');
select is(dopmi_claim_meta_ads_events(10),'[]'::jsonb,'normal mode never claims a test');
set local role authenticated;
select is(dopmi_meta_ads_preference(),false,'test consent cannot authorize ordinary measurement');
select is(dopmi_set_meta_ads_preference(true),true,'normal consent still works after separate explicit grant');
select * from finish();
rollback;
