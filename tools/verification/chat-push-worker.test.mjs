import assert from 'node:assert/strict';
import { test } from 'node:test';
import { chatPushMessage, createChatPushWorker } from '../../supabase/functions/chat-push-worker/handler.mjs';

const now = 1780000000000;
const key = 'test-worker-secret';
const lease = { notification_id: 'notice', installation_id: 'install', lease: 'lease' };

function harness({ outcome = Response.json({ name: 'accepted' }), enabled = 'true', token = 'test-fcm-token' } = {}) {
  const calls = [], sent = [];
  const env = {
    DOPMI_CHAT_PUSH_WORKER_SECRET: key, DOPMI_CHAT_PUSH_WORKER_ENABLED: enabled,
    DOPMI_CHAT_PUSH_FCM_CREDENTIALS: JSON.stringify({
      project_id: 'fixture', client_email: 'fixture@fixture.iam.gserviceaccount.com', private_key: 'fixture',
    }),
  };
  const handle = createChatPushWorker({
    env: name => env[name], clock: () => now,
    getAccessToken: async () => ({ value: 'access', until: now + 3600000 }),
    createDb: () => ({
      rpc: async (name, args) => {
        calls.push([name, args]);
        return { data: name.includes('_claim_') ? [lease] : name.includes('_resolve_') ? token : null };
      },
    }),
    fetcher: async (url, options) => {
      sent.push([url, JSON.parse(options.body)]);
      if (outcome instanceof Error) throw outcome;
      return outcome;
    },
  });
  return { calls, sent, run: (secret = key) => handle(new Request('https://example.test', {
    method: 'POST', headers: { 'x-dopmi-push-secret': secret },
  })) };
}

test('serves only a configured, authenticated worker', async () => {
  const off = harness({ enabled: 'false' });
  assert.equal((await off.run('wrong')).status, 401);
  assert.deepEqual(await (await off.run()).json(), { status: 'disabled' });
  assert.deepEqual(off.calls, []);
});

test('sends only a generic notification and one opaque notification ID', async () => {
  const worker = harness();
  assert.equal((await (await worker.run()).json()).accepted, 1);
  assert.deepEqual(worker.sent, [[
    'https://fcm.googleapis.com/v1/projects/fixture/messages:send',
    chatPushMessage('notice', 'test-fcm-token', now),
  ]]);
  const { message } = worker.sent[0][1];
  assert.deepEqual(message.data, { kind: 'chat', notification_id: 'notice' });
  assert.deepEqual(message.notification, { title: 'Dopmi', body: 'Tienes un nuevo mensaje.' });
  assert.equal(message.apns.headers['apns-collapse-id'], 'notice');
  assert.equal(message.android.notification.tag, 'notice');
  assert.equal(message.android.notification.channel_id, 'dopmi_chat');
  assert.equal(worker.calls.at(-1)[1].p_token, null);
});

test('skips revoked, read or otherwise ineligible delivery after claiming', async () => {
  const worker = harness({ token: null });
  assert.equal((await (await worker.run()).json()).skipped, 1);
  assert.deepEqual(worker.sent, []);
  assert.equal(worker.calls.at(-1)[1].p_result, 'skipped');
});

test('invalidates only the token explicitly rejected as unregistered', async () => {
  const worker = harness({ outcome: Response.json({ error: { details: [
    { '@type': 'type.googleapis.com/google.firebase.fcm.v1.FcmError', errorCode: 'UNREGISTERED' },
  ] } }, { status: 404 }) });
  assert.equal((await (await worker.run()).json()).unregistered, 1);
  assert.equal(worker.calls.at(-1)[1].p_token, 'test-fcm-token');
});

test('uses bounded retries and preserves the token after transport or credential errors', async () => {
  for (const outcome of [new Error('offline'), new Response(null, { status: 403 }),
    new Response(null, { status: 429, headers: { 'retry-after': '120' } })]) {
    const worker = harness({ outcome });
    assert.equal((await (await worker.run()).json()).retry, 1);
    assert.equal(worker.calls.at(-1)[1].p_token, null);
    if (outcome.status === 429) assert.equal(worker.calls.at(-1)[1].p_retry_seconds, 120);
  }
});
