-- Amazon is opt-in independently of the legacy store and the private TEST preview.
alter table private.dopmi_store_settings
  add column amazon_enabled boolean not null default false,
  add column amazon_activation_reference text not null default '',
  add column revision bigint not null default 0,
  add check (not amazon_enabled or length(btrim(amazon_activation_reference)) >= 10);

-- The first transfer can be signed by the database operator without
-- impersonating an auth.users account. No RPC accepts these audit columns.
alter table private.dopmi_store_merchants
  add column import_reference text,
  alter column updated_by drop not null,
  add check (updated_by is not null or (version=1 and coalesce(length(import_reference),0)>=20
    and (data->>'domain') is not distinct from 'www.amazon.com.mx'));
alter table private.dopmi_store_products
  add column import_reference text,
  alter column updated_by drop not null,
  add check (updated_by is not null or (version=1 and coalesce(length(import_reference),0)>=20
    and coalesce(data->>'kind','') in ('food','kit')));

-- Existing data is the editor's working copy. No v2 row has the v1 published flag.
create unique index dopmi_store_key on private.dopmi_store_products ((data->>'key')) where data ? 'kind';
create unique index dopmi_store_asin on private.dopmi_store_products ((data->>'asin')) where data ? 'kind';

-- Append-only deltas. A tombstone wins over every earlier revision for the key.
create table private.dopmi_store_editions (
  product_id uuid not null references private.dopmi_store_products(id),
  revision bigint not null,
  data jsonb,
  editor uuid,
  import_reference text,
  check (editor is not null or coalesce(length(import_reference),0)>=20),
  edited_at timestamptz not null default now(),
  primary key(product_id,revision)
);
alter table private.dopmi_store_editions enable row level security;
revoke all on private.dopmi_store_editions from public,anon,authenticated;
create view private.dopmi_store_live with (security_invoker=true) as
  select e.product_id,e.revision,e.data,m.data as merchant
  from (select distinct on (product_id) * from private.dopmi_store_editions
        order by product_id,revision desc) e
  join private.dopmi_store_products p on p.id=e.product_id
  join private.dopmi_store_merchants m on m.id=p.merchant_id
  where e.data is not null;
revoke all on private.dopmi_store_live from public,anon,authenticated;

create function private.dopmi_store_check_item(d jsonb, m jsonb, publishing boolean)
returns void language plpgsql set search_path='' as $$
declare
  field text; part text; params text[] := '{}'; token text;
  required text[] := array['kind','key','name','brand','asin','image_url','external_url','presentation'];
  food text[] := array['age','size','sizes','weight_kg','pack_kg','family_id','family_name','flavor','search_alias'];
