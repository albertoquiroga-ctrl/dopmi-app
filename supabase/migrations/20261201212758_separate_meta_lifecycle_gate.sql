begin;

-- Keep pre-login measurement opt-in at the deployment level even when the
-- normal, consented adoption-event worker is open.
alter table private.dopmi_meta_ads_gate
  add column lifecycle_enabled boolean not null default false;

create or replace function public.dopmi_meta_lifecycle_enabled() returns boolean
language sql stable security definer set search_path='' as $$
  select exists (
    select 1 from private.dopmi_meta_ads_gate g
    where g.singleton and g.enabled and g.lifecycle_enabled
  );
$$;

commit;
