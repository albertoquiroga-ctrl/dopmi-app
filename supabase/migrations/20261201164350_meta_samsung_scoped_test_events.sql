begin;

-- A production test is limited to two server-selected account/action pairs.
-- A closed production gate continues to block every other account and the pre-login lifecycle signal.
create table private.dopmi_meta_ads_test_scope (
  event_name text primary key check (event_name in ('first_adoption_message','first_adoption_submission')),
  actor_id uuid not null references auth.users(id) on delete cascade,
  app_build integer not null check (app_build > 0),
  starts_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  check (expires_at > starts_at and expires_at <= starts_at + interval '2 hours')
);
alter table private.dopmi_meta_ads_test_scope enable row level security;
revoke all on private.dopmi_meta_ads_test_scope from public,anon,authenticated,service_role;

create function private.dopmi_meta_ads_guard_scope() returns trigger
language plpgsql set search_path='' as $$
begin
  if tg_table_name='dopmi_meta_ads_test_scope' then
    perform 1 from private.dopmi_meta_ads_gate where singleton and not enabled for share;
    if not found then raise exception 'Close the normal Meta gate before configuring a test' using errcode='55000'; end if;
  elsif new.enabled and exists (
    select 1 from private.dopmi_meta_ads_test_scope where expires_at>clock_timestamp()
  ) then
    raise exception 'Close the Meta test before enabling normal collection' using errcode='55000';
  end if;
  return new;
end;
$$;
revoke all on function private.dopmi_meta_ads_guard_scope() from public,anon,authenticated,service_role;
create trigger dopmi_meta_ads_guard_scope before insert or update on private.dopmi_meta_ads_test_scope
  for each row execute function private.dopmi_meta_ads_guard_scope();
create trigger dopmi_meta_ads_guard_gate before update of enabled on private.dopmi_meta_ads_gate
  for each row execute function private.dopmi_meta_ads_guard_scope();

-- A test row remains excluded from ordinary dispatch, including after the scope ends.
alter table private.dopmi_meta_ads_outbox
  add column is_test boolean not null default false;
alter table private.dopmi_meta_ads_preferences
  add column is_test boolean not null default false;

create function private.dopmi_meta_ads_test_allows(
  actor uuid, kind text default null, build integer default null, occurred_at timestamptz default null
) returns boolean language sql stable set search_path='' as $$
  select exists (
    select 1 from private.dopmi_meta_ads_test_scope s
    where s.actor_id=actor and (kind is null or s.event_name=kind)
      and (build is null or s.app_build=build)
      and statement_timestamp()>=s.starts_at and statement_timestamp()<s.expires_at
      and (occurred_at is null or (occurred_at>=s.starts_at and occurred_at<s.expires_at))
  );
$$;
revoke all on function private.dopmi_meta_ads_test_allows(uuid,text,integer,timestamptz)
  from public,anon,authenticated,service_role;


create or replace function public.dopmi_meta_ads_preference() returns boolean
language sql stable security definer set search_path='' as $$
  select exists(
    select 1
    from private.dopmi_meta_ads_gate g
    join private.dopmi_meta_ads_preferences p on p.actor_id=(select auth.uid())
    join public.profiles profile on profile.id=p.actor_id and profile.account_status='active'
    join auth.users u on u.id=p.actor_id and u.deleted_at is null
    where (g.enabled and not p.is_test) or (not g.enabled and p.is_test
      and private.dopmi_meta_ads_test_allows(p.actor_id,null,null,p.granted_at))
  );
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
    where o.actor_id=actor and o.advertising_id is not null;
  return false;
end;
$$;

create or replace function private.dopmi_enqueue_meta_ads_event(actor uuid,event_name text,occurred_at timestamptz,context jsonb) returns void
language plpgsql set search_path='' as $$
declare
  gate_enabled boolean;
  ad_id text := context->>'advertising_id';
  os_version text := context->>'os_version';
  app_version text := context->>'app_version';
  app_build text := context->>'app_build';
begin
  if jsonb_typeof(context) is distinct from 'object' then return; end if;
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

create or replace function public.dopmi_meta_ads_action_eligible(p_event_kind text,p_target_id uuid) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare
  actor uuid;
  draft public.dopmi_adoptions;
begin
  if p_target_id is null or p_event_kind is null
    or p_event_kind not in ('first_adoption_message','first_adoption_submission')
    or not public.dopmi_meta_ads_preference() then
    return false;
  end if;

  actor := private.dopmi_require_actor();
  if not exists(select 1 from private.dopmi_meta_ads_gate where singleton and enabled)
     and not private.dopmi_meta_ads_test_allows(actor,p_event_kind) then return false; end if;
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
        select 1 from private.dopmi_meta_ads_preferences p
        join public.profiles profile on profile.id=p.actor_id and profile.account_status='active'
        join auth.users u on u.id=p.actor_id and u.deleted_at is null
        where p.actor_id=o.actor_id and p.is_test=o.is_test
      )
    );
  get diagnostics cleared = row_count;
  return cleared;
end;
$$;

create function private.dopmi_claim_meta_ads_events(batch_size integer, test_ids uuid[]) returns jsonb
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
    join private.dopmi_meta_ads_preferences p on p.actor_id=o.actor_id and p.is_test=o.is_test
    join public.profiles profile on profile.id=o.actor_id and profile.account_status='active'
    join auth.users u on u.id=o.actor_id and u.deleted_at is null
    where ((test_ids is null and not o.is_test)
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
    returning o.event_id,o.lease_token,o.event_name,o.event_at,o.advertising_id,o.os_version,o.app_version,o.app_build
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'event_id',c.event_id,'lease_token',c.lease_token,
    'event_name',case c.event_name when 'first_adoption_message' then 'Contact' else 'SubmitApplication' end,
    'event_time',floor(extract(epoch from c.event_at))::bigint,'advertising_id',c.advertising_id,
    'os_version',c.os_version,'app_version',c.app_version,'app_build',c.app_build
  ) order by c.event_at,c.event_id),'[]'::jsonb) into result from claimed c;
  return result;
end;
$$;

revoke all on function private.dopmi_claim_meta_ads_events(integer,uuid[])
  from public,anon,authenticated,service_role;

create or replace function public.dopmi_claim_meta_ads_events(batch_size integer) returns jsonb
language sql security definer set search_path='' as $$
  select private.dopmi_claim_meta_ads_events(batch_size,null);
$$;

create function public.dopmi_claim_meta_ads_test_events(event_ids uuid[]) returns jsonb
language sql security definer set search_path='' as $$
  select case when event_ids is null then '[]'::jsonb
    else private.dopmi_claim_meta_ads_events(2,event_ids) end;
$$;
revoke all on function public.dopmi_claim_meta_ads_test_events(uuid[]) from public,anon,authenticated;
grant execute on function public.dopmi_claim_meta_ads_test_events(uuid[]) to service_role;

create or replace function public.dopmi_meta_ads_event_allowed(event_id uuid,lease_token uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(
    select 1 from private.dopmi_meta_ads_outbox o
    join private.dopmi_meta_ads_preferences p on p.actor_id=o.actor_id and p.is_test=o.is_test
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

commit;
