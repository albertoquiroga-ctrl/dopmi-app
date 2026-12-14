
import { useEffect, useMemo, useState, type FormEvent } from 'react';
import { rate, type GrowthApi, type GrowthCut, type GrowthPlacement, type GrowthPlacementInput, type GrowthReport } from './growthApi';

const labels: Record<string, string> = {
  facebook: 'Facebook', instagram: 'Instagram', other: 'Otra red', unknown: 'Desconocido',
  post: 'Publicación propia', comment: 'Comentario', private_message: 'Mensaje privado',
  rescuer: 'Rescatista', adopter: 'Adoptante', individual_adoption: 'Adopción individual',
  urgent_rescue: 'Rescate urgente', help_request: 'Solicitud de ayuda', general: 'Difusión general',
  publish: 'Publicar', discover: 'Conocer mascotas', help: 'Ayudar', download: 'Descargar',
  direct: 'Directo', empathetic: 'Empático', informative: 'Informativo',
  prepared: 'Preparado', sent: 'Enviado o publicado', visible: 'Visible',
  moderated: 'En moderación', withdrawn: 'Retirado',
  adopter_tab: 'Pestaña de Adoptante', profile: 'Perfil', rescuer_home: 'Inicio Rescatista',
  approval: 'Aviso de aprobación', android: 'Android', ios: 'iOS', all: 'Agregado',
  mature: 'Con seguimiento suficiente', recent: 'Reciente',
  promotion: 'Promoción visible', catalog: 'Catálogo visto', product: 'Producto visto',
  presentation: 'Presentación elegida', empty_results: 'Sin resultados', results_restored: 'Resultados recuperados',
  intent: 'Intento de salida', accepted: 'Apertura aceptada', failed: 'Apertura fallida',
  dog: 'Perro', cat: 'Gato', kit: 'Kit', amazon: 'Amazon México', apple: 'App Store Connect',
  google_ads: 'Google Ads', meta_ads: 'Meta Ads', ga4: 'Firebase y GA4',
  installs: 'Instalaciones o descargas', first_open: 'Primeras aperturas',
  sign_up: 'Altas confirmadas', contact_created: 'Conversaciones iniciadas', adopter_reply: 'Respuestas humanas del adoptante',
  manual_message: 'Primeros mensajes atribuidos', rescuer_reply: 'Respuestas atribuidas',
  spend_mxn: 'Gasto (MXN)', clicks: 'Clics de Amazon', items_ordered: 'Artículos pedidos',
  items_shipped: 'Artículos enviados', commission_mxn: 'Comisiones (MXN)',
};
const label = (value: string) => labels[value] ?? value;
const amount = new Intl.NumberFormat('es-MX', { maximumFractionDigits: 2 });
const money = new Intl.NumberFormat('es-MX', { style: 'currency', currency: 'MXN' });
const mxDate = (date: Date) => new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Mexico_City' }).format(date);
const datetimeInMexico = (value: string | null) => value
  ? new Intl.DateTimeFormat('sv-SE', { timeZone: 'America/Mexico_City', dateStyle: 'short', timeStyle: 'short' })
      .format(new Date(value)).replace(' ', 'T')
  : '';
const mxTimestamp = (value: string) => value ? new Date(value + '-06:00').toISOString() : null;

const emptyPlacement: GrowthPlacementInput = {
  network: 'facebook', channel: 'comment', audience: 'rescuer', post_type: 'unknown',
  proposition: 'unknown', tone: 'unknown', cta: 'unknown', copy_version: 'sin-clasificar',
  campaign: '', experiment: '', variant: '', status: 'prepared', contacted_at: null, social_reply_at: null,
};
function metricLabel(provider: string, metric: string) {
  if (metric === 'rescuer_reply') return provider === 'ga4'
    ? 'Primera respuesta humana del rescatista por conversación'
    : 'Primera respuesta humana del rescatista atribuida por conversación';
  if (metric !== 'manual_message') return label(metric);
  if (provider === 'meta_ads') return 'Contact de Meta · primer envío elegible por cuenta desde el consentimiento publicitario';
  return provider === 'ga4' ? 'Primer mensaje histórico por cuenta en GA4'
    : 'Primer mensaje histórico por cuenta atribuido a Google Ads';
}

