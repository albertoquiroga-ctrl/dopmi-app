
begin;

create table private.dopmi_growth_placements (
  token text primary key references private.dopmi_campaign_placements(token),
  request_id uuid unique,
  network text not null check (network in ('facebook','instagram','other','unknown')),
  channel text not null check (channel in ('post','comment','private_message','unknown')),
  audience text not null check (audience in ('rescuer','adopter')),
  post_type text not null check (post_type in ('individual_adoption','urgent_rescue','help_request','general','unknown')),
  proposition text not null check (proposition in ('publish','discover','help','unknown')),
  tone text not null check (tone in ('direct','empathetic','informative','unknown')),
  cta text not null check (cta in ('publish','download','discover','unknown')),
  copy_version text not null check (copy_version ~ '^[a-z0-9_-]{1,40}$'),
  campaign text not null check (campaign ~ '^[a-z0-9_-]{1,60}$'),
  experiment text not null check (experiment ~ '^[a-z0-9_-]{1,60}$'),
  variant text not null check (variant ~ '^[a-z0-9_-]{1,40}$'),
  apple_campaign text generated always as ('social_' || substr(md5(campaign || ':' || experiment || ':' || network || ':' || channel || ':' || audience || ':' || variant),1,20)) stored,
  status text not null default 'prepared' check (status in ('prepared','sent','visible','moderated','withdrawn')),
  prepared_at timestamptz not null default statement_timestamp(),
  contacted_at timestamptz,
  status_at timestamptz not null default statement_timestamp(),
  social_reply_at timestamptz
);

create table private.dopmi_growth_traffic (
  receipt uuid primary key,
  token text not null references private.dopmi_campaign_placements(token),
  platform text not null check (platform in ('android','ios','unknown')),
  kind text not null check (kind in ('activation','ios_redirect','preview')),
  observed_at timestamptz not null default statement_timestamp()
);
create index dopmi_growth_traffic_placement on private.dopmi_growth_traffic (token, observed_at);

create table private.dopmi_store_growth (
  event_id uuid primary key,
  visit_id uuid not null,
  attempt_id uuid,
  actor_id uuid not null references auth.users(id) on delete cascade,
  revision bigint not null,
  stage text not null check (stage in ('promotion','catalog','product','presentation','empty_results','results_restored','intent','accepted','failed')),
  mode text not null check (mode in ('adopter','rescuer','unknown')),
  surface text not null check (surface in ('adopter_tab','profile','rescuer_home','approval','unknown')),
  platform text not null check (platform in ('android','ios')),
  product text check (product ~ '^[A-Za-z0-9_-]{1,100}$'),
  asin text check (asin ~ '^[A-Z0-9]{10}$'),
  category text check (category in ('dog','cat','kit')),
  observed_at timestamptz not null default statement_timestamp(),
  check ((stage in ('intent','accepted','failed')) = (attempt_id is not null)),
  check (stage<>'accepted' or asin is not null)
);
create unique index dopmi_growth_catalog_once on private.dopmi_store_growth(actor_id,visit_id) where stage='catalog';
create unique index dopmi_growth_attempt_once on private.dopmi_store_growth(actor_id,visit_id,attempt_id) where stage='intent';
create unique index dopmi_growth_outcome_once on private.dopmi_store_growth(actor_id,visit_id,attempt_id) where stage in ('accepted','failed');
create index dopmi_store_growth_visit on private.dopmi_store_growth (actor_id, visit_id);
create index dopmi_store_growth_observed on private.dopmi_store_growth (observed_at);

create table private.dopmi_growth_qa_actors (
  actor_id uuid primary key references auth.users(id) on delete cascade
);

alter table private.dopmi_growth_placements enable row level security;
alter table private.dopmi_growth_traffic enable row level security;
alter table private.dopmi_store_growth enable row level security;
alter table private.dopmi_growth_qa_actors enable row level security;
revoke all on private.dopmi_growth_placements, private.dopmi_growth_traffic,
  private.dopmi_store_growth, private.dopmi_growth_qa_actors from public, anon, authenticated, service_role;

create function public.dopmi_admin_save_growth_placement(
  p_token text, p_request_id uuid, p_fields jsonb
) returns text language plpgsql security definer set search_path='' as $$
declare
  token_value text := p_token;
  status_value text := coalesce(p_fields->>'status','prepared');
  first_contact timestamptz := (p_fields->>'contacted_at')::timestamptz;
  reply_date timestamptz := (p_fields->>'social_reply_at')::timestamptz;
  previous_contact timestamptz;
  previous_reply timestamptz;
