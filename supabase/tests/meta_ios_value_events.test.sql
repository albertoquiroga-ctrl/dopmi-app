begin;
set local search_path=public,extensions;
create extension if not exists pgtap with schema extensions;
select no_plan();

insert into auth.users(id,email,raw_user_meta_data,email_confirmed_at)
select ('91280000-0000-4000-8000-00000000000'||n)::uuid,'meta-ios-'||n||'@example.test',
  '{"display_name":"Cuenta de prueba","terms_version":"development-2026-09-13","terms_accepted":true}',now()
from generate_series(1,5) n;
insert into public.dopmi_adoptions(id,owner_id,pet_name,status,published_at)
values('91281000-0000-4000-8000-000000000001','91280000-0000-4000-8000-000000000001','Luna','published',now());

select set_config('test.ios',
  '{"platform":"ios","att_authorized":true,"advertising_id":"91285000-0000-4000-8000-000000000001","os_version":"18.1","app_version":"2.3.5","app_build":498}',true);
select ok(not has_function_privilege('anon','public.dopmi_meta_ios_preference()','execute'),'anonymous cannot access iOS consent');
select ok(not has_function_privilege('authenticated','public.dopmi_set_meta_ios_gate(boolean)','execute'),'user cannot open iOS gate');
select ok(not has_function_privilege('authenticated','public.dopmi_claim_meta_ads_events_v2(integer)','execute'),'user cannot acquire leases');
select ok(not has_table_privilege('authenticated','private.dopmi_meta_ios_preferences','select'),'no direct consent access');
select ok(not has_table_privilege('authenticated','private.dopmi_meta_ios_qa_actors','select'),'no direct read of the iOS QA roster');
select ok(not has_table_privilege('service_role','private.dopmi_meta_ios_qa_actors','insert'),'worker cannot modify the iOS QA roster');
select is(dopmi_set_meta_ads_gate(true),true,'general value events on');
set local role authenticated;
select set_config('request.jwt.claim.sub','91280000-0000-4000-8000-000000000002',true);
select is(dopmi_meta_ios_enabled(),false,'Android does not enable iOS');
select is(dopmi_set_meta_ios_preference(true),false,'no grant while disabled');
set local role service_role;
select is(dopmi_set_meta_ios_gate(true),true,'separate iOS release');
set local role authenticated;
select is(dopmi_set_meta_ads_preference(true),true,'Android consent');
select is(dopmi_meta_ios_preference(),false,'Android consent cannot authorize iOS');
select set_config('test.thread',dopmi_start_adoption_contact('91281000-0000-4000-8000-000000000001')::text,true);
select is(dopmi_meta_ios_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),false,'preflight denies without iOS choice');
select is(dopmi_set_meta_ios_preference(true),true,'independent opt in');
select is(dopmi_meta_ios_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),true,'greeting does not count');
select is(dopmi_send_message_meta_v2(current_setting('test.thread')::uuid,'91282000-0000-4000-8000-000000000001',
  'Primer mensaje',null,current_setting('test.ios')::jsonb)->'message'->>'body','Primer mensaje','canonical send accepted');
select is(dopmi_set_meta_ads_preference(false),false,'Android withdrawal is independent');
select is(dopmi_meta_ios_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),false,'first event consumed');
select is(dopmi_set_meta_ads_preference(true),true,'second platform opt-in');
select is(dopmi_meta_ads_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),false,'shared deduplication');
set local role service_role;
select is(dopmi_claim_meta_ads_events(10),'[]'::jsonb,'old Android worker cannot claim iOS');
select set_config('test.claim',dopmi_claim_meta_ads_events_v2(10)::text,true);
select is(jsonb_array_length(current_setting('test.claim')::jsonb),1,'one confirmed action');
select is(current_setting('test.claim')::jsonb->0->>'event_name','Contact','correct action');
select is(current_setting('test.claim')::jsonb->0->>'platform','ios','iOS context');
select is(current_setting('test.claim')::jsonb->0->'att_authorized','true'::jsonb,'ATT confirmed');
select is(dopmi_meta_ads_event_allowed((current_setting('test.claim')::jsonb->0->>'event_id')::uuid,
  (current_setting('test.claim')::jsonb->0->>'lease_token')::uuid),true,'current grant and lease authorize');
reset role;
insert into private.dopmi_meta_ios_qa_actors(actor_id) values('91280000-0000-4000-8000-000000000002');
set local role service_role;
select is(dopmi_meta_ads_event_allowed((current_setting('test.claim')::jsonb->0->>'event_id')::uuid,
  (current_setting('test.claim')::jsonb->0->>'lease_token')::uuid),false,'iOS QA roster blocks an active lease');
set local role authenticated;
select is(dopmi_meta_ads_preference(),true,'iOS QA roster preserves the Android grant');
reset role;
delete from private.dopmi_meta_ios_qa_actors where actor_id='91280000-0000-4000-8000-000000000002';
create table if not exists private.dopmi_growth_qa_actors(actor_id uuid primary key);
insert into private.dopmi_growth_qa_actors(actor_id) values('91280000-0000-4000-8000-000000000002');
set local role service_role;
select is(dopmi_meta_ads_event_allowed((current_setting('test.claim')::jsonb->0->>'event_id')::uuid,
  (current_setting('test.claim')::jsonb->0->>'lease_token')::uuid),false,'QA designation blocks an active lease');