const cutMetrics: Record<string, string[]> = {
  google_ads: ['installs', 'first_open', 'manual_message', 'rescuer_reply', 'spend_mxn'],
  meta_ads: ['installs', 'manual_message', 'rescuer_reply', 'spend_mxn'],
  ga4: ['first_open', 'sign_up', 'contact_created', 'manual_message', 'adopter_reply', 'rescuer_reply'],
  apple: ['installs', 'first_open'],
  amazon: ['clicks', 'items_ordered', 'items_shipped', 'commission_mxn'],
};

function Choices({ title, values, value, onChange, all, describe = label }: {
  title: string; values: string[]; value: string; onChange: (value: string) => void; all?: string; describe?: (value: string) => string;
}) {
  return <label>{title}<select value={value} onChange={event => onChange(event.target.value)}>
    {all && <option value="">{all}</option>}
    {values.map(option => <option key={option} value={option}>{describe(option)}</option>)}
  </select></label>;
}

function PlacementEditor({ api, selected, onSaved }: {
  api: GrowthApi; selected: GrowthPlacement | null; onSaved: () => void;
}) {
  const [draft, setDraft] = useState<GrowthPlacementInput>(() => selected == null ? emptyPlacement
    : Object.fromEntries(Object.keys(emptyPlacement).map(key => [key, selected[key as keyof GrowthPlacementInput]])) as GrowthPlacementInput);
  const [token, setToken] = useState(selected?.token ?? '');
  const [savedToken, setSavedToken] = useState('');
  const [requestId, setRequestId] = useState(() => crypto.randomUUID());
  const [feedback, setFeedback] = useState('');
  const [busy, setBusy] = useState(false);
  const [contacted, setContacted] = useState(datetimeInMexico(selected?.contacted_at ?? null));
  const [replied, setReplied] = useState(datetimeInMexico(selected?.social_reply_at ?? null));
  const set = <K extends keyof GrowthPlacementInput>(key: K, value: GrowthPlacementInput[K]) =>
    setDraft(previous => ({ ...previous, [key]: value }));
  const classificationLocked = !!selected || !!savedToken;
  const shareUrl = savedToken ? 'https://www.dopmi.org/descargar/piloto/' + savedToken : '';
  async function save(event: FormEvent) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    setFeedback('');
    try {
      const result = await api.savePlacement(token.trim() || null, requestId, {
        ...draft, contacted_at: mxTimestamp(contacted), social_reply_at: mxTimestamp(replied),
      });
      setSavedToken(result);
      setToken(result);
      setRequestId(crypto.randomUUID());
      setFeedback('Colocación guardada.');
      onSaved();
    } catch {
      setFeedback('No pudimos guardar. Revisa las fechas y el estado e intenta de nuevo.');
    } finally {
      setBusy(false);
    }
  }
  return <form className="report-filters" onSubmit={save}>
    <fieldset className="report-filters" disabled={classificationLocked || busy}>
      <legend>Clasificación de la colocación</legend>
      <label>Token de un enlace existente<input value={token} onChange={e => setToken(e.target.value)} pattern="[a-f0-9]{32}" placeholder="Déjalo vacío para reservar uno nuevo" /></label>
      <Choices title="Red" values={['facebook','instagram','other','unknown']} value={draft.network} onChange={v => set('network', v)} />
      <Choices title="Canal" values={['post','comment','private_message','unknown']} value={draft.channel} onChange={v => set('channel', v)} />
      <Choices title="Audiencia" values={['rescuer','adopter']} value={draft.audience} onChange={v => set('audience', v)} />
      <Choices title="Publicación de origen" values={['individual_adoption','urgent_rescue','help_request','general','unknown']} value={draft.post_type} onChange={v => set('post_type', v)} />
      <Choices title="Propuesta" values={['publish','discover','help','unknown']} value={draft.proposition} onChange={v => set('proposition', v)} />
      <Choices title="Tono" values={['direct','empathetic','informative','unknown']} value={draft.tone} onChange={v => set('tone', v)} />
      <Choices title="Llamada a la acción" values={['download','publish','discover','unknown']} value={draft.cta} onChange={v => set('cta', v)} />
      {([['campaign','Campaña',60],['experiment','Experimento',60],['variant','Variante',40],['copy_version','Versión del mensaje',40]] as const)
        .map(([key, title, max]) => <label key={key}>{title}<input required maxLength={max} pattern={'[a-z0-9_\\-]+'} value={draft[key]} onChange={e => set(key, e.target.value)} /></label>)}
      {!token && <label><input type="checkbox" checked={draft.is_qa === true} onChange={e => set('is_qa', e.target.checked)} /> Enlace de QA</label>}
    </fieldset>
    <Choices title="Estado" values={['prepared','sent','visible','moderated','withdrawn']} value={draft.status} onChange={v => set('status', v)} />
    <label>Fecha real de envío o publicación (CDMX)<input type="datetime-local" value={contacted} disabled={!!selected?.contacted_at} onChange={e => setContacted(e.target.value)} /></label>
    <label>Primera respuesta observada en la red (CDMX)<input type="datetime-local" value={replied} disabled={!!selected?.social_reply_at} onChange={e => setReplied(e.target.value)} /></label>
    <button disabled={busy}>{busy ? 'Guardando…' : 'Guardar colocación'}</button>
    {shareUrl && <label>Enlace de descarga<input readOnly value={shareUrl} onFocus={e => e.target.select()} /></label>}
    <p aria-live="polite">{feedback}</p>
  </form>;
}

