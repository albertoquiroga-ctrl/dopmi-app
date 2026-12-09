export type Target = { kind: 'guardian' } | { kind: 'caso' | 'gasto'; id: string };
export const uuid = (value: unknown): value is string =>
  typeof value === 'string' && /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(value);

export function targetFrom(query: string): Target | null {
  const pairs = [...new URLSearchParams(query)];
  if (pairs.length !== 1) return null;
  const [kind, id] = pairs[0];
  if (kind === 'guardian' && id === '1') return { kind };
  if ((kind === 'caso' || kind === 'gasto') && uuid(id)) return { kind, id: id.toLowerCase() };
  return null;
}

export function cents(value: string, kind: Target['kind']) {
  if (!/^\d{1,5}(?:\.\d{1,2})?$/.test(value)) return null;
  const [whole, decimal = ''] = value.split('.');
  const amount = Number(whole) * 100 + Number(decimal.padEnd(2, '0'));
  return amount >= (kind === 'guardian' ? 2000 : 1000) && amount <= 1000000 ? amount : null;
}

export const pesos = (amount: number) => new Intl.NumberFormat('es-MX', {
  style: 'currency', currency: 'MXN', currencyDisplay: 'code',
}).format(amount / 100);
export type Attempt = { key: string; amount: number; editable?: boolean };
export type Breakdown = { platform_fee_cents: number; stripe_fee_cents: number; allocated_cents: number;
  refund_cents: number; refund_status: string; transfer_status: string; external_refund_pending: boolean; processed_at: string | null };
export type Receipt = { id: string; key?: string; status: string; secret?: string; action?: string; breakdown?: Breakdown };
export type Registration = {
  id: string; key: string; status: string; gross_cents: number; revision: number;
  next_evaluation_at?: string | null; payment?: { state: string; attempt_id?: string; allocated_cents?: number };
  method_change?: { key: string; status: string; revision: number } | null;
};

// Only a public request reference and amount persist. The single read-write
// transaction serializes concurrent Safari tabs before either sends a request.
export async function attemptFor(scope: string, amount?: number, forget?: string, existingKey?: string,
  rejectedKey?: string): Promise<Attempt | null> {
  const db = await new Promise<IDBDatabase>((resolve, reject) => {
    const open = indexedDB.open('dopmi-web-apoyos', 1);
    open.onupgradeneeded = () => open.result.createObjectStore('attempts');
    open.onsuccess = () => resolve(open.result);
    open.onerror = () => reject(new Error('Permite el almacenamiento del navegador para conservar tu intento.'));
  });
  try {
    return await new Promise<Attempt | null>((resolve, reject) => {
      const tx = db.transaction('attempts', 'readwrite');
      const store = tx.objectStore('attempts');
      const read = store.get(scope);
      let result: Attempt | null = null;
      read.onsuccess = () => {
        result = read.result ?? null;
        if (result && forget === result.key) { store.delete(scope); result = null; }
        if (result && rejectedKey === result.key) {
          result = { ...result, editable: true };
          store.put(result, scope);
        } else if (result?.editable && amount !== undefined) {
          // Correct the terms of a rejected request under the original key.
          // A concurrent late acceptance can never produce a second charge.
          result = { key: result.key, amount };
          store.put(result, scope);
        }
        if (!result && amount !== undefined) {
          result = { key: existingKey ?? crypto.randomUUID(), amount };
          store.put(result, scope);
        }
      };
      tx.oncomplete = () => resolve(result);
      tx.onabort = () => reject(new Error('No pudimos conservar la referencia. Intenta de nuevo.'));
    });
  } finally { db.close(); }
}

export function receiptLabel(r: Receipt, kind: Target['kind']) {
  const b = r.breakdown;
  if (b?.external_refund_pending || b?.refund_status === 'attention') return 'Devolución en revisión';
  if (b?.refund_status === 'pending' || (b && b.refund_cents > 0 && b.refund_status !== 'refunded')) return 'Devolución en proceso';
  if (r.status === 'refunded' || (b?.refund_status === 'refunded' && b.allocated_cents === 0)) return 'Aportación devuelta';
  if (b?.refund_status === 'refunded' && b.allocated_cents > 0) return kind === 'caso' ? 'Devolución en conciliación' : 'Aportación con devolución parcial';
  if (r.status === 'canceled') return 'Intento cancelado';
  if (r.status === 'confirmed' && kind === 'caso' && !b?.allocated_cents) return 'Asignación en proceso';
  return r.status === 'confirmed' ? 'Pago confirmado' : 'Aportación pendiente';
}