begin
  if jsonb_typeof(d) is distinct from 'object' or octet_length(d::text)>20000
    or coalesce(d->>'kind','') not in ('food','kit') then raise exception 'Tipo de ficha inválido'; end if;
  if m->>'domain' is distinct from 'www.amazon.com.mx' or m->>'image_domain' is distinct from 'm.media-amazon.com'
    then raise exception 'Verifica los dominios de Amazon México y sus imágenes'; end if;
  if d - required - array['image_rights_reference','position','species'] -
     (case when d->>'kind'='food' then food else '{}'::text[] end) <> '{}'::jsonb
    then raise exception 'La ficha contiene campos incompatibles con su tipo'; end if;
  foreach field in array required loop
    if jsonb_typeof(d->field) is distinct from 'string' or length(btrim(d->>field)) not between 1 and 2048 or d->>field !~ '[^[:space:]]'
      then raise exception 'Falta el campo % o su formato es inválido',field; end if;
  end loop;
  foreach field in array array['family_id','family_name','flavor','search_alias','image_rights_reference'] loop
    if d->>field is not null and (jsonb_typeof(d->field)<>'string' or length(d->>field)>500)
      then raise exception 'Texto inválido en %',field; end if;
  end loop;
  if d->>'key' !~ '^[A-Za-z0-9_-]{1,100}$' or length(d->>'name')>160 or length(d->>'brand')>100
    or length(d->>'presentation')>250 then raise exception 'Revisa clave, nombre, marca y presentación'; end if;
  if jsonb_typeof(d->'position') is distinct from 'number' or d->>'position' !~ '^[0-9]{1,6}$'
    then raise exception 'Orden editorial inválido'; end if;
  if d->>'asin' !~ '^[A-Z0-9]{10}$'
    or not private.dopmi_store_url_ok(d->>'external_url','www.amazon.com.mx')
    or d->>'external_url' !~ ('^https://www\.amazon\.com\.mx/dp/'||(d->>'asin')||'\?&?[A-Za-z0-9_=&-]+$')
    then raise exception 'El destino debe coincidir con el ASIN en Amazon México'; end if;
  foreach part in array string_to_array(regexp_replace(split_part(d->>'external_url','?',2),'^&',''),'&') loop
    token := split_part(part,'=',1);
    if part !~ '^(tag|th|linkCode|linkId|ref_)=[A-Za-z0-9_-]+$' or token=any(params)
      or (token='tag' and part<>'tag=dopmi0b-20') or (token='th' and part<>'th=1')
      then raise exception 'Parámetro de afiliado inválido o repetido'; end if;
    params := array_append(params,token);
  end loop;
  if not (params @> array['tag','linkCode','linkId','ref_']) then raise exception 'Falta el enlace completo de SiteStripe'; end if;
  if d->>'image_url' !~ '^https://m\.media-amazon\.com/images/I/[A-Za-z0-9._+-]+\.(jpg|png|webp)$'
    then raise exception 'Usa la URL HTTPS de la imagen de la presentación'; end if;
  if publishing and (not private.dopmi_store_merchant_ready(m)
       or coalesce(length(regexp_replace(d->>'image_rights_reference','[[:space:]]','','g')),0)<10)
    then raise exception 'Faltan derechos de imagen o autorización comercial'; end if;
  if d->>'kind'='kit' then
    if jsonb_typeof(d->'species') is distinct from 'array' or jsonb_array_length(d->'species')=0
      or not (d->'species' <@ '["dog","cat"]'::jsonb)
      or jsonb_array_length(d->'species')<>(select count(distinct value) from jsonb_array_elements(d->'species'))
      then raise exception 'Selecciona las especies del kit sin repetirlas'; end if;
    return;
  end if;
  if coalesce(d->>'species','') not in ('dog','cat') or coalesce(d->>'age','') not in ('puppy','adult','senior','all')
    or coalesce(d->>'size','') not in ('small','medium','large')
    or jsonb_typeof(d->'sizes') is distinct from 'array' or not (d->'sizes' <@ '["small","medium","large"]'::jsonb)
    or (d->'sizes'<>'[]'::jsonb and not (d->'sizes' ? (d->>'size')))
    or jsonb_array_length(d->'sizes')<>(select count(distinct value) from jsonb_array_elements(d->'sizes'))
    then raise exception 'Revisa especie, etapa y tamaños compatibles'; end if;
  if (d->>'family_id' is null)<>(d->>'family_name' is null)
    or d->>'family_id' !~ '^[A-Za-z0-9_-]{1,100}$' or d->>'family_name' !~ '[^[:space:]]'
    then raise exception 'La familia requiere identificador y nombre'; end if;
  if jsonb_typeof(d->'weight_kg') is distinct from 'number' or (d->>'weight_kg')::numeric<=0
    or (d->>'weight_kg')::numeric>1000 or jsonb_typeof(d->'pack_kg') is distinct from 'array'
    then raise exception 'Revisa el peso y la composición'; end if;
  if d->'pack_kg'<>'[]'::jsonb and (jsonb_array_length(d->'pack_kg')<>2
    or exists(select from jsonb_array_elements(d->'pack_kg') where jsonb_typeof(value)<>'number' or value::numeric<=0)
    or (select sum(value::numeric) from jsonb_array_elements(d->'pack_kg'))<>(d->>'weight_kg')::numeric)
    then raise exception 'Los dos pesos del paquete deben sumar el peso total'; end if;
end $$;
revoke all on function private.dopmi_store_check_item(jsonb,jsonb,boolean) from public,anon,authenticated;

-- Keep the installed signatures and the original v1 implementation, inaccessible directly.
alter function public.dopmi_admin_save_store(text,uuid,integer,jsonb,uuid) set schema private;
alter function public.dopmi_admin_delete_store(text,uuid,integer) set schema private;
alter function public.dopmi_store_catalog(jsonb) set schema private;
revoke all on function private.dopmi_admin_save_store(text,uuid,integer,jsonb,uuid),
 private.dopmi_admin_delete_store(text,uuid,integer), private.dopmi_store_catalog(jsonb) from public,anon,authenticated;