begin
  if not public.dopmi_is_admin() then
    raise exception 'Acceso administrativo requerido' using errcode='42501';
  end if;
  if p_request_id is null or jsonb_typeof(p_fields) is distinct from 'object'
     or octet_length(p_fields::text)>3000 or status_value not in ('prepared','sent','visible','moderated','withdrawn') then
    raise exception 'Datos de colocación inválidos' using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_request_id::text, 113));
  if p_token is null then
    select t.token into token_value from private.dopmi_growth_placements t where t.request_id=p_request_id;
    if found then return token_value; end if;
    if coalesce(p_fields->>'network','') not in ('facebook','instagram','other') or
       coalesce(p_fields->>'channel','') not in ('post','comment','private_message') then
      raise exception 'Elige red y canal para el enlace nuevo' using errcode='22023';
    end if;
    token_value := replace(gen_random_uuid()::text,'-','');
    -- Registry transport fields keep the historic constraints. Social campaign
    -- taxonomy comes solely from the associated growth record.
    insert into private.dopmi_campaign_placements(token,experiment_id,arm_id,variant,is_qa,enabled)
      values(token_value,'social_v1','R1','personal-a',coalesce(p_fields->'is_qa'='true'::jsonb,false),true);
  end if;
  perform 1 from private.dopmi_campaign_placements t
    where t.token=token_value and (not t.is_qa or t.experiment_id='social_v1') for update;
  if not found then raise exception 'Enlace no disponible' using errcode='22023'; end if;
  select t.contacted_at,t.social_reply_at into previous_contact,previous_reply
    from private.dopmi_growth_placements t where t.token=token_value for update;
  first_contact := coalesce(previous_contact,first_contact);
  reply_date := coalesce(previous_reply,reply_date);
  if first_contact > statement_timestamp() or reply_date > statement_timestamp() or
     (status_value in ('sent','visible') and first_contact is null) or
     (status_value='prepared' and first_contact is not null) or
     (reply_date is not null and (first_contact is null or reply_date < first_contact)) then
    raise exception 'Fechas de contacto o respuesta inválidas' using errcode='22023';
  end if;
  insert into private.dopmi_growth_placements(
    token,request_id,network,channel,audience,post_type,proposition,tone,cta,copy_version,campaign,experiment,variant,status,contacted_at,social_reply_at
  ) values (
    token_value,p_request_id,p_fields->>'network',p_fields->>'channel',p_fields->>'audience',
    p_fields->>'post_type',p_fields->>'proposition',p_fields->>'tone',p_fields->>'cta',
    p_fields->>'copy_version',p_fields->>'campaign',p_fields->>'experiment',p_fields->>'variant',status_value,first_contact,reply_date
  ) on conflict(token) do update set
    status=excluded.status,status_at=statement_timestamp(),
    contacted_at=excluded.contacted_at,social_reply_at=excluded.social_reply_at;
  return token_value;
end;
$$;

create function public.dopmi_public_growth_destination(p_token text)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_build_object('network',p.network,'channel',p.channel,'audience',p.audience,
    'campaign',p.campaign,'variant',p.variant,'apple_campaign',p.apple_campaign,'is_qa',r.is_qa)
  from private.dopmi_growth_placements p
  join private.dopmi_campaign_placements r using(token)
  where p.token=p_token and r.experiment_id='social_v1' and r.enabled
    and p.status in ('prepared','sent','visible') and p_token ~ '^[0-9a-f]{32}$'
$$;

create function public.dopmi_record_growth_traffic(
  p_token text, p_receipt uuid, p_platform text, p_kind text, p_secret text
) returns void language plpgsql security definer set search_path='' as $$
begin
  if p_secret is null or length(p_secret)<32 or length(p_secret)>256 or not exists (
    select 1 from vault.decrypted_secrets s where s.name='dopmi_growth_ingest_secret' and s.decrypted_secret=p_secret
  ) then return; end if;
  insert into private.dopmi_growth_traffic(receipt,token,platform,kind)
    select p_receipt,p_token,p_platform,p_kind
    from private.dopmi_campaign_placements p where p.token=p_token and p.enabled
    on conflict(receipt) do nothing;
end;
$$;

