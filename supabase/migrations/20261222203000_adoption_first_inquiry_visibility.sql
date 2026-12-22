begin;

-- Replace the existing rule in place so its grants and dependents are preserved.
do $$
begin
  if to_regprocedure('private.dopmi_adoption_accepts_inquiries(uuid)') is null then
    raise exception 'Missing adoption response visibility prerequisite';
  end if;
end;
$$;

create or replace function private.dopmi_adoption_accepts_inquiries(target_post uuid)
returns boolean
language sql stable set search_path = '' as $$
  with interested as materialized (
    -- A post has at most one thread per adopter. Only their first message
    -- can start a response window for this pet.
    select t.id, t.owner_id, t.adopter_id, t.status, first_inquiry.sent_at
    from public.dopmi_threads t
    cross join lateral (
      select min(m.created_at) as sent_at
      from public.dopmi_messages m
      where m.thread_id = t.id and m.sender_id = t.adopter_id
    ) first_inquiry
    where t.post_id = target_post and first_inquiry.sent_at is not null
  ), last_reply as (
    select max(answer.sent_at) as sent_at
    from interested t
    cross join lateral (
      -- A confirmed reply was accepted after an inquiry under the thread
      -- lock, even if overlapping transactions started in the opposite order.
      select greatest(m.created_at, t.sent_at) as sent_at
      from public.dopmi_messages m
      where m.thread_id = t.id and m.sender_id = t.owner_id
        and ((m.origin='user' and m.is_adoption_reply is true)
          or (m.origin in ('user','unknown') and m.is_adoption_reply is null and m.created_at >= t.sent_at))
      order by m.created_at desc limit 1
    ) answer
  )
  select not exists (
    select 1 from interested t
    join public.profiles adopter on adopter.id = t.adopter_id
    cross join last_reply
    -- Only pending inquiries need a reachable recipient. A prior answer still
    -- counts for the pet even if its conversation subsequently closed.
    where t.status = 'active' and adopter.account_status = 'active'
      and t.sent_at <= statement_timestamp() - interval '120 hours'
      and (last_reply.sent_at is null or t.sent_at > last_reply.sent_at)
  );
$$;

commit;