create function private.dopmi_store_lock(expected bigint default null)
returns bigint language plpgsql set search_path='' as $$
declare rev bigint;
begin
  if public.dopmi_is_admin() is not true or auth.uid() is null then
    raise exception 'Acceso administrativo requerido' using errcode='42501';
  end if;
  select revision into strict rev from private.dopmi_store_settings for update;
  if expected is not null and expected<>rev then
    raise exception 'El catálogo cambió. Actualiza antes de publicar' using errcode='40001';
  end if;
  return rev;
end $$;
revoke all on function private.dopmi_store_lock(bigint) from public,anon,authenticated;

create function public.dopmi_admin_save_store(entity text,item_id uuid,expected_version integer,payload jsonb,merchant uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  previous private.dopmi_store_products%rowtype;
  m jsonb; result jsonb; saved_id uuid; saved_version integer;
begin
  perform private.dopmi_store_lock();
  if entity='product' then
    select * into previous from private.dopmi_store_products where id=item_id;
    if previous.data ? 'kind' and (payload->>'key' is distinct from previous.data->>'key'
        or payload->>'kind' is distinct from previous.data->>'kind' or previous.merchant_id is distinct from merchant)
      then raise exception 'La clave, el tipo y el comercio no se pueden cambiar'; end if;
    if payload ? 'kind' then
      if previous.id is not null and not (previous.data ? 'kind') then raise exception 'La ficha pertenece al catálogo anterior'; end if;
      select data into m from private.dopmi_store_merchants where id=merchant;
      perform private.dopmi_store_check_item(payload,m,false);
      if expected_version=0 then
        insert into private.dopmi_store_products(id,merchant_id,data,updated_by)
          values(coalesce(item_id,gen_random_uuid()),merchant,payload,auth.uid()) on conflict(id) do nothing
          returning id,version into saved_id,saved_version;
        if saved_id is null and previous.version=1 and previous.data=payload and previous.updated_by=auth.uid() then
          saved_id:=previous.id; saved_version:=1;
        end if;
      else
        update private.dopmi_store_products set data=payload,version=version+1,updated_at=now(),updated_by=auth.uid()
          where id=item_id and version=expected_version returning id,version into saved_id,saved_version;
      end if;
      if saved_id is null then raise exception 'El registro cambió. Actualiza antes de guardar' using errcode='40001'; end if;
      return jsonb_build_object('id',saved_id,'version',saved_version);
    end if;
  end if;
  if entity='merchant' and (jsonb_typeof(payload->'name') is distinct from 'string'
    or payload->>'name' !~ '[^[:space:]]' or (payload->>'enabled'='true' and
      (jsonb_typeof(payload->'approval_reference') is distinct from 'string'
        or length(regexp_replace(payload->>'approval_reference','[[:space:]]','','g'))<10))) then
    raise exception 'Falta revisión comercial o nombre de comercio';
  end if;
  result:=private.dopmi_admin_save_store(entity,item_id,expected_version,payload,merchant);
  if entity='merchant' and exists(select from private.dopmi_store_products where merchant_id=item_id and data ? 'kind') then
    if payload->>'domain' is distinct from 'www.amazon.com.mx' or payload->>'image_domain' is distinct from 'm.media-amazon.com'
      then raise exception 'No cambies los dominios del comercio con fichas de Amazon'; end if;
    update private.dopmi_store_settings set revision=revision+1;
  end if;
  return result;
exception when unique_violation then raise exception 'Ya existe la clave o el ASIN de la presentación';
end $$;

create function public.dopmi_admin_delete_store(entity text,item_id uuid,expected_version integer)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.dopmi_store_lock();
  if entity='product' and exists(select from private.dopmi_store_products where id=item_id and data ? 'kind')
    then raise exception 'Retira la ficha de Amazon para conservar su historial'; end if;
  perform private.dopmi_admin_delete_store(entity,item_id,expected_version);
end $$;

create or replace function public.dopmi_admin_store_catalog()
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if public.dopmi_is_admin() is not true or auth.uid() is null then
    raise exception 'Acceso administrativo requerido' using errcode='42501'; end if;
  return (select jsonb_build_object('enabled',s.amazon_enabled,'legacy_enabled',s.enabled,'revision',s.revision,
    'merchants',coalesce((select jsonb_agg(jsonb_build_object('id',id,'version',version,'data',data)
      order by updated_at,id) from private.dopmi_store_merchants),'[]'::jsonb),
    'products',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'version',p.version,
      'merchant_id',p.merchant_id,'data',p.data,'live',exists(select from private.dopmi_store_live l where l.product_id=p.id),
      'history',coalesce((select jsonb_agg(jsonb_build_object('revision',revision,'data',data) order by revision desc)
        from private.dopmi_store_editions where product_id=p.id and data is not null),'[]'::jsonb))
      order by p.updated_at,p.id) from private.dopmi_store_products p),'[]'::jsonb))
    from private.dopmi_store_settings s);
