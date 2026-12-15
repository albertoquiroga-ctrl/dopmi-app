-- TEST only. Emulate PostgREST claims inside a subtransaction, without issuing
-- tokens, changing membership or contacting the merchant. Roll back on success.
do $qa$
declare
  actor uuid; m uuid; result jsonb; article jsonb; link text; reading jsonb;
begin
  if not exists(select from private.dopmi_store_merchants where data->>'domain'='example.invalid')
    or exists(select from private.dopmi_store_settings where revision<>0 or enabled or amazon_enabled)
    then raise exception 'Requiere el corte TEST previo a la activación'; end if;
  select user_id into actor from private.admin_memberships a join auth.users u on u.id=a.user_id join public.profiles p on p.id=a.user_id where a.active and p.account_status='active' and u.email_confirmed_at is not null limit 1;
  if actor is null then raise exception 'Falta rol administrativo TEST'; end if;
  begin
    perform set_config('request.jwt.claim.sub',actor::text,true);
    set local role authenticated;
    result:=public.dopmi_admin_save_store('merchant',null,0,'{"name":"Amazon México TEST","domain":"www.amazon.com.mx","image_domain":"m.media-amazon.com","permission_reviewed":true,"rights_reviewed":true,"links_reviewed":true,"enabled":true,"approval_reference":"Validación transitoria TEST"}');
    m:=(result->>'id')::uuid;
    article:='{"kind":"kit","key":"fixture-only","name":"Prueba de retiro","brand":"TEST","presentation":"Pieza de prueba","species":["dog"],"position":0,"asin":"B00000TEST","image_url":"https://m.media-amazon.com/images/I/test.jpg","image_rights_reference":"Prueba sintética aislada","external_url":"https://www.amazon.com.mx/dp/B00000TEST?&linkCode=ll2&tag=dopmi0b-20&linkId=test&ref_=as_li_ss_tl"}';
    result:=public.dopmi_admin_save_store('product',null,0,article,m);
    perform public.dopmi_admin_store_activation(true,'Transitorio TEST',0);
    if jsonb_array_length(public.dopmi_store_catalog('{"contract":2}')->'kit_items')<>0 then raise exception 'Borrador visible'; end if;
    perform public.dopmi_admin_publish_store((result->>'id')::uuid,1,1,true);
    begin
      perform public.dopmi_admin_publish_store((result->>'id')::uuid,1,1,false);
      raise exception 'Aceptó versión obsoleta';
    exception when serialization_failure then null;
    end;
    perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    begin
      perform public.dopmi_admin_save_store('product',null,0,article,m);
      raise exception 'Autorización incorrecta';
    exception when insufficient_privilege then null;
    end;
    reading:=public.dopmi_store_catalog('{"contract":2}');
    link:=public.dopmi_store_product_link('fixture-only','B00000TEST',2);
    if link is distinct from article->>'external_url' or reading#>>'{kit_items,0,id}' is distinct from 'fixture-only'
      or reading::text like '%external_url%' then raise exception 'Lectura de prueba incorrecta'; end if;
    perform set_config('request.jwt.claim.sub',actor::text,true);
    perform public.dopmi_admin_publish_store((result->>'id')::uuid,2,2,false);
    if public.dopmi_store_product_link('fixture-only','B00000TEST',3) is not null or public.dopmi_store_product_link('fixture-only','B00000TEST',2) is not null then raise exception 'Retiro falló'; end if;
    raise exception using errcode='Z0027';
  exception when sqlstate 'Z0027' then null;
  end;
end $qa$;
select count(*) as persistent_editions from private.dopmi_store_editions;
