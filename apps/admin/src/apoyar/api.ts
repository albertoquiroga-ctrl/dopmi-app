import { createClient, FunctionsHttpError, type SupabaseClient } from '@supabase/supabase-js';
import { uuid, type Attempt, type Breakdown, type Receipt, type Registration, type Target } from './model';

const registrationConsent = 'guardian-registration-2026-10-14';
const cardConsent = 'saved-cards-2026-10-03';
const invalid = () => new Error('No pudimos verificar el resultado de esta solicitud. Consulta el mismo intento.');
type PublicRecord = { id: string; kind: string; parent_id?: string; public_data?: Record<string, string> };
type OneoffTarget = Exclude<Target, { kind: 'guardian' }>;
class Declined extends Error {}
export class CanCorrect extends Error {}

export function donorConfig(env: Record<string, string | undefined>) {
  const live = env.VITE_APOYOS_ENVIRONMENT === 'production';
  if (!live && env.VITE_APOYOS_ENVIRONMENT !== 'test') return null;
  const project = live ? 'ysaoeuidcvgtlmphmeyb' : 'ohqxranynackjignryep';
  const url = env.VITE_SUPABASE_URL;
  const key = env.VITE_SUPABASE_PUBLISHABLE_KEY;
  const stripeKey = env.VITE_STRIPE_PUBLISHABLE_KEY;
  if (url?.replace(/\/$/, '') !== 'https://' + project + '.supabase.co' || !key || !stripeKey ||
    !new RegExp(live ? '^pk_live_[a-zA-Z0-9]+$' : '^pk_test_[a-zA-Z0-9]+$').test(stripeKey)) return null;
  if (!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) {
    try {
      const parts = key.split('.');
      if (parts.length !== 3) return null;
      const payload = JSON.parse(atob(parts[1].replace(/-/g, '+').replace(/_/g, '/')));
      if (payload.role !== 'anon' || payload.ref !== project) return null;
    } catch { return null; }
  }
  return { live, url, key, stripeKey };
}

export function donorClient(config: NonNullable<ReturnType<typeof donorConfig>>) {
  return createClient(config.url!, config.key, { auth: {
    storageKey: 'dopmi-apoyos-session', flowType: 'pkce', detectSessionInUrl: false,
    storage: window.sessionStorage,
  } });
}

