
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, test, vi } from 'vitest';
import GrowthReports from './GrowthReports';
import type { GrowthApi, GrowthReport } from './growthApi';

afterEach(cleanup);

test('un contacto confirmado sin conversiones cuenta y el corte no inventa atribución de Tienda', async () => {
  const report: GrowthReport = {
    as_of: '2026-12-13T21:00:00Z', traffic_observed_from: null, store: [], store_funnels: [],
    placements: [{
      token:'11111111111111111111111111111111', network:'facebook', channel:'comment',
      audience:'rescuer', post_type:'urgent_rescue', proposition:'publish', tone:'direct',
      cta:'download', copy_version:'v1', campaign:'mty', experiment:'diciembre', variant:'a', experiment_id:'social_v1', apple_campaign:'social_01234567890123456789',
      status:'sent', contacted_at:'2026-12-12T18:00:00Z', social_reply_at:null, mature:false,
      traffic:{android:0,ios:0,ios_requests:0,previews:0}, outcomes:null,
    }],
    provider_cuts: [
      {provider:'meta_ads', platform:'android', campaign:'23190215229', metric:'manual_message',
        period_start:'2026-12-12', period_end:'2026-12-12', amount:1, evidence_ref:'corte-meta'},
      {provider:'meta_ads', platform:'ios', campaign:'23190215229', metric:'spend_mxn',
        period_start:'2026-12-12', period_end:'2026-12-12', amount:89, evidence_ref:'otro-so'},
      {provider:'google_ads', platform:'android', campaign:'23190215229', metric:'manual_message',
        period_start:'2026-12-12', period_end:'2026-12-12', amount:2, evidence_ref:'corte-google'},
      {provider:'google_ads', platform:'android', campaign:'23190215229', metric:'spend_mxn',
        period_start:'2026-12-12', period_end:'2026-12-12', amount:40, evidence_ref:'corte-google'},
    ],
  };
  const api: GrowthApi = { report: vi.fn().mockResolvedValue(report), savePlacement: vi.fn(), saveCut: vi.fn() };
  render(<GrowthReports api={api} />);
  await screen.findByText('Cobertura sin confirmar');
  expect(screen.getByText('0 envíos por 100 · 0 aprobaciones por 100')).toBeTruthy();
  expect(screen.getByText(/20.00 por mensaje/)).toBeTruthy();
  expect(screen.getByText('Contact de Meta · primer envío elegible por cuenta desde el consentimiento publicitario')).toBeTruthy();
  expect(screen.getAllByText(/Primer mensaje histórico por cuenta/).length).toBeGreaterThan(0);
  expect(screen.queryByText(/por Contact/)).toBeNull();
  expect(screen.getByText('Sin visitas con cobertura para esta selección.')).toBeTruthy();
  expect(screen.getByText('Sin un corte confirmado en esta selección.')).toBeTruthy();
});
