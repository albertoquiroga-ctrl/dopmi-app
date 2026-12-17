begin;

-- A device's ATT indication is evidence from the native bridge at emission.
-- The account grant is separate from Android, lifecycle and Analytics consent.
alter table private.dopmi_meta_ads_gate
  add column ios_enabled boolean not null default false;

create table private.dopmi_meta_ios_preferences (
  actor_id uuid primary key references auth.users(id) on delete cascade,
  notice_version text not null check (notice_version='meta-ios-2026-12-17'),
  granted_at timestamptz not null default clock_timestamp()
);
alter table private.dopmi_meta_ios_preferences enable row level security;
revoke all on private.dopmi_meta_ios_preferences from public,anon,authenticated,service_role;

-- Keep the existing unique (actor_id,event_name) key across platforms.
alter table private.dopmi_meta_ads_outbox
  add column platform text not null default 'android' check (platform in ('android','ios')),
  add column att_authorized boolean,
  add constraint dopmi_meta_platform_context check (
    (platform='android' and att_authorized is null)
    or (platform='ios' and not is_test and att_authorized is true)
  );

-- Gate the new production route against the QA registry when #26 is
-- installed, regardless of the order in which the migrations are applied.
create function private.dopmi_meta_ios_qa(actor uuid) returns boolean
language plpgsql stable set search_path='' as $$
begin
  if exists(select 1 from private.dopmi_meta_ads_test_scope t where t.actor_id=actor) then return true; end if;
  if to_regclass('private.dopmi_growth_qa_actors') is null then return false; end if;
  return exists(select 1 from private.dopmi_growth_qa_actors q where q.actor_id=actor);
end;
$$;
revoke all on function private.dopmi_meta_ios_qa(uuid) from public,anon,authenticated,service_role;

-- Only an iOS-aware worker can claim iOS rows, even during rolling upgrades.
-- The dispatch check uses this same view after the lease and immediately before POST.
create view private.dopmi_meta_active_grants with (security_invoker=true) as
  select actor_id,granted_at,is_test,'android'::text as platform
  from private.dopmi_meta_ads_preferences
  union all
  select p.actor_id,p.granted_at,false,'ios'::text
  from private.dopmi_meta_ios_preferences p
  join private.dopmi_meta_ads_gate g on g.singleton and g.enabled and g.ios_enabled
  where p.notice_version='meta-ios-2026-12-17' and not private.dopmi_meta_ios_qa(p.actor_id);
revoke all on private.dopmi_meta_active_grants from public,anon,authenticated,service_role;

create function public.dopmi_meta_ios_enabled() returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from private.dopmi_meta_ads_gate
    where singleton and enabled and ios_enabled);
$$;

create function public.dopmi_meta_ios_preference() returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from private.dopmi_meta_ios_preferences p
    join public.profiles profile on profile.id=p.actor_id and profile.account_status='active'
    join auth.users u on u.id=p.actor_id and u.deleted_at is null
    where p.actor_id=(select auth.uid()) and p.notice_version='meta-ios-2026-12-17');
$$;

create function public.dopmi_set_meta_ios_preference(enabled boolean) returns boolean
language plpgsql security definer set search_path='' as $$
declare
  actor uuid := auth.uid();
begin
  if actor is null or enabled is null then
    raise exception 'Se requiere una elección y sesión válidas' using errcode='42501';
  end if;
  if enabled then
    perform 1 from private.dopmi_meta_ads_gate g where g.singleton and g.enabled and g.ios_enabled for share;
    if not found then return false; end if;
    perform private.dopmi_require_actor();
    if not exists(select 1 from auth.users u where u.id=actor and u.deleted_at is null) then return false; end if;
    insert into private.dopmi_meta_ios_preferences(actor_id,notice_version)
      values(actor,'meta-ios-2026-12-17') on conflict(actor_id) do nothing;
    return true;
  end if;
  delete from private.dopmi_meta_ios_preferences where actor_id=actor;
  update private.dopmi_meta_ads_outbox
    set advertising_id=null,os_version=null,app_version=null,app_build=null,lease_token=null,lease_until=null
    where actor_id=actor and platform='ios' and advertising_id is not null;
  return false;
end;
$$;

