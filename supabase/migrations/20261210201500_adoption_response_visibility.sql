begin;

-- CREATE OR REPLACE must retain the existing owners and grants. Stop if an
-- environment lacks a prerequisite RPC instead of creating it with default ACLs.
do $prerequisites$
declare signature text;
begin
  foreach signature in array array[
    'public.dopmi_adoption_detail(uuid)',
    'public.dopmi_can_read_photo(text)',
    'public.dopmi_catalog(jsonb,integer,integer)',
    'public.dopmi_discovery(jsonb,integer,integer)',
    'public.dopmi_mark_adoption_seen(uuid)',
    'public.dopmi_match_favorites(integer,integer)',
    'public.dopmi_public_profile(uuid)',
    'public.dopmi_record_adoption_detail_activity(uuid)',
    'public.dopmi_record_adoption_detail_view(uuid,boolean)',
    'public.dopmi_record_adoption_view(uuid,boolean)',
    'public.dopmi_report_content(text,uuid,text,text)',
    'public.dopmi_rescuer_public_metrics(uuid)',
    'public.dopmi_rescuer_public(uuid)',
    'public.dopmi_saved_adoptions(integer,integer)',
    'public.dopmi_start_thread(uuid)',
    'public.dopmi_thread_detail(uuid)',
    'private.dopmi_notification_decorate()',
    'private.dopmi_notification_projection(public.dopmi_notifications,uuid)',
    'private.dopmi_start_adoption_contact_result(uuid)'
  ] loop
    if to_regprocedure(signature) is null then
      raise exception 'Missing adoption visibility prerequisite: %', signature;
    end if;
  end loop;
end;
$prerequisites$;

-- The display hold belongs to a single published post. Derive it from committed
-- conversation history so old posts and new messages follow the same clock.
-- This index supports the first inquiry and the most recent qualifying reply.
create index dopmi_messages_thread_sender_time
  on public.dopmi_messages(thread_id, sender_id, created_at);

create function private.dopmi_adoption_accepts_inquiries(target_post uuid)
returns boolean
language sql stable set search_path = '' as $$
  with interested as materialized (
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
    join public.dopmi_messages m on m.thread_id = t.id and m.sender_id = t.adopter_id
    join public.profiles adopter on adopter.id = t.adopter_id
    cross join last_reply
    -- Only pending inquiries need a reachable recipient. A prior answer still
    -- counts for the pet even if its conversation subsequently closed.
    where t.status = 'active' and adopter.account_status = 'active'
      and m.created_at <= statement_timestamp() - interval '120 hours'
      and (last_reply.sent_at is null or m.created_at > last_reply.sent_at)
  );
$$;
revoke all on function private.dopmi_adoption_accepts_inquiries(uuid)
  from public, anon, authenticated, service_role;

-- Public reads apply the hold before aggregating and paginating. The private
-- listing table is still visible only to its owner and authorized moderators.

