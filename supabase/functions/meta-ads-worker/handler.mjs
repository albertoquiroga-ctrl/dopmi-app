const graphVersion = 'v27.0';
const packageName = 'com.mycompany.dopmi';
const eventNames = new Set(['Contact', 'SubmitApplication']);
const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const zeroUuid = '00000000-0000-0000-0000-000000000000';
const sevenDaysInSeconds = 7 * 24 * 60 * 60;

function reply(value, status = 200) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
  });
}

async function authorized(request, secret) {
  const supplied = request.headers.get('authorization');
  if (!secret || secret.length < 32 || !supplied || supplied.length > 1024) return false;
  const encoder = new TextEncoder();
  const [expected, actual] = await Promise.all(
    ['Bearer ' + secret, supplied].map(async (value) =>
      new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(value)))),
  );
  let difference = 0;
  for (let i = 0; i < expected.length; i++) difference |= expected[i] ^ actual[i];
  return difference === 0;
}

function eventPayload(row, now, multiPlatform) {
  // Legacy and scoped QA claims are Android-only. A v2 claim must label every row.
  const ios = row.platform === 'ios';
  if (multiPlatform ? !['android', 'ios'].includes(row.platform) : row.platform !== undefined) return null;
  if (ios ? row.att_authorized !== true : row.att_authorized !== undefined) return null;
  const eventTime = row.event_time;
  const nowInSeconds = Math.floor(now / 1000);
  const appBuild = Number(row.app_build);
  const isVersion = (value) => typeof value === 'string' && /^[a-z0-9][a-z0-9.+_-]{0,23}$/i.test(value);
  if (!eventNames.has(row.event_name) ||
      !uuid.test(row.advertising_id) || row.advertising_id === zeroUuid ||
      !Number.isSafeInteger(eventTime) || eventTime > nowInSeconds ||
      nowInSeconds - eventTime >= sevenDaysInSeconds ||
      !isVersion(row.os_version) || !isVersion(row.app_version) ||
      !Number.isInteger(appBuild) || appBuild <= 0 || appBuild > 2_100_000_000) {
    return null;
  }

  return {
    event_id: row.event_id,
    event_name: row.event_name,
    event_time: eventTime,
    action_source: 'app',
    user_data: { madid: row.advertising_id },
    app_data: {
      advertiser_tracking_enabled: true,
      application_tracking_enabled: true,
      extinfo: [
        ios ? 'i2' : 'a2', packageName, String(appBuild), row.app_version, row.os_version,
        // Meta's remaining eleven device fields are positions, so keep placeholders.
        '', '', '', '', '', '', '', '', '', '', '',
      ],
    },
  };
}

async function rpc(db, name, params) {
  const { data, error } = await db.rpc(name, params);
  if (error) throw new Error('meta_ads_database_unavailable');
  return data;
}

async function deliver(fetchImpl, url, token, event, testCode) {
  // Meta accepts the token as a POST form field. Do not put the secret in a URL.
  const body = new FormData();
  body.set('access_token', token);
  body.set('data', JSON.stringify([event]));
  if (testCode) body.set('test_event_code', testCode);
  // Only these fixed categories may leave the transport. Never log a Graph
  // error, response body, request, event identifier or credential.
  try {
    const response = await fetchImpl(url, {
      method: 'POST', body, redirect: 'error', signal: AbortSignal.timeout(5_000),
    });
    if (response.status === 401 || response.status === 403 || response.status === 429) {
      await response.body?.cancel();
      return response.status === 429 ? 'rate_limit' : 'authorization';
    }
    let result;
    try {
      result = await response.json();
    } catch (error) {
      if (error?.name === 'TimeoutError') return 'timeout';
      return response.ok || response.status >= 500 ? 'ambiguous' : 'rejected';
    }
    const code = result?.error?.code;
    if ([10, 190, 200].includes(code)) return 'authorization';
    if (code === 100) return 'schema';
    if (response.status >= 500) return 'ambiguous';
    if (!response.ok || result?.error) return 'rejected';
    return result?.events_received === 1 ? 'accepted' : 'ambiguous';
  } catch (error) {
    return error?.name === 'TimeoutError' ? 'timeout' : 'network';
  }
}

