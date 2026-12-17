begin;

create table private.dopmi_chat_push_config (
  singleton boolean primary key check (singleton),
  mode text not null check (mode in ('off', 'qa', 'all')),
  qa_users uuid[] not null default '{}'
);
insert into private.dopmi_chat_push_config(singleton, mode) values (true, 'off');

create table private.dopmi_chat_push_installations (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  session_id uuid not null references auth.sessions(id) on delete cascade,
  token text not null unique check (length(token) between 1 and 4096),
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);
create index dopmi_chat_push_installations_user on private.dopmi_chat_push_installations(user_id);
create index dopmi_chat_push_installations_session on private.dopmi_chat_push_installations(session_id);

create table private.dopmi_chat_push_deliveries (
  notification_id uuid not null references public.dopmi_notifications(id) on delete cascade,
  installation_id uuid not null references private.dopmi_chat_push_installations(id) on delete cascade,
  created_at timestamptz not null default now(),
  next_attempt timestamptz not null default now(),
  attempt integer not null default 0,
  lease uuid,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'failed', 'skipped')),
  primary key (notification_id, installation_id)
);
create index dopmi_chat_push_deliveries_due
  on private.dopmi_chat_push_deliveries(next_attempt) where status = 'pending';
create index dopmi_chat_push_deliveries_installation
  on private.dopmi_chat_push_deliveries(installation_id);
create index dopmi_chat_push_deliveries_created
  on private.dopmi_chat_push_deliveries(created_at);

alter table private.dopmi_chat_push_config enable row level security;
alter table private.dopmi_chat_push_installations enable row level security;
alter table private.dopmi_chat_push_deliveries enable row level security;
revoke all on private.dopmi_chat_push_config, private.dopmi_chat_push_installations,
  private.dopmi_chat_push_deliveries from public, anon, authenticated, service_role;

create function private.dopmi_chat_push_allowed(p_user uuid) returns boolean
language sql stable set search_path = '' as $$
  select coalesce((select mode = 'all' or (mode = 'qa' and p_user = any(qa_users))
    from private.dopmi_chat_push_config where singleton), false);
$$;

create function public.dopmi_chat_push_available() returns boolean
language sql stable security definer set search_path = '' as $$
  select public.dopmi_actor_active() and private.dopmi_chat_push_allowed(auth.uid());
$$;

create function public.dopmi_set_chat_push_installation(
  p_installation uuid, p_token text, p_platform text
) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  session_text text := auth.jwt()->>'session_id';
  bound_session uuid;
begin
  if actor is null or p_installation is null then
    raise exception 'Sesión requerida' using errcode = '42501';
  end if;
  if p_token is null then
    delete from private.dopmi_chat_push_installations
      where id = p_installation and user_id = actor;
    return true;
  end if;
  if not public.dopmi_chat_push_available() then return false; end if;
  if p_platform is null or p_platform not in ('ios', 'android')
    or length(p_token) not between 1 and 4096 then
    raise exception 'Instalación inválida' using errcode = '22023';
  end if;
  if session_text is null or session_text !~*
    '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' then
    raise exception 'Sesión inválida' using errcode = '42501';
  end if;
  select id into bound_session from auth.sessions
    where id = session_text::uuid and user_id = actor
      and (not_after is null or not_after > now()) for key share;
  if not found then raise exception 'Sesión inválida' using errcode = '42501'; end if;

  -- Ownership or session changes retire outstanding deliveries before rebinding.
  -- Only this transaction knows both the installation UUID and the FCM token.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_token, 0));
  delete from private.dopmi_chat_push_installations i
    where (i.token = p_token and i.id <> p_installation)
      or (i.id = p_installation and (i.user_id <> actor or i.session_id <> bound_session));
  insert into private.dopmi_chat_push_installations(id, user_id, session_id, token, platform)
    values (p_installation, actor, bound_session, p_token, p_platform)
    on conflict (id) do update set token = excluded.token, platform = excluded.platform,
      updated_at = now()
      where dopmi_chat_push_installations.user_id = actor
        and dopmi_chat_push_installations.session_id = bound_session;
  return found;
end;
$$;

create function private.dopmi_queue_chat_push() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'message' and new.thread_id is not null
    and private.dopmi_chat_push_allowed(new.user_id) then
    insert into private.dopmi_chat_push_deliveries(notification_id, installation_id)
      select new.id, i.id
      from private.dopmi_chat_push_installations i
      join auth.sessions s on s.id = i.session_id and s.user_id = i.user_id
      where i.user_id = new.user_id and (s.not_after is null or s.not_after > now())
        and i.updated_at >= now() - interval '90 days'
      on conflict do nothing;
  end if;
  return new;
