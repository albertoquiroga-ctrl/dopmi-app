begin;

drop index private.dopmi_chat_push_installations_session;
create unique index dopmi_chat_push_installations_session
  on private.dopmi_chat_push_installations(session_id);

create or replace function public.dopmi_set_chat_push_installation(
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
      and (not_after is null or not_after > now()) for no key update;
  if not found then raise exception 'Sesión inválida' using errcode = '42501'; end if;

  -- A cross-account transfer requires possession of both installation secrets.
  -- Own-session renewals can replace a token or installation on their own.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_token, 0));
  if exists (
    select 1 from private.dopmi_chat_push_installations i
    where i.user_id <> actor and (
      (i.token = p_token and i.id <> p_installation)
      or (i.id = p_installation and i.token <> p_token)
    )
  ) then return false; end if;
  delete from private.dopmi_chat_push_installations i
    where (i.id <> p_installation and i.user_id = actor
      and (i.token = p_token or i.session_id = bound_session))
      or (i.id = p_installation and i.session_id <> bound_session
        and (i.user_id = actor or i.token = p_token));
  insert into private.dopmi_chat_push_installations(id, user_id, session_id, token, platform)
    values (p_installation, actor, bound_session, p_token, p_platform)
    on conflict (id) do update set token = excluded.token, platform = excluded.platform,
      updated_at = now()
      where dopmi_chat_push_installations.user_id = actor
        and dopmi_chat_push_installations.session_id = bound_session;
  return found;
end;
$$;

create or replace function private.dopmi_queue_chat_push() returns trigger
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
      -- Keep the installation alive through the foreign-key check. A delete
      -- already in progress wins, and the internal notice still commits.
      for key share of i
      on conflict do nothing;
  end if;
  return new;
end;
$$;
commit;