create function public.dopmi_set_meta_ios_gate(enabled boolean) returns boolean
language plpgsql security definer set search_path='' as $$
begin
  if enabled is null then raise exception 'Estado requerido' using errcode='22023'; end if;
  update private.dopmi_meta_ads_gate g set ios_enabled=$1 where g.singleton and (g.enabled or not $1);
  if not found then return false; end if;
  if not enabled then
    update private.dopmi_meta_ads_outbox
      set advertising_id=null,os_version=null,app_version=null,app_build=null,lease_token=null,lease_until=null
      where platform='ios' and advertising_id is not null;
  end if;
  return enabled;
end;
$$;

-- The product RPCs call enqueue only after a successful *new* adopter send
-- or initial submission. Count that row only in the post-write check.
create function private.dopmi_meta_ios_first(actor uuid, kind text, after_write boolean) returns boolean
language sql stable set search_path='' as $$
  select case kind
    when 'first_adoption_message' then
      (select count(*)=after_write::integer from (
         select 1 from public.dopmi_threads t
         join public.dopmi_messages m on m.thread_id=t.id and m.sender_id=t.adopter_id
         where t.adopter_id=actor and m.origin in ('user','unknown') limit 2
       ) history)
    when 'first_adoption_submission' then
      (select count(*)=after_write::integer from (
         select 1 from public.dopmi_adoptions a where a.owner_id=actor
           and (a.submitted_at is not null or a.published_at is not null) limit 2
       ) history)
    else false end;
$$;
revoke all on function private.dopmi_meta_ios_first(uuid,text,boolean) from public,anon,authenticated,service_role;

create or replace function public.dopmi_set_meta_ads_gate(enabled boolean) returns boolean
language plpgsql security definer set search_path='' as $$
begin
  if enabled is null then
    raise exception 'Especifica el estado de la medición publicitaria' using errcode='22023';
  end if;
  update private.dopmi_meta_ads_gate g set enabled=$1,ios_enabled=g.ios_enabled and $1 where g.singleton;
  if not enabled then
    delete from private.dopmi_meta_ads_preferences;
    update private.dopmi_meta_ads_outbox o
      set advertising_id=null,os_version=null,app_version=null,app_build=null,lease_token=null,lease_until=null
      where o.advertising_id is not null;
  end if;
  return enabled;
end;
$$;

create or replace function public.dopmi_set_meta_ads_preference(enabled boolean) returns boolean
language plpgsql security definer set search_path='' as $$
declare
  actor uuid := auth.uid();
  gate_enabled boolean;
begin
  if actor is null then
    raise exception 'Inicia sesión para controlar la medición publicitaria' using errcode='42501';
  end if;
  if enabled is null then
    raise exception 'Confirma tu preferencia de medición publicitaria' using errcode='22023';
  end if;
  select g.enabled into gate_enabled from private.dopmi_meta_ads_gate g where g.singleton for share;
  if enabled then
    if gate_enabled is distinct from true and not private.dopmi_meta_ads_test_allows(actor) then return false; end if;
    perform private.dopmi_require_actor();
    if not exists(select 1 from auth.users u where u.id=actor and u.deleted_at is null) then return false; end if;
    insert into private.dopmi_meta_ads_preferences as p(actor_id,notice_version,is_test)
      values(actor,'meta-ads-2026-11-22',not gate_enabled)
      on conflict(actor_id) do update set is_test=excluded.is_test,granted_at=excluded.granted_at
      where p.is_test<>excluded.is_test or (p.is_test and not private.dopmi_meta_ads_test_allows(actor,null,null,p.granted_at));
    return true;
  end if;
  delete from private.dopmi_meta_ads_preferences p where p.actor_id=actor;
  update private.dopmi_meta_ads_outbox o
    set advertising_id=null,os_version=null,app_version=null,app_build=null,lease_token=null,lease_until=null
    where o.actor_id=actor and o.platform='android' and o.advertising_id is not null;
  return false;
end;
$$;

create function public.dopmi_meta_ios_action_eligible(p_event_kind text,p_target_id uuid) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare
  actor uuid;
  draft public.dopmi_adoptions;