function EvidenceEditor({ api, from, to, onSaved }: {
  api: GrowthApi; from: string; to: string; onSaved: () => void;
}) {
  const [provider, setProvider] = useState('google_ads');
  const [platform, setPlatform] = useState('android');
  const [metric, setMetric] = useState('installs');
  const [status, setStatus] = useState('');
  const [busy, setBusy] = useState(false);
  return <form className="report-filters" onSubmit={async event => {
    event.preventDefault();
    const values = new FormData(event.currentTarget);
    setBusy(true);
    try {
      await api.saveCut({
        provider, platform, metric, campaign: String(values.get('campaign')).trim(),
        period_start: from, period_end: to, amount: Number(values.get('amount')),
        evidence_ref: String(values.get('reference')).trim(),
      });
      setStatus('Corte guardado. Si ya existía, se actualizó el mismo corte.');
      onSaved();
    } catch {
      setStatus('No pudimos guardar el corte. Revisa importe, periodo y referencia.');
    } finally {
      setBusy(false);
    }
  }}>
    <Choices title="Proveedor" values={Object.keys(cutMetrics)} value={provider} onChange={v => {
      setProvider(v); setMetric(cutMetrics[v][0]);
      setPlatform(v === 'apple' ? 'ios' : v === 'amazon' ? 'all' : 'android');
    }} />
    <Choices title="Plataforma" values={provider === 'apple' ? ['ios'] : provider === 'amazon' ? ['all'] : ['android','ios']} value={platform} onChange={setPlatform} />
    <Choices title="Métrica" describe={key => metricLabel(provider, key)} values={cutMetrics[provider]} value={metric} onChange={setMetric} />
    <label>Campaña o ID de seguimiento<input required name="campaign" pattern={'[A-Za-z0-9_\\-]+'} maxLength={80} /></label>
    <label>Valor del proveedor<input required name="amount" type="number" step="0.0001" /></label>
    <label>Referencia del comprobante<input required name="reference" pattern={'[A-Za-z0-9._\\/\\-]+'} maxLength={180} /></label>
    <button disabled={busy}>{busy ? 'Guardando…' : 'Guardar corte verificado'}</button>
    <p aria-live="polite">{status}</p>
  </form>;
}

function groupContacts(rows: GrowthPlacement[]) {
  const groups = new Map<string, {
    dimensions: string[]; contacts: number; social: number; android: number; ios: number; iosRequests: number;
    previews: number; sources: number; first: number; approved: number; extra: number; ownReplies: number;
    firstMessages: number; received: number; mature72: number; bilateral: number; adopterReplies: number;
  }>();
  for (const row of rows) {
    if (!row.contacted_at) continue;
    const dimensions = [row.network, row.channel, row.audience, row.post_type, row.campaign, row.experiment, row.variant, row.copy_version, row.proposition, row.tone, row.cta];
    const key = JSON.stringify(dimensions);
    const group = groups.get(key) ?? {
      dimensions, contacts: 0, social: 0, android: 0, ios: 0, iosRequests: 0, previews: 0, sources: 0,
      first: 0, approved: 0, extra: 0, ownReplies: 0, firstMessages: 0, received: 0, mature72: 0, bilateral: 0, adopterReplies: 0,
    };
    group.contacts++;
    group.social += Number(!!row.social_reply_at);
    group.android += row.traffic.android;
    group.ios += row.traffic.ios;
    group.iosRequests += row.traffic.ios_requests;
    group.previews += row.traffic.previews;
    group.sources += row.outcomes?.retained_sources ?? 0;
    group.first += row.outcomes?.first_submissions ?? 0;
    group.approved += row.outcomes?.first_approvals ?? 0;
    group.extra += row.outcomes?.extra_submissions ?? 0;
    group.ownReplies += row.outcomes?.own_replies ?? 0;
    group.firstMessages += row.outcomes?.first_messages ?? 0;
    group.received += row.outcomes?.received_replies_72h ?? 0;
    group.mature72 += row.outcomes?.first_messages_mature_72h ?? 0;
    group.bilateral += row.outcomes?.bilateral_conversations ?? 0;
    group.adopterReplies += row.outcomes?.adopter_replies ?? 0;
    groups.set(key, group);
  }
  return groups;
}