end $$;

create function private.dopmi_store_issue(pid uuid,v integer,rev bigint,show_item boolean,initial_import text default null)
returns void language plpgsql set search_path='' as $$
declare d jsonb; m jsonb;
begin
  select p.data,c.data into d,m from private.dopmi_store_products p
    join private.dopmi_store_merchants c on c.id=p.merchant_id
    where p.id=pid and p.version=v and p.data ? 'kind';
  if d is null then raise exception 'La ficha cambió. Actualiza antes de publicar' using errcode='40001'; end if;
  if show_item then
    perform private.dopmi_store_check_item(d,m,true);
    if exists(select from private.dopmi_store_live l where l.product_id<>pid and l.data->>'asin'=d->>'asin')
      then raise exception 'ASIN ya publicado'; end if;
    if exists(select from private.dopmi_store_live l where l.product_id<>pid and l.data->>'family_id'=d->>'family_id'
      and (l.data->>'family_name',l.data->>'brand',l.data->>'age',l.data->>'species',l.merchant->>'name')
          is distinct from (d->>'family_name',d->>'brand',d->>'age',d->>'species',m->>'name'))
      then raise exception 'Nombre, marca, etapa, especie y comercio deben coincidir en la familia'; end if;
    if exists(select from private.dopmi_store_live l where l.product_id<>pid and l.data->>'family_id'=d->>'family_id'
      and coalesce(l.data->>'flavor','')=coalesce(d->>'flavor','') and l.data->'weight_kg'=d->'weight_kg'
      and l.data->'pack_kg'=d->'pack_kg') then raise exception 'Presentación repetida en la familia'; end if;
  elsif show_item is not false or not exists(select from private.dopmi_store_live where product_id=pid) then
    raise exception 'La ficha no está publicada';
  end if;
  insert into private.dopmi_store_editions(product_id,revision,data,editor,import_reference)
    values(pid,rev,case when show_item then d end,auth.uid(),initial_import);
  if initial_import is null then
    update private.dopmi_store_products set version=version+1,updated_by=auth.uid(),updated_at=now() where id=pid;
  end if;
end $$;
revoke all on function private.dopmi_store_issue(uuid,integer,bigint,boolean,text) from public,anon,authenticated;

create function public.dopmi_admin_publish_store(p_id uuid,p_version integer,p_revision bigint,p_publish boolean)
returns bigint language plpgsql security definer set search_path='' as $$
begin
  perform private.dopmi_store_lock(p_revision);
  if p_revision is null then raise exception 'Falta la revisión'; end if;
  perform private.dopmi_store_issue(p_id,p_version,p_revision+1,p_publish);
  update private.dopmi_store_settings set revision=revision+1;
  return p_revision+1;
end $$;

