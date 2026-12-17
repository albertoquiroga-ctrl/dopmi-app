import assert from 'node:assert/strict';
import test from 'node:test';
import { createMetaAdsWorkerHandler } from '../../supabase/functions/meta-ads-worker/handler.mjs';

const eventId = '9bf74037-a756-44f7-88b1-bdec26137a17';
const leaseToken = '9d26fac2-27e5-45fd-8f85-5e6ce3dfe009';
const advertisingId = '99516daa-b64d-44e1-a8d5-04a907a36425';
const workerSecret = 'synthetic-worker-secret-at-least-32-characters';
const metaAccessToken = 'synthetic-meta-access-token';
const datasetId = '123456789012345';
const event = {
  event_id: eventId,
  lease_token: leaseToken,
  event_name: 'Contact',
  event_time: 1794848400,
  advertising_id: advertisingId,
  os_version: '16',
  app_version: '2.3.5',
  app_build: 401,
};

function fixture({ settings = {}, rows = [event], allow = true, fetchImpl, rpcError, complete = true } = {}) {
  const effects = [], diagnostics = [];
  const meta = [];
  const env = {
    DOPMI_META_ADS_ENABLED: 'true',
    DOPMI_META_ADS_WORKER_SECRET: workerSecret,
    DOPMI_META_ADS_DATASET_ID: datasetId,
    DOPMI_META_ADS_ACCESS_TOKEN: metaAccessToken,
    ...settings,
  };
  const handler = createMetaAdsWorkerHandler({
    diagnose: category => diagnostics.push(category),
    env: (name) => env[name],
    createDb: () => ({
      async rpc(name, input) {
        effects.push([name, input]);
        if (name === rpcError) return { error: { message: 'private backend failure' } };
        if (name === 'dopmi_claim_meta_ads_events_v2' || name === 'dopmi_claim_meta_ads_events' || name === 'dopmi_claim_meta_ads_test_events') return { data: rows };
        if (name === 'dopmi_meta_ads_event_allowed') return { data: allow };
        return { data: complete };
      },
    }),
    now: () => Date.parse('2026-11-16T17:05:00Z'),
    fetchImpl: async (url, init) => {
      effects.push(['fetch']);
      meta.push({ url, init });
      return fetchImpl ? fetchImpl() : Response.json({ events_received: 1, fbtrace_id: 'private-trace' });
    },
  });
  const invoke = ({ method = 'POST', authorization = 'Bearer ' + workerSecret, body } = {}) =>
    handler(new Request('https://dopmi.example/functions/v1/meta-ads-worker', {
      method,
      headers: { authorization },
      body,
    }));
  return { invoke, effects, meta, diagnostics };
}

test('private worker requires POST and its independent scheduler secret before claiming', async () => {
  const { invoke, effects } = fixture();
  assert.equal((await invoke({ method: 'GET' })).status, 405);
  assert.equal((await invoke({ authorization: 'Bearer signed-user-token' })).status, 401);
  assert.equal((await invoke({ authorization: '' })).status, 401);
  assert.deepEqual(effects, []);
});

test('disabled or unconfigured dispatch leaves the outbox untouched', async () => {
  for (const settings of [
    { DOPMI_META_ADS_ENABLED: undefined },
    { DOPMI_META_ADS_DATASET_ID: 'not-a-dataset-id' },
    { DOPMI_META_ADS_ACCESS_TOKEN: undefined },
  ]) {
    const { invoke, effects } = fixture({ settings });
    assert.equal((await invoke()).status, 503);
    assert.deepEqual(effects, []);
  }
});

test('worker rechecks the active lease then sends the exact Android app event and settles it', async () => {
  const { invoke, effects, meta } = fixture();
  const response = await invoke();
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { delivered: 1, skipped: 0, failed: 0 });
  assert.deepEqual(effects, [
    ['dopmi_claim_meta_ads_events', { batch_size: 10 }],
    ['dopmi_meta_ads_event_allowed', { event_id: eventId, lease_token: leaseToken }],
    ['fetch'],
    ['dopmi_complete_meta_ads_event', { event_id: eventId, lease_token: leaseToken, delivered: true }],
  ]);
  assert.equal(String(meta[0].url), 'https://graph.facebook.com/v27.0/' + datasetId + '/events');
  assert.equal(meta[0].init.body.get('access_token'), metaAccessToken);
  assert.equal(meta[0].init.body.has('test_event_code'), false);
  assert.equal(meta[0].init.method, 'POST');
  assert.equal(meta[0].init.redirect, 'error');
  assert.deepEqual(JSON.parse(meta[0].init.body.get('data')), [
    {
      event_id: eventId,
      event_name: 'Contact',
      event_time: 1794848400,
      action_source: 'app',
      user_data: { madid: advertisingId },
      app_data: {
        advertiser_tracking_enabled: true,
        application_tracking_enabled: true,
        extinfo: ['a2', 'com.mycompany.dopmi', '401', '2.3.5', '16', '', '', '', '', '', '', '', '', '', '', ''],
      },
    },
  ]);
});

