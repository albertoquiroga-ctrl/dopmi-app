-- Only for the first migration, via a trusted database operator. Run as one
-- transaction with the manifest in pg_temp, without impersonating a user.
-- Daily edits and retries use the versioned admin RPCs.
do $bootstrap$
declare
  origin text; merchant_data jsonb; mid uuid; pid uuid; item jsonb;
  manifest jsonb; active boolean; rev bigint;
begin
  if current_user <> session_user or auth.uid() is not null or
     not pg_has_role(current_user,(select relowner from pg_class where oid='private.dopmi_store_products'::regclass),'usage')
    then raise exception 'Se requiere el operador de la base'; end if;
  select amazon_enabled,revision into strict active,rev from private.dopmi_store_settings for update;
  if active or rev<>0 or exists(select from private.dopmi_store_editions)
    or exists(select from private.dopmi_store_products where data ? 'kind')
    or exists(select from private.dopmi_store_merchants where data->>'domain'='www.amazon.com.mx')
    then raise exception 'Ya existe catálogo. Usa la conciliación administrativa'; end if;
  select contents into strict manifest from pg_temp.dopmi_first_store_import;
  if jsonb_array_length(manifest->'items') is distinct from 85
    or manifest->>'sha256' is distinct from '6211ed6fdef41a63caee82c9908169802f8c0546dabe3e6cb9fce69827b260ba'
    or manifest->>'source' is distinct from '374d2874ef41fa85d623dd0745bd4ceb59e98ef1'
    or (select encode(sha256(convert_to(jsonb_agg(value-'image_rights_reference' order by ord)::text,'UTF8')),'hex')
          from jsonb_array_elements(manifest->'items') with ordinality as t(value,ord))
       is distinct from 'bdccb0731761a75186bad6c02df8c043c8f676ec17473cf75e4c624266b0ec35'
    then raise exception 'Corte de importación incorrecto'; end if;
  origin:=session_user||' / dopmi-operaciones#27 / '||(manifest->>'source')||' / '||(manifest->>'sha256');
  merchant_data:=jsonb_build_object('name','Amazon México','domain','www.amazon.com.mx',
    'image_domain','m.media-amazon.com','enabled',true,'permission_reviewed',true,
    'rights_reviewed',true,'links_reviewed',true,'approval_reference',manifest->>'approval_reference');
  insert into private.dopmi_store_merchants(data,import_reference)
    values(merchant_data,origin) returning id into mid;
  for item in select value from jsonb_array_elements(manifest->'items') loop
    insert into private.dopmi_store_products(merchant_id,data,import_reference)
      values(mid,item,origin) returning id into pid;
    perform private.dopmi_store_issue(pid,1,1,true,origin);
  end loop;
  if (select count(*) from private.dopmi_store_live where data->>'kind'='food')<>77
    or (select count(distinct data->>'family_id') from private.dopmi_store_live)<>38
    or (select count(*) from private.dopmi_store_live where data->>'kind'='kit')<>8
    or exists(select value from jsonb_array_elements(manifest->'items') except select data from private.dopmi_store_live)
    then raise exception 'No coincide el inventario comercial'; end if;
  update private.dopmi_store_settings set revision=1 where singleton is true;
end $bootstrap$;