create function public.dopmi_admin_import_store(p_merchant uuid,p_items jsonb,p_revision bigint,p_publish boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  item jsonb; p private.dopmi_store_products%rowtype;
  added integer:=0; issued integer:=0; saved jsonb;
begin
  perform private.dopmi_store_lock(p_revision);
  if p_revision is null or p_publish is null or jsonb_typeof(p_items) is distinct from 'array'
    or jsonb_array_length(p_items) not between 1 and 500 then raise exception 'Lote de importación inválido'; end if;
  if (select count(distinct value->>'key') from jsonb_array_elements(p_items))<>jsonb_array_length(p_items)
    then raise exception 'Clave faltante o repetida en el lote'; end if;
  for item in select value from jsonb_array_elements(p_items) loop
    if coalesce(item->>'kind','') not in ('food','kit') then raise exception 'Tipo de ficha inválido'; end if;
    select * into p from private.dopmi_store_products where data->>'key'=item->>'key';
    if p.id is null then
      saved:=public.dopmi_admin_save_store('product',null,0,item,p_merchant);
      p.id:=(saved->>'id')::uuid; p.version:=1; added:=added+1;
    elsif p.data<>item or p.merchant_id is distinct from p_merchant then
      raise exception 'Conciliar primero la edición existente de %',item->>'key';
    elsif exists(select from private.dopmi_store_live where product_id=p.id and data=item) then
      continue;
    elsif exists(select from private.dopmi_store_editions where product_id=p.id) then
      raise exception 'La ficha % fue retirada o modificada. Revísala individualmente',item->>'key';
    end if;
    if p_publish then
      perform private.dopmi_store_issue(p.id,p.version,p_revision+1,true);
      issued:=issued+1;
    end if;
  end loop;
  if issued>0 then
    update private.dopmi_store_settings set revision=revision+1 returning revision into p_revision;
  end if;
  return jsonb_build_object('revision',p_revision,'inserted',added,'published',issued);
end $$;

-- A separate activation gate avoids switching on TEST, legacy readers or drafts.
create function public.dopmi_admin_store_activation(p_enabled boolean,p_reference text,p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
begin
  perform private.dopmi_store_lock(p_revision);
  if p_revision is null or p_enabled is null or coalesce(length(regexp_replace(p_reference,'[[:space:]]','','g')),0)<10
    then raise exception 'Falta la revisión o la referencia de activación'; end if;
  update private.dopmi_store_settings set amazon_enabled=p_enabled,amazon_activation_reference=p_reference,revision=revision+1;
  return p_revision+1;
end $$;

create function public.dopmi_store_catalog(filters jsonb default '{}'::jsonb)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare active boolean; rev bigint;
begin
  if not coalesce(filters ? 'contract',false) then return private.dopmi_store_catalog(filters); end if;
  if filters->'contract' is distinct from '2'::jsonb then raise exception 'Versión de catálogo incompatible'; end if;
  select amazon_enabled and auth.uid() is not null,revision into strict active,rev from private.dopmi_store_settings;
  return (
    with visible as (
      select data->>'kind' as kind,(data->>'position')::int as pos,data->>'key' as k,
        jsonb_build_object('id',data->>'key','merchant_name',merchant->>'name') ||
        (select jsonb_object_agg(key,value) from jsonb_each(data)
          where key in ('name','brand','asin','species','image_url','position','presentation','age',
            'size','sizes','weight_kg','pack_kg','family_id','family_name','flavor','search_alias')) as item
      from private.dopmi_store_live where active and private.dopmi_store_merchant_ready(merchant)
    )
    select jsonb_build_object('enabled',active,'contract',2,'amazon_product_links',true,'revision',rev,
      'items',coalesce(jsonb_agg(item order by pos,k) filter(where kind='food'),'[]'::jsonb),
      'kit_items',coalesce(jsonb_agg(item order by pos,k) filter(where kind='kit'),'[]'::jsonb))
    from visible);
end $$;

create function public.dopmi_store_product_link(p_key text,p_asin text,p_revision bigint)
returns text language sql stable security definer set search_path='' as $$
  select l.data->>'external_url' from private.dopmi_store_live l
  cross join private.dopmi_store_settings s
  where auth.uid() is not null and s.amazon_enabled and s.revision=p_revision
    and l.data->>'key'=p_key and l.data->>'asin'=p_asin
    and private.dopmi_store_merchant_ready(l.merchant);
$$;
revoke all on function public.dopmi_admin_save_store(text,uuid,integer,jsonb,uuid),
 public.dopmi_admin_delete_store(text,uuid,integer), public.dopmi_admin_store_catalog(),
 public.dopmi_admin_publish_store(uuid,integer,bigint,boolean), public.dopmi_admin_import_store(uuid,jsonb,bigint,boolean),
 public.dopmi_admin_store_activation(boolean,text,bigint), public.dopmi_store_catalog(jsonb),
 public.dopmi_store_product_link(text,text,bigint) from public,anon,authenticated;
grant execute on function public.dopmi_admin_save_store(text,uuid,integer,jsonb,uuid),
 public.dopmi_admin_delete_store(text,uuid,integer),public.dopmi_admin_store_catalog(),
 public.dopmi_admin_publish_store(uuid,integer,bigint,boolean),public.dopmi_admin_import_store(uuid,jsonb,bigint,boolean),
 public.dopmi_admin_store_activation(boolean,text,bigint),public.dopmi_store_product_link(text,text,bigint) to authenticated;
grant execute on function public.dopmi_store_catalog(jsonb) to anon,authenticated;