test('iOS claim opt-in, lease, ATT and platform control the CAPI envelope', async () => {
  const settings = { DOPMI_META_IOS_ENABLED: 'true' };
  const ios = { ...event, platform: 'ios', att_authorized: true };
  const { invoke, meta, effects } = fixture({ settings, rows: [ios, { ...event, platform: 'android' }] });
  assert.deepEqual(await (await invoke()).json(), { delivered: 2, skipped: 0, failed: 0 });
  assert.equal(effects[0][0], 'dopmi_claim_meta_ads_events_v2');
  const sent = meta.map(r => JSON.parse(r.init.body.get('data'))[0]);
  assert.equal(sent[0].app_data.extinfo[0], 'i2');
  assert.equal(sent[1].app_data.extinfo[0], 'a2');
  assert.deepEqual(sent[0].user_data, { madid: advertisingId });
  assert.equal(sent[0].app_data.advertiser_tracking_enabled, true);
  assert.equal(sent[0].att_authorized, undefined);
  for (const input of [
    { rows: [ios] }, { settings, rows: [ios], allow: false },
    ...[false, null, 'true', undefined].map(att_authorized => ({ settings, rows: [{ ...ios, att_authorized }] })),
    { settings, rows: [{ ...ios, platform: 'other' }] },
    { settings, rows: [{ ...ios, platform: undefined }] },
  ]) {
    const denied = fixture(input);
    await denied.invoke();
    assert.equal(denied.meta.length, 0);
  }
});

test('test dispatch names a matching dataset and exact event IDs and uses the same CAPI envelope', async () => {
  const id2 = '4f01a7c8-360e-453a-ace3-f55660e55e01';
  const rows = [event, { ...event, event_id: id2, event_name: 'SubmitApplication' }];
  const { invoke, effects, meta } = fixture({ rows });
  const options = { dataset_id: datasetId, event_ids: [eventId, id2], test_event_code: 'TEST99122' };
  const response = await invoke({ body: JSON.stringify(options) });
  assert.deepEqual(await response.json(), { delivered: 2, skipped: 0, failed: 0 });
  assert.deepEqual(effects[0], ['dopmi_claim_meta_ads_test_events', { event_ids: [eventId, id2] }]);
  assert.deepEqual(meta.map(request => request.init.body.get('test_event_code')), ['TEST99122', 'TEST99122']);
  const events = meta.map(request => JSON.parse(request.init.body.get('data'))[0]);
  assert.deepEqual(events.map(item => [item.event_name, item.event_id, item.action_source]), [
    ['Contact', eventId, 'app'], ['SubmitApplication', id2, 'app'],
  ]);
  assert.ok(events.every(item => !('test_event_code' in item)));
});

test('malformed or nonmatching test dispatches cannot fall back to the regular worker', async () => {
  const options = { dataset_id: datasetId, event_ids: [eventId], test_event_code: 'TEST99122' };
  const { invoke, effects } = fixture();
  for (const body of ['{', 'null', '[]', ...[
    { ...options, dataset_id: '123' }, { ...options, test_event_code: '' }, { ...options, event_ids: [] },
    { ...options, event_ids: [eventId, eventId] }, { ...options, event_ids: ['bad'] }, { ...options, extra: true },
  ].map(item => JSON.stringify(item))]) {
    assert.equal((await invoke({ body })).status, 400);
  }
  assert.deepEqual(effects, []);
  const wrong = fixture({ rows: [event, { ...event, event_id: leaseToken }] });
  assert.equal((await wrong.invoke({ body: JSON.stringify(options) })).status, 503);
  assert.deepEqual(wrong.meta, []);
  const revoked = fixture({ allow: false });
  assert.deepEqual(await (await revoked.invoke({ body: JSON.stringify(options) })).json(), { delivered: 0, skipped: 1, failed: 0 });
  assert.deepEqual(revoked.meta, []);
});

