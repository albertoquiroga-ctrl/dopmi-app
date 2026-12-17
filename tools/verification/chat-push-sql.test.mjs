import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { before, after, beforeEach, afterEach, test } from 'node:test';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';

const db = new PGlite();
const adopter = randomUUID(), rescuer = randomUUID(), other = randomUUID();
const thread = randomUUID(), adopterDevice = randomUUID(), rescuerDevice = randomUUID();
const sessions = Object.fromEntries([adopter, rescuer, other].map(id => [id, randomUUID()]));
const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
const query = (sql, args = []) => db.query(sql, args);
const useRole = async (role, actor) => {
  await db.exec('reset role');
  await query("select set_config('request.jwt.claims', $1, true)", [
    JSON.stringify(actor ? { sub: actor, session_id: sessions[actor] } : {}),
  ]);
  await db.exec('set local role ' + role);
};
const register = (device, token) => value(
  'select public.dopmi_set_chat_push_installation($1,$2,$3) value', [device, token, 'ios'],
);
async function message(sender, recipient, kind = 'message') {
  const id = randomUUID();
  await query('insert into public.dopmi_messages values ($1,$2,$3)', [id, thread, sender]);
  return value('insert into public.dopmi_notifications(user_id, kind, thread_id, source_id) values ($1,$2,$3,$4) returning id value',
    [recipient, kind, thread, id]);
}
const claims = async () => (await query('select * from public.dopmi_claim_chat_push()')).rows;
const resolve = c => value('select public.dopmi_resolve_chat_push($1,$2,$3) value',
  [c.notification_id, c.installation_id, c.lease]);

