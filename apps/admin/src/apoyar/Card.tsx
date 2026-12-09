import { useEffect, useRef, useState } from 'react';
import type { Stripe, StripeCardElement } from '@stripe/stripe-js';
import type { Receipt } from './model';

type Props = { sdk: () => Promise<Stripe>, receipt: Receipt; verify: () => Promise<unknown>;
  refresh: () => Promise<void>; disabled: boolean; label: string; onAuthorizing?: (value: boolean) => void };

export function Card({ sdk, receipt, verify, refresh, disabled, label, onAuthorizing }: Props) {
  const box = useRef<HTMLDivElement>(null);
  const card = useRef<StripeCardElement | null>(null);
  const lock = useRef(false);
  const current = useRef(true);
  const [complete, setComplete] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const askCard = receipt.action === 'requires_payment_method';
  useEffect(() => {
    current.current = true;
    let active = true;
    setComplete(false);
    if (askCard) sdk().then(stripe => {
      if (!active || !box.current) return;
      const element = stripe.elements({ locale: 'es' }).create('card', {
        style: { base: { fontSize: '17px', color: '#243b36' } },
      });
      element.mount(box.current);
      element.on('change', event => { if (active) setComplete(event.complete); });
      card.current = element;
    }).catch(() => { if (active) setMessage('Stripe no cargó. Recarga la página para continuar este intento.'); });
    return () => { active = false; current.current = false; card.current?.destroy(); card.current = null; };
  }, [askCard, receipt.secret, sdk]);

  async function authorize() {
    if (lock.current || disabled || !receipt.secret || (askCard && (!complete || !card.current))) return;
    lock.current = true; onAuthorizing?.(true); setBusy(true); setMessage('');
    try {
      const stripe = await sdk();
      await verify();
      if (!current.current) return;
      const secret = receipt.secret;
      const params = askCard && card.current ? { payment_method: { card: card.current } } : undefined;
      // Card-only intents. Stripe handles the bank challenge. No secret,
      // callback token or payment result is put into a Dopmi URL.
      const result = receipt.action === 'requires_action' ? await stripe.handleNextAction({ clientSecret: secret }) :
        secret.startsWith('seti_') ? await stripe.confirmCardSetup(secret, params) : await stripe.confirmCardPayment(secret, params);
      if (current.current && result.error) setMessage(result.error.message || 'Revisa el estado del intento antes de continuar.');
    } catch {
      if (current.current) setMessage('La confirmación se interrumpió. Consulta este intento antes de continuar.');
    } finally {
      // The server alone confirms funding, registration and allocation.
      if (current.current) {
        try { await refresh(); } catch { if (current.current) setMessage('Aún no pudimos consultar el resultado. Actualiza el estado.'); }
        if (current.current) setBusy(false);
      }
      lock.current = false;
      onAuthorizing?.(false);
    }
  }
  return <section className="cardField" aria-label="Pago seguro con Stripe">
    {askCard && <><h2>Tu tarjeta</h2><div ref={box} className="stripeField" /></>}
    <button onClick={authorize} disabled={busy || disabled || (askCard && !complete)}>
      {busy ? 'Esperando a tu banco…' : receipt.action === 'requires_action' ? 'Autorizar con mi banco' : label}
    </button>
    {message && <p role="status">{message}</p>}
  </section>;
}