test('withdrawal or obsolete lease skips vendor dispatch', async () => {
  const { invoke, effects, meta } = fixture({ allow: false });
  const response = await invoke();
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { delivered: 0, skipped: 1, failed: 0 });
  assert.deepEqual(meta, []);
  assert.deepEqual(effects.at(-1), [
    'dopmi_complete_meta_ads_event', { event_id: eventId, lease_token: leaseToken, delivered: false },
  ]);
});

test('unknown event, zeroed ad ID and expired timestamp never reach Meta', async () => {
  const { invoke, meta } = fixture({
    rows: [
      { ...event, event_name: 'UnapprovedEvent' },
      { ...event, advertising_id: '00000000-0000-0000-0000-000000000000' },
      { ...event, event_time: 1793552400 },
    ],
  });
  const response = await invoke();
  assert.deepEqual(await response.json(), { delivered: 0, skipped: 3, failed: 0 });
  assert.deepEqual(meta, []);
});

test('unconfirmed Meta responses are retried with the same event identity and time', async () => {
  const { invoke, effects, meta } = fixture({
    rows: [{ ...event, event_name: 'SubmitApplication' }],
    fetchImpl: () => Response.json({ events_received: 0, messages: [advertisingId] }),
  });
  for (let attempt = 0; attempt < 2; attempt++) {
    const response = await invoke();
    assert.equal(response.status, 503);
    assert.deepEqual(await response.json(), { delivered: 0, skipped: 0, failed: 1 });
    assert.deepEqual(effects.at(-1), [
      'dopmi_complete_meta_ads_event', { event_id: eventId, lease_token: leaseToken, delivered: false },
    ]);
  }
  assert.equal(meta[0].init.body.get('data'), meta[1].init.body.get('data'));
  assert.equal(JSON.parse(meta[0].init.body.get('data'))[0].event_name, 'SubmitApplication');
});

test('a failed consent recheck cannot dispatch or leak internal errors', async () => {
  const { invoke, effects, meta } = fixture({ rpcError: 'dopmi_meta_ads_event_allowed' });
  const response = await invoke();
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { delivered: 0, skipped: 0, failed: 1 });
  assert.deepEqual(effects.at(-1), [
    'dopmi_complete_meta_ads_event', { event_id: eventId, lease_token: leaseToken, delivered: false },
  ]);
  assert.deepEqual(meta, []);
});

test('Meta ingestion without a current lease acknowledgment reports an unsettled delivery', async () => {
  const { invoke, meta } = fixture({ complete: false });
  const response = await invoke();
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { delivered: 0, skipped: 0, failed: 1 });
  assert.equal(meta.length, 1);
});

test('an HTTP rejection does not return provider response details', async () => {
  const { invoke, effects } = fixture({
    fetchImpl: () => Response.json({
      error: { message: 'private details ' + advertisingId },
    }, { status: 429 }),
  });
  const response = await invoke();
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { delivered: 0, skipped: 0, failed: 1 });
  assert.deepEqual(effects.at(-1), [
    'dopmi_complete_meta_ads_event', { event_id: eventId, lease_token: leaseToken, delivered: false },
  ]);
});

test('diagnostics expose only bounded categories and never change settlement', async () => {
  for (const [kind, fetchImpl] of [
    ['authorization', () => Response.json({error:{code:190,message:advertisingId}}, {status:400})],
    ['authorization', () => new Response('private', {status:403})],
    ['schema', () => Response.json({error:{code:100}}, {status:400})],
    ['rate_limit', () => new Response(null, {status:429})],
    ['rejected', () => Response.json({error:{code:99}})],
    ['ambiguous', () => Response.json({events_received:0})],
    ['ambiguous', () => new Response('not-json')],
    ['timeout', () => { throw new DOMException(advertisingId, 'TimeoutError'); }],
    ['network', () => { throw new TypeError(advertisingId); }],
  ]) {
    const {invoke, diagnostics} = fixture({fetchImpl});
    assert.deepEqual(await (await invoke()).json(), {delivered:0,skipped:0,failed:1});
    assert.deepEqual(diagnostics, [kind]);
  }
});