create function public.dopmi_record_store_growth(
  p_event_id uuid,p_visit_id uuid,p_revision bigint,p_stage text,p_mode text,p_surface text,
  p_platform text,p_product text default null,p_asin text default null,p_category text default null,
  p_attempt_id uuid default null
) returns void language plpgsql security definer set search_path='' as $$
declare actor uuid := private.dopmi_require_actor();
begin
  perform 1 from auth.users u where u.id=actor and u.deleted_at is null for key share;
  if not found then return; end if;
  perform 1 from public.profiles p where p.id=actor and p.account_status='active' for share;
  if not found then return; end if;
  perform 1 from private.dopmi_adoption_measurement m
    where m.actor_id=actor and m.consent and m.revision=p_revision for update;
  if not found or not exists (
    select 1 from private.dopmi_usage_analytics_choices c
    where c.actor_id=actor and c.revision=p_revision and c.consent
      and c.notice_version='usage-analytics-2026-11-21'
  ) then return; end if;
  if p_stage not in ('catalog','promotion') and not exists (
    select 1 from private.dopmi_store_growth e
    where e.actor_id=actor and e.visit_id=p_visit_id and e.stage='catalog'
      and e.mode=p_mode and e.surface=p_surface and e.platform=p_platform and e.revision=p_revision
      and e.observed_at >= statement_timestamp()-interval '24 hours'
  ) then return; end if;
  if p_stage in ('accepted','failed') and not exists (
    select 1 from private.dopmi_store_growth e
    where e.actor_id=actor and e.visit_id=p_visit_id and e.stage='intent'
      and e.attempt_id=p_attempt_id and e.revision=p_revision
      and e.product is not distinct from p_product and e.category is not distinct from p_category
      and (p_stage='failed' or e.asin is null or e.asin=p_asin)
  ) then return; end if;
  insert into private.dopmi_store_growth(
    event_id,visit_id,attempt_id,actor_id,revision,stage,mode,surface,platform,product,asin,category
  ) values (
    p_event_id,p_visit_id,p_attempt_id,actor,p_revision,p_stage,p_mode,p_surface,p_platform,p_product,p_asin,p_category
  ) on conflict do nothing;
end;
$$;

create function private.dopmi_erase_store_growth_on_withdrawal()
returns trigger language plpgsql set search_path='' security definer as $$
begin
  if not new.consent then
    delete from private.dopmi_store_growth where actor_id=new.actor_id;
  end if;
  return new;
end;
$$;
create trigger dopmi_erase_store_growth_on_withdrawal
  after update of consent on private.dopmi_adoption_measurement
  for each row execute function private.dopmi_erase_store_growth_on_withdrawal();

create function private.dopmi_erase_store_growth_on_deletion()
returns trigger language plpgsql set search_path='' security definer as $$
begin
  delete from private.dopmi_store_growth where actor_id=new.id;
  delete from private.dopmi_growth_qa_actors where actor_id=new.id;
  return new;
end;
$$;
create trigger dopmi_erase_store_growth_on_deletion
  after update of account_status on public.profiles
  for each row when (old.account_status is distinct from new.account_status and new.account_status='deleted')
  execute function private.dopmi_erase_store_growth_on_deletion();

create function public.dopmi_purge_growth_measurement()
returns void language sql security definer set search_path='' as $$
  delete from private.dopmi_store_growth where observed_at < statement_timestamp()-interval '90 days';
  delete from private.dopmi_growth_traffic where observed_at < statement_timestamp()-interval '90 days';
$$;

revoke all on function public.dopmi_admin_save_growth_placement(text,uuid,jsonb),
  public.dopmi_public_growth_destination(text), public.dopmi_record_growth_traffic(text,uuid,text,text,text),
  public.dopmi_record_store_growth(uuid,uuid,bigint,text,text,text,text,text,text,text,uuid),
  public.dopmi_purge_growth_measurement(), private.dopmi_erase_store_growth_on_withdrawal(),
  private.dopmi_erase_store_growth_on_deletion()
  from public, anon, authenticated, service_role;
grant execute on function public.dopmi_admin_save_growth_placement(text,uuid,jsonb),
  public.dopmi_record_store_growth(uuid,uuid,bigint,text,text,text,text,text,text,text,uuid) to authenticated;
grant execute on function public.dopmi_public_growth_destination(text),
  public.dopmi_record_growth_traffic(text,uuid,text,text,text) to anon;
grant execute on function public.dopmi_purge_growth_measurement() to service_role;

-- Keep the policy active independently of the landing and mobile clients.
do $$
begin
  if to_regprocedure('cron.schedule(text,text,text)') is not null then
    execute 'select cron.schedule($1,$2,$3)'
      using 'dopmi-growth-measurement-purge','22 6 * * *','select public.dopmi_purge_growth_measurement()';
  end if;
end;
$$;

commit;