function ContactsTable({ rows, platform, trafficAvailable }: { rows: GrowthPlacement[]; platform: string; trafficAvailable: boolean }) {
  const groups = groupContacts(rows);
  if (!groups.size) return <p>Sin contactos realizados que coincidan con los filtros.</p>;
  const showAndroid = platform !== 'ios';
  const showIos = platform !== 'android';
  return <div className="table-scroll" tabIndex={0}><table>
    <caption className="sr-only">Resultados por cohorte de contactos</caption>
    <thead><tr>{['Colocaciones comparables','Contactos','Respuestas en redes','Activaciones observadas',
      'Fuentes Android','Primeras fichas / aprobaciones','Fichas adicionales','Respuestas de rescatistas',
      'Primeros mensajes de adoptantes','Respuesta en 72 h','Hilos bilaterales','Respuestas de adoptantes',
    ].map(name => <th key={name} scope="col">{name}</th>)}</tr></thead>
    <tbody>{Array.from(groups, ([key, g]) => <tr key={key}>
      <th scope="row">{g.dimensions.map(label).join(' · ')}</th>
      <td>{g.contacts}</td><td>{g.social}</td>
      <td>{trafficAvailable ? <>{showAndroid && <span>Android {g.android} </span>}{showIos && <span>iOS {g.ios} ({g.iosRequests} redirecciones) </span>}<small>{g.previews} previsualizaciones</small></> : 'Cobertura sin confirmar'}</td>
      <td>{showAndroid ? g.sources : 'Fuera de cobertura'}</td>
      <td>{showAndroid ? <>{g.first} / {g.approved}<small>{amount.format(rate(g.first, g.contacts) ?? 0)} envíos por 100 · {amount.format(rate(g.approved, g.contacts) ?? 0)} aprobaciones por 100</small></> : 'Fuera de cobertura'}</td>
      <td>{showAndroid ? g.extra : '—'}</td>
      <td>{showAndroid ? <>{g.ownReplies}<small>{amount.format(rate(g.ownReplies, g.contacts) ?? 0)} por 100</small></> : '—'}</td>
      <td>{showAndroid ? <>{g.firstMessages}<small>{amount.format(rate(g.firstMessages, g.contacts) ?? 0)} por 100</small></> : '—'}</td>
      <td>{showAndroid && g.mature72 ? g.received + ' de ' + g.mature72 : '—'}</td>
      <td>{showAndroid ? g.bilateral : '—'}</td>
      <td>{showAndroid ? g.adopterReplies : '—'}</td>
    </tr>)}</tbody>
  </table></div>;
}

function ProviderTable({ rows }: { rows: GrowthCut[] }) {
  if (!rows.length) return <p>Sin un corte confirmado en esta selección.</p>;
  return <div className="table-scroll" tabIndex={0}><table>
    <thead><tr>{['Proveedor','Plataforma','Campaña o ID','Periodo','Métrica','Valor','Evidencia'].map(name => <th key={name} scope="col">{name}</th>)}</tr></thead>
    <tbody>{rows.map(row => {
      const match = row.metric === 'manual_message' ? rows.find(cut =>
        cut.provider === row.provider && cut.platform === row.platform && cut.campaign === row.campaign &&
        cut.period_start === row.period_start && cut.period_end === row.period_end && cut.metric === 'spend_mxn') : undefined;
      return <tr key={[row.provider,row.platform,row.campaign,row.metric,row.period_start,row.period_end].join('|')}>
        <th scope="row">{label(row.provider)}</th><td>{label(row.platform)}</td><td>{row.campaign}</td>
        <td>{row.period_start} a {row.period_end}</td><td>{metricLabel(row.provider, row.metric)}</td>
        <td>{row.metric.endsWith('_mxn') ? money.format(row.amount) : amount.format(row.amount)}
          {match && row.amount > 0 && <small>{money.format(match.amount / row.amount)} por {row.provider === 'meta_ads' ? 'Contact' : 'mensaje'}</small>}</td>
        <td>{row.evidence_ref}</td>
      </tr>;
    })}</tbody>
  </table></div>;
}

