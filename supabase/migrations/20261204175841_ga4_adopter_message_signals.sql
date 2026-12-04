begin;

-- Positive receipts only, without message content, device, campaign, or time.
-- The consent row and the canonical thread supply the existing account and
-- conversation identities. No new state is written for an unconsented send.
create table private.dopmi_adopter_manual_claim (
  actor_id uuid primary key references private.dopmi_adoption_measurement(actor_id) on delete cascade
);
create table private.dopmi_adopter_reply_claim (
  thread_id uuid primary key references public.dopmi_threads(id) on delete cascade
);
alter table private.dopmi_adopter_manual_claim enable row level security;
alter table private.dopmi_adopter_reply_claim enable row level security;
revoke all on private.dopmi_adopter_manual_claim, private.dopmi_adopter_reply_claim
  from public, anon, authenticated, service_role;

create function private.dopmi_erase_adopter_message_claims(actor uuid)
returns void language plpgsql set search_path='' as $$
begin
  delete from private.dopmi_adopter_manual_claim c where c.actor_id=actor;
  delete from private.dopmi_adopter_reply_claim c using public.dopmi_threads t
    where c.thread_id=t.id and t.adopter_id=actor;
end;
$$;
create function private.dopmi_erase_adopter_claims_on_withdrawal()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  perform private.dopmi_erase_adopter_message_claims(new.actor_id);
  return null;
end;
$$;
create trigger dopmi_erase_adopter_claims_on_withdrawal
after update of consent on private.dopmi_adoption_measurement
for each row when (not new.consent) execute function private.dopmi_erase_adopter_claims_on_withdrawal();

create function private.dopmi_erase_adopter_claims_on_account_deletion()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  -- Serialize erasure with a send that passed the sender-status check.
  perform 1 from private.dopmi_adoption_measurement m where m.actor_id=new.id for update;
  perform private.dopmi_erase_adopter_message_claims(new.id);
  return null;
end;
$$;
create trigger dopmi_erase_adopter_claims_on_account_deletion
after update of account_status on public.profiles
for each row when (old.account_status is distinct from new.account_status and new.account_status='deleted')
execute function private.dopmi_erase_adopter_claims_on_account_deletion();

revoke all on function private.dopmi_erase_adopter_message_claims(uuid),
  private.dopmi_erase_adopter_claims_on_withdrawal(),
  private.dopmi_erase_adopter_claims_on_account_deletion()
  from public, anon, authenticated, service_role;

-- Called only for an accepted, new adopter-authored entry, while holding the
-- conversation lock. The public RPCs themselves determine its role and origin.
create function private.dopmi_adopter_ga4_signals(t public.dopmi_threads, message_id uuid)
returns jsonb language plpgsql set search_path='' as $$
declare
  consent_revision bigint;
  consent_started timestamptz;
  uninterrupted boolean;
  first_known_owner timestamptz;
  first_possible_owner timestamptz;
  signals jsonb := '[]'::jsonb;
begin
  -- The same actor lock also serializes two consented sends in different
  -- conversations. A fresh query after the lock checks erasure and the receipt.
  select m.revision into consent_revision from private.dopmi_adoption_measurement m
    where m.actor_id=t.adopter_id and m.consent for update;
  if not found then return signals; end if;
  if not exists(select 1 from private.dopmi_usage_analytics_choices c
    join public.profiles p on p.id=c.actor_id and p.account_status='active'
    join auth.users u on u.id=c.actor_id and u.deleted_at is null
    where c.actor_id=t.adopter_id and c.revision=consent_revision and c.consent
      and c.notice_version='usage-analytics-2026-11-21') then return signals; end if;

  -- A previous withdrawal or an unreceipted legacy grant leaves a gap. If
  -- that interval's product history has since been erased, an empty query
  -- cannot establish a lifetime first. Never keep an opt-out history ledger.
  select count(*)=consent_revision, min(chain.decided_at) into uninterrupted,consent_started
    from (select c.revision,c.decided_at,row_number() over(order by c.revision desc) step
      from private.dopmi_usage_analytics_choices c where c.actor_id=t.adopter_id
        and c.consent and c.revision<=consent_revision) chain
    where chain.revision+chain.step-1=consent_revision;
  if uninterrupted
    and not exists(select 1 from private.dopmi_adopter_manual_claim c where c.actor_id=t.adopter_id)
    and not exists(
      select 1 from public.dopmi_threads prior join public.dopmi_messages m on m.thread_id=prior.id
      where prior.adopter_id=t.adopter_id and m.sender_id=t.adopter_id and m.id<>message_id
        and m.origin in ('user','unknown')
    ) then
    insert into private.dopmi_adopter_manual_claim(actor_id) values(t.adopter_id) on conflict do nothing;
    if found then signals := '["adopter_first_manual_message"]'::jsonb; end if;
  end if;

  if exists(select 1 from private.dopmi_adopter_reply_claim c where c.thread_id=t.id) then return signals; end if;
  select min(m.created_at) filter (where m.origin='user'), min(m.created_at)
    into first_known_owner, first_possible_owner
    from public.dopmi_messages m where m.thread_id=t.id and m.sender_id=t.owner_id
      and m.origin in ('user','unknown');
  -- A known human owner must already have spoken. A prior ambiguous response
  -- or timestamp tie cannot establish a new first. The current send follows
  -- earlier accepted turns under the thread lock, even with a timestamp tie.
  if first_known_owner is not null and (uninterrupted or t.created_at>=consent_started)
    and not exists(select 1 from public.dopmi_messages m where m.thread_id=t.id
      and m.sender_id=t.adopter_id and m.id<>message_id and m.origin in ('user','unknown')
      and m.created_at>=first_possible_owner) then
    insert into private.dopmi_adopter_reply_claim(thread_id) values(t.id) on conflict do nothing;
    if found then signals := signals || '["adopter_first_reply"]'::jsonb; end if;
  end if;
  return signals;
exception when others then
  -- The canonical write has already succeeded. Roll back only this helper's
  -- optional claims, returning no telemetry if either claim could not be saved.
  raise warning 'Dopmi adopter GA4 signal unavailable (SQLSTATE %)', sqlstate;
  return '[]'::jsonb;
end;
$$;
revoke all on function private.dopmi_adopter_ga4_signals(public.dopmi_threads, uuid)
  from public, anon, authenticated, service_role;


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
  return jsonb_build_object('message', to_jsonb(m) - 'is_adoption_reply', 'signals', signals);
end;
$$;

commit;