begin
  if p_target_id is null or p_event_kind is null
    or p_event_kind not in ('first_adoption_message','first_adoption_submission')
    or not public.dopmi_meta_ios_enabled() or not public.dopmi_meta_ios_preference() then
    return false;
  end if;

  actor := private.dopmi_require_actor();
  if private.dopmi_meta_ios_qa(actor) or not private.dopmi_meta_ios_first(actor,p_event_kind,false) then return false; end if;
  if exists(select 1 from private.dopmi_meta_ads_outbox o where o.actor_id=actor and o.event_name=p_event_kind) then
    return false;
  end if;

  if p_event_kind='first_adoption_message' then
    return exists(
      select 1 from public.dopmi_threads t
      join public.profiles recipient on recipient.id=t.owner_id and recipient.account_status='active'
      where t.id=p_target_id and t.adopter_id=actor and t.status='active'
    );
  end if;

  select a.* into draft from public.dopmi_adoptions a where a.id=p_target_id and a.owner_id=actor;
  if not found or not private.dopmi_meta_ads_initial_adoption(draft) then return false; end if;

  if to_regprocedure('private.dopmi_adoption_validate(public.dopmi_adoptions)') is not null then
    perform private.dopmi_adoption_validate(draft);
    return true;
  end if;
  -- Legacy canonical transitions inline the submission checks.
  return draft.species is not null and draft.sex is not null and draft.size is not null
    and char_length(draft.pet_name)>0 and char_length(draft.city)>0 and char_length(draft.region)>0
    and char_length(draft.story)>=20 and char_length(draft.publisher_name)>0 and cardinality(draft.photos)>0
    and not exists(
      select 1 from unnest(draft.photos) photo where not exists(
        select 1 from storage.objects o where o.bucket_id='dopmi-adoption-photos' and o.name=photo
      )
    );
exception when insufficient_privilege or invalid_parameter_value then
  return false;
end;
$$;

create or replace function private.dopmi_enqueue_meta_ads_event(actor uuid,event_name text,occurred_at timestamptz,context jsonb) returns void
language plpgsql set search_path='' as $$
declare
  gate_enabled boolean;
  ios boolean := (context->>'platform') is not distinct from 'ios';
  ad_id text := context->>'advertising_id';
  os_version text := context->>'os_version';
  app_version text := context->>'app_version';
  app_build text := context->>'app_build';
begin
  if jsonb_typeof(context) is distinct from 'object' then return; end if;
  if ios then
    if context->'att_authorized' is distinct from 'true'::jsonb then return; end if;
    context := context - array['platform','att_authorized'];
  end if;
  if not (context ?& array['advertising_id','os_version','app_version','app_build'])
    or context - array['advertising_id','os_version','app_version','app_build'] <> '{}'::jsonb
    or jsonb_typeof(context->'advertising_id') <> 'string'
    or jsonb_typeof(context->'os_version') <> 'string'
    or jsonb_typeof(context->'app_version') <> 'string'
    or jsonb_typeof(context->'app_build') not in ('string','number')
    or ad_id is null
    or ad_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    or ad_id='00000000-0000-0000-0000-000000000000'
    or os_version is null or os_version !~ '^[0-9][0-9A-Za-z._+-]{0,23}$'
    or app_version is null or char_length(app_version)>24
    or app_version !~ '^[0-9]+(\.[0-9]+){1,3}([+-][0-9A-Za-z.-]+)?$'
    or app_build is null or app_build !~ '^[1-9][0-9]{0,9}$'
  then return; end if;
  if app_build::bigint>2100000000 then return; end if;

  select g.enabled into gate_enabled from private.dopmi_meta_ads_gate g where g.singleton for share;
  if ios then
    if gate_enabled is distinct from true or not public.dopmi_meta_ios_enabled() then return; end if;
    perform 1 from private.dopmi_meta_ios_preferences p
      join public.profiles profile on profile.id=p.actor_id and profile.account_status='active'
      join auth.users u on u.id=p.actor_id and u.deleted_at is null
      where p.actor_id=actor and p.granted_at<=occurred_at and p.notice_version='meta-ios-2026-12-17'
      for share of p;
    if not found or private.dopmi_meta_ios_qa(actor) or not private.dopmi_meta_ios_first(actor,event_name,true) then return; end if;
    insert into private.dopmi_meta_ads_outbox(
      actor_id,event_name,event_at,advertising_id,os_version,app_version,app_build,platform,att_authorized
    ) values(actor,event_name,occurred_at,ad_id::uuid,os_version,app_version,app_build::integer,'ios',true)
    on conflict on constraint dopmi_meta_ads_outbox_actor_id_event_name_key do nothing;
    return;
  end if;
  if gate_enabled is distinct from true and not private.dopmi_meta_ads_test_allows(
    actor,event_name,app_build::integer,occurred_at) then return; end if;
  perform 1 from private.dopmi_meta_ads_preferences p
    join public.profiles profile on profile.id=p.actor_id and profile.account_status='active'
    join auth.users u on u.id=p.actor_id and u.deleted_at is null
    where p.actor_id=actor and p.is_test=not gate_enabled and p.granted_at<=occurred_at
      and (gate_enabled or private.dopmi_meta_ads_test_allows(actor,event_name,app_build::integer,p.granted_at))
    for share of p;
  if not found then return; end if;

  insert into private.dopmi_meta_ads_outbox(actor_id,event_name,event_at,advertising_id,os_version,app_version,app_build,is_test)
  values(actor,event_name,occurred_at,ad_id::uuid,os_version,app_version,app_build::integer,not gate_enabled)
  on conflict on constraint dopmi_meta_ads_outbox_actor_id_event_name_key do nothing;