export default function GrowthReports({ api }: { api: GrowthApi }) {
  const [to, setTo] = useState(() => mxDate(new Date()));
  const [from, setFrom] = useState(() => mxDate(new Date(Date.now() - 29 * 86400000)));
  const [platform, setPlatform] = useState('');
  const [campaign, setCampaign] = useState('');
  const [channel, setChannel] = useState('');
  const [variant, setVariant] = useState('');
  const [quality, setQuality] = useState('');
  const [mode, setMode] = useState('');
  const [selected, setSelected] = useState<GrowthPlacement | null>(null);
  const [report, setReport] = useState<GrowthReport | null>(null);
  const [status, setStatus] = useState('');
  const [counter, setCounter] = useState(0);
  const refresh = () => setCounter(value => value + 1);
  useEffect(() => {
    let current = true;
    setReport(null);
    setStatus('Consultando…');
    api.report(from, to).then(data => {
      if (current) { setReport(data); setStatus(''); }
    }).catch(() => { if (current) setStatus('Reporte no disponible para este periodo o entorno.'); });
    return () => { current = false; };
  }, [api, from, to, counter]);
  const social = useMemo(() => (report?.placements ?? []).filter(row =>
    (!campaign || row.campaign === campaign) && (!channel || row.channel === channel) &&
    (!variant || row.variant === variant) && (!quality || row.mature === (quality === 'mature'))),
  [report, campaign, channel, variant, quality]);
  const store = (report?.store ?? []).filter(row => (!platform || row.platform === platform) && (!mode || row.mode === mode));
  const funnel = (report?.store_funnels ?? []).filter(row => (!platform || row.platform === platform) && (!mode || row.mode === mode));
  const providers = (report?.provider_cuts ?? []).filter(row =>
    (!platform || row.platform === platform) && (!campaign || row.campaign === campaign));
  const choices = (field: 'campaign' | 'channel' | 'variant') => [...new Set([
    ...(report?.placements ?? []).map(row => row[field]),
    ...(field === 'campaign' ? (report?.provider_cuts ?? []).map(row => row.campaign) : []),
  ])].sort();
  return <section className="users-card adoption-report" aria-label="Medición y crecimiento">
    <div className="table-toolbar"><div><h2>Medición y crecimiento</h2>
      <p aria-live="polite">{status || (report ? 'Corte ' + new Date(report.as_of).toLocaleString('es-MX', { timeZone: 'America/Mexico_City' }) + ' CDMX' : '')}</p></div>
      <button className="secondary" onClick={refresh}>Actualizar</button>
    </div>
    <div className="report-filters">
      <label>Desde (CDMX)<input type="date" value={from} max={to} onChange={e => e.target.value && setFrom(e.target.value)} /></label>
      <label>Hasta (CDMX)<input type="date" value={to} min={from} onChange={e => e.target.value && setTo(e.target.value)} /></label>
      <Choices title="Plataforma" value={platform} values={['android','ios']} all="Todas" onChange={setPlatform} />
      <Choices title="Campaña" value={campaign} values={choices('campaign')} all="Todas" onChange={setCampaign} />
      <Choices title="Canal" value={channel} values={choices('channel')} all="Todos" onChange={setChannel} />
      <Choices title="Variante" value={variant} values={choices('variant')} all="Todas" onChange={setVariant} />
      <Choices title="Seguimiento social" value={quality} values={['mature','recent']} all="Todo" onChange={setQuality} />
    </div>
    <details open><summary>Registrar una publicación, comentario o mensaje</summary>
      <p>Guarda como preparado para obtener el enlace. Marca el envío cuando ocurra y registra su fecha real. Copiar el enlace deja el contacto preparado.</p>
      {selected && <button type="button" className="secondary" onClick={() => setSelected(null)}>Nueva colocación</button>}
      <PlacementEditor key={selected?.token ?? 'new'} api={api} selected={selected} onSaved={refresh} />
      {selected?.experiment_id === 'social_v1' && <p>Campaña agregada de App Store <code>{selected.apple_campaign}</code></p>}
      {social.length > 0 && <ul>{social.map(row => <li key={row.token}>
        <button type="button" className="secondary" onClick={() => setSelected(row)}>{label(row.status)} · {row.campaign} · {row.variant} · {row.token.slice(-8)}</button>
      </li>)}</ul>}
    </details>
    {report && <>
      <section aria-label="Captación social">
        <h2>Captación social</h2>
        <p>El denominador incluye contactos realizados con cero resultados. La fecha de contacto define la cohorte. Android mide resultados asociados a fuente retenida. Las activaciones de botón son observables y una redirección de iOS mide una solicitud. Las cifras de App Store agregadas aparecen en los cortes de proveedores.</p>
        <ContactsTable rows={social} platform={platform} trafficAvailable={!!report.traffic_observed_from} />
      </section>
      <section aria-label="Adquisición pagada">
        <h2>Adquisición de adoptantes</h2>
        <p>Cortes agregados por proveedor. El costo usa gasto y conversiones del mismo proveedor, campaña, plataforma y periodo. Un Contact de Meta puede provenir de una cuenta que ya había escrito antes de dar su consentimiento. Los filtros de canal y variante aplican a captación social.</p>
        <ProviderTable rows={providers.filter(row => row.provider !== 'amazon')} />
      </section>
      <section aria-label="Conversión de Tienda">
        <h2>Tienda</h2>
        <Choices title="Modo activo en Tienda" value={mode} values={['adopter','rescuer','unknown']} all="Todos" onChange={setMode} />
        <p>Visitas consentidas. Aprobación forma parte del total. Cuando una visita vio cero resultados, se muestra cuántas abrieron un producto después. La apertura aceptada corresponde al sistema del teléfono.</p>
        {funnel.length ? <div className="table-scroll" tabIndex={0}><table>
          <thead><tr>{['Plataforma','Modo','Entrada','Visitas','Visitas con apertura','Visitas sin resultados','Recuperaron y vieron producto'].map(name => <th key={name} scope="col">{name}</th>)}</tr></thead>
          <tbody>{funnel.map(row => <tr key={[row.platform,row.mode,row.surface].join('|')}>
            <th scope="row">{label(row.platform)}</th><td>{label(row.mode)}</td><td>{label(row.surface)}</td><td>{row.catalog_visits}</td>
            <td>{row.visits_with_accepted} de {row.catalog_visits}</td><td>{row.visits_with_empty}</td><td>{row.empty_visits_with_product}</td>
          </tr>)}</tbody>
        </table></div> : <p>Sin visitas con cobertura para esta selección.</p>}
        {store.length > 0 && <div className="table-scroll" tabIndex={0}><table><thead><tr>
          {['Plataforma','Modo','Entrada','Etapa','Categoría','Producto','ASIN','Eventos','Visitas'].map(name => <th key={name} scope="col">{name}</th>)}
        </tr></thead><tbody>{store.map(row => <tr key={[row.platform,row.mode,row.surface,row.stage,row.category,row.product,row.asin].join('|')}>
          <th scope="row">{label(row.platform)}</th><td>{label(row.mode)}</td><td>{label(row.surface)}</td><td>{label(row.stage)}</td>
          <td>{row.category ? label(row.category) : '—'}</td><td>{row.product ?? '—'}</td><td>{row.asin ?? '—'}</td><td>{row.events}</td><td>{row.visits}</td>
        </tr>)}</tbody></table></div>}
        <h3>Pedidos y comisiones de Amazon</h3>
        <p>El ID de seguimiento agrupa los recorridos. {platform ? 'Selecciona Todas las plataformas para consultar los cortes agregados de Amazon.' : 'Consulta pedidos, envíos y comisiones del corte de Afiliados.'} <a href="https://afiliados.amazon.com.mx/home/reports">Central de Afiliados de Amazon México</a></p>
        <ProviderTable rows={providers.filter(row => row.provider === 'amazon')} />
      </section>
    </>}
    <details><summary>Registrar un corte verificado de proveedor</summary>
      <p>Captura los números del periodo seleccionado con una referencia al comprobante privado. Los cortes de distintos proveedores se leen por separado.</p>
      <EvidenceEditor api={api} from={from} to={to} onSaved={refresh} />
    </details>
  </section>;
}
