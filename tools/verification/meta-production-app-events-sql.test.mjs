import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { readdir, readFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import pg from 'pg';
import { PGlite } from '@electric-sql/pglite';
import { pgtap } from '@electric-sql/pglite/pgtap';

const migration = '20261122222303_meta_production_adoption_events.sql';
const laterMetaMigrations = [
  '20261124194104_meta_lifecycle_readonly_gate.sql',
  '20261201164350_meta_samsung_scoped_test_events.sql',
  '20261201212758_separate_meta_lifecycle_gate.sql',
];
const iosMetaMigrations = [
  '20261217150500_meta_ios_value_events.sql',
  '20261217174911_meta_ios_qa_exclusions.sql',
];
const protectedFunctions = [
  'public.dopmi_send_message(uuid,uuid,text)',
  'public.dopmi_send_message_v2(uuid,uuid,text,text)',
  'public.dopmi_send_message_v3(uuid,uuid,text,text)',
  'private.dopmi_send_message_result(uuid,uuid,text,text,text)',
  'private.dopmi_send_message_with_origin(uuid,uuid,text,text,text)',
  'private.dopmi_confirmed_adoption_signals(uuid,text)',
  'public.dopmi_start_adoption_contact(uuid)',
  'public.dopmi_start_adoption_contact_v2(uuid)',
  'public.dopmi_transition_adoption(uuid,integer,text)',
  'public.dopmi_adoption_measurement_state()',
  'public.dopmi_choose_usage_analytics(boolean,bigint,text)',
];
let db, beforeMigration;
const schema = `create role anon; create role authenticated; create role service_role;
    create schema auth; create schema storage; create schema extensions;
    create schema vault;
    create table vault.decrypted_secrets(name text,decrypted_secret text);
    create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb default '{}',
      email_confirmed_at timestamptz,last_sign_in_at timestamptz,phone text,phone_confirmed_at timestamptz,
      created_at timestamptz not null default now(),is_anonymous boolean not null default false,deleted_at timestamptz);
    create table auth.identities(user_id uuid,provider text,provider_id text);
    create table auth.sessions(id uuid primary key,user_id uuid not null references auth.users(id) on delete cascade,not_after timestamptz);
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    create function auth.jwt() returns jsonb language sql stable as $$select jsonb_build_object('role',current_setting('role',true),'session_id',current_setting('request.jwt.claim.session_id',true))$$;
    grant usage on schema auth,public,extensions to anon,authenticated,service_role;
    create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
    create table storage.objects(id uuid default gen_random_uuid(),bucket_id text,name text,owner_id text,metadata jsonb);
    alter table storage.objects enable row level security;
    grant usage on schema storage to anon,authenticated;
    grant select on storage.objects to anon;
    grant select,insert,update,delete on storage.objects to authenticated;`;
const definitions = () => db.query(`select oid::text,oid::regprocedure::text signature,
  pg_get_functiondef(oid) definition,proacl::text acl
  from pg_proc where oid=any($1::regprocedure[]) order by 2`, [protectedFunctions]).then(r => r.rows);

before(async () => {
  db = new PGlite({ extensions: { pgtap } });
  await db.exec(schema);
  const directory = new URL('../../supabase/migrations/', import.meta.url);
  for (const file of (await readdir(directory)).filter(file => file.endsWith('.sql') && file <= migration).sort()) {
    if (file === migration) beforeMigration = await definitions();
    try { await db.exec(await readFile(new URL(file, directory), 'utf8')); }
    catch (error) { throw new Error(`Migration ${file}: ${error.code}: ${error.message}`); }
  }
}, { timeout: 120000 });

after(async () => db?.close());

test('Meta migration preserves confirmed-value, attribution and legacy RPC identities and permissions', async () => {
  assert.deepEqual(await definitions(), beforeMigration);
});

test('Meta production preference, message envelope, private submission and worker lifetime pass actual pgTAP', async t => {
  const source = await readFile(new URL('../../supabase/tests/meta_production_app_events.test.sql', import.meta.url), 'utf8');
  const result = await db.exec(source);
  const reports = result.flatMap(item => item.rows).flatMap(Object.values).filter(value => typeof value === 'string');
  const failures = reports.filter(value => value.startsWith('not ok'));
  assert.deepEqual(failures, []);
  assert.ok(reports.some(value => /^1\.\.[1-9][0-9]+$/.test(value)), 'pgTAP completed its complete plan');
  assert.ok(reports.filter(value => value.startsWith('ok ')).length >= 80, 'all integration scenarios executed');
  t.diagnostic(`${reports.filter(value => value.startsWith('ok ')).length} pgTAP assertions passed`);
});

test('scoped test runs the canonical product routes with explicit consent under a closed gate', async t => {
  for (const file of [...laterMetaMigrations, ...iosMetaMigrations]) {
    await db.exec(await readFile(new URL('../../supabase/migrations/' + file, import.meta.url), 'utf8'));
  }
  for (const name of ['meta_scoped_test_events', 'meta_production_app_events', 'meta_lifecycle_gate', 'meta_ios_value_events']) {
    const result = await db.exec(await readFile(new URL('../../supabase/tests/' + name + '.test.sql', import.meta.url), 'utf8'));
    const reports = result.flatMap(item => item.rows).flatMap(Object.values).filter(value => typeof value === 'string');
    assert.deepEqual(reports.filter(value => value.startsWith('not ok')), []);
    assert.ok(reports.some(value => /^1\.\.[1-9][0-9]+$/.test(value)));
    t.diagnostic(name + ': ' + reports.filter(value => value.startsWith('ok ')).length + ' assertions');
  }
  assert.deepEqual(await definitions(), beforeMigration);
});

// The historical identity checks above must run against their original schema.
// The race suite exercises both transports together after the growth migrations.
async function integrateGrowth(execute, alreadyApplied) {
  const dir = new URL('../../supabase/migrations/', import.meta.url);
  const end = '20261214030500_growth_reports.sql';
  for (const file of (await readdir(dir)).sort()) {
    if (!file.endsWith('.sql') || file <= migration || file > end || alreadyApplied.includes(file)) continue;
    await execute(await readFile(new URL(file, dir), 'utf8'));
  }
}

test('combined Meta and growth schema preserves scoped consent and ordinary event checks', async () => {
  await integrateGrowth(sql => db.exec(sql), laterMetaMigrations);
  const check = await db.query("select to_regclass('private.dopmi_growth_message_receipts') is not null as ready");
  assert.equal(check.rows[0].ready, true);
  const result = await db.exec(await readFile(new URL('../../supabase/tests/meta_production_app_events.test.sql', import.meta.url), 'utf8'));
  const lines = result.flatMap(r => r.rows).flatMap(Object.values).filter(v => typeof v === 'string');
  assert.deepEqual(lines.filter(v => v.startsWith('not ok')), []);
  assert.ok(lines.filter(v => v.startsWith('ok ')).length >= 80);
});

// A new database on the existing disposable loopback stack keeps local app and
// Auth data intact. No URL/host input can redirect this opt-in suite to a remote.
test('real PostgreSQL: production Meta pgTAP and message/revocation races preserve product actions', {
  skip: process.env.DOPMI_META_ADS_POSTGRES_TEST !== 'true', timeout: 120000,
}, async t => {
  assert.equal(process.env.PGPASSWORD, 'postgres', 'Only the disposable CI stack is supported');
  const config = { host: '127.0.0.1', port: 54322, user: 'postgres', database: 'postgres',
    password: 'postgres', ssl: false, connectionTimeoutMillis: 5000,
    options: '-c statement_timeout=20000 -c lock_timeout=15000' };
  const database = `dopmi_meta_ads_test_${randomUUID().replaceAll('-', '')}`;
  const admin = new pg.Client(config), control = new pg.Client({ ...config, database });
  const first = new pg.Client({ ...config, database }), second = new pg.Client({ ...config, database });
  const clients = [];
  let adminConnected = false, created = false, pending;
  const value = async (client, sql, params = []) => (await client.query(sql, params)).rows[0]?.value;
  const session = randomUUID();
  const actor = async (client, id) => {
    await client.query('begin');
    await client.query("select set_config('request.jwt.claim.sub',$1,true)", [id]);
    await client.query("select set_config('request.jwt.claim.session_id',$1,true)", [session]);
    await client.query('set local role authenticated');
  };
  const blocked = async (waiter, blocker) => {
    const deadline = Date.now() + 10000;
    while (Date.now() < deadline) {
      if (await value(control, 'select $2::int=any(pg_blocking_pids($1::int)) value', [waiter.processID, blocker.processID])) return;
      await new Promise(resolve => setTimeout(resolve, 25));
    }
    assert.fail('Expected overlapping Meta consent/dedup lock was not observed');
  };
  const context = { advertising_id: randomUUID(), os_version: '17', app_version: '2.3.6', app_build: 439 };
  const send = (client, thread) => value(client, 'select public.dopmi_send_message_meta_v2($1,$2,$3,null,$4) value',
    [thread, randomUUID(), 'Mensaje sintético local', context]);
  try {
    await admin.connect(); adminConnected = true;
    await admin.query(`create database "${database}" template template0`); created = true;
    for (const client of [control, first, second]) { await client.connect(); clients.push(client); }
    await control.query(schema.replace('create role anon; create role authenticated; create role service_role;', ''));
    const directory = new URL('../../supabase/migrations/', import.meta.url);
    for (const file of (await readdir(directory)).filter(file => file.endsWith('.sql') && file <= migration).sort()) {
      await control.query(await readFile(new URL(file, directory), 'utf8'));
    }
    await integrateGrowth(sql => control.query(sql), []);
    for (const name of ['meta_scoped_test_events', 'meta_lifecycle_gate']) {
      const sql = await readFile(new URL('../../supabase/tests/' + name + '.test.sql', import.meta.url), 'utf8');
      const results = (await control.query(sql)).flatMap(item => item.rows).flatMap(Object.values)
        .filter(item => typeof item === 'string');
      assert.deepEqual(results.filter(item => item.startsWith('not ok')), []);
      assert.ok(results.some(item => /^1\.\.[1-9][0-9]+$/.test(item)));
      t.diagnostic(name + ': ' + results.filter(item => item.startsWith('ok ')).length + ' native assertions');
    }
    for (const file of iosMetaMigrations) {
      await control.query(await readFile(new URL(file, directory), 'utf8'));
    }
    const ios = await readFile(new URL('../../supabase/tests/meta_ios_value_events.test.sql', import.meta.url), 'utf8');
    const iosReports = (await control.query(ios)).flatMap(item => item.rows).flatMap(Object.values)
      .filter(item => typeof item === 'string');
    assert.deepEqual(iosReports.filter(item => item.startsWith('not ok')), []);
    assert.ok(iosReports.some(item => /^1\.\.[1-9][0-9]+$/.test(item)));
    t.diagnostic(iosReports.filter(item => item.startsWith('ok ')).length + ' native iOS assertions');
    const sql = await readFile(new URL('../../supabase/tests/meta_production_app_events.test.sql', import.meta.url), 'utf8');
    const result = await control.query(sql);
    const reports = result.flatMap(item => item.rows).flatMap(Object.values).filter(item => typeof item === 'string');
    assert.deepEqual(reports.filter(item => item.startsWith('not ok')), []);
    assert.ok(reports.some(item => /^1\.\.[1-9][0-9]+$/.test(item)));
    t.diagnostic(`${reports.filter(item => item.startsWith('ok ')).length} native pgTAP assertions passed`);

    const adopter = randomUUID(), owner = randomUUID();
    for (const id of [adopter, owner]) await control.query(`insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data)
      values($1,$2,now(),'{"display_name":"Prueba local","terms_version":"terms-2026-10-17","privacy_version":"privacy-2026-10-17","adult_confirmed":true}')`,
      [id, `${id}@example.test`]);
    await control.query('insert into auth.sessions(id,user_id) values($1,$2)', [session, adopter]);
    await control.query('select public.dopmi_set_meta_ads_gate(true)');
    await actor(first, adopter);
    const choice = await value(first, 'select public.dopmi_adoption_measurement_state() value');
    await first.query("select public.dopmi_choose_usage_analytics(true,$1,'usage-analytics-2026-11-21')", [choice.revision]);
    await first.query('commit');
    const threads = [];
    for (let i = 0; i < 2; i++) {
      const listing = randomUUID();
      await control.query("insert into public.dopmi_adoptions(id,owner_id,pet_name,status) values($1,$2,'Luna sintética','published')", [listing, owner]);
      await actor(first, adopter);
      threads.push(await value(first, 'select public.dopmi_start_adoption_contact($1) value', [listing]));
      await first.query('select public.dopmi_set_meta_ads_preference(true)');
      await first.query('commit');
    }
    await actor(first, adopter); const initial = await send(first, threads[0]);
    await actor(second, adopter); pending = send(second, threads[1]); pending.catch(() => {});
    await blocked(second, first); await first.query('commit');
    const concurrent = await pending; pending = undefined; await second.query('commit');
    assert.deepEqual(initial.signals, ['adopter_first_manual_message']);
    assert.deepEqual(concurrent.signals, []);
    assert.equal(await value(control, 'select count(*)::int value from private.dopmi_meta_ads_outbox where actor_id=$1', [adopter]), 1);
    assert.equal(await value(control, "select count(*)::int value from public.dopmi_messages where sender_id=$1 and origin='user'", [adopter]), 2);

    // Remove only synthetic dedup evidence so this independent race can prove
    // the actual consent-row lock. This is never a production operation.
    await control.query('delete from private.dopmi_meta_ads_outbox where actor_id=$1', [adopter]);
    await actor(first, adopter); await first.query('select public.dopmi_set_meta_ads_preference(false)');
    await actor(second, adopter); pending = send(second, threads[0]); pending.catch(() => {});
    await blocked(second, first); await first.query('commit');
    const afterRevocation = await pending; pending = undefined; await second.query('commit');
    assert.equal(afterRevocation.message.body, 'Mensaje sintético local');
    assert.equal(await value(control, 'select count(*)::int value from private.dopmi_meta_ads_outbox where actor_id=$1', [adopter]), 0);
  } finally {
    for (const client of clients) await client.query('rollback').catch(() => {});
    if (pending) await pending.catch(() => {});
    for (const client of clients) await client.end();
    if (created) await admin.query(`drop database "${database}"`);
    if (adminConnected) await admin.end();
  }
});
