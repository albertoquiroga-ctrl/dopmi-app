import 'fake-indexeddb/auto';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import type { Stripe } from '@stripe/stripe-js';
import { DonorApi, donorConfig } from './api';
import { attemptFor, cents, receiptLabel, targetFrom, type Registration } from './model';
import { Flow } from './flow';
import { Card } from './Card';

const id = '10000000-0000-4000-8000-000000000001';
const key = '10000000-0000-4000-8000-000000000002';
const donor = '10000000-0000-4000-8000-000000000003';
const sample: Registration = { id, key, gross_cents: 5000, revision: 1, status: 'registered' };
afterEach(cleanup);
describe('el enlace y el intento del donante', () => {
  it('admite sólo un destino público y valida importes en centavos', () => {
    expect(targetFrom('?caso=' + id)).toEqual({ kind: 'caso', id });
    expect(targetFrom('?guardian=1&amount=1')).toBeNull();
    expect(targetFrom('?gasto=' + id + '&gasto=' + id)).toBeNull();
    expect(targetFrom('?caso=abc')).toBeNull();
    expect(cents('20.03', 'guardian')).toBe(2003);
    expect(cents('19.99', 'guardian')).toBeNull();
    expect(cents('1e3', 'caso')).toBeNull();
  });
  it('conserva una referencia en dos pestañas y una limpieza tardía no borra la siguiente', async () => {
    const scope = 'parallel-' + crypto.randomUUID();
    const [a,b] = await Promise.all([attemptFor(scope, 5000), attemptFor(scope, 7000)]);
    expect(a).toEqual(b);
    expect(await attemptFor(scope, undefined, 'viejo')).toEqual(a);
    expect(await attemptFor(scope, undefined, a!.key)).toBeNull();
    const c = await attemptFor(scope, 7000);
    expect(c!.key).not.toBe(a!.key);
    expect(await attemptFor(scope, undefined, a!.key)).toEqual(c);
  });
  it('rehúsa mezclar el sitio de producción, el proyecto de pruebas y las claves', () => {
    const env = { VITE_APOYOS_ENVIRONMENT: 'test', VITE_SUPABASE_URL: 'https://ohqxranynackjignryep.supabase.co',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_example', VITE_STRIPE_PUBLISHABLE_KEY: 'pk_test_example' };
    expect(donorConfig(env)?.live).toBe(false);
    expect(donorConfig({ ...env, VITE_STRIPE_PUBLISHABLE_KEY: 'pk_live_example' })).toBeNull();
    expect(donorConfig({ ...env, VITE_APOYOS_ENVIRONMENT: 'production' })).toBeNull();
  });
  it('corrige el monto rechazado sin cambiar de referencia', async () => {
    const scope = 'edit-' + crypto.randomUUID();
    const a = await attemptFor(scope, 6000);
    expect((await attemptFor(scope, 5000))?.amount).toBe(6000);
    await attemptFor(scope, undefined, undefined, undefined, a!.key);
    const fixed = await attemptFor(scope, 5000);
    expect(fixed).toEqual({key:a!.key, amount:5000});
  });
  it('presenta devoluciones pendientes y diferencias entre gasto y caso', () => {
    const breakdown = { platform_fee_cents:100,stripe_fee_cents:100,allocated_cents:3000,refund_cents:1800,
      refund_status:'pending',transfer_status:'transferred',external_refund_pending:false,processed_at:'2026-12-08' };
    expect(receiptLabel({id,status:'confirmed',breakdown}, 'caso')).toBe('Devolución en proceso');
    const refunded = {...breakdown, refund_status:'refunded'};
    expect(receiptLabel({id,status:'confirmed',breakdown:refunded}, 'caso')).toBe('Devolución en conciliación');
    expect(receiptLabel({id,status:'confirmed',breakdown:refunded}, 'gasto')).toBe('Aportación con devolución parcial');
  });
});
describe('cuenta, consentimiento y conciliación', () => {
  it('no invoca al servidor si la sesión cambió de titular', async () => {
    const invoke = vi.fn();
    const db = { auth: { getSession: vi.fn().mockResolvedValue({ data: { session: { user: { id: key }, access_token: 'demo' } } }) },
      functions: { invoke } } as unknown as SupabaseClient;
    await expect(new DonorApi(db, donor, false).prepareGuardian({ key, amount: 5000 })).rejects.toThrow('sesión');
    expect(invoke).not.toHaveBeenCalled();
  });
  it('no prepara nuevos intentos al buscar uno cuyo servidor aún no tiene recibo', async () => {
    const query = { select: vi.fn().mockReturnThis(), eq: vi.fn().mockReturnThis(), maybeSingle: vi.fn().mockResolvedValue({data: null, error:null}) };
    const api = new DonorApi({ from: () => query } as unknown as SupabaseClient, donor, false);
    const invoke = vi.spyOn(api, 'invoke');
    expect(await api.oneoff({ kind:'caso', id }, { key,amount:5000 }, false)).toBeNull();
    expect(invoke).not.toHaveBeenCalled();
  });
  it('solicita ambos consentimientos fuera de la app aunque la persona ya tenga tarjeta', async () => {
    const api = {
      owner: crypto.randomUUID(), verifyOwner: vi.fn().mockResolvedValue('token'), currentConsent:vi.fn().mockResolvedValue(true),
      requireConsent:vi.fn().mockResolvedValue(undefined),
      registration: vi.fn().mockResolvedValueOnce(null).mockResolvedValue(sample),
      prepareGuardian: vi.fn().mockResolvedValue({ id, key, status: 'registered' }),
    } as unknown as DonorApi;
    render(<Flow api={api} target={{kind:'guardian'}} sdk={vi.fn()} />);
    await screen.findByLabelText('Importe mensual en pesos mexicanos');
    const confirm = screen.getByRole('button', { name:'Confirmar mi registro Guardián' });
    fireEvent.change(screen.getByLabelText('Importe mensual en pesos mexicanos'), { target:{value:'50'} });
    const [month, card] = screen.getAllByRole('checkbox');
    fireEvent.click(month); expect(confirm).toBeDisabled();
    expect(api.prepareGuardian).not.toHaveBeenCalled();
    fireEvent.click(card); fireEvent.click(confirm);
    await screen.findByText('Registro Guardián activo');
    expect(api.prepareGuardian).toHaveBeenCalledTimes(1);
    expect(screen.queryByText(/Aportación asignada/)).not.toBeInTheDocument();
  });
  it('reconcilia con el servidor después de 3DS incluso cuando el SDK se interrumpe', async () => {
    const refresh = vi.fn().mockResolvedValue(undefined);
    const verify = vi.fn().mockResolvedValue('token');
    const handleNextAction = vi.fn().mockRejectedValue(new Error('interrupted'));
    const sdk = vi.fn().mockResolvedValue({ handleNextAction } as unknown as Stripe);
    render(<Card sdk={sdk} receipt={{id,status:'pending',action:'requires_action',secret:'pi_test_secret_mock'}}
      verify={verify} refresh={refresh} disabled={false} label="Autorizar" />);
    fireEvent.click(screen.getByRole('button', {name:'Autorizar con mi banco'}));
    await waitFor(() => expect(refresh).toHaveBeenCalledTimes(1));
    expect(verify).toHaveBeenCalledTimes(1);
    expect(handleNextAction).toHaveBeenCalledWith({clientSecret:'pi_test_secret_mock'});
    expect(screen.queryByText('Pago confirmado')).not.toBeInTheDocument();
  });
  it('mantiene la cancelación disponible sin consentimiento general vigente', async () => {
    const api = { owner:crypto.randomUUID(), verifyOwner:vi.fn(), currentConsent:vi.fn().mockResolvedValue(false),
      registration:vi.fn().mockResolvedValue(sample), update:vi.fn(), prepareGuardian:vi.fn() } as unknown as DonorApi;
    render(<Flow api={api} target={{kind:'guardian'}} sdk={vi.fn()} />);
    await screen.findByText('Registro Guardián activo');
    expect(api.registration).toHaveBeenCalledWith(true);
    expect(screen.queryByText('Cambiar tarjeta')).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', {name:'Cancelar Guardián'}));
    fireEvent.click(screen.getByRole('checkbox'));
    fireEvent.click(screen.getByRole('button', {name:'Confirmar cambio'}));
    await waitFor(() => expect(api.update).toHaveBeenCalledWith(sample));
    expect(api.prepareGuardian).not.toHaveBeenCalled();
  });
});
