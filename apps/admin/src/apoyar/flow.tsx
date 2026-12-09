import { useCallback, useEffect, useRef, useState } from 'react';
import type { Stripe } from '@stripe/stripe-js';
import { CanCorrect, DonorApi } from './api';
import { attemptFor, cents, pesos, receiptLabel, type Attempt, type Receipt, type Registration, type Target } from './model';
import { Card } from './Card';

type Props = { api: DonorApi; target: Target; sdk: () => Promise<Stripe> };
function registrationSummary(r: Registration) {
  if (r.status === 'canceled') return 'Registro cancelado';
  if (r.status === 'method_pending') return 'Falta confirmar tu método de pago';
  return 'Registro Guardián activo';
}

export function Flow({ api, target, sdk }: Props) {
  const monthly = target.kind === 'guardian';
  const scope = api.owner + ':' + (monthly ? 'guardian' : target.kind + ':' + target.id);
  const [title, setTitle] = useState('');
  const [amount, setAmount] = useState('');
  const [consent, setConsent] = useState(false);
  const [cardConsent, setCardConsent] = useState(false);
  const [attempt, setAttempt] = useState<Attempt | null>(null);
  const [receipt, setReceipt] = useState<Receipt | null>(null);
  const [reg, setReg] = useState<Registration | null>(null);
  const [action, setAction] = useState<'amount' | 'card' | 'cancel' | null>(null);
  const [ready, setReady] = useState(false);
  const [legal, setLegal] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const locked = useRef(false);
  const current = useRef(true);
  const latest = useRef(0);
  const parsed = cents(amount, target.kind);
  const guarded = async (fn: () => Promise<void>) => {
    if (locked.current) return;
    locked.current = true; setBusy(true); setMessage('');
    try { await fn(); }
    catch (e) { if (current.current) setMessage(e instanceof Error ? e.message : 'No pudimos actualizar el estado. Intenta de nuevo.'); }
    finally { locked.current = false; if (current.current) setBusy(false); }
  };

  const refresh = useCallback(async () => {
    const n = ++latest.current;
    const valid = () => current.current && n === latest.current;
    await api.verifyOwner();
    const admitted = await api.currentConsent();
    let saved = await attemptFor(scope);
    let received: Receipt | null = null;
    let state: Registration | null = null;
    let destination = 'Guardián mensual';
    if (target.kind === 'guardian') {
      state = await api.registration(!admitted);
      if (admitted && state && state.status !== 'canceled') {
        if (state.status === 'method_pending') {
          received = await api.prepareGuardian({ key: state.key, amount: state.gross_cents }, state);
          state = await api.registration();
        } else if (state.method_change?.status === 'pending') {
          received = await api.changeCard(state, state.method_change.key, false);
          if (received.status !== 'pending') {
            await attemptFor(scope + ':card:' + state.id + ':' + state.revision, undefined, state.method_change.key);
          }
          state = await api.registration();
        }
      }
    } else {
      if (!saved) {
        const pending = await api.pendingOneoff(target);
        if (pending) saved = await attemptFor(scope, pending.amount, undefined, pending.key);
      }
      if (saved) received = await api.oneoff(target, saved, false, !admitted);
      try { destination = await api.destination(target); }
      catch (error) {
        // A withdrawn case can still have an owned receipt. Never permit
        // retrying payment or showing its former public details.
        if (!received) throw error;
        destination = 'Recibo de tu aportación';
        received = { id: received.id, status: received.status, breakdown: received.breakdown };
      }
    }
    if (!valid()) return;
    setTitle(destination); setReg(state); setReceipt(received); setAttempt(saved);
    if (saved && !state) setAmount((saved.amount / 100).toFixed(2));
    setLegal(admitted); setReady(true);
  }, [api, target, scope]);

  useEffect(() => {
    current.current = true;
    const check = () => { if (document.visibilityState === 'visible' && !locked.current) void guarded(refresh); };
    void guarded(refresh);
    window.addEventListener('pageshow', check);
    document.addEventListener('visibilitychange', check);
    return () => { current.current = false; ++latest.current; window.removeEventListener('pageshow', check); document.removeEventListener('visibilitychange', check); };
  }, [refresh]);

  async function begin() {
    if (!parsed || !consent || (monthly && !cardConsent)) return;
    await guarded(async () => {
      await api.requireConsent();
      if (target.kind !== 'guardian') await api.destination(target);
      const item = await attemptFor(scope, parsed);
      if (!item || item.amount !== parsed) throw new Error('Hay una solicitud anterior. Actualiza el estado para continuarla.');
      if (!current.current) return;
      setAttempt(item);
      let result;
      try { result = target.kind === 'guardian' ? await api.prepareGuardian(item) : await api.oneoff(target, item, true); }
      catch (error) {
        if (error instanceof CanCorrect) {
          const draft = await attemptFor(scope, undefined, undefined, undefined, item.key);
          if (current.current) { setAttempt(draft); setConsent(false); setCardConsent(false); }
        }
        throw error;
      }
      if (!current.current) return;
      setReceipt(result);
      if (monthly) { const state = await api.registration(); if (current.current) setReg(state); }
    });
  }

  async function newAttempt() {
    const key = reg?.key || attempt?.key;
    if (key) await attemptFor(scope, undefined, key);
    setAttempt(null); setReceipt(null); setConsent(false); setCardConsent(false); setAmount(''); setReg(null);
    setAction(null); setMessage('');
  }
  const active = reg && reg.status !== 'canceled';
  const receiptTitle = receipt && receiptLabel(receipt, target.kind);
  const settled = !!receiptTitle && ['Pago confirmado', 'Intento cancelado', 'Aportación devuelta', 'Aportación con devolución parcial'].includes(receiptTitle);
  const showEntry = ready && legal && !active && !receipt && (!reg || reg.status !== 'canceled');
  const fmtDate = (value: string) => new Intl.DateTimeFormat('es-MX', { dateStyle: 'long', timeZone: 'America/Mexico_City' }).format(new Date(value));
  const reload = () => guarded(refresh);
  const verify = async () => {
    await api.requireConsent();
    if (target.kind !== 'guardian') await api.destination(target);
    // Recheck the owner after the public lookup, immediately before Stripe.
    await api.verifyOwner();
  };
  async function change() {
    if (!reg) return;
    await guarded(async () => {
      if (action === 'card' && cardConsent) {
        const op = await attemptFor(scope + ':card:' + reg.id + ':' + reg.revision, 0);
        if (!op) throw new Error('No pudimos conservar la solicitud.');
        const result = await api.changeCard(reg, op.key, true);
        if (result.status !== 'pending') await attemptFor(scope + ':card:' + reg.id + ':' + reg.revision, undefined, op.key);
      } else if (action === 'amount' && consent && parsed) {
        await api.update(reg, parsed);
      } else if (action === 'cancel' && consent) {
        await api.update(reg);
      } else return;
      setAction(null); setConsent(false); setCardConsent(false);
      await refresh();
    });
  }
  const selectAction = (value: typeof action) => {
    setAction(value); setConsent(false); setCardConsent(false); setMessage('');
    if (value === 'amount' && reg) setAmount((reg.gross_cents / 100).toFixed(2));
  };
  return <>
    <h1>{title || (monthly ? 'Guardián mensual' : 'Apoya un rescate')}</h1>
    {!ready && !message && <p role="status">Consultando tu cuenta…</p>}
    {ready && !legal && <p>Revisa los Términos y el Aviso de privacidad vigentes desde tu cuenta en Dopmi para autorizar nuevos apoyos.</p>}
    {showEntry && <>
      <p>{monthly ? 'Elige cuánto aportar al mes para cubrir gastos de rescate aprobados.' : 'Tu aportación ayuda a cubrir gastos de rescate ya aprobados.'}</p>
      <label>Importe {monthly ? 'mensual' : 'único'} en pesos mexicanos
        <input inputMode="decimal" value={amount} onChange={e => { setAmount(e.target.value); setConsent(false); }} disabled={busy || (!!attempt && !attempt.editable)} placeholder={monthly ? '50.00' : '100.00'} />
      </label>
      <small>De {monthly ? '$20' : '$10'} a $10,000 MXN.</small>
      <p>Dopmi descuenta el 2 % y los costos de Stripe. {monthly ? 'El primer cargo se evalúa al registrarte y después cada aniversario mensual. Si el neto completo no puede asignarse, se omite ese mes sin deuda.' : target.kind === 'caso' ? 'Si el neto completo no cabe en los gastos aprobados del caso, se devuelve el pago completo.' : 'La parte que no pueda asignarse al gasto se devuelve.'}</p>
      <label className="choice"><input type="checkbox" checked={consent} onChange={e => setConsent(e.target.checked)} />
        <span>{monthly ? 'Autorizo el primer cobro y los cobros mensuales condicionados' : 'Autorizo una aportación única'}{parsed ? ' de ' + pesos(parsed) : ''}.</span></label>
      {monthly && <label className="choice"><input type="checkbox" checked={cardConsent} onChange={e => setCardConsent(e.target.checked)} /><span>Autorizo guardar mi tarjeta en Stripe para estas aportaciones. Puedo cancelar ciclos futuros.</span></label>}
      <button onClick={begin} disabled={!parsed || !consent || (monthly && !cardConsent) || busy}>{monthly ? 'Confirmar mi registro Guardián' : 'Continuar al pago'}</button>
    </>}
    {monthly && reg && <>
      <h2>{registrationSummary(reg)}</h2><p>{pesos(reg.gross_cents)} al mes.</p>
      {reg.next_evaluation_at && <p>Próxima evaluación el {fmtDate(reg.next_evaluation_at)}.</p>}
      {reg.payment?.state === 'allocated' && !!reg.payment.allocated_cents && <p>Aportación asignada a gastos aprobados: {pesos(reg.payment.allocated_cents)}.</p>}
      {['skipped', 'expired'].includes(reg.payment?.state || '') && <p>Este ciclo se omitió sin cargo ni deuda.</p>}
      {['prepared', 'processing', 'processor_confirmed'].includes(reg.payment?.state || '') && <p>El servidor está conciliando tu aportación.</p>}
      {legal && reg.payment?.state === 'requires_action' && <button disabled={busy} onClick={() => guarded(async () => {
        const secret = await api.bankAction(reg); if (!current.current) return;
        if (secret) { const stripe = await sdk(); await verify(); if (!current.current) return; await stripe.handleNextAction({ clientSecret: secret }); }
        await refresh();
      })}>Autorizar el cobro pendiente con mi banco</button>}
      {legal && reg.status === 'canceled' && <button disabled={busy} onClick={() => guarded(newAttempt)}>Iniciar un nuevo registro</button>}
      {active && !action && <div className="actions">
        {legal && reg.status === 'registered' && <><button className="secondary" disabled={busy} onClick={() => selectAction('amount')}>Cambiar monto</button>
          {reg.method_change?.status !== 'pending' && <button className="secondary" disabled={busy} onClick={() => selectAction('card')}>Cambiar tarjeta</button>}</>}
        <button className="secondary" disabled={busy} onClick={() => selectAction('cancel')}>Cancelar Guardián</button></div>}
      {action && <section>
        {action === 'amount' && <label>Nuevo monto mensual en MXN<input inputMode="decimal" value={amount} onChange={e => { setAmount(e.target.value); setConsent(false); }} /></label>}
        <label className="choice"><input type="checkbox" checked={action === 'card' ? cardConsent : consent}
          onChange={e => action === 'card' ? setCardConsent(e.target.checked) : setConsent(e.target.checked)} />
          <span>{action === 'card' ? 'Autorizo guardar otra tarjeta para mis futuras aportaciones.' : action === 'cancel' ? 'Confirmo que quiero cancelar los ciclos futuros de Guardián.' : 'Autorizo el nuevo monto para los ciclos futuros. Los ya preparados conservan su monto.'}</span></label>
        <div className="actions"><button disabled={busy || (action === 'card' ? !cardConsent : !consent) || (action === 'amount' && !parsed)} onClick={change}>Confirmar cambio</button>
          <button className="secondary" disabled={busy} onClick={() => selectAction(null)}>Volver</button></div>
      </section>}
    </>}
    {!monthly && receipt && <section aria-live="polite"><h2>{receiptTitle}</h2>
      {attempt && <p>{pesos(attempt.amount)} · Pago único</p>}
      {receipt.breakdown?.processed_at && <dl className="breakdown">
        <dt>Comisión Dopmi</dt><dd>{pesos(receipt.breakdown.platform_fee_cents)}</dd>
        <dt>Costo de Stripe</dt><dd>{pesos(receipt.breakdown.stripe_fee_cents)}</dd>
        <dt>Neto asignado</dt><dd>{pesos(receipt.breakdown.allocated_cents)}</dd>
        {receipt.breakdown.refund_cents > 0 && <><dt>{receipt.breakdown.refund_status === 'refunded' ? 'Devuelto' : 'Devolución en proceso'}</dt><dd>{pesos(receipt.breakdown.refund_cents)}</dd></>}
      </dl>}
      {!receipt.secret && !settled && <p>Consulta el resultado de este intento antes de volver a pagar.</p>}
      {legal && settled && <button className="secondary" disabled={busy || title === 'Recibo de tu aportación'} onClick={() => guarded(newAttempt)}>Hacer otra aportación</button>}
    </section>}
    {receipt?.secret && !action && <Card sdk={sdk} receipt={receipt} verify={verify} refresh={refresh} disabled={busy}
      onAuthorizing={value => { locked.current = value; if (current.current) setBusy(value); }}
      label={monthly ? 'Confirmar tarjeta con Stripe' : 'Pagar ' + pesos(attempt?.amount || 0)} />}
    {monthly && reg?.status === 'method_pending' && !receipt?.secret && <p>Consulta tu registro para confirmar el método de pago.</p>}
    {message && <p role="alert">{message}</p>}
    <button className="textBtn" disabled={busy} onClick={reload}>{busy ? 'Consultando…' : 'Actualizar estado'}</button>
  </>;
}
