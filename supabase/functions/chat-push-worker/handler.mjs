const encoder = new TextEncoder();
const tokenEndpoint = 'https://oauth2.googleapis.com/token';
const messagingScope = 'https://www.googleapis.com/auth/firebase.messaging';

function base64Url(bytes) {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function readCredentials(raw) {
  const credentials = JSON.parse(raw ?? '{}');
  if (typeof credentials.project_id !== 'string' || !/^[a-z][a-z0-9-]+$/.test(credentials.project_id)
    || typeof credentials.client_email !== 'string' || !credentials.client_email.endsWith('.gserviceaccount.com')
    || typeof credentials.private_key !== 'string') {
    throw new Error('invalid_fcm_configuration');
  }
  return credentials;
}

async function googleAccessToken(credentials, fetcher, now) {
  const issued = Math.floor(now / 1000);
  const claim = {
    iss: credentials.client_email, scope: messagingScope, aud: tokenEndpoint, iat: issued, exp: issued + 3600,
  };
  const unsigned = [
    { alg: 'RS256', typ: 'JWT' }, claim,
  ].map(part => base64Url(encoder.encode(JSON.stringify(part)))).join('.');
  const pem = credentials.private_key.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(pem), char => char.charCodeAt(0)),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, encoder.encode(unsigned));
  const response = await fetcher(tokenEndpoint, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: unsigned + '.' + base64Url(new Uint8Array(signature)),
    }),
    signal: AbortSignal.timeout(8000),
  });
  if (!response.ok) throw new Error('fcm_oauth_rejected');
  const token = await response.json();
  if (typeof token.access_token !== 'string' || !Number.isFinite(token.expires_in)) {
    throw new Error('invalid_fcm_token_response');
  }
  return { value: token.access_token, until: now + token.expires_in * 1000 };
}

async function validSecret(expected, received) {
  if (!expected || !received) return false;
  const digest = async value => new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(value)));
  const [a, b] = await Promise.all([digest(expected), digest(received)]);
  let difference = 0;
  for (let index = 0; index < a.length; index++) difference |= a[index] ^ b[index];
  return difference === 0;
}

export function chatPushMessage(id, token, now = Date.now()) {
  return {
    message: {
      token,
      notification: { title: 'Dopmi', body: 'Tienes un nuevo mensaje.' },
      data: { kind: 'chat', notification_id: id },
      android: { priority: 'HIGH', ttl: '300s', notification: { tag: id, channel_id: 'dopmi_chat' } },
      apns: {
        headers: {
          'apns-push-type': 'alert',
          'apns-priority': '10',
          'apns-collapse-id': id,
          'apns-expiration': String(Math.floor(now / 1000) + 300),
        },
        payload: { aps: { sound: 'default' } },
      },
    },
  };
}

async function send({ fetcher, project, access, token, id, now }) {
  try {
    const response = await fetcher('https://fcm.googleapis.com/v1/projects/' + project + '/messages:send', {
      method: 'POST',
      headers: { authorization: 'Bearer ' + access, 'content-type': 'application/json' },
      body: JSON.stringify(chatPushMessage(id, token, now)),
      signal: AbortSignal.timeout(8000),
    });
    if (response.ok) return { result: 'accepted' };
    const body = await response.json().catch(() => null);
    const code = Array.isArray(body?.error?.details) && body.error.details.find(
      entry => entry['@type'] === 'type.googleapis.com/google.firebase.fcm.v1.FcmError',
    )?.errorCode;
    if (code === 'UNREGISTERED') return { result: 'unregistered' };
    if (response.status === 429 || response.status >= 500) {
      const retry = response.headers.get('retry-after');
      const seconds = /^\d+$/.test(retry ?? '') ? Number(retry) : (Date.parse(retry ?? '') - now) / 1000;
      return { result: 'retry', retrySeconds: Math.min(900,
        Math.ceil(Math.max(response.status === 429 ? 60 : 0, Number.isFinite(seconds) ? seconds : 0))) };
    }
    // A credential or project problem must not delete an installation.
    if (response.status === 401 || response.status === 403) return { result: 'retry', clearAccess: true };
    return { result: 'failed' };
  } catch {
    return { result: 'retry' };
  }
}

export function createChatPushWorker({ env, createDb, fetcher = fetch, clock = Date.now,
  getAccessToken = googleAccessToken }) {
  let cachedAccess;
  return async function handle(request) {
    if (request.method !== 'POST') return Response.json({ error: 'method_not_allowed' }, { status: 405 });
    if (!await validSecret(env('DOPMI_CHAT_PUSH_WORKER_SECRET'), request.headers.get('x-dopmi-push-secret'))) {
      return Response.json({ error: 'unauthorized' }, { status: 401 });
    }
    if (env('DOPMI_CHAT_PUSH_WORKER_ENABLED') !== 'true') {
      return Response.json({ status: 'disabled' });
    }
    try {
      const credentials = readCredentials(env('DOPMI_CHAT_PUSH_FCM_CREDENTIALS'));
      const started = clock();
      const db = createDb();
      const rpc = async (name, args) => {
        const { data, error } = await db.rpc(name, args);
        if (error) throw new Error('chat_push_database_error');
        return data;
      };
      const claims = await rpc('dopmi_claim_chat_push', { p_limit: 20 });
      if (!claims.length) return Response.json({ claimed: 0 });
      if (!cachedAccess || cachedAccess.until <= started + 60000) {
        cachedAccess = await getAccessToken(credentials, fetcher, started);
      }
      const access = cachedAccess.value;
      const totals = { claimed: claims.length, accepted: 0, failed: 0, skipped: 0, retry: 0, unregistered: 0 };
      for (let offset = 0; offset < claims.length; offset += 5) {
        await Promise.all(claims.slice(offset, offset + 5).map(async claim => {
          const keys = { p_notification: claim.notification_id, p_installation: claim.installation_id, p_lease: claim.lease };
          const token = await rpc('dopmi_resolve_chat_push', keys);
          const outcome = token
            ? await send({ fetcher, project: credentials.project_id, access, token, id: claim.notification_id, now: clock() })
            : { result: 'skipped' };
          if (outcome.clearAccess) cachedAccess = undefined;
          await rpc('dopmi_finish_chat_push', {
            ...keys, p_result: outcome.result, p_token: outcome.result === 'unregistered' ? token : null,
            p_retry_seconds: outcome.retrySeconds ?? null,
          });
          totals[outcome.result]++;
        }));
      }
      return Response.json(totals);
    } catch {
      return Response.json({ error: 'chat_push_worker_unavailable' }, { status: 503 });
    }
  };
}