function requireValidUser() { return new Error('Vuelve a iniciar sesión con tu cuenta de Dopmi.'); }
export class DonorApi {
  constructor(readonly db: SupabaseClient, readonly owner: string, readonly live: boolean) {}
  async verifyOwner() {
    const { data } = await this.db.auth.getSession();
    const session = data.session;
    if (session?.user.id !== this.owner) throw requireValidUser();
    const verified = await this.db.auth.getUser(session.access_token);
    if (verified.error || verified.data.user?.id !== this.owner || !verified.data.user.email_confirmed_at) throw requireValidUser();
    return session.access_token;
  }
  async currentConsent() {
    const { data, error } = await this.db.from('profiles').select('id,account_status,terms_version,privacy_version')
      .eq('id', this.owner).maybeSingle();
    if (error || !data || data.id !== this.owner || data.account_status !== 'active') throw requireValidUser();
    return this.live
      ? data.terms_version === 'terms-live-2026-11-01' && data.privacy_version === 'privacy-live-2026-11-01-ubicacion-precisa'
      : data.terms_version === 'terms-2026-11-01' && data.privacy_version === 'privacy-2026-11-01-ubicacion';
  }
  async requireConsent() {
    await this.verifyOwner();
    if (!await this.currentConsent()) throw new Error('Abre Dopmi y revisa los Términos y el Aviso de privacidad vigentes para continuar.');
  }
  async invoke(name: 'payments' | 'guardian-client', body: Record<string, unknown>) {
    const token = await this.verifyOwner();
    const { data, error } = await this.db.functions.invoke(name, { body, headers: { Authorization: 'Bearer ' + token } });
    if ((await this.db.auth.getSession()).data.session?.user.id !== this.owner) throw requireValidUser();
    if (error instanceof FunctionsHttpError && [400,403,409].includes(error.context.status)) {
      throw new Declined('Dopmi rechazó la solicitud. Revisa el monto, los requisitos de tu cuenta y la disponibilidad del destino.');
    }
    if (error) throw new Error('No pudimos confirmar la operación. Puedes consultar o continuar el mismo intento.');
    return data;
  }
  private async catalog(id: string) {
    const rows = new Map<string, PublicRecord>();
    for (let page = 1;; page++) {
      const { data, error } = await this.db.rpc('dopmi_rescue_public', { case_id: id, page_number: page });
      if (error || !Array.isArray(data?.items) || !Number.isSafeInteger(data.total)) throw invalid();
      if (!data.total) return [];
      const count = rows.size;
      for (const row of data.items) rows.set(row.id, row);
      if (rows.size === data.total) return [...rows.values()];
      if (rows.size === count || rows.size > data.total) throw invalid();
    }
  }
  async destination(target: OneoffTarget) {
    const selected = (await this.catalog(target.id)).find(row => row.id === target.id &&
      row.kind === (target.kind === 'caso' ? 'case' : 'expense'));
    if (!selected) throw new Error('Este rescate ya no está disponible para recibir apoyos.');
    const title = (r: PublicRecord) => r.public_data?.public_name || r.public_data?.pet_name || r.public_data?.title;
    if (target.kind === 'caso') return title(selected) || 'Caso de rescate';
    if (!uuid(selected.parent_id)) throw invalid();
    const family = await this.catalog(selected.parent_id);
    const parent = family.find(r => r.kind === 'case' && r.id === selected.parent_id);
    if (!parent || !family.some(r => r.kind === 'expense' && r.id === target.id && r.parent_id === parent.id)) throw invalid();
    return [title(selected) || 'Gasto aprobado', title(parent)].filter(Boolean).join(' · ');
  }
  private donations(target: OneoffTarget) {
    let query = this.db.from('dopmi_donations').select('id,idempotency_key,gross_cents,payment_status,processed_at,platform_fee_cents,stripe_fee_cents,allocated_cents,refund_cents,refund_status,transfer_status,external_refund_pending')
      .eq('donor_id', this.owner);
    query = target.kind === 'caso' ? query.eq('case_id', target.id).eq('contribution_scope', 'case') :
      query.eq('expense_id', target.id).eq('contribution_scope', 'expense');
    return query;
  }
  async pendingOneoff(target: OneoffTarget): Promise<Attempt | null> {
    const { data, error } = await this.donations(target).eq('payment_status', 'pending')
      .order('created_at', { ascending: false }).limit(1).maybeSingle();
    if (error) throw invalid();
    return data ? { key: data.idempotency_key, amount: data.gross_cents } : null;
  }
  async oneoff(target: OneoffTarget, attempt: Attempt, submit: boolean, readOnly = false): Promise<Receipt | null> {
    const find = () => this.donations(target).eq('idempotency_key', attempt.key).maybeSingle();
    const before = await find();
    if (before.error) throw invalid();
    if (!before.data && !submit) return null;
    if (before.data && before.data.gross_cents !== attempt.amount) throw invalid();
    if (before.data && (readOnly || before.data.payment_status !== 'pending')) return { id: before.data.id, status: before.data.payment_status, breakdown: before.data as Breakdown };
    if (submit) await this.requireConsent();
    const body = before.data ? { action: 'native_status', key: attempt.key } : {
      action: target.kind === 'caso' ? 'native_case_checkout' : 'native_checkout', key: attempt.key,
      [target.kind === 'caso' ? 'case_id' : 'expense_id']: target.id, gross_cents: attempt.amount, consent: true,
      consent_version: this.live ? 'oneoff-live-2026-10-28' : 'oneoff-test-2026-10-15',
    };
    let receipt;
    try { receipt = await this.invoke('payments', body); }
    catch (error) {
      if (error instanceof Declined && !before.data) {
        const lookup = await find();
        if (!lookup.error && !lookup.data) throw new CanCorrect(error.message);
      }
      throw error;
    }
    const after = await find();
    if (after.error || !after.data || receipt?.donation_id !== after.data.id || after.data.gross_cents !== attempt.amount) throw invalid();
    const secret = receipt.payment_client_secret;
    if (secret && (!/^pi_[A-Za-z0-9]+_secret_[A-Za-z0-9]+$/.test(secret) ||
      !['requires_payment_method', 'requires_confirmation', 'requires_action'].includes(receipt.payment_state))) throw invalid();
    return { id: after.data.id, status: after.data.payment_status, breakdown: after.data as Breakdown,
      ...(after.data.payment_status === 'pending' && secret ? { secret, action: receipt.payment_state } : {}) };
  }
  async registration(readOnly = false): Promise<Registration | null> {
    const { data, error } = await this.db.rpc(readOnly ? 'dopmi_guardian_registration_cancellation_state' : 'dopmi_guardian_registration_state');
    if (error || (data && (!uuid(data.id) || !uuid(data.key) ||
      !['method_pending', 'registered', 'canceled'].includes(data.status)))) throw invalid();
    return data;
  }
  async prepareGuardian(attempt: Attempt, existing?: Registration): Promise<Receipt> {
    if (!existing) await this.requireConsent();
    const data = await this.invoke('guardian-client', existing ?
      { action: 'registration_status', id: existing.id } :
      { action: 'register', key: attempt.key, gross_cents: attempt.amount, consent: true,
        consent_version: registrationConsent, method_consent: true, method_consent_version: cardConsent }).catch(async error => {
          if (!existing && error instanceof Declined && (await this.registration())?.key !== attempt.key) throw new CanCorrect(error.message);
          throw error;
        });
    if (!uuid(data?.id) || data.key !== attempt.key || data.gross_cents !== attempt.amount ||
      (existing && existing.id !== data.id) || !['method_pending', 'registered', 'canceled'].includes(data.status)) throw invalid();
    return this.setupReceipt(data);
  }
  private setupReceipt(data: { id: string; key: string; status: string; setup_client_secret?: string; method_status?: string; checkout_url?: string }) {
    if (data.checkout_url) throw new Error('Este registro anterior tiene un método de pago pendiente. Consúltalo desde tu perfil de Dopmi.');
    if (data.setup_client_secret && (!/^seti_[A-Za-z0-9]+_secret_[A-Za-z0-9]+$/.test(data.setup_client_secret) ||
      !['method_pending', 'pending'].includes(data.status) || !['requires_payment_method', 'requires_action', 'requires_confirmation'].includes(data.method_status || ''))) throw invalid();
    return { id: data.id, key: data.key, status: data.status, secret: data.setup_client_secret, action: data.method_status };
  }
  async changeCard(r: Registration, key: string, creating: boolean) {
    if (creating) await this.requireConsent();
    const data = await this.invoke('guardian-client', { action: creating ? 'registration_method' : 'registration_method_status',
      id: r.id, key, ...(creating ? { revision: r.revision, consent: true, consent_version: cardConsent } : {}) });
    if (data?.id !== r.id || data.key !== key || !['pending', 'applied', 'canceled', 'expired'].includes(data.status) ||
      !Number.isInteger(data.registration_revision) ||
      (data.status === 'pending' && data.registration_revision !== r.revision)) throw invalid();
    return this.setupReceipt(data);
  }
  async bankAction(r: Registration) {
    const attempt = r.payment?.attempt_id;
    if (!uuid(attempt) || r.payment?.state !== 'requires_action') throw invalid();
    const data = await this.invoke('guardian-client', { action: 'registration_action', id: r.id, attempt_id: attempt });
    if (data?.id !== r.id || data.attempt_id !== attempt) throw invalid();
    if (data.state === 'processing') return null;
    if (data.state !== 'requires_action' || !/^pi_[A-Za-z0-9]+_secret_[A-Za-z0-9]+$/.test(data.client_secret)) throw invalid();
    return data.client_secret as string;
  }
  async update(r: Registration, amount?: number) {
    if (amount !== undefined && amount > r.gross_cents) await this.requireConsent();
    const data = await this.invoke('guardian-client', amount === undefined ?
      { action: 'registration_cancel', id: r.id } :
      { action: 'registration_amount', id: r.id, revision: r.revision, gross_cents: amount, consent: true, consent_version: registrationConsent });
    if (data?.id !== r.id || (amount === undefined ? data.status !== 'canceled' : data.gross_cents !== amount)) throw invalid();
  }
}