// The existing scheduler POSTs {}. The test caller must name its dataset,
// an active Events Manager test code and individual pending event IDs.
async function dispatchOptions(request, datasetId) {
  const raw = await request.text();
  if (raw.length > 1024) throw new Error('invalid_dispatch_request');
  const options = raw.trim() ? JSON.parse(raw) : {};
  if (!options || typeof options !== 'object' || Array.isArray(options)) throw new Error('invalid_dispatch_request');
  if (!Object.keys(options).length) return null;
  if (Object.keys(options).sort().join(',') !== 'dataset_id,event_ids,test_event_code' ||
      options.dataset_id !== datasetId || typeof options.test_event_code !== 'string' ||
      !/^TEST[0-9]{4,12}$/.test(options.test_event_code) || !Array.isArray(options.event_ids) ||
      options.event_ids.length < 1 || options.event_ids.length > 2 ||
      options.event_ids.some(id => typeof id !== 'string' || !uuid.test(id) || id === zeroUuid) ||
      new Set(options.event_ids).size !== options.event_ids.length) throw new Error('invalid_dispatch_request');
  return options;
}

export function createMetaAdsWorkerHandler({ env, createDb, fetchImpl = fetch, now = Date.now, diagnose = () => {} }) {
  return async (request) => {
    if (request.method !== 'POST') return reply({ error: 'method_not_allowed' }, 405);
    if (!await authorized(request, env('DOPMI_META_ADS_WORKER_SECRET'))) {
      return reply({ error: 'access_denied' }, 401);
    }
    if (env('DOPMI_META_ADS_ENABLED') !== 'true') return reply({ error: 'meta_ads_disabled' }, 503);
    const datasetId = env('DOPMI_META_ADS_DATASET_ID');
    const token = env('DOPMI_META_ADS_ACCESS_TOKEN');
    if (!/^[1-9][0-9]{0,31}$/.test(datasetId ?? '') || !token?.trim()) {
      return reply({ error: 'meta_ads_unconfigured' }, 503);
    }
    const url = 'https://graph.facebook.com/' + graphVersion + '/' + datasetId + '/events';

    let options;
    try {
      options = await dispatchOptions(request, datasetId);
    } catch {
      return reply({ error: 'invalid_dispatch_request' }, 400);
    }
    try {
      const db = createDb();
      const multiPlatform = !options && env('DOPMI_META_IOS_ENABLED') === 'true';
      const claim = multiPlatform ? 'dopmi_claim_meta_ads_events_v2' : 'dopmi_claim_meta_ads_events';
      const rows = options
        ? await rpc(db, 'dopmi_claim_meta_ads_test_events', { event_ids: options.event_ids })
        : await rpc(db, claim, { batch_size: 10 });
      if (!Array.isArray(rows)) return reply({ error: 'meta_ads_unavailable' }, 503);
      if (options && rows.some(row => !options.event_ids.includes(row?.event_id))) {
        return reply({ error: 'unexpected_test_selection' }, 503);
      }
      const result = { delivered: 0, skipped: 0, failed: 0 };
      for (const row of rows) {
        if (!uuid.test(row?.event_id) || !uuid.test(row?.lease_token)) {
          result.failed++;
          continue;
        }
        const lease = { event_id: row.event_id, lease_token: row.lease_token };
        const event = eventPayload(row, now(), multiPlatform);
        let state = 'skipped';
        try {
          if (event && await rpc(db, 'dopmi_meta_ads_event_allowed', lease) === true) {
            const outcome = await deliver(fetchImpl, url, token, event, options?.test_event_code);
            state = outcome === 'accepted' ? 'delivered' : 'failed';
            if (state === 'failed') {
              try { diagnose(outcome); } catch { /* telemetry is optional */ }
            }
          }
        } catch {
          state = 'failed';
        }
        try {
          const delivered = state === 'delivered';
          const settled = await rpc(db, 'dopmi_complete_meta_ads_event', { ...lease, delivered });
          if (delivered && settled !== true) state = 'failed';
        } catch {
          state = 'failed';
        }
        result[state]++;
      }
      return reply(result, result.failed > 0 ? 503 : 200);
    } catch {
      return reply({ error: 'meta_ads_unavailable' }, 503);
    }
  };
}
