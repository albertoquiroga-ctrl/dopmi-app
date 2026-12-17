
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readdir, readFile } from 'node:fs/promises';
import { after, before, test } from 'node:test';
import { PGlite } from '@electric-sql/pglite';

const admin = randomUUID(), reader = randomUUID(), donor = randomUUID();
const db = new PGlite();
const migrations = new URL('../../supabase/migrations/', import.meta.url);
const fixtures = new Map();
const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
const state = () => value('select public.dopmi_adoption_measurement_state() value');
async function as(actor, role = 'authenticated') {
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claim.session_id',$2,false)",
    [actor ?? '', fixtures.get(actor) ?? '']);
  await db.exec('set role ' + role);
}
async function choose(consent) {
  const previous = await state();
  return value('select public.dopmi_choose_usage_analytics($1,$2,$3) value',
    [consent, previous.revision, 'usage-analytics-2026-11-21']);
}

before(async () => {
  await db.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema auth; create schema storage; create schema vault;
    create table vault.decrypted_secrets(name text,decrypted_secret text);
    create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb default '{}',
      email_confirmed_at timestamptz,last_sign_in_at timestamptz,phone text,phone_confirmed_at timestamptz,
      created_at timestamptz default now(),deleted_at timestamptz);
    create table auth.identities(user_id uuid,provider text,provider_id text);
    create table auth.sessions(id uuid primary key,user_id uuid not null references auth.users(id) on delete cascade,not_after timestamptz);
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$
      select jsonb_build_object('role',current_setting('role',true),'session_id',current_setting('request.jwt.claim.session_id',true))$$;
    grant usage on schema auth,public to anon,authenticated,service_role;
    create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
    create table storage.objects(id uuid default gen_random_uuid(),bucket_id text,name text,owner_id text,metadata jsonb);
    alter table storage.objects enable row level security;
    grant usage on schema storage to anon,authenticated;
    grant select on storage.objects to anon;
    grant select,insert,update,delete on storage.objects to authenticated;
  `);
  for (const name of (await readdir(migrations)).filter(name => name.endsWith('.sql') && name <= '20261214030500_growth_reports.sql').sort()) {
    await db.exec(await readFile(new URL(name, migrations), 'utf8'));
  }
  for (const id of [admin,reader,donor]) {
    await db.query('insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values($1,$2,now(),$3)',
      [id, id + '@example.test', { display_name:'Persona de prueba', adult_confirmed:true,
        terms_version:'terms-2026-10-17', privacy_version:'privacy-2026-10-17', is_admin:true }]);
    const session = randomUUID();
    fixtures.set(id, session);
    await db.query('insert into auth.sessions(id,user_id) values($1,$2)', [session,id]);
  }
  await db.query('insert into private.admin_memberships(user_id) values($1)', [admin]);
});
after(async () => { await db.close(); });

const report = () => value("select public.dopmi_admin_growth_report((now() at time zone 'America/Mexico_City')::date-10,(now() at time zone 'America/Mexico_City')::date) value");
const placementFields = {
  network:'instagram', channel:'post', audience:'adopter', post_type:'individual_adoption',
  proposition:'discover', tone:'direct', cta:'download', copy_version:'v1', campaign:'mty',
  experiment:'diciembre', variant:'a', status:'prepared',
};
const save = (token, request, fields) => value('select public.dopmi_admin_save_growth_placement($1,$2,$3) value', [token, request, fields]);

test('membresía real, reserva idempotente, contacto posterior con fuente retenida y cero resultados', async () => {
  await as(reader);
  await assert.rejects(save(null, randomUUID(), placementFields), { code:'42501' });
  await assert.rejects(report(), { code:'42501' });
  await as(admin);
  const request = randomUUID();
  const token = await save(null, request, placementFields);
  assert.equal(await save(null, request, placementFields), token);
  const qaToken = await save(null, randomUUID(), { ...placementFields, is_qa:true });
  const withoutResult = await save(null, randomUUID(), {
    ...placementFields, status:'sent', contacted_at:new Date(Date.now()-60000).toISOString(),
  });
  await as(null, 'anon');
  const publicFields = await value('select public.dopmi_public_growth_destination($1) value', [token]);
  const { apple_campaign, ...classification } = publicFields;
  assert.match(apple_campaign,/^social_[a-f0-9]{20}$/);
  assert.deepEqual(classification, {network:'instagram',channel:'post',audience:'adopter',campaign:'mty',variant:'a',is_qa:false});
  assert.equal(await value("select public.dopmi_public_growth_destination('bad') value"), null);
  assert.equal((await value('select public.dopmi_public_growth_destination($1) value',[qaToken])).is_qa,true);
  await as(donor);
  const consent = await choose(true);
  const claim = await value("select public.dopmi_record_android_experiment_acquisition($1,clock_timestamp()-interval '10 seconds',$2) value", [token,consent.revision]);
  assert.equal(claim.status, 'recorded');
  await as(admin);
  const before = await report();
  assert.equal(before.placements.find(row => row.token===token).outcomes, null);
  assert.equal(before.placements.find(row => row.token===withoutResult).outcomes, null);
  await save(token, randomUUID(), {
    ...placementFields, status:'visible', contacted_at:new Date(Date.now()-60000).toISOString(),
  });
  const after = await report();
  assert.equal(after.placements.some(row => row.token===qaToken),false);
  const row = after.placements.find(row => row.token===token);
  assert.equal(row.outcomes.retained_sources, 1);
  assert.equal(row.outcomes.first_messages, 0);
  assert.equal(row.mature, false);
  assert.equal(JSON.stringify(after).includes(donor), false);

  await db.exec('reset role');
  const oldReport = await readFile(new URL('./android-rescuer-acquisition.sql',import.meta.url),'utf8');
  const oldVariants = (await db.query(oldReport)).rows;
  assert.equal(oldVariants.length,4);
  assert.ok(oldVariants.every(variant => variant.attributed_accounts===0));
  const post = randomUUID(), thread = randomUUID();
  await db.query("insert into public.dopmi_adoptions(id,owner_id,pet_name,status) values($1,$2,'Mascota sintética','published')",[post,admin]);
  await db.query("insert into public.dopmi_threads(id,post_id,owner_id,adopter_id,pet_name) values($1,$2,$3,$4,'Mascota sintética')",[thread,post,admin,donor]);
  const send = (message,body) => value('select public.dopmi_send_message_v3($1,$2,$3,null) value',[thread,message,body]);
  await as(donor);
  const first = randomUUID();
  assert.deepEqual((await send(first,'Primer mensaje humano')).signals,['adopter_first_manual_message']);
  assert.deepEqual((await send(first,'Primer mensaje humano')).signals,[]);
  await as(admin);
  await send(randomUUID(),'Primera respuesta del rescatista');
  await as(donor);
  assert.deepEqual((await send(randomUUID(),'Primera respuesta del adoptante')).signals,['adopter_first_reply']);
  await as(admin);
  const messaging = (await report()).placements.find(item => item.token===token).outcomes;
  assert.equal(messaging.first_messages, 1);
  assert.equal(messaging.bilateral_conversations, 1);
  assert.equal(messaging.adopter_replies, 1);
  assert.equal(messaging.first_messages_mature_72h, 0);
  assert.equal(messaging.received_replies_72h, 0);
  for (const actor of [admin, donor]) {
    await db.exec('reset role');
    await db.query('insert into private.dopmi_growth_qa_actors(actor_id) values($1)',[actor]);
    await as(admin);
    const filtered = (await report()).placements.find(item => item.token===token).outcomes;
    assert.equal(filtered?.first_messages ?? 0, 0);
    assert.equal(filtered?.bilateral_conversations ?? 0, 0);
    await db.exec('reset role');
    await db.query('delete from private.dopmi_growth_qa_actors where actor_id=$1',[actor]);
  }
});

test('ingestión anónima exige secreto de TEST, descarta duplicados y separa colocaciones QA', async () => {
  await as(admin);
  const token = await save(null, randomUUID(), {...placementFields,is_qa:true});
  const receipt = randomUUID(), secret = randomUUID();
  const ingest = (key, id = receipt) => db.query(
    "select public.dopmi_record_growth_traffic($1,$2,'android','activation',$3)",[token,id,key]);
  await as(null,'anon');
  await ingest(secret, randomUUID());
  await assert.rejects(db.query('select * from private.dopmi_growth_traffic'), {code:'42501'});
  await db.exec('reset role');
  await db.query("insert into vault.decrypted_secrets values('dopmi_growth_ingest_secret',$1)",[secret]);
  await as(null,'anon');
  await ingest(null, randomUUID());
  await ingest(randomUUID(), randomUUID());
  await ingest(secret);
  await ingest(secret);
  await db.exec('reset role');
  assert.equal(await value('select count(*)::int value from private.dopmi_growth_traffic where token=$1',[token]),1);
  await as(admin);
  assert.equal((await report()).placements.some(row => row.token===token), false);
});

test('Tienda deduplica el catálogo, exige un intento y elimina el recorrido al revocar', async () => {
  await as(donor);
  const grant = (await state()).revision;
  const visit = randomUUID(), attempt = randomUUID();
  const log = (stage, id, outcome = null) => db.query(`
    select public.dopmi_record_store_growth($1,$2,$3,$4,'adopter','adopter_tab','android',$5,$6,$7,$8)
  `, [id, visit, grant, stage, stage==='catalog'?null:'costal', stage==='catalog'?null:'B00AN6LTEC',
    stage==='catalog'?null:'cat',outcome]);
  await log('catalog', randomUUID());
  await log('catalog', randomUUID());
  await log('accepted', randomUUID(), attempt);
  await log('intent', randomUUID(), attempt);
  await log('accepted', randomUUID(), attempt);
  await log('failed', randomUUID(), attempt);
  await as(admin);
  const result = await report();
  assert.deepEqual(result.store_funnels, [{
    mode:'adopter',surface:'adopter_tab',platform:'android',catalog_visits:1,visits_with_accepted:1,
    visits_with_empty:0,empty_visits_with_product:0,
  }]);
  assert.deepEqual(result.store.map(row => [row.stage,row.events]).sort(), [['accepted',1],['catalog',1],['intent',1]]);
  await as(donor);
  await choose(false);
  await log('catalog', randomUUID());
  await as(admin);
  assert.deepEqual((await report()).store, []);
});

test('desactivación de una cuenta preservada retira su recorrido y bloquea escrituras posteriores', async () => {
  await as(donor);
  const grant = (await choose(true)).revision;
  const log = () => db.query(`select public.dopmi_record_store_growth($1,$2,$3,'catalog','adopter','profile','android')`,
    [randomUUID(),randomUUID(),grant]);
  await log();
  await as(admin);
  assert.equal((await report()).store_funnels[0].catalog_visits,1);
  await db.exec('reset role');
  await db.query("update public.profiles set account_status='deleted' where id=$1",[donor]);
  await as(donor);
  await assert.rejects(log(), {code:'42501'});
  await as(admin);
  assert.deepEqual((await report()).store,[]);
});
