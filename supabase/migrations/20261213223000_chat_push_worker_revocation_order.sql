begin;

create or replace function public.dopmi_claim_chat_push(p_limit integer default 25)
returns table(notification_id uuid, installation_id uuid, lease uuid)
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.dopmi_chat_push_installations where updated_at < now() - interval '90 days';
  delete from private.dopmi_chat_push_deliveries where created_at < now() - interval '7 days';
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

create or replace function public.dopmi_finish_chat_push(
  p_notification uuid, p_installation uuid, p_lease uuid, p_result text,
  p_token text default null, p_retry_seconds integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  still_current boolean := false;
begin
  if p_result is null or p_result not in ('accepted','failed','skipped','retry','unregistered') then
    raise exception 'Resultado inválido' using errcode = '22023';
  end if;
  if p_result = 'unregistered' then
    -- Unregistration and session revocation both lock the installation first.
    select i.token = p_token into still_current from private.dopmi_chat_push_installations i
      where i.id = p_installation for update;
    if not found then return; end if;
  end if;
  update private.dopmi_chat_push_deliveries d set
    status = case p_result
      when 'retry' then 'pending'
      when 'unregistered' then case when still_current then 'failed' else 'pending' end
      else p_result end,
    next_attempt = now() + (greatest(15 * (1 << least(d.attempt, 5)),
      least(coalesce(p_retry_seconds, 0), 900)) * interval '1 second'),
    lease = null
  where d.notification_id = p_notification and d.installation_id = p_installation
    and d.status = 'pending' and d.lease = p_lease;
  if found and p_result = 'unregistered' and still_current then
    delete from private.dopmi_chat_push_installations where id = p_installation and token = p_token;
  end if;
end;
$$;

commit;
