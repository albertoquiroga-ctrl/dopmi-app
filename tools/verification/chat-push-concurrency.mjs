import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import pg from 'pg';

assert.equal(process.env.PGPASSWORD, 'postgres', 'A disposable local Supabase stack is required.');
const config = {
  host: '127.0.0.1', port: 54322, database: 'postgres', user: 'postgres',
  password: process.env.PGPASSWORD, ssl: false, connectionTimeoutMillis: 5000,
  options: '-c statement_timeout=20000 -c lock_timeout=15000',
};
const [control, sender, receiver] = ['control', 'sender', 'receiver'].map(name =>
  new pg.Client({ ...config, application_name: 'chat_push_' + name }));
const clients = [control, sender, receiver];
const connected = new Set();
const adopter = randomUUID(), rescuer = randomUUID(), rescuerSession = randomUUID();
const thread = randomUUID(), post = randomUUID(), installation = randomUUID();
const ids = [randomUUID(), randomUUID()];
const delivered = query => query.then(() => null, error => error);
let pending;

async function asActor(client, actor, session) {
  await client.query('begin');
  await client.query("select set_config('request.jwt.claim.sub',$1,true), set_config('request.jwt.claims',$2,true)",
    [actor, JSON.stringify({ sub: actor, session_id: session })]);
  await client.query('set local role authenticated');
}

async function blockedBy(waiter, blocker) {
  const waitPid = waiter.processID, blockPid = blocker.processID;
  const until = Date.now() + 8000;
  while (Date.now() < until) {
    const rows = (await control.query('select $2 = any(pg_blocking_pids($1)) as blocked', [waitPid, blockPid])).rows;
    if (rows[0].blocked) return;
    await new Promise(resolve => setTimeout(resolve, 50));
  }
  assert.fail('The database did not observe the installation lock across connections.');
}

const send = id => sender.query(
  "select public.dopmi_send_message_v3($1,$2,'Prueba concurrente de chat',null)", [thread, id],
);
const registration = token => receiver.query(
  "select public.dopmi_set_chat_push_installation($1,$2,'android') ok", [installation, token],
);

try {
  const connections = await Promise.allSettled(clients.map(async client => {
    await client.connect();
    connected.add(client);
  }));
  for (const result of connections) if (result.status === 'rejected') throw result.reason;

  await control.query('begin');
  await control.query(`insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data)
    select actor::uuid, actor||'@example.test', now(),
    '{"display_name":"Chat CI","terms_accepted":true,"terms_version":"development-2026-09-13"}'::jsonb
    from unnest($1::text[]) actor`, [[adopter, rescuer]]);
  await control.query('insert into auth.sessions(id, user_id) values ($1,$2)', [rescuerSession, rescuer]);
  await control.query("insert into public.dopmi_adoptions(id,owner_id,pet_name) values($1,$2,'Adopción CI')", [post, rescuer]);
  await control.query("insert into public.dopmi_threads(id,post_id,owner_id,adopter_id,pet_name) values($1,$2,$3,$4,'Adopción CI')",
    [thread, post, rescuer, adopter]);
  await control.query("update private.dopmi_chat_push_config set mode='qa', qa_users=array[$1]::uuid[]", [rescuer]);
  await control.query('commit');

  await asActor(receiver, rescuer, rescuerSession);
  assert.equal((await registration('synthetic-receiver-token')).rows[0].ok, true);
  await receiver.query('commit');

  // Logout gets the installation row first. The notice must survive that delete.
  await asActor(receiver, rescuer, rescuerSession);
  assert.equal((await registration(null)).rows[0].ok, true);
  await asActor(sender, adopter, null);
  pending = delivered(send(ids[0]));
  await blockedBy(sender, receiver);
  await receiver.query('commit');
  assert.ifError(await pending);
  await sender.query('commit');

  await asActor(receiver, rescuer, rescuerSession);
  assert.equal((await registration('synthetic-receiver-token')).rows[0].ok, true);
  await receiver.query('commit');

  // The send wins the row lock this time. Logout deletes the resulting delivery.
  await asActor(sender, adopter, null);
  await send(ids[1]);
  await asActor(receiver, rescuer, rescuerSession);
  pending = delivered(registration(null));
  await blockedBy(receiver, sender);
  await sender.query('commit');
  assert.ifError(await pending);
  await receiver.query('commit');
  const evidence = (await control.query(`select
    (select count(*)::integer from public.dopmi_messages where id = any($1)) messages,
    (select count(*)::integer from public.dopmi_notifications where source_id = any($1) and user_id=$2) notices,
    (select count(*)::integer from private.dopmi_chat_push_deliveries where installation_id=$3) queued`,
  [ids, rescuer, installation])).rows[0];
  assert.deepEqual(evidence, { messages: 2, notices: 2, queued: 0 });
  console.log('Chat push: both lock orders retain the message and internal notice and revoke the delivery.');
} finally {
  await Promise.allSettled([sender, receiver].filter(client => connected.has(client)).map(client => client.end()));
  if (pending) await pending;
  if (connected.has(control)) {
    try {
      await control.query('rollback');
      await control.query("update private.dopmi_chat_push_config set mode='off', qa_users='{}'");
      await control.query('delete from auth.users where id = any($1)', [[adopter, rescuer]]);
    } finally {
      await control.end();
    }
  }
}
