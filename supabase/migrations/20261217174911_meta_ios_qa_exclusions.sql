begin;

create table private.dopmi_meta_ios_qa_actors (
  actor_id uuid primary key references auth.users(id) on delete cascade
);
alter table private.dopmi_meta_ios_qa_actors enable row level security;
revoke all on private.dopmi_meta_ios_qa_actors from public,anon,authenticated,service_role;

create or replace function private.dopmi_meta_ios_qa(actor uuid) returns boolean
language plpgsql stable set search_path='' as $$
begin
  if exists(select 1 from private.dopmi_meta_ios_qa_actors q where q.actor_id=actor)
    or exists(select 1 from private.dopmi_meta_ads_test_scope t where t.actor_id=actor) then
    return true;
  end if;
  if to_regclass('private.dopmi_growth_qa_actors') is null then return false; end if;
  return exists(select 1 from private.dopmi_growth_qa_actors q where q.actor_id=actor);
end;
$$;
revoke all on function private.dopmi_meta_ios_qa(uuid) from public,anon,authenticated,service_role;

commit;