end;
$$;
create trigger dopmi_queue_chat_push after insert on public.dopmi_notifications
  for each row when (new.kind = 'message') execute function private.dopmi_queue_chat_push();

create function public.dopmi_claim_chat_push(p_limit integer default 25)
returns table(notification_id uuid, installation_id uuid, lease uuid)
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.dopmi_chat_push_deliveries where created_at < now() - interval '7 days';
  delete from private.dopmi_chat_push_installations where updated_at < now() - interval '90 days';
  update private.dopmi_chat_push_deliveries set status = 'skipped', lease = null
    where status = 'pending' and next_attempt <= now()
      and (created_at < now() - interval '15 minutes' or attempt >= 5);
  return query
    with due as (
      select d.notification_id, d.installation_id
        from private.dopmi_chat_push_deliveries d
        where d.status = 'pending' and d.next_attempt <= now()
        order by d.next_attempt, d.notification_id, d.installation_id
        limit greatest(0, least(coalesce(p_limit, 25), 50)) for update skip locked
    )
    update private.dopmi_chat_push_deliveries d set
      lease = gen_random_uuid(), attempt = d.attempt + 1,
      next_attempt = now() + interval '2 minutes'
    from due where d.notification_id = due.notification_id and d.installation_id = due.installation_id
    returning d.notification_id, d.installation_id, d.lease;
end;
$$;

-- Fetch eligibility immediately before delivery. The payload sent to the
-- provider will contain only the opaque notification ID and generic text.
create function public.dopmi_resolve_chat_push(
  p_notification uuid, p_installation uuid, p_lease uuid
) returns text
language sql stable security definer set search_path = '' as $$
  select i.token
    from private.dopmi_chat_push_deliveries d
    join public.dopmi_notifications n on n.id = d.notification_id
    join public.dopmi_threads t on t.id = n.thread_id
    join public.dopmi_messages m on m.id = n.source_id and m.thread_id = t.id
    join private.dopmi_chat_push_installations i on i.id = d.installation_id and i.user_id = n.user_id
    join auth.sessions s on s.id = i.session_id and s.user_id = i.user_id
    join public.profiles p on p.id = i.user_id
    where d.notification_id = p_notification and d.installation_id = p_installation
      and d.lease = p_lease and d.status = 'pending' and d.next_attempt > now()
      and n.kind = 'message' and n.read_at is null and m.sender_id <> n.user_id
      and n.user_id in (t.owner_id, t.adopter_id) and m.sender_id in (t.owner_id, t.adopter_id)
      and p.account_status = 'active' and (s.not_after is null or s.not_after > now())
      and private.dopmi_chat_push_allowed(i.user_id);
$$;

create function public.dopmi_finish_chat_push(
  p_notification uuid, p_installation uuid, p_lease uuid, p_result text,
  p_token text default null, p_retry_seconds integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_result is null or p_result not in ('accepted','failed','skipped','retry','unregistered') then
    raise exception 'Resultado inválido' using errcode = '22023';
  end if;
  update private.dopmi_chat_push_deliveries d set
    status = case p_result when 'retry' then 'pending' when 'unregistered' then 'failed' else p_result end,
    next_attempt = now() + (greatest(15 * (1 << least(d.attempt, 5)),
      least(coalesce(p_retry_seconds, 0), 900)) * interval '1 second'),
    lease = null
  where d.notification_id = p_notification and d.installation_id = p_installation
    and d.status = 'pending' and d.lease = p_lease;
  if found and p_result = 'unregistered' then
    delete from private.dopmi_chat_push_installations where id = p_installation and token = p_token;
  end if;
end;
$$;

revoke all on function private.dopmi_chat_push_allowed(uuid), private.dopmi_queue_chat_push()
  from public, anon, authenticated, service_role;
revoke all on function public.dopmi_chat_push_available(),
  public.dopmi_set_chat_push_installation(uuid,text,text) from public, anon, authenticated, service_role;
grant execute on function public.dopmi_chat_push_available(),
  public.dopmi_set_chat_push_installation(uuid,text,text) to authenticated;
revoke all on function public.dopmi_claim_chat_push(integer),
  public.dopmi_resolve_chat_push(uuid,uuid,uuid),
  public.dopmi_finish_chat_push(uuid,uuid,uuid,text,text,integer) from public, anon, authenticated, service_role;
grant execute on function public.dopmi_claim_chat_push(integer),
  public.dopmi_resolve_chat_push(uuid,uuid,uuid),
  public.dopmi_finish_chat_push(uuid,uuid,uuid,text,text,integer) to service_role;

commit;
