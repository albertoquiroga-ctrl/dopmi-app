import { after, afterEach, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readdir, readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import pg from 'pg';
import { bootstrapSql } from './rescuer-seal-profile-concurrency.mjs';

const directory = new URL('../../supabase/migrations/', import.meta.url);
const owner = randomUUID(), first = randomUUID(), second = randomUUID(), viewer = randomUUID();
let db;
const value = async (sql, params = []) => (await db.query(sql, params)).rows[0]?.value;
const detail = pet => value('select public.dopmi_adoption_detail($1) value', [pet.id]);
const visiblePhoto = pet => value("select exists(select 1 from storage.objects where bucket_id='dopmi-adoption-photos' and name=$1) value", [pet.photo]);

async function actor(id) {
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claim.sub',$1,true)", [id ?? '']);
  await db.exec(id ? 'set local role authenticated' : 'set local role anon');
}

async function listing(name) {
  await db.exec('reset role');
  const id = randomUUID(), photo = `${owner}/${id}/${randomUUID()}.jpg`;
  await db.query(`insert into public.dopmi_adoptions(id,owner_id,pet_name,status,published_at,photos)
    values($1,$2,$3,'published',now()-interval '30 days',$4)`, [id, owner, name, [photo]]);
  await db.query("insert into storage.objects(bucket_id,name) values('dopmi-adoption-photos',$1)", [photo]);
  return { id, photo };
}

async function contact(id, pet) {
  await actor(id);
  return (await value('select public.dopmi_start_adoption_contact_v2($1) value', [pet.id])).thread_id;
}

async function emptyThread(id, pet) {
  await actor(id);
  return value('select public.dopmi_start_thread($1) value', [pet.id]);
}

async function closeThread(id, thread) {
  await actor(id);
  await db.query('select public.dopmi_close_thread($1)', [thread]);
}

async function message(id, thread, body) {
  await actor(id);
  const messageId = randomUUID();
  await db.query('select public.dopmi_send_message_v3($1,$2,$3,null)', [thread, messageId, body]);
  return messageId;
}

// Only move the disposable fixture clock. Public reads and writes use the real RPCs.
async function ageMessage(messageId, age) {
  await db.exec('reset role');
  await db.query('update public.dopmi_messages set created_at=now()-$2::interval where id=$1', [messageId, age]);
}

async function isPublic(pet) {
  await actor(null);
  return (await detail(pet))?.id === pet.id;
}

before(async () => {
  if (process.env.DOPMI_RESPONSE_VISIBILITY_POSTGRES_TEST === 'true') {
    assert.equal(process.env.PGPASSWORD, 'postgres');
    const client = new pg.Client({ host: '127.0.0.1', port: 54322, user: 'postgres',
      database: 'postgres', password: 'postgres', ssl: false, connectionTimeoutMillis: 5000 });
    await client.connect();
    db = { query: (sql, params) => client.query(sql, params), exec: sql => client.query(sql), close: () => client.end() };
    return;
  }
  db = new PGlite();
  await db.exec('create role anon; create role authenticated; create role service_role');
  await db.exec(bootstrapSql);
  for (const file of (await readdir(directory)).filter(f => f.endsWith('.sql')).sort()) {
    await db.exec(await readFile(new URL(file, directory), 'utf8'));
  }
}, { timeout: 120000 });
after(async () => db?.close());
beforeEach(async () => {
  await db.exec('begin');
  for (const id of [owner, first, second, viewer]) {
    await db.query('insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values($1,$2,now(),$3)',
      [id, id + '@example.test', { display_name: 'Persona sintética', terms_version: 'terms-2026-10-17',
        privacy_version: 'privacy-2026-10-17', adult_confirmed: true }]);
  }
});
afterEach(async () => db.exec('rollback'));

test('only an inquiry starts the clock, including confirmed contact; more questions do not extend it', async () => {
  const pet = await listing('Luna');
  const empty = await emptyThread(viewer, pet);
  await db.exec('reset role');
  await db.query("update public.dopmi_threads set created_at=now()-interval '15 days' where id=$1", [empty]);
  assert.equal(await isPublic(pet), true);
  const thread = await contact(first, pet);
  const nextThread = await contact(second, pet);
  await db.exec('reset role');
  const inquiry = await value("select id value from public.dopmi_messages where thread_id=$1 and origin='automatic_greeting'", [thread]);
  await ageMessage(inquiry, '119 hours 59 minutes');
  await message(first, thread, '¿Luna convive con gatos?');
  await message(second, nextThread, '¿Sigue disponible Luna?');
  assert.equal(await isPublic(pet), true);
  await ageMessage(inquiry, '120 hours');
  assert.equal(await isPublic(pet), false);
  await actor(owner);
  await db.query('select public.dopmi_read_thread($1)', [thread]);
  assert.equal(await isPublic(pet), false);
});

test('an answer restores only that pet; only a first inquiry from a new person starts the next cycle', async () => {
  const luna = await listing('Luna'), sol = await listing('Sol');
  const lunaFirst = await emptyThread(first, luna), lunaSecond = await emptyThread(second, luna);
  const lunaNew = await emptyThread(viewer, luna), solFirst = await emptyThread(first, sol);
  const old = await message(first, lunaFirst, '¿Cómo adopto a Luna?');
  await ageMessage(old, '20 days');
  const recent = await message(second, lunaSecond, '¿Qué edad tiene Luna?');
  await ageMessage(recent, '18 days');
  const other = await message(first, solFirst, '¿Cómo adopto a Sol?');
  await ageMessage(other, '17 days');
  await ageMessage(await message(owner, lunaNew, 'Hola, ¿hay alguna pregunta?'), '12 days');
  assert.equal(await isPublic(luna), false, 'the recipient never asked a question');
  assert.equal(await isPublic(sol), false);
  const reply = await message(owner, lunaSecond, 'Luna tiene dos años.');
  await ageMessage(reply, '10 days');
  assert.equal(await isPublic(luna), true);
  assert.equal(await isPublic(sol), false);
  await ageMessage(await message(second, lunaSecond, 'Gracias, ¿cuándo puedo conocerla?'), '7 days');
  await actor(owner);
  await db.query('select public.dopmi_read_thread($1)', [lunaSecond]);
  assert.equal(await isPublic(luna), true, 'leaving a follow-up on read does not hide Luna');
  assert.ok((await value('select public.dopmi_catalog() value')).items.some(row => row.id === luna.id));
  await ageMessage(await message(first, lunaFirst, '¿Todavía sigue en adopción?'), '6 days');
  assert.equal(await isPublic(luna), true, 'a person who already asked before the reply is not a new person');

  const inquiry = await message(viewer, lunaNew, '¿Cómo puedo conocer a Luna?');
  await ageMessage(inquiry, '10 days');
  assert.equal(await isPublic(luna), true, 'an inquiry at the reply timestamp does not start a new cycle');
  await ageMessage(inquiry, '119 hours 59 minutes');
  assert.equal(await isPublic(luna), true);
  await message(viewer, lunaNew, '¿Me puedes compartir más detalles?');
  await ageMessage(inquiry, '120 hours');
  assert.equal(await isPublic(luna), false, 'a follow-up does not extend a new person’s original deadline');
  await message(owner, lunaNew, 'Puedes conocerla el sábado.');
  assert.equal(await isPublic(luna), true);
  assert.equal(await isPublic(sol), false);
});

test('existing conversations without origin labels participate; an attachment can answer the inquiry', async () => {
  const pet = await listing('Estrella');
  const thread = await emptyThread(first, pet);
  await db.exec('reset role');
  await db.query(`insert into public.dopmi_messages(id,thread_id,sender_id,body,created_at,origin)
    values($1,$2,$3,'Pregunta previa al etiquetado',now()-interval '8 days','unknown')`,
    [randomUUID(), thread, first]);
  assert.equal(await isPublic(pet), false);
  const id = randomUUID(), path = `${owner}/${thread}/${id}.jpg`;
  await db.exec('reset role');
  await db.query("insert into storage.objects(bucket_id,name) values('dopmi-chat-photos',$1)", [path]);
  await actor(owner);
  await db.query("select public.dopmi_send_message_v3($1,$2,'',$3)", [thread, id, path]);
  assert.equal(await isPublic(pet), true);
});

test('closing the sole overdue inquiry restores the listing and admits a new adopter', async () => {
  const pet = await listing('Nube');
  const thread = await emptyThread(first, pet);
  await emptyThread(second, pet);
  await ageMessage(await message(first, thread, '¿Dónde conozco a Nube?'), '7 days');
  assert.equal(await isPublic(pet), false);
  await closeThread(first, thread);
  assert.equal(await isPublic(pet), true);
  const catalog = await value('select public.dopmi_catalog() value');
  assert.ok(catalog.items.some(row => row.id === pet.id));
  await actor(viewer);
  const result = await value('select public.dopmi_start_adoption_contact_v2($1) value', [pet.id]);
  assert.equal(result.created_new, true);
  assert.notEqual(result.thread_id, thread);
  assert.equal(await isPublic(pet), true);
});

test('only closing the last of two overdue threads restores the pet to discovery', async () => {
  const pet = await listing('Miel');
  const older = await emptyThread(first, pet), later = await emptyThread(second, pet);
  await ageMessage(await message(first, older, '¿Cuántos años tiene Miel?'), '10 days');
  await ageMessage(await message(second, later, '¿Está vacunada?'), '6 days');
  assert.equal(await isPublic(pet), false);
  await closeThread(owner, older);
  assert.equal(await isPublic(pet), false);
  assert.ok(!(await value('select public.dopmi_discovery() value')).items.some(row => row.id === pet.id));
  await closeThread(second, later);
  assert.equal(await isPublic(pet), true);
  assert.ok((await value('select public.dopmi_discovery() value')).items.some(row => row.id === pet.id));
});

test('after an old thread closes, the remaining inquiry uses its own original five-day deadline', async () => {
  const pet = await listing('Pipa');
  const older = await emptyThread(first, pet), recent = await emptyThread(second, pet);
  await ageMessage(await message(first, older, '¿Qué tamaño tiene Pipa?'), '8 days');
  const remaining = await message(second, recent, '¿Convive con otros perros?');
  await ageMessage(remaining, '119 hours 59 minutes');
  assert.equal(await isPublic(pet), false);
  await closeThread(first, older);
  assert.equal(await isPublic(pet), true);
  await ageMessage(remaining, '120 hours');
  assert.equal(await isPublic(pet), false);
});

test('a valid answer still counts after its conversation closes', async () => {
  const pet = await listing('Mora');
  const answered = await emptyThread(first, pet), open = await emptyThread(second, pet);
  const newContact = await emptyThread(viewer, pet);
  await ageMessage(await message(first, answered, '¿Qué edad tiene Mora?'), '20 days');
  await ageMessage(await message(second, open, '¿Cómo es su carácter?'), '18 days');
  assert.equal(await isPublic(pet), false);
  await ageMessage(await message(owner, answered, 'Tiene un año.'), '10 days');
  await closeThread(owner, answered);
  assert.equal(await isPublic(pet), true);
  await ageMessage(await message(second, open, '¿Podría visitarla?'), '6 days');
  assert.equal(await isPublic(pet), true);
  await ageMessage(await message(viewer, newContact, '¿Cómo adopto a Mora?'), '6 days');
  assert.equal(await isPublic(pet), false);
});

test('an overdue question from a suspended adopter does not keep a published pet hidden', async () => {
  const pet = await listing('Milo');
  const thread = await emptyThread(first, pet);
  await ageMessage(await message(first, thread, '¿Sigue Milo en adopción?'), '6 days');
  assert.equal(await isPublic(pet), false);
  await db.exec('reset role');
  await db.query("update public.profiles set account_status='suspended' where id=$1", [first]);
  assert.equal(await isPublic(pet), true);
});

test('a hidden pet is unavailable across public surfaces and new contacts; owner and participants retain access', async () => {
  const pet = await listing('Luna'), visible = await listing('Sol');
  await db.query('update public.dopmi_adoptions set published_at=now() where id=$1', [pet.id]);
  const thread = await contact(first, pet);
  await actor(viewer);
  await db.query('select public.dopmi_set_favorite($1,true)', [pet.id]);
  assert.equal((await value('select public.dopmi_match_favorites() value')).items[0].id, pet.id);
  assert.equal(await visiblePhoto(pet), true);
  await db.exec('reset role');
  const inquiry = await value("select id value from public.dopmi_messages where thread_id=$1 and origin='automatic_greeting'", [thread]);
  await ageMessage(inquiry, '7 days');
  await ageMessage(await message(first, thread, '¿Luna sigue en adopción?'), '6 days');
  for (const id of [null, viewer]) {
    await actor(id);
    assert.equal(await detail(pet), null);
    for (const name of ['dopmi_discovery', 'dopmi_catalog']) {
      const result = await value(`select public.${name}('{}',1,1) value`);
      assert.equal(result.total, 1, name);
      assert.deepEqual(result.items.map(row => row.id), [visible.id], name);
    }
    const profile = await value('select public.dopmi_public_profile($1) value', [owner]);
    assert.deepEqual(profile.adoptions.map(row => row.id), [visible.id]);
    const counts = await value('select public.dopmi_rescuer_public_metrics($1) value', [owner]);
    assert.equal(counts.active_adoptions, 1);
    assert.equal(counts.published_adoptions, 2);
    assert.equal(await visiblePhoto(pet), false);
    assert.equal(await visiblePhoto(visible), true);
  }
  const saved = await value('select public.dopmi_saved_adoptions() value');
  assert.deepEqual(saved.items, [{ id: pet.id, saved: true, available: false }]);
  assert.equal(saved.total, 1);
  assert.deepEqual((await value('select public.dopmi_match_favorites() value')).items, []);
  for (const rpc of ['dopmi_start_thread', 'dopmi_start_adoption_contact', 'dopmi_start_adoption_contact_v2']) {
    await db.exec('savepoint hidden');
    await assert.rejects(() => db.query(`select public.${rpc}($1)`, [pet.id]), { code: '22023' }, rpc);
    await db.exec('rollback to savepoint hidden; release savepoint hidden');
  }
  await actor(first);
  const retry = await value('select public.dopmi_start_adoption_contact_v2($1) value', [pet.id]);
  assert.equal(retry.thread_id, thread);
  assert.equal(retry.created_new, false);
  assert.deepEqual(retry.signals, []);
  const history = await value('select public.dopmi_thread_messages($1) value', [thread]);
  assert.equal(history.filter(m => m.origin === 'automatic_greeting').length, 1);
  await actor(owner);
  assert.equal((await value('select public.dopmi_adoption_own($1) value', [pet.id])).id, pet.id);
  assert.equal(await visiblePhoto(pet), true);
  for (const id of [owner, first]) {
    await actor(id);
    const info = await value('select public.dopmi_thread_detail($1) value', [thread]);
    assert.equal(info.photo, id === owner ? pet.photo : null);
    assert.ok((await value('select public.dopmi_thread_messages($1) value', [thread])).some(m => m.body === '¿Luna sigue en adopción?'));
  }
  await message(owner, thread, 'Sí, sigue en adopción.');
  await actor(viewer);
  assert.equal((await detail(pet)).id, pet.id);
  assert.equal((await value('select public.dopmi_rescuer_public_metrics($1) value', [owner])).active_adoptions, 2);
  assert.equal((await value('select public.dopmi_saved_adoptions() value')).items[0].id, pet.id);
  assert.equal((await value('select public.dopmi_match_favorites() value')).items[0].id, pet.id);
  assert.equal(await visiblePhoto(pet), true);
});
