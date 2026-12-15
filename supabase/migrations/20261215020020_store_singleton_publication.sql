-- PostgREST loads safeupdate for requests. Target the singleton explicitly,
-- preserving the deployed validators, ACL and signature of each RPC.
do $fix$
declare
  fn regprocedure;
  ddl text;
  patched text;
begin
  foreach fn in array array[
    'public.dopmi_admin_save_store(text,uuid,integer,jsonb,uuid)'::regprocedure,
    'public.dopmi_admin_publish_store(uuid,integer,bigint,boolean)'::regprocedure,
    'public.dopmi_admin_import_store(uuid,jsonb,bigint,boolean)'::regprocedure,
    'public.dopmi_admin_store_activation(boolean,text,bigint)'::regprocedure
  ] loop
    ddl:=pg_get_functiondef(fn);
    patched:=regexp_replace(ddl,
      '(update private[.]dopmi_store_settings set [^;]*revision=revision[+]1)(;| returning )',
      '\1 where singleton is true\2');
    if ddl=patched or patched not like '%revision=revision+1 where singleton is true%' then
      raise exception 'La función % cambió. Revisa su definición antes de aplicar',fn;
    end if;
    execute patched;
  end loop;
end $fix$;