before(async () => {
  await db.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema private; create schema auth;
    create table auth.sessions(id uuid primary key, user_id uuid, not_after timestamptz);
    create function auth.jwt() returns jsonb language sql stable as
      $$select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb$$;
    create function auth.uid() returns uuid language sql stable as $$select (auth.jwt()->>'sub')::uuid$$;
    create table public.profiles(id uuid primary key, account_status text default 'active');
    create function public.dopmi_actor_active() returns boolean language sql stable as
      $$select exists(select 1 from public.profiles where id=auth.uid() and account_status='active')$$;
    create table public.dopmi_threads(id uuid primary key, owner_id uuid, adopter_id uuid);
    create table public.dopmi_messages(id uuid primary key, thread_id uuid, sender_id uuid);
    create table public.dopmi_notifications(id uuid primary key default gen_random_uuid(),
      user_id uuid, kind text, thread_id uuid, source_id uuid, read_at timestamptz,
      unique(user_id,kind,source_id));
  `);
  await db.exec(await readFile(new URL('../../supabase/migrations/20261213220000_chat_push.sql', import.meta.url), 'utf8'));
  await db.exec(await readFile(new URL('../../supabase/migrations/20261213221500_chat_push_serialize_installations.sql', import.meta.url), 'utf8'));
  await db.exec(await readFile(new URL('../../supabase/migrations/20261213223000_chat_push_worker_revocation_order.sql', import.meta.url), 'utf8'));
  for (const actor of [adopter, rescuer, other]) {
    await query('insert into public.profiles(id) values ($1)', [actor]);
    await query('insert into auth.sessions(id, user_id) values ($1,$2)', [sessions[actor], actor]);
  }
  await query('insert into public.dopmi_threads values ($1,$2,$3)', [thread, rescuer, adopter]);
});
after(async () => db.close());
beforeEach(async () => db.exec('begin'));
afterEach(async () => db.exec('rollback'));

test('ships off and keeps registration data and delivery RPCs away from mobile roles', async () => {
  await useRole('authenticated', adopter);
  assert.equal(await register(adopterDevice, 'adopter-token'), false);
  assert.equal(await value("select has_function_privilege('public.dopmi_claim_chat_push(integer)','execute') value"), false);
  assert.equal(await value("select has_function_privilege('public.dopmi_resolve_chat_push(uuid,uuid,uuid)','execute') value"), false);
  assert.equal(await value("select has_table_privilege(c.oid,'select') value from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='private' and c.relname='dopmi_chat_push_installations'"), false);
  await useRole('anon');
  assert.equal(await value("select has_function_privilege('public.dopmi_set_chat_push_installation(uuid,text,text)','execute') value"), false);
});

async function enroll() {
  await db.exec("update private.dopmi_chat_push_config set mode = 'all'");
  await useRole('authenticated', adopter);
  assert.equal(await register(adopterDevice, 'adopter-token'), true);
  await useRole('authenticated', rescuer);
  assert.equal(await register(rescuerDevice, 'rescuer-token'), true);
  await db.exec('reset role');
}

test('queues one notice per recipient installation in both directions, with no concurrent re-claim or review push', async () => {
  await enroll();
  const toRescuer = await message(adopter, rescuer);
  const toAdopter = await message(rescuer, adopter);
  await message(adopter, rescuer, 'review');
  await useRole('service_role');
  const jobs = await claims();
  assert.equal(jobs.length, 2);
  assert.equal(await resolve(jobs.find(job => job.notification_id === toRescuer)), 'rescuer-token');
  assert.equal(await resolve(jobs.find(job => job.notification_id === toAdopter)), 'adopter-token');
  assert.deepEqual(await claims(), []);
});

test('suppresses read notices and retires old delivery on account change or session deletion', async () => {
  await enroll();
  const read = await message(adopter, rescuer);
  const old = await message(rescuer, adopter);
  const revoked = await message(adopter, rescuer);
  await useRole('service_role');
  const jobs = await claims();
  await db.exec('reset role');
  await query('update public.dopmi_notifications set read_at=now() where id=$1', [read]);
  await useRole('service_role');
  assert.equal(await resolve(jobs.find(job => job.notification_id === read)), null);
  await useRole('authenticated', other);
  assert.equal(await register(adopterDevice, 'adopter-token'), true);
  await useRole('service_role');
  assert.equal(await resolve(jobs.find(job => job.notification_id === old)), null);
  await db.exec('reset role');
  await query('delete from auth.sessions where id=$1', [sessions[rescuer]]);
  await useRole('service_role');
  assert.equal(await resolve(jobs.find(job => job.notification_id === revoked)), null);
});

test('admits only designated QA participants in QA mode', async () => {
  await query("update private.dopmi_chat_push_config set mode = 'qa', qa_users = array[$1]::uuid[]", [adopter]);
  await useRole('authenticated', rescuer);
  assert.equal(await register(rescuerDevice, 'rescuer-token'), false);
  await useRole('authenticated', adopter);
  assert.equal(await register(adopterDevice, 'adopter-token'), true);
  await db.exec('reset role');
  const toAdopter = await message(rescuer, adopter);
  await message(adopter, rescuer);
  await useRole('service_role');
  assert.deepEqual((await claims()).map(job => job.notification_id), [toAdopter]);
});

test('a renewed installation in the same Auth session replaces the previous token and queued notices', async () => {
  await enroll();
  await message(rescuer, adopter);
  await useRole('authenticated', adopter);
  const renewed = randomUUID();
  assert.equal(await register(renewed, 'renewed-token'), true);
  await db.exec('reset role');
  const newNotice = await message(rescuer, adopter);
  await useRole('service_role');
  const jobs = await claims();
  assert.deepEqual(jobs.map(job => job.notification_id), [newNotice]);
  assert.equal(await resolve(jobs[0]), 'renewed-token');
});

test('an unrelated account cannot transfer an installation with only its ID or only its token', async () => {
  await enroll();
  await useRole('authenticated', other);
  assert.equal(await register(adopterDevice, 'other-token'), false);
  assert.equal(await register(randomUUID(), 'adopter-token'), false);
  await db.exec('reset role');
  await message(rescuer, adopter);
  await useRole('service_role');
  const jobs = await claims();
  assert.equal(jobs.length, 1);
  assert.equal(await resolve(jobs[0]), 'adopter-token');
});

test('an invalid response for a previous token retries the delivery without revoking the new token', async () => {
  await enroll();
  const notice = await message(rescuer, adopter);
  await useRole('service_role');
  const [first] = await claims();
  assert.equal(await resolve(first), 'adopter-token');
  await useRole('authenticated', adopter);
  assert.equal(await register(adopterDevice, 'new-adopter-token'), true);
  await useRole('service_role');
  await query("select public.dopmi_finish_chat_push($1,$2,$3,'unregistered','adopter-token')",
    [first.notification_id, first.installation_id, first.lease]);
  await db.exec('reset role');
  await query("update private.dopmi_chat_push_deliveries set next_attempt=now() where notification_id=$1", [notice]);
  await useRole('service_role');
  const [second] = await claims();
  assert.notEqual(second.lease, first.lease);
  assert.equal(await resolve(second), 'new-adopter-token');
});
