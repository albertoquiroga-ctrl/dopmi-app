-- Private operator SELECT. Bind one placement at a time:
-- $1 experiment, $2 token, $3 time of contact, $4 report cutoff,
-- $5 excluded QA account UUIDs (explicit empty array if none). Use UTC instants.
-- Keep authors, post URLs and the group/pair manifest on the operator's machine.
-- Zero rows means unmeasurable input: do not turn it into a zero outcome.
-- Disabled historical links may still have valid outcomes. Consent and receipts
-- reflect what is retained at query time, even when reading an earlier cutoff.
-- Source milestones count once per retained account. A deleted pet may lose its
-- separate receipt; report that limitation without removing the source milestone.
with placement as (
  select p.token, p.arm_id, p.variant,
         $3::timestamptz as contact_at, $4::timestamptz as cutoff_at
  from private.dopmi_campaign_placements p
  where p.experiment_id = $1 and p.token = $2 and not p.is_qa
    and $3::timestamptz <= $4::timestamptz
    and $4::timestamptz <= statement_timestamp()
    and $5::uuid[] is not null and array_position($5::uuid[], null::uuid) is null
), sources as (
  select s.actor_id, s.clicked_at, s.first_submitted_at, s.first_approved_at,
         s.first_submitted_at >= s.attributed_at
           and s.first_submitted_at < s.clicked_at + interval '336 hours'
           and s.first_submitted_at <= p.cutoff_at as submitted,
         s.clicked_at < p.contact_at + interval '168 hours' as in_click_window,
         exists (
           select 1 from private.dopmi_campaign_adoption_submissions r
           join public.dopmi_adoptions a on a.id = r.post_id and a.owner_id = r.actor_id
           where r.actor_id = s.actor_id and r.post_id = s.first_adoption_id
             and r.placement_token = s.placement_token
             and r.first_submitted_at <= p.cutoff_at
         ) as has_first_receipt
  from placement p
  join private.dopmi_android_rescuer_acquisition s
    on s.placement_token = p.token and s.variant = p.variant
  join private.dopmi_adoption_measurement m on m.actor_id = s.actor_id and m.consent
  where s.clicked_at >= p.contact_at and s.attributed_at <= p.cutoff_at
    and s.actor_id <> all($5::uuid[])
), outcomes as (
  select s.*, s.submitted and s.in_click_window as first_filing,
         s.first_approved_at >= s.first_submitted_at
           and s.first_approved_at <= p.cutoff_at as approved_by_cutoff,
         s.first_submitted_at + interval '336 hours' as quality_deadline
  from sources s cross join placement p
)
select p.token, p.arm_id,
       p.cutoff_at >= p.contact_at + interval '504 hours' as primary_window_complete,
       p.cutoff_at >= p.contact_at + interval '840 hours' as quality_window_complete,
       count(*) filter (where o.in_click_window) as in_window_sources,
       count(*) filter (where not o.in_click_window) as late_sources,
       count(*) filter (where o.submitted and o.in_click_window and not o.has_first_receipt)
         as first_submissions_without_retained_receipt,
       count(*) filter (where o.first_filing) as first_submissions,
       count(*) filter (where o.first_filing and o.approved_by_cutoff
                          and o.first_approved_at < o.quality_deadline) as first_approved_in_14d,
       count(*) filter (where o.first_filing and o.approved_by_cutoff
                          and o.first_approved_at >= o.quality_deadline) as later_approvals,
       count(*) filter (where o.first_filing and o.approved_by_cutoff is not true
                          and p.cutoff_at < o.quality_deadline) as awaiting_quality_deadline,
       -- A later approval does not change what was true at the deadline.
       -- later_approvals is a subset of unapproved_at_deadline.
       count(*) filter (where o.first_filing and p.cutoff_at >= o.quality_deadline
                          and (o.approved_by_cutoff and o.first_approved_at < o.quality_deadline)
                              is not true) as unapproved_at_deadline
from placement p left join outcomes o on true
group by p.token, p.arm_id, p.contact_at, p.cutoff_at;