CREATE OR REPLACE FUNCTION public.dopmi_adoption_detail(post_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select private.dopmi_public_post(a)||jsonb_build_object('saved',exists(
    select 1 from public.dopmi_favorites f where f.user_id=auth.uid() and f.post_id=a.id and public.dopmi_actor_active()))
  from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
  where a.id=post_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id) and p.account_status='active';
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_can_read_photo(object_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists(select 1 from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
    left join private.dopmi_adoption_edits e on e.id=a.id
    where split_part(object_name,'/',1)=a.owner_id::text and split_part(object_name,'/',2)=a.id::text
      and ((public.dopmi_actor_active() and a.owner_id=auth.uid())
        or (public.dopmi_is_admin() and (object_name=any(a.photos)
          or (e.status in ('submitted','changes_requested','rejected') and object_name=any(e.photos))))
        or ((a.status='adopted' or (a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id))) and p.account_status='active' and object_name=any(a.photos))));
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_catalog(filters jsonb DEFAULT '{}'::jsonb, page_number integer DEFAULT 1, page_size integer DEFAULT 12)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb; actor uuid:=auth.uid();
begin
  if page_number is null or page_number<1 or page_size is null or page_size not between 1 and 30
    or jsonb_typeof(filters) is distinct from 'object' or char_length(filters::text)>1000 then
    raise exception 'Filtros o paginación inválidos' using errcode='22023';
  end if;
  with matches as (
    select a.* from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
    where a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id) and p.account_status='active'
      and (coalesce(filters->>'species','')='' or a.species=filters->>'species')
      and (coalesce(filters->>'sex','')='' or a.sex=filters->>'sex')
      and (coalesce(filters->>'size','')='' or a.size=filters->>'size')
      and (coalesce(filters->>'city','')='' or strpos(lower(a.city),lower(filters->>'city'))>0)
      and (coalesce(filters->>'region','')='' or strpos(lower(a.region),lower(filters->>'region'))>0)
      and (coalesce(filters->>'query','')='' or strpos(lower(a.pet_name||' '||a.story),lower(filters->>'query'))>0)
      and (nullif(filters->>'min_age','') is null or a.age_months >= (filters->>'min_age')::integer)
      and (nullif(filters->>'max_age','') is null or a.age_months <= (filters->>'max_age')::integer)
      and (coalesce((filters->>'saved')::boolean,false)=false or (public.dopmi_actor_active() and exists(
        select 1 from public.dopmi_favorites f where f.post_id=a.id and f.user_id=actor)))
      and (nullif(filters->>'owner_id','') is null or a.owner_id=(filters->>'owner_id')::uuid)
  ), page as (select * from matches order by published_at desc,id limit page_size offset (page_number::bigint-1)*page_size)
  select jsonb_build_object('total',(select count(*) from matches),'items',coalesce((select jsonb_agg(
    private.dopmi_public_post(page::public.dopmi_adoptions) || jsonb_build_object('saved',exists(
      select 1 from public.dopmi_favorites f where f.post_id=page.id and f.user_id=actor and public.dopmi_actor_active()))
    order by page.published_at desc,page.id) from page),'[]'::jsonb)) into result;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_discovery(filters jsonb DEFAULT '{}'::jsonb, page_number integer DEFAULT 1, page_size integer DEFAULT 12)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result jsonb;
  actor uuid := auth.uid();
  requested_traits text[] := '{}';
  origin_lat numeric;
  origin_lon numeric;
  radius_km numeric;
