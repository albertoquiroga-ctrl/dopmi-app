
begin;

-- The original four variants remain valid and keep their historical meanings.
-- New social placements use a distinct source variant in legacy aggregates.
alter table private.dopmi_android_rescuer_acquisition
  drop constraint dopmi_android_rescuer_acquisition_variant_check,
  add constraint dopmi_android_rescuer_acquisition_variant_check
    check (variant in ('personal-a','personal-b','pagina-a','pagina-b')
      or (variant='social-v1' and placement_token is not null));

create or replace function public.dopmi_record_android_experiment_acquisition(
  p_placement_token text, p_clicked_at timestamptz, p_expected_consent_revision bigint
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := private.dopmi_require_actor();
  received_at timestamptz := clock_timestamp();
  consent_state private.dopmi_adoption_measurement;
  placement private.dopmi_campaign_placements;
  social_audience text;
begin
  if p_expected_consent_revision is null or p_expected_consent_revision < 0 then
    raise exception 'Revisión de consentimiento no válida' using errcode = '22023';
  end if;
  if p_clicked_at is null or p_clicked_at > received_at
    or p_clicked_at <= received_at - interval '336 hours' then
    raise exception 'Fecha de referencia fuera del periodo de medición' using errcode = '22023';
  end if;
  if p_placement_token is null or p_placement_token !~ '^[0-9a-f]{32}$' then
    return jsonb_build_object('status', 'invalid_placement');
  end if;

  -- Preserve the existing profile -> consent -> source order. No adoption or
  -- thread row is locked by enrollment. Registry assignment is operator-owned.
  perform 1 from public.profiles p where p.id = actor and p.account_status = 'active'
    for no key update;
  if not found then return jsonb_build_object('status', 'ineligible'); end if;
  select * into consent_state from private.dopmi_adoption_measurement m
    where m.actor_id = actor for update;
  if not found or not consent_state.consent or consent_state.revision <> p_expected_consent_revision then
    return jsonb_build_object('status', 'consent_changed');
  end if;
  select * into placement from private.dopmi_campaign_placements p
    where p.token = p_placement_token and p.enabled for share;
  if not found then return jsonb_build_object('status', 'invalid_placement'); end if;
  if exists (select 1 from private.dopmi_android_rescuer_acquisition s where s.actor_id = actor) then
    return jsonb_build_object('status', 'already_recorded');
  end if;
  if placement.experiment_id='social_v1' then
    select g.audience into social_audience from private.dopmi_growth_placements g
      where g.token=placement.token;
    if not found then return jsonb_build_object('status', 'ineligible'); end if;
  end if;
  if social_audience='adopter' then
    if exists (
      select 1 from public.dopmi_threads t join public.dopmi_messages m on m.thread_id=t.id
        where t.adopter_id=actor and m.sender_id=actor and m.origin in ('user','unknown')
    ) then return jsonb_build_object('status', 'ineligible'); end if;
  elsif exists (
    select 1 from public.dopmi_adoptions a where a.owner_id = actor and (
      a.submitted_at is not null or a.published_at is not null
      or a.status in ('submitted', 'changes_requested', 'published', 'rejected', 'adopted')
      or exists (select 1 from private.dopmi_adoption_reviews r where r.post_id = a.id)
    )
  ) then
    return jsonb_build_object('status', 'ineligible');
  end if;
  received_at := clock_timestamp();
  if p_clicked_at > received_at or p_clicked_at <= received_at - interval '336 hours' then
    return jsonb_build_object('status', 'ineligible');
  end if;
  insert into private.dopmi_android_rescuer_acquisition(
    actor_id, variant, clicked_at, attributed_at, placement_token
  ) values (actor, case when social_audience is null then placement.variant else 'social-v1' end,
    p_clicked_at, received_at, placement.token)
    on conflict(actor_id) do nothing;
  return jsonb_build_object('status', case when found then 'recorded' else 'already_recorded' end);
end;
$$;




create table private.dopmi_growth_message_receipts (
  actor_id uuid not null references private.dopmi_android_rescuer_acquisition(actor_id) on delete cascade,
  thread_id uuid not null references public.dopmi_threads(id) on delete cascade,
  message_id uuid not null references public.dopmi_messages(id) on delete cascade,
  event_name text not null check (event_name in ('adopter_first_manual_message','adopter_first_reply','rescuer_first_reply')),
  observed_at timestamptz not null,
  primary key(event_name,message_id)
);
create index dopmi_growth_message_actor on private.dopmi_growth_message_receipts(actor_id,event_name);
alter table private.dopmi_growth_message_receipts enable row level security;
revoke all on private.dopmi_growth_message_receipts from public,anon,authenticated,service_role;

create function private.dopmi_capture_growth_message(
  m public.dopmi_messages,t public.dopmi_threads,signals jsonb
) returns void language plpgsql security definer set search_path='' as $$
declare
  source private.dopmi_android_rescuer_acquisition;
  seen_at timestamptz := clock_timestamp();
begin
  if signals='[]'::jsonb or m.origin<>'user' then return; end if;
  -- The canonical signal path has already locked the sender's consent.
  select s.* into source from private.dopmi_android_rescuer_acquisition s
    where s.actor_id=m.sender_id and s.placement_token is not null for key share;
  if not found or seen_at<source.attributed_at or seen_at>=source.clicked_at+interval '336 hours'
    or not exists(select 1 from private.dopmi_growth_placements p where p.token=source.placement_token)
    then return; end if;
  insert into private.dopmi_growth_message_receipts(actor_id,thread_id,message_id,event_name,observed_at)
    select m.sender_id,t.id,m.id,event_name,seen_at from jsonb_array_elements_text(signals) e(event_name)
    where event_name in ('adopter_first_manual_message','adopter_first_reply','rescuer_first_reply')
    on conflict do nothing;
exception when others then
  -- Optional measurement cannot roll back a canonical product operation.
  raise warning 'Dopmi growth message receipt unavailable (SQLSTATE %)',sqlstate;
end;
$$;
revoke all on function private.dopmi_capture_growth_message(public.dopmi_messages,public.dopmi_threads,jsonb)
  from public,anon,authenticated,service_role;

create or replace function private.dopmi_send_message_result(
  thread_id uuid, message_id uuid, message_body text, attachment_path text, message_origin text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := private.dopmi_require_actor();
  t public.dopmi_threads;
  m public.dopmi_messages;
  recipient uuid;
  body_value text := btrim(coalesce(message_body, ''));
  photo text := nullif(attachment_path, '');
  reply_value boolean;
  first_reply boolean;
  signals jsonb := '[]'::jsonb;
begin
  select * into t from public.dopmi_threads where id = thread_id for update;
  if not found or actor not in(t.owner_id, t.adopter_id) then
    raise exception 'Conversación no disponible' using errcode = '42501';
  end if;
  select * into m from public.dopmi_messages where id = message_id;
  if found then
    if m.thread_id <> t.id or m.sender_id <> actor or m.body is distinct from body_value
      or m.attachment_path is distinct from photo then
      raise exception 'El identificador del mensaje ya se utilizó' using errcode = '22023';
    end if;
    -- A successful retry never mutates its flag, notifies twice or re-emits.
    return jsonb_build_object('message', to_jsonb(m) - 'is_adoption_reply', 'signals', signals);
  end if;
  recipient := case when actor = t.owner_id then t.adopter_id else t.owner_id end;
  if t.status <> 'active' or not exists(select 1 from public.profiles where id = recipient and account_status = 'active') then
    raise exception 'La conversación está cerrada o la cuenta no está disponible' using errcode = '22023';
  end if;
  if message_id is null or char_length(body_value) > 2000 or (body_value = '' and photo is null) then
    raise exception 'Escribe un mensaje o adjunta una foto' using errcode = '22023';
  end if;
  if photo is not null and (photo <> actor::text || '/' || t.id::text || '/' || message_id::text || '.jpg'
    or not exists(select 1 from storage.objects where bucket_id = 'dopmi-chat-photos' and name = photo)) then
    raise exception 'La foto no está disponible o no terminó de subir' using errcode = '22023';
  end if;
  if message_origin is null or message_origin not in('automatic_greeting', 'user')
    or (message_origin = 'automatic_greeting' and actor <> t.adopter_id) then
    raise exception 'Origen de mensaje no válido' using errcode = '22023';
  end if;
  -- The thread lock serializes incoming entries, owner sends and their retries.
  -- A greeting, text, photo or legacy adopter entry can be answered. Prior owner
  -- false means a send before any incoming entry; true/NULL prevents reattribution.
  reply_value := actor = t.owner_id and message_origin = 'user' and exists(
    select 1 from public.dopmi_messages prior
      where prior.thread_id = t.id and prior.sender_id = t.adopter_id);
  first_reply := reply_value and not exists(
    select 1 from public.dopmi_messages prior where prior.thread_id = t.id
      and prior.sender_id = t.owner_id and prior.is_adoption_reply is distinct from false);
  insert into public.dopmi_messages(id, thread_id, sender_id, body, attachment_path, origin, is_adoption_reply)
    values(message_id, t.id, actor, body_value, photo, message_origin, reply_value) returning * into m;
  update public.dopmi_threads set updated_at = now() where id = t.id;
  insert into public.dopmi_notifications(user_id, kind, post_id, thread_id, source_id, title)
    values(recipient, 'message', t.post_id, t.id, m.id, 'Tienes un nuevo mensaje sobre ' || t.pet_name);
  if first_reply then
    signals := private.dopmi_confirmed_adoption_signals(actor, 'rescuer_first_reply');
  elsif actor=t.adopter_id and message_origin='user' then
    signals := private.dopmi_adopter_ga4_signals(t,m.id);
  end if;
  perform private.dopmi_capture_growth_message(m,t,signals);
  return jsonb_build_object('message', to_jsonb(m) - 'is_adoption_reply', 'signals', signals);
end;
$$;


create table private.dopmi_growth_provider_cuts (
  provider text not null check (provider in ('google_ads','meta_ads','ga4','apple','amazon')),
  platform text not null check (platform in ('android','ios','all')),
  campaign text not null check (campaign ~ '^[A-Za-z0-9_-]{1,80}$'),
  metric text not null,
  period_start date not null,
  period_end date not null,
  amount numeric(16,4) not null,
  evidence_ref text not null check (evidence_ref ~ '^[A-Za-z0-9._/-]{1,180}$'),
  recorded_at timestamptz not null default statement_timestamp(),
  primary key(provider,platform,campaign,metric,period_start,period_end),
  check (period_end >= period_start),
  check ((provider in ('google_ads','meta_ads') and platform <> 'all' and
          metric in ('installs','first_open','manual_message','spend_mxn','rescuer_reply'))
      or (provider='ga4' and platform <> 'all' and metric in ('first_open','sign_up','contact_created','manual_message','adopter_reply','rescuer_reply'))
      or (provider='apple' and platform='ios' and metric in ('installs','first_open'))
      or (provider='amazon' and platform='all' and metric in ('clicks','items_ordered','items_shipped','commission_mxn'))),
  check (amount >= 0 or metric='commission_mxn'),
  check (metric in ('commission_mxn','spend_mxn','manual_message','rescuer_reply','installs','first_open')
    or amount=trunc(amount))
);
alter table private.dopmi_growth_provider_cuts enable row level security;
revoke all on private.dopmi_growth_provider_cuts from public, anon, authenticated, service_role;

create function public.dopmi_admin_save_growth_cut(
  p_provider text,p_platform text,p_campaign text,p_metric text,p_from date,p_to date,p_amount numeric,p_evidence text
) returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.dopmi_is_admin() then
    raise exception 'Acceso administrativo requerido' using errcode='42501';
  end if;
  insert into private.dopmi_growth_provider_cuts(provider,platform,campaign,metric,period_start,period_end,amount,evidence_ref)
    values(p_provider,p_platform,p_campaign,p_metric,p_from,p_to,p_amount,p_evidence)
    on conflict(provider,platform,campaign,metric,period_start,period_end)
    do update set amount=excluded.amount,evidence_ref=excluded.evidence_ref,recorded_at=statement_timestamp();
end;
$$;

create function public.dopmi_admin_growth_report(p_from date,p_to date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  start_at timestamptz := p_from::timestamp at time zone 'America/Mexico_City';
  end_at timestamptz := (p_to+1)::timestamp at time zone 'America/Mexico_City';
  report_at timestamptz := least(end_at, statement_timestamp());
  result jsonb;
begin
  if not public.dopmi_is_admin() then
    raise exception 'Acceso administrativo requerido' using errcode='42501';
  end if;
  if p_from is null or p_to is null or p_to-p_from not between 0 and 90 then
    raise exception 'Elige un periodo de hasta 91 días' using errcode='22023';
  end if;
  with placements as (
    select p.*,r.experiment_id,r.arm_id
    from private.dopmi_growth_placements p
    join private.dopmi_campaign_placements r using(token)
    where not r.is_qa and (p.contacted_at is null or (p.contacted_at>=start_at and p.contacted_at<report_at))
  ), sources as (
    select s.*,p.audience
    from private.dopmi_android_rescuer_acquisition s
    join placements p on p.token=s.placement_token
    where s.clicked_at>=p.contacted_at
      and s.clicked_at<p.contacted_at+interval '336 hours'
      and s.attributed_at<statement_timestamp()
      and not exists(select 1 from private.dopmi_growth_qa_actors q where q.actor_id=s.actor_id)
  ), social as (
    select p.*,p.contacted_at is not null and p.contacted_at+interval '672 hours' <= statement_timestamp() as mature,
      jsonb_build_object(
        'android',count(*) filter (where g.kind='activation' and g.platform='android'),
        'ios',count(*) filter (where g.kind='activation' and g.platform='ios'),
        'ios_requests',count(*) filter (where g.kind='ios_redirect'),
        'previews',count(*) filter (where g.kind='preview')
      ) as traffic
    from placements p left join private.dopmi_growth_traffic g on g.token=p.token
      and g.observed_at>=p.contacted_at and g.observed_at<least(statement_timestamp(),p.contacted_at+interval '336 hours')
    group by p.token,p.request_id,p.network,p.channel,p.audience,p.post_type,p.proposition,p.tone,p.cta,p.copy_version,
      p.campaign,p.experiment,p.variant,p.apple_campaign,p.status,p.prepared_at,p.contacted_at,p.status_at,p.social_reply_at,p.experiment_id,p.arm_id
  ), outcomes as (
    select s.placement_token,
      count(*) as retained_sources,
      count(*) filter (where s.audience='rescuer' and s.first_submitted_at is not null) as first_submissions,
      count(*) filter (where s.audience='rescuer' and s.first_approved_at is not null) as first_approvals,
      coalesce(sum(extra.total) filter(where s.audience='rescuer'),0) as extra_submissions,
      count(*) filter (where s.audience='adopter' and first_message.thread_id is not null) as first_messages,
      count(*) filter (where s.audience='adopter' and first_message.observed_at <= statement_timestamp()-interval '72 hours') as first_messages_mature_72h,
      count(*) filter (where s.audience='adopter' and first_message.observed_at <= statement_timestamp()-interval '72 hours' and received.first_reply_at <= first_message.observed_at + interval '72 hours') as received_replies_72h,
      count(*) filter (where s.audience='adopter' and received.has_human_turn) as bilateral_conversations,
      coalesce(sum(adopter_replies.total) filter(where s.audience='adopter'),0) as adopter_replies,
      coalesce(sum(own_replies.total) filter(where s.audience='rescuer'),0) as own_replies
    from sources s
    left join lateral (
      select count(*) as total from private.dopmi_campaign_adoption_submissions c
      where c.actor_id=s.actor_id and c.placement_token=s.placement_token and c.post_id<>s.first_adoption_id
    ) extra on true
    left join lateral (
      select r.thread_id,r.observed_at,m.created_at as message_at,t.owner_id
      from private.dopmi_growth_message_receipts r
      join public.dopmi_threads t on t.id=r.thread_id
      join public.dopmi_messages m on m.id=r.message_id
      where s.audience='adopter' and r.actor_id=s.actor_id and r.event_name='adopter_first_manual_message'
    ) first_message on not exists(select 1 from private.dopmi_growth_qa_actors q where q.actor_id=first_message.owner_id)
    left join lateral (
      select count(*)>0 as has_human_turn,
        min(m.created_at) filter(where m.is_adoption_reply and m.created_at>=first_message.message_at) as first_reply_at
      from public.dopmi_messages m
      where m.thread_id=first_message.thread_id and m.sender_id=first_message.owner_id and m.origin='user'
    ) received on true
    left join lateral (
      select count(*) as total
      from private.dopmi_growth_message_receipts r join public.dopmi_threads t on t.id=r.thread_id
      where s.audience='adopter' and r.actor_id=s.actor_id and r.event_name='adopter_first_reply'
        and not exists(select 1 from private.dopmi_growth_qa_actors q where q.actor_id=t.owner_id)
    ) adopter_replies on true
    left join lateral (
      select count(*) as total
      from private.dopmi_growth_message_receipts r join public.dopmi_threads t on t.id=r.thread_id
      where s.audience='rescuer' and r.actor_id=s.actor_id and r.event_name='rescuer_first_reply'
        and not exists(select 1 from private.dopmi_growth_qa_actors q where q.actor_id=t.adopter_id)
    ) own_replies on true
    group by s.placement_token
  ), store_events as (
    select e.* from private.dopmi_store_growth e
    where e.observed_at >= start_at and e.observed_at < report_at
      and e.observed_at >= statement_timestamp()-interval '90 days'
      and not exists(select 1 from private.dopmi_growth_qa_actors q where q.actor_id=e.actor_id)
  ), store_breakdown as (
    select e.mode,e.surface,e.platform,e.category,e.product,e.asin,e.stage,
      count(*) as events,count(distinct (e.actor_id,e.visit_id)) as visits
    from store_events e group by e.mode,e.surface,e.platform,e.category,e.product,e.asin,e.stage
  ), store_visits as (
    select mode,surface,platform,actor_id,visit_id,
      min(observed_at) filter(where stage='catalog') as catalog_at,
      min(observed_at) filter(where stage='accepted') as accepted_at,
      min(observed_at) filter(where stage='empty_results') as empty_at,
      max(observed_at) filter(where stage='product') as last_product_at
    from store_events group by mode,surface,platform,actor_id,visit_id
  ), store_funnels as (
    select mode,surface,platform,
      count(*) as catalog_visits,
      count(*) filter(where accepted_at>=catalog_at) as visits_with_accepted,
      count(*) filter(where empty_at>=catalog_at) as visits_with_empty,
      count(*) filter(where empty_at>=catalog_at and last_product_at>=empty_at) as empty_visits_with_product
    from store_visits where catalog_at is not null group by mode,surface,platform
  )
  select jsonb_build_object(
    'as_of',statement_timestamp(),
    'traffic_observed_from',(select min(observed_at) from private.dopmi_growth_traffic),
    'placements',coalesce((select jsonb_agg(to_jsonb(s)-'request_id' || jsonb_build_object('outcomes',to_jsonb(o)-'placement_token') order by s.prepared_at desc)
      from social s left join outcomes o on o.placement_token=s.token),'[]'::jsonb),
    'store',coalesce((select jsonb_agg(to_jsonb(s) order by s.platform,s.mode,s.surface,s.stage,s.product) from store_breakdown s),'[]'::jsonb),
    'store_funnels',coalesce((select jsonb_agg(s order by s.platform,s.mode,s.surface) from store_funnels s),'[]'::jsonb),
    'provider_cuts',coalesce((select jsonb_agg(c order by c.provider,c.period_start,c.campaign,c.metric)
      from private.dopmi_growth_provider_cuts c where c.period_start>=p_from and c.period_end<=p_to),'[]'::jsonb)
  ) into result;
  return result;
end;
$$;

revoke all on function public.dopmi_admin_growth_report(date,date),
  public.dopmi_admin_save_growth_cut(text,text,text,text,date,date,numeric,text)
  from public,anon,authenticated,service_role;
grant execute on function public.dopmi_admin_growth_report(date,date),
  public.dopmi_admin_save_growth_cut(text,text,text,text,date,date,numeric,text) to authenticated;
commit;
