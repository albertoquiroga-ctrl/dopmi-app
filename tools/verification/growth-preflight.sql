-- Read-only preflight for #26. No actor, placement, key material or message content.
with requirements(name) as (values
  ('private.dopmi_campaign_placements'), ('private.dopmi_adoption_measurement'),
  ('private.dopmi_usage_analytics_choices'), ('private.dopmi_android_rescuer_acquisition'),
  ('private.dopmi_adopter_manual_claim'), ('private.dopmi_adopter_reply_claim'),
  ('private.dopmi_meta_ads_outbox'), ('private.admin_memberships'),
  ('public.dopmi_threads'), ('public.dopmi_messages')
), canonical(signature,expected) as (values
  ('private.dopmi_send_message_result(uuid,uuid,text,text,text)','3bdc8a8acf1921866f1677d17a3e5ab5'),
  ('public.dopmi_record_android_experiment_acquisition(text,timestamptz,bigint)','b9a71cdda74223dcc0743c69f31127ec')
)
select statement_timestamp() as observed_at,
  (select max(version) from supabase_migrations.schema_migrations) as latest_version,
  (select coalesce(json_agg(name order by name),'[]') from requirements where to_regclass(name) is null) missing,
  (select json_object_agg(signature,case when p.oid is null then 'missing'
    when md5(regexp_replace(p.prosrc,'\s','','g'))=expected then 'baseline'
    else 'compare definition' end)
    from canonical c left join pg_proc p on p.oid=to_regprocedure(c.signature)) functions,
  to_regclass('private.dopmi_growth_qa_actors') is not null as census_table,
  to_regclass('private.dopmi_growth_provider_cuts') is not null as cuts_table,
  exists(select 1 from vault.secrets where name='dopmi_growth_ingest_secret') as has_ingestion_secret;