begin
  if page_number is null or page_number < 1
    or page_size is null or page_size not between 1 and 30
    or jsonb_typeof(filters) is distinct from 'object'
    or char_length(filters::text) > 1500 then
    raise exception 'Filtros o paginación inválidos' using errcode = '22023';
  end if;

  if filters ? 'personality' then
    if jsonb_typeof(filters->'personality') is distinct from 'array' then
      raise exception 'Personalidad inválida' using errcode = '22023';
    end if;
    select coalesce(array_agg(value), '{}') into requested_traits
      from jsonb_array_elements_text(filters->'personality') value;
    if cardinality(requested_traits) > 22
      or not requested_traits <@ array['affectionate','playful','calm','active','sociable','independent','alegre','feliz','esperanzado','emocionado','triste','enojado','ansioso','tranquilo','contento','satisfecho','solo','nervioso','dormilon','protector','obediente','timido']::text[] then
      raise exception 'Personalidad inválida' using errcode = '22023';
    end if;
  end if;

  if requested_traits && array['tranquilo','calm']::text[] then
    requested_traits:=requested_traits || array['tranquilo','calm']::text[];
  end if;
  if filters ?| array['latitude','longitude','radius_km'] then
    if not (filters ?& array['latitude','longitude','radius_km'])
      or coalesce(filters->>'latitude','') !~ '^-?[0-9]+([.][0-9]+)?$'
      or coalesce(filters->>'longitude','') !~ '^-?[0-9]+([.][0-9]+)?$'
      or coalesce(filters->>'radius_km','') !~ '^[0-9]+([.][0-9]+)?$' then
      raise exception 'Ubicación aproximada inválida' using errcode = '22023';
    end if;
    origin_lat := (filters->>'latitude')::numeric;
    origin_lon := (filters->>'longitude')::numeric;
    radius_km := (filters->>'radius_km')::numeric;
    if origin_lat not between -90 and 90 or origin_lon not between -180 and 180
      or radius_km not between 1 and 100 then
      raise exception 'Ubicación aproximada inválida' using errcode = '22023';
    end if;
  end if;

  with candidates as (
    select a as post, a.id, a.published_at, a.personality,
      case when origin_lat is not null and a.approximate_latitude is not null then
        (6371 * acos(least(1, greatest(-1,
          cos(radians(origin_lat::double precision))
          * cos(radians(a.approximate_latitude::double precision))
          * cos(radians(a.approximate_longitude::double precision) - radians(origin_lon::double precision))
          + sin(radians(origin_lat::double precision))
          * sin(radians(a.approximate_latitude::double precision))
        ))))::numeric
      end as distance_km
    from public.dopmi_adoptions a
    join public.profiles p on p.id = a.owner_id
    where a.status = 'published' and private.dopmi_adoption_accepts_inquiries(a.id) and p.account_status = 'active'
      and (coalesce(filters->>'species','') = '' or a.species = filters->>'species')
      and (coalesce(filters->>'sex','') = '' or a.sex = filters->>'sex')
      and (coalesce(filters->>'size','') = '' or a.size = filters->>'size')
      and (coalesce(filters->>'city','') = '' or strpos(lower(a.city), lower(filters->>'city')) > 0)
      and (coalesce(filters->>'region','') = '' or strpos(lower(a.region), lower(filters->>'region')) > 0)
      and (cardinality(requested_traits) = 0 or a.personality && requested_traits)
      and (coalesce((filters->>'saved')::boolean,false) = false or (
        public.dopmi_actor_active() and exists(
          select 1 from public.dopmi_favorites f where f.post_id = a.id and f.user_id = actor
        )
      ))
  ), matches as (
    select * from candidates
    where radius_km is null or (distance_km is not null and distance_km <= radius_km)
  ), page as (
    select * from matches
    order by distance_km asc nulls last, published_at desc, id
    limit page_size offset (page_number::bigint - 1) * page_size
  )
  select jsonb_build_object(
    'total', (select count(*) from matches),
    'items', coalesce((select jsonb_agg(
      private.dopmi_public_post(page.post)
      || jsonb_build_object(
        'personality', page.personality,
        'distance_km', round(page.distance_km,1),
        'saved', exists(
          select 1 from public.dopmi_favorites f
          where f.post_id = page.id and f.user_id = actor and public.dopmi_actor_active()
        )
      ) order by page.distance_km asc nulls last, page.published_at desc, page.id
    ) from page), '[]'::jsonb)
  ) into result;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_mark_adoption_seen(post_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=private.dopmi_require_actor();
begin
  perform pg_advisory_xact_lock(hashtextextended('dopmi-discovery-history:'||actor::text,0));
  if not exists(select 1 from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
    where a.id=post_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id) and p.account_status='active') then return; end if;
  insert into private.dopmi_adoption_seen(actor_id,post_id) values(actor,post_id)
    on conflict on constraint dopmi_adoption_seen_pkey do nothing;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_match_favorites(page_number integer DEFAULT 1, page_size integer DEFAULT 20)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor uuid := auth.uid();