reset role;
delete from private.dopmi_growth_qa_actors where actor_id='91280000-0000-4000-8000-000000000002';
set local role authenticated;
select is(dopmi_set_meta_ios_preference(false),false,'iOS withdrawal');
select is(dopmi_meta_ads_preference(),true,'Android grant unaffected');
set local role service_role;
select is(dopmi_meta_ads_event_allowed((current_setting('test.claim')::jsonb->0->>'event_id')::uuid,
  (current_setting('test.claim')::jsonb->0->>'lease_token')::uuid),false,'withdrawal invalidates active lease');
reset role;
select ok(exists(select 1 from private.dopmi_meta_ads_outbox where platform='ios' and advertising_id is null and lease_token is null),
  'withdrawal purges ID and retains receipt');

insert into private.dopmi_meta_ios_qa_actors(actor_id) values('91280000-0000-4000-8000-000000000004');
set local role authenticated;
select set_config('request.jwt.claim.sub','91280000-0000-4000-8000-000000000004',true);
select is(dopmi_set_meta_ios_preference(true),true,'QA can exercise the consent control');
select set_config('test.thread',dopmi_start_adoption_contact('91281000-0000-4000-8000-000000000001')::text,true);
select is(dopmi_meta_ios_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),false,
  'iOS QA roster denies preflight before the first message');
select is(dopmi_send_message_meta_v2(current_setting('test.thread')::uuid,gen_random_uuid(),
  'Mensaje de prueba',null,current_setting('test.ios')::jsonb)->'message'->>'body',
  'Mensaje de prueba','iOS QA exclusions preserve the product action');
reset role;
select ok(not exists(select 1 from private.dopmi_meta_ads_outbox where actor_id='91280000-0000-4000-8000-000000000004'),
  'iOS QA roster prevents queueing even if context is sent');

set local role authenticated;
select set_config('request.jwt.claim.sub','91280000-0000-4000-8000-000000000003',true);
select set_config('test.thread',dopmi_start_adoption_contact('91281000-0000-4000-8000-000000000001')::text,true);
select is(dopmi_set_meta_ios_preference(true),true,'second user opts in');
select is(dopmi_send_message_meta_v2(current_setting('test.thread')::uuid,gen_random_uuid(),
  'Sin permiso ATT',null,current_setting('test.ios')::jsonb||'{"att_authorized":false}'::jsonb)->'message'->>'body',
  'Sin permiso ATT','denied ATT preserves canonical action');
select is(dopmi_meta_ios_action_eligible('first_adoption_message',current_setting('test.thread')::uuid),false,
  'no first message after a previous unmeasured send');
select is(dopmi_send_message_meta_v2(current_setting('test.thread')::uuid,gen_random_uuid(),
  'Después del permiso',null,current_setting('test.ios')::jsonb)->'message'->>'body','Después del permiso','bypassing preflight does not backfill');
set local role service_role;
select is(dopmi_claim_meta_ads_events_v2(10),'[]'::jsonb,'no event for denied ATT or later second message');

reset role;
insert into public.dopmi_adoptions(
  id,owner_id,pet_name,city,region,story,publisher_name,photos,personality,approximate_latitude,approximate_longitude
) values(
  '91281000-0000-4000-8000-000000000002','91280000-0000-4000-8000-000000000003','Sol','Monterrey',
  'Nuevo León','Sol busca una familia que le dedique tiempo.','Cuenta de prueba',
  array['91280000-0000-4000-8000-000000000003/91281000-0000-4000-8000-000000000002/91284000-0000-4000-8000-000000000002.jpg'],
  array['affectionate','calm'],25.69,-100.32
);
insert into storage.objects(bucket_id,name)
values('dopmi-adoption-photos','91280000-0000-4000-8000-000000000003/91281000-0000-4000-8000-000000000002/91284000-0000-4000-8000-000000000002.jpg');
set local role authenticated;
select is(dopmi_meta_ios_action_eligible('first_adoption_submission','91281000-0000-4000-8000-000000000002'),true,'valid first draft eligible');
select is(dopmi_transition_adoption_meta('91281000-0000-4000-8000-000000000002',1,'submit',
  current_setting('test.ios')::jsonb)->>'status','submitted','server confirms submission');
set local role service_role;
select set_config('test.submit',dopmi_claim_meta_ads_events_v2(10)::text,true);
select is(current_setting('test.submit')::jsonb->0->>'event_name','SubmitApplication','submission not approval');
select is(dopmi_set_meta_ios_gate(false),false,'close only iOS');
select is(dopmi_meta_ads_event_allowed((current_setting('test.submit')::jsonb->0->>'event_id')::uuid,
  (current_setting('test.submit')::jsonb->0->>'lease_token')::uuid),false,'closed gate invalidates lease');
set local role authenticated;
select is(dopmi_meta_ios_preference(),true,'grant visible even while disabled');
select is(dopmi_set_meta_ios_preference(false),false,'withdrawal possible while disabled');
reset role;
select ok((select enabled and not ios_enabled from private.dopmi_meta_ads_gate),'general gate remains open');
select ok(not exists(select 1 from private.dopmi_meta_ads_outbox where platform='ios' and advertising_id is not null),'all identifiers cleared');
select * from finish();
rollback;