exception when others then
  -- A telemetry write failure must not roll back the enclosing product action.
  raise warning 'Dopmi Meta event enqueue failed (SQLSTATE %)',sqlstate;
end;
$$;

create or replace function public.dopmi_purge_expired_meta_ads_events() returns bigint
language plpgsql security definer set search_path='' as $$
declare
  gate_enabled boolean;
  checked_at timestamptz;
  cleared bigint;
begin
  select g.enabled into gate_enabled from private.dopmi_meta_ads_gate g where g.singleton for share;
  checked_at := clock_timestamp();
  update private.dopmi_meta_ads_outbox o
    set advertising_id=null,os_version=null,app_version=null,app_build=null,lease_token=null,lease_until=null
    where o.advertising_id is not null
    and (
      (not o.is_test and gate_enabled is distinct from true)
      or (o.is_test and not private.dopmi_meta_ads_test_allows(o.actor_id,o.event_name,o.app_build,o.event_at))
      or o.event_at<=checked_at-interval '24 hours'
      or (o.attempts>=5 and (o.lease_until is null or o.lease_until<=checked_at))
      or not exists(
        select 1 from private.dopmi_meta_active_grants p
        join public.profiles profile on profile.id=p.actor_id and profile.account_status='active'
        join auth.users u on u.id=p.actor_id and u.deleted_at is null
        where p.actor_id=o.actor_id and p.is_test=o.is_test and p.platform=o.platform
          and (p.platform='android' or (p.granted_at<=o.event_at and o.att_authorized is true))
      )
    );
  get diagnostics cleared = row_count;
  return cleared;
end;
$$;