begin
  if not public.dopmi_actor_active() then
    raise exception 'Se requiere una cuenta activa y confirmada' using errcode = '42501';
  end if;
  if page_number is null or page_number < 1
    or page_size is null or page_size not between 1 and 50 then
    raise exception 'No se puede mostrar esa lista' using errcode = '22023';
  end if;

  return (
    with eligible as (
      select f.post_id, f.created_at
      from public.dopmi_favorites f
      join public.dopmi_adoptions a on a.id = f.post_id
      join public.profiles p on p.id = a.owner_id
      where f.user_id = actor and a.status = 'published' and private.dopmi_adoption_accepts_inquiries(a.id) and p.account_status = 'active'
        and not exists (
          select 1
          from public.dopmi_threads t
          join public.dopmi_messages m on m.thread_id = t.id and m.sender_id = t.adopter_id
          where t.post_id = f.post_id and t.adopter_id = actor
        )
    ),
    page as (
      select post_id, created_at from eligible
      order by created_at desc, post_id
      limit page_size offset (page_number::bigint - 1) * page_size
    )
    select jsonb_build_object(
      'total', (select count(*) from eligible),
      'items', coalesce((
        select jsonb_agg(
          private.dopmi_public_post(a) || jsonb_build_object('saved', true, 'available', true)
          order by page.created_at desc, page.post_id
        )
        from page
        join public.dopmi_adoptions a on a.id = page.post_id
      ), '[]'::jsonb)
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION private.dopmi_notification_decorate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.dopmi_rescue_records; a public.dopmi_adoptions; p public.dopmi_rescuer_profiles;
begin
 if new.kind in ('contribution','guardian') and new.photo_record_id is not null then
  select * into r from public.dopmi_rescue_records where id=new.photo_record_id;
  if private.dopmi_rescue_public_visible(r) then new.photo_path:=r.approved_snapshot->'photos'->>0; new.photo_purpose:='rescue'; end if;
 end if;
 if new.kind='message' and new.thread_id is not null then
  new.target_kind:='thread'; new.target_id:=new.thread_id;
  select left(m.body,240) into new.body from public.dopmi_messages m join public.dopmi_threads t on t.id=m.thread_id where m.id=new.source_id and t.id=new.thread_id and new.user_id in(t.owner_id,t.adopter_id);
  new.body:=coalesce(new.body,'');
  select listing.photos[1] into new.photo_path from public.dopmi_threads t join public.dopmi_adoptions listing on listing.id=t.post_id where t.id=new.thread_id and new.user_id in(t.owner_id,t.adopter_id) and listing.status='published'
      and (new.user_id=t.owner_id or private.dopmi_adoption_accepts_inquiries(listing.id));
  if new.photo_path is not null then new.photo_purpose:='adoption'; end if;
 elsif new.rescue_id is not null then
  select * into r from public.dopmi_rescue_records where id=new.rescue_id and owner_id=new.user_id;
  if found then
   new.target_kind:='rescue'; new.target_id:=r.id;
   new.body:=r.feedback;
   new.tone:=case when r.status='approved' then 'positive' when r.status in ('changes_requested','rejected') then 'negative' else 'pending' end;
   if private.dopmi_rescue_public_visible(r) then new.photo_path:=r.approved_snapshot->'photos'->>0; new.photo_purpose:='rescue'; end if;
  end if;
 elsif new.post_id is not null then
  select * into a from public.dopmi_adoptions where id=new.post_id and owner_id=new.user_id;
  if found then
   new.target_kind:='post'; new.target_id:=a.id;
   new.body:=a.review_feedback;
   new.tone:=case when a.status='published' then 'positive' when a.status in ('changes_requested','rejected') then 'negative' else 'pending' end;
   if a.status='published' then new.photo_path:=a.photos[1]; new.photo_purpose:='adoption'; end if;
  end if;
 elsif new.kind='review' and new.source_id=new.user_id then
  new.target_kind:='profile'; new.target_id:=new.user_id;
  select * into p from public.dopmi_rescuer_profiles where owner_id=new.user_id;
  if found then new.body:=p.review_feedback; new.tone:=case when p.status='published' then 'positive' when p.status in ('changes_requested','rejected') then 'negative' else 'pending' end; end if;
 end if;
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.dopmi_notification_projection(n public.dopmi_notifications, actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare target text:=n.target_kind; target_id uuid:=n.target_id; available boolean:=false; photo text; purpose text;
 r public.dopmi_rescue_records; a public.dopmi_adoptions;
begin
 if n.user_id<>actor or actor is distinct from auth.uid() then raise exception 'Notificación no disponible' using errcode='42501'; end if;
 -- Resolve historical rows without rewriting them or restoring consumed events.
 if target is null then
  if n.thread_id is not null then target:='thread'; target_id:=n.thread_id;
  elsif n.rescue_id is not null then target:='rescue'; target_id:=n.rescue_id;
  elsif n.post_id is not null then target:='post'; target_id:=n.post_id;
  elsif n.kind='review' and n.source_id=actor then target:='profile'; target_id:=actor; end if;
 end if;
 if target='thread' then
  available:=exists(select 1 from public.dopmi_threads t where t.id=target_id and actor in(t.owner_id,t.adopter_id));
  if available then select listing.photos[1] into photo from public.dopmi_threads t join public.dopmi_adoptions listing on listing.id=t.post_id where t.id=target_id and listing.status='published'
      and (actor=t.owner_id or private.dopmi_adoption_accepts_inquiries(listing.id)); purpose:='adoption'; end if;
 elsif target='post' then
  select * into a from public.dopmi_adoptions where id=target_id and owner_id=actor;
  available:=found;
  if available and a.status='published' then photo:=a.photos[1]; purpose:='adoption'; end if;
 elsif target='rescue' then
  select * into r from public.dopmi_rescue_records where id=target_id and owner_id=actor;
  available:=found;
  if available and private.dopmi_rescue_public_visible(r) then photo:=r.approved_snapshot->'photos'->>0; purpose:='rescue'; end if;
 elsif target='profile' then available:=target_id=actor;
 elsif target in ('history','received_history') then
  available:=true;
  if n.photo_record_id is not null then
   select * into r from public.dopmi_rescue_records where id=n.photo_record_id;
   if private.dopmi_rescue_public_visible(r) then photo:=r.approved_snapshot->'photos'->>0; purpose:='rescue'; end if;
  end if;
 end if;
 return (to_jsonb(n)-'user_id'-'source_id'-'photo_path'-'photo_purpose'-'photo_record_id')||jsonb_build_object(
  'target_kind',case when available then target end,'target_id',case when available then target_id end,
  'available',available,'photo_path',photo,'photo_purpose',purpose,
  'thumb_style',case when photo is not null then 'photo' when n.kind='guardian' or target='profile' then 'brand' else 'icon' end);
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_public_profile(person_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id',a.owner_id,'name',a.publisher_name,'bio',a.publisher_bio,'city',a.city,'region',a.region,
    'adoptions',coalesce((
      select jsonb_agg(private.dopmi_public_post(listing) order by listing.published_at desc,listing.id)
      from public.dopmi_adoptions listing
      where listing.owner_id=person_id and listing.status='published' and private.dopmi_adoption_accepts_inquiries(listing.id)
    ),'[]'::jsonb),
    'adopted_count',(select count(*) from public.dopmi_adoptions x where x.owner_id=person_id and x.status='adopted'),
    'saved',exists(select 1 from public.dopmi_saved_rescuers s where s.user_id=auth.uid() and s.rescuer_id=person_id and public.dopmi_actor_active())
  )
  from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
  where a.owner_id=person_id and a.status in ('published','adopted') and p.account_status='active'
  order by a.published_at desc,a.id limit 1;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_record_adoption_detail_activity(post_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid := private.dopmi_require_actor();
begin
  -- Serialize with account deletion, including retained/anonymized profiles.
  -- Match the canonical deletion order: Auth, profile, then product records.
  perform 1 from auth.users u where u.id=actor for key share;
  if not found then return; end if;
  perform 1 from public.profiles p where p.id=actor and p.account_status='active' for share;
  if not found then return; end if;
  perform 1 from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
    where a.id=post_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id) and a.owner_id<>actor
      and p.account_status='active' for share of a;
  if not found then return; end if;
  insert into private.dopmi_adoption_detail_activity(post_id,actor_id)
    values(post_id,actor) on conflict do nothing;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_record_adoption_detail_view(post_id uuid, consent boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid := private.dopmi_require_actor(); allowed boolean;
begin
  if consent is distinct from true then return; end if;
  perform 1 from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
    where a.id=post_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id) and a.owner_id<>actor
      and p.account_status='active' for share of a;
  if not found then return; end if;
  -- Serialize with withdrawal: a delayed observation cannot survive an opt-out.
  select m.consent into allowed from private.dopmi_adoption_measurement m
    where m.actor_id=actor for share;
  if allowed is distinct from true then return; end if;
  insert into private.dopmi_adoption_detail_views(post_id,actor_id)
    values(post_id,actor) on conflict do nothing;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_record_adoption_view(post_id uuid, consent boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=private.dopmi_require_actor();
begin
  if consent is distinct from true or not exists(select 1 from private.dopmi_adoption_measurement m where m.actor_id=actor and m.consent) then return; end if;
  if not exists(select 1 from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
    where a.id=post_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id) and p.account_status='active' and a.owner_id<>actor) then return; end if;
  insert into private.dopmi_adoption_views(post_id,actor_id) values(post_id,actor) on conflict do nothing;
  insert into private.dopmi_adoption_view_days(post_id,actor_id,viewed_on)
    values(post_id,actor,timezone('America/Mexico_City',now())::date) on conflict do nothing;
end; $function$;

CREATE OR REPLACE FUNCTION public.dopmi_report_content(target_type text, target_id uuid, reason text, details text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=auth.uid(); report_id uuid; visible boolean:=false;
begin
  if not public.dopmi_actor_active() then raise exception 'Sesión activa requerida' using errcode='42501'; end if;
  if target_type is null or target_type not in ('adoption','case','rescuer') or reason is null
    or reason not in ('incorrect','unsafe','fraud','privacy','other') or char_length(coalesce(details,''))>1000 then
    raise exception 'Reporte inválido' using errcode='22023'; end if;
  if target_type='adoption' then
    visible:=exists(select 1 from public.dopmi_adoptions a join public.profiles p on p.id=a.owner_id
      where a.id=target_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id) and p.account_status='active');
  elsif target_type='case' then
    visible:=exists(select 1 from public.dopmi_rescue_records r where r.id=target_id and r.kind='case' and private.dopmi_rescue_public_visible(r));
  else visible:=private.dopmi_public_rescuer(target_id);
  end if;
  if not visible then raise exception 'Contenido no disponible' using errcode='22023'; end if;
  insert into public.dopmi_content_reports as existing(reporter_id,target_type,target_id,reason,details)
    values(actor,target_type,target_id,reason,btrim(coalesce(details,'')))
    on conflict on constraint dopmi_content_reports_reporter_id_target_type_target_id_key do update set
      reason=excluded.reason,details=excluded.details,status='open',resolution='',
      reported_at=clock_timestamp(),cutoff_basis='reported_at',updated_at=clock_timestamp()
      where existing.reason is distinct from excluded.reason or existing.details is distinct from excluded.details or existing.status<>'open'
    returning id into report_id;
  if report_id is null then
    select r.id into report_id from public.dopmi_content_reports r
      where r.reporter_id=actor and r.target_type=$1 and r.target_id=$2;
  end if;
  return report_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_rescuer_public(person_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare verification public.dopmi_rescue_records; edited public.dopmi_rescuer_profiles; profile jsonb; source jsonb;
begin
  select * into verification from public.dopmi_rescue_records where owner_id=person_id and kind='verification' and status='approved' and approved_snapshot is not null order by approved_at desc,id limit 1;
  if not private.dopmi_public_rescuer(person_id) or (verification.id is null and not exists(
    select 1 from public.dopmi_rescue_records c where c.owner_id=person_id
      and c.kind='case' and private.dopmi_rescue_public_visible(c))) then return null; end if;
  select * into edited from public.dopmi_rescuer_profiles where owner_id=person_id and approved_snapshot is not null;
  source:=case when found then edited.approved_snapshot else verification.approved_snapshot end;
  profile:=jsonb_build_object(
    'id',person_id,'name',coalesce(source->>'display_name',source->>'public_name','Rescatista Dopmi'),'bio',coalesce(source->>'bio',''),
    'city',coalesce(source->>'city',''),'region',coalesce(source->>'region',source->>'state',''),'avatar_path',source->>'avatar_path',
    'instagram_url',coalesce(source->>'instagram_url',''),'facebook_url',coalesce(source->>'facebook_url',''),'verified',private.dopmi_rescuer_verified(person_id),
    'saved',exists(select 1 from public.dopmi_saved_rescuers s where s.user_id=auth.uid() and s.rescuer_id=person_id and public.dopmi_actor_active()),
    'adopted_count',(select count(*) from public.dopmi_adoptions where owner_id=person_id and status='adopted'),
    'adoptions',coalesce((select jsonb_agg(private.dopmi_public_post(a) order by a.published_at desc,a.id) from public.dopmi_adoptions a where a.owner_id=person_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id)),'[]'::jsonb),
    'cases',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'status',r.status,'public_data',r.approved_snapshot,
      'accepts_support',r.status='approved' and exists(
        select 1 from public.dopmi_rescue_records e
        where e.parent_id=r.id and e.kind='expense' and e.status='approved'
          and private.dopmi_rescue_public_visible(e)
          and e.reimbursable_cents>(public.dopmi_expense_funding(e.id)->>'funded_cents')::bigint)) order by r.approved_at desc,r.id) from public.dopmi_rescue_records r where r.owner_id=person_id and r.kind='case' and private.dopmi_rescue_public_visible(r)),'[]'::jsonb),
    'activity',coalesce((select jsonb_agg(jsonb_build_object('id',u.id,'case_id',u.case_id,'body',u.approved_snapshot->>'body','photos',u.approved_snapshot->'photos','published_at',u.published_at) order by u.published_at desc,u.id) from public.dopmi_case_updates u where u.owner_id=person_id and u.status='published' and u.approved_snapshot is not null and exists(select 1 from public.dopmi_rescue_records c where c.id=u.case_id and private.dopmi_rescue_public_visible(c))),'[]'::jsonb));
  profile:=profile || jsonb_build_object(
    'member_since',(select created_at from public.profiles where id=person_id),
    'active_adoptions',(select count(*) from public.dopmi_adoptions a where a.owner_id=person_id and a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id)),
    'website_url',case when edited.contact_consent and edited.contact_publication_enabled and coalesce((source->>'contact_consent')::boolean,false) then coalesce(source->>'website_url','') else '' end,
    'public_email',case when edited.contact_consent and edited.contact_publication_enabled and coalesce((source->>'contact_consent')::boolean,false) then coalesce(source->>'public_email','') else '' end,
    'public_address',case when edited.contact_consent and edited.contact_publication_enabled and coalesce((source->>'contact_consent')::boolean,false) then coalesce(source->>'public_address','') else '' end,
    'public_phone',case when edited.contact_consent and edited.contact_publication_enabled and coalesce((source->>'contact_consent')::boolean,false)
      and exists(select 1 from auth.users u where u.id=person_id and ltrim(u.phone,'+')=ltrim(source->>'public_phone','+') and u.phone_confirmed_at is not null)
      then coalesce(source->>'public_phone','') else '' end);
  return profile;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_rescuer_public_metrics(person_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
  if public.dopmi_rescuer_public(person_id) is null and public.dopmi_public_profile(person_id) is null then return null; end if;
  with cases as materialized (
    select r.id,r.status from public.dopmi_rescue_records r
    where r.owner_id=person_id and r.kind='case' and private.dopmi_rescue_public_visible(r)
  ), expenses as materialized (
    select e.parent_id,e.status,e.reimbursable_cents as target,
      (public.dopmi_expense_funding(e.id)->>'funded_cents')::bigint as funded
    from public.dopmi_rescue_records e join cases c on c.id=e.parent_id
    where e.kind='expense' and private.dopmi_rescue_public_visible(e)
  ), adoptions as materialized (
    -- Historical counts reveal no retired listing identity or unpublished edits.
    select a.id,a.rescue_case_id,a.status from public.dopmi_adoptions a
    where a.owner_id=person_id and a.published_at is not null
  )
  select jsonb_build_object(
    'received_support_pets',(select count(distinct parent_id) from expenses where funded>0),
    'published_cases',(select count(*) from cases),
    'active_donation_cases',(select count(*) from cases c where c.status='approved'
      and exists(select 1 from expenses e where e.parent_id=c.id and e.status='approved' and e.target>e.funded)),
    'active_adoptions',(select count(*) from adoptions where status='published' and private.dopmi_adoption_accepts_inquiries(id)),
    'published_donation_cases',(select count(*) from cases c where exists(select 1 from expenses e where e.parent_id=c.id)),
    'published_adoptions',(select count(*) from adoptions),
    'funded_cents',(select coalesce(sum(funded),0) from expenses),
    'completed_needs',(select count(*) from expenses where target>0 and funded>=target),
    'helped_pets',(select count(*) from (
      select id from cases union select coalesce(rescue_case_id,id) from adoptions
    ) pets),
    'closed_cases',(select count(*) from cases where status='closed')
  ) into result;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_saved_adoptions(page_number integer DEFAULT 1, page_size integer DEFAULT 20)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid := auth.uid();
begin
  if not public.dopmi_actor_active() then raise exception 'Sesión activa requerida' using errcode='42501'; end if;
  if page_number is null or page_number<1 or page_size is null or page_size<1 or page_size>50 then
    raise exception 'Página inválida' using errcode='22023';
  end if;
  return jsonb_build_object(
    'total',(select count(*) from public.dopmi_favorites f where f.user_id=actor),
    'items',coalesce((select jsonb_agg(x.item order by x.created_at desc,x.id) from (
      select f.created_at,f.post_id id,
        case when a.status='published' and p.account_status='active'
            and private.dopmi_adoption_accepts_inquiries(a.id)
          then private.dopmi_public_post(a)||jsonb_build_object('saved',true,'available',true)
          else jsonb_build_object('id',f.post_id,'saved',true,'available',false)
        end item
      from public.dopmi_favorites f
      left join public.dopmi_adoptions a on a.id=f.post_id
      left join public.profiles p on p.id=a.owner_id
      where f.user_id=actor
      order by f.created_at desc,f.post_id
      limit page_size offset (page_number::bigint-1)*page_size
    ) x),'[]'::jsonb)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION private.dopmi_start_adoption_contact_result(post_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor uuid := private.dopmi_require_actor();
  a public.dopmi_adoptions;
  result uuid;
  created_new boolean;
  signals jsonb := '[]'::jsonb;
begin
  select * into a from public.dopmi_adoptions where id = $1 for update;
  if not found or a.status <> 'published' or a.owner_id = actor or not exists(
    select 1 from public.profiles where id = a.owner_id and account_status = 'active') then
    raise exception 'Esta publicación no está disponible para contacto' using errcode = '22023';
  end if;
  if not private.dopmi_adoption_accepts_inquiries(a.id) and not exists (
    select 1 from public.dopmi_threads t where t.post_id = a.id and t.adopter_id = actor
  ) then
    raise exception 'Esta publicación no está disponible para contacto' using errcode = '22023';
  end if;
  insert into public.dopmi_threads(post_id, owner_id, adopter_id, pet_name)
    values(a.id, a.owner_id, actor, a.pet_name)
    on conflict on constraint dopmi_threads_post_id_adopter_id_key do nothing returning id into result;
  created_new := result is not null;
  if created_new then
    perform private.dopmi_send_message_with_origin(result, gen_random_uuid(),
      '¡Hola! 👋 Me encantó ' || a.pet_name || ', me gustaría saber un poquito más sobre ' ||
      case when a.sex = 'female' then 'ella' else 'él' end || ' 🐾', null, 'automatic_greeting');
    signals := private.dopmi_confirmed_adoption_signals(actor, 'adoption_contact_created');
  else
    select id into result from public.dopmi_threads t where t.post_id = $1 and t.adopter_id = actor;
  end if;
  return jsonb_build_object('thread_id', result, 'created_new', created_new, 'signals', signals);
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_start_thread(post_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=private.dopmi_require_actor(); a public.dopmi_adoptions; result uuid;
begin
  select * into a from public.dopmi_adoptions where id=post_id for update;
  if not found or a.status<>'published' or a.owner_id=actor or not exists(
    select 1 from public.profiles where id=a.owner_id and account_status='active') then
    raise exception 'Esta publicación no está disponible para contacto' using errcode='22023'; end if;
  if not private.dopmi_adoption_accepts_inquiries(a.id) and not exists (
    select 1 from public.dopmi_threads t where t.post_id = a.id and t.adopter_id = actor
  ) then
    raise exception 'Esta publicación no está disponible para contacto' using errcode = '22023';
  end if;
  insert into public.dopmi_threads(post_id,owner_id,adopter_id,pet_name) values(a.id,a.owner_id,actor,a.pet_name)
    on conflict on constraint dopmi_threads_post_id_adopter_id_key do nothing;
  select id into result from public.dopmi_threads t where t.post_id=$1 and t.adopter_id=actor;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.dopmi_thread_detail(thread_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=private.dopmi_require_actor(); result jsonb;
begin
  select to_jsonb(t)||jsonb_build_object('participant_name',p.display_name,
    'case_id',case when actor=t.owner_id then a.rescue_case_id end,
    'photo',case when actor=t.owner_id or (a.status='published' and private.dopmi_adoption_accepts_inquiries(a.id)) then a.photos[1] end)
  into result from public.dopmi_threads t join public.dopmi_adoptions a on a.id=t.post_id
    join public.profiles p on p.id=case when actor=t.owner_id then t.adopter_id else t.owner_id end
  where t.id=$1 and actor in(t.owner_id,t.adopter_id);
  if result is null then raise exception 'Conversación no disponible' using errcode='42501'; end if;
  return result;
end;
$function$;

commit;