create function private.dopmi_claim_meta_ads_batch(batch_size integer, test_ids uuid[], multi_platform boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  gate_enabled boolean;
  claim_at timestamptz := clock_timestamp();
  result jsonb;
begin
  if batch_size is null or batch_size not between 1 and 50 then
    raise exception 'El lote debe contener de 1 a 50 eventos' using errcode='22023';
  end if;
  select g.enabled into gate_enabled from private.dopmi_meta_ads_gate g where g.singleton for share;
  if (test_ids is null and not gate_enabled) or (test_ids is not null and gate_enabled) then return '[]'::jsonb; end if;
  if test_ids is not null and (cardinality(test_ids) not between 1 and 2 or
      cardinality(test_ids)<>(select count(distinct id) from unnest(test_ids) id)) then
    raise exception 'Invalid test event selection' using errcode='22023';
  end if;

  perform public.dopmi_purge_expired_meta_ads_events();

  with due as (
    select o.event_id from private.dopmi_meta_ads_outbox o
    join private.dopmi_meta_active_grants p on p.actor_id=o.actor_id and p.is_test=o.is_test and p.platform=o.platform
      and (p.platform='android' or (p.granted_at<=o.event_at and o.att_authorized is true))
    join public.profiles profile on profile.id=o.actor_id and profile.account_status='active'
    join auth.users u on u.id=o.actor_id and u.deleted_at is null
    where (multi_platform or o.platform='android')
      and ((test_ids is null and not o.is_test)
        or (test_ids is not null and o.is_test and o.event_id=any(test_ids)
          and private.dopmi_meta_ads_test_allows(o.actor_id,o.event_name,o.app_build,o.event_at)
          and private.dopmi_meta_ads_test_allows(o.actor_id,o.event_name,o.app_build,p.granted_at)))
      and o.advertising_id is not null and o.available_at<=claim_at
      and o.event_at>claim_at-interval '24 hours' and o.attempts<5
      and (o.lease_until is null or o.lease_until<=claim_at)
    order by o.available_at,o.event_id for update of o skip locked limit batch_size
  ), claimed as (
    update private.dopmi_meta_ads_outbox o
      set lease_token=gen_random_uuid(),lease_until=claim_at+interval '5 minutes',attempts=o.attempts+1
    from due where o.event_id=due.event_id
    returning o.event_id,o.lease_token,o.event_name,o.event_at,o.advertising_id,o.os_version,o.app_version,o.app_build,o.platform,o.att_authorized
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'event_id',c.event_id,'lease_token',c.lease_token,
    'event_name',case c.event_name when 'first_adoption_message' then 'Contact' else 'SubmitApplication' end,
    'event_time',floor(extract(epoch from c.event_at))::bigint,'advertising_id',c.advertising_id,
    'os_version',c.os_version,'app_version',c.app_version,'app_build',c.app_build
  ) || case when multi_platform then jsonb_strip_nulls(
    jsonb_build_object('platform',c.platform,'att_authorized',c.att_authorized)
  ) else '{}'::jsonb end order by c.event_at,c.event_id),'[]'::jsonb) into result from claimed c;
  return result;
end;
$$;

revoke all on function private.dopmi_claim_meta_ads_batch(integer,uuid[],boolean)
  from public,anon,authenticated,service_role;

create or replace function private.dopmi_claim_meta_ads_events(batch_size integer,test_ids uuid[]) returns jsonb
language sql security definer set search_path='' as $$
  select private.dopmi_claim_meta_ads_batch(batch_size,test_ids,false);
$$;

create function public.dopmi_claim_meta_ads_events_v2(batch_size integer) returns jsonb
language sql security definer set search_path='' as $$
  select private.dopmi_claim_meta_ads_batch(batch_size,null,true);
$$;

create or replace function public.dopmi_meta_ads_event_allowed(event_id uuid,lease_token uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(
    select 1 from private.dopmi_meta_ads_outbox o
    join private.dopmi_meta_active_grants p on p.actor_id=o.actor_id and p.is_test=o.is_test and p.platform=o.platform
      and (p.platform='android' or (p.granted_at<=o.event_at and o.att_authorized is true))
    join public.profiles profile on profile.id=o.actor_id and profile.account_status='active'
    join auth.users u on u.id=o.actor_id and u.deleted_at is null
    join private.dopmi_meta_ads_gate g on g.singleton
      and ((g.enabled and not o.is_test) or (o.is_test and not g.enabled
        and private.dopmi_meta_ads_test_allows(o.actor_id,o.event_name,o.app_build,o.event_at)
        and private.dopmi_meta_ads_test_allows(o.actor_id,o.event_name,o.app_build,p.granted_at)))
    where o.event_id=$1 and o.lease_token=$2 and o.advertising_id is not null
      and o.lease_until>statement_timestamp() and o.event_at>statement_timestamp()-interval '24 hours'
  );
$$;

revoke all on function public.dopmi_meta_ios_enabled(),public.dopmi_meta_ios_preference(),
  public.dopmi_set_meta_ios_preference(boolean),public.dopmi_meta_ios_action_eligible(text,uuid),
  public.dopmi_set_meta_ios_gate(boolean),public.dopmi_claim_meta_ads_events_v2(integer)
  from public,anon,authenticated,service_role;
grant execute on function public.dopmi_meta_ios_enabled(),public.dopmi_meta_ios_preference(),
  public.dopmi_set_meta_ios_preference(boolean),public.dopmi_meta_ios_action_eligible(text,uuid)
  to authenticated;
grant execute on function public.dopmi_set_meta_ios_gate(boolean),public.dopmi_claim_meta_ads_events_v2(integer)
  to service_role;

commit;
