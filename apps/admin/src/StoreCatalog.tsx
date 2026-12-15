import { useEffect, useState } from 'react';
import StoreFields from './StoreFields';
import {
  articleError, draftRow, isArticle, legacyDefaults, merchantDefaults, newArticle,
  type StoreCatalogApi, type StoreRow, type StoreState,
} from './storeEditorial';
import './storeCatalog.css';

export { createStoreCatalogApi } from './storeEditorial';
export type { StoreCatalogApi, StoreRow, StoreState } from './storeEditorial';

const blankMerchant = () => ({ id: crypto.randomUUID(), version: 0, data: { ...merchantDefaults } });
const blankProduct = (merchant_id?: string) =>
  ({ id: crypto.randomUUID(), version: 0, merchant_id, data: { ...legacyDefaults } });

function status(item: StoreRow) {
  if (!isArticle(item)) return 'Anterior';
  if (item.live) return 'Publicada';
  return item.history?.length ? 'Retirada' : 'Borrador';
}

export default function StoreCatalog({ api }: { api: StoreCatalogApi }) {
  const [state, setState] = useState<StoreState>();
  const [row, setRow] = useState<StoreRow>(blankMerchant);
  const [merchant, setMerchant] = useState(true);
  const [dirty, setDirty] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');
  const [query, setQuery] = useState('');
  const article = isArticle(row);
  const revision = state?.revision;
  const v2 = revision !== undefined && !!api.publish;
  const amazon = state?.merchants.find(m => m.data.domain === 'www.amazon.com.mx' &&
    m.data.image_domain === 'm.media-amazon.com');
  const products = state?.products.filter(p =>
    [p.data.name, p.data.presentation, p.data.key, p.data.brand, p.data.asin, p.data.search_alias,
      p.data.family_id, p.data.family_name, p.data.flavor, status(p)]
      .join(' ').toLocaleLowerCase('es-MX').includes(query.trim().toLocaleLowerCase('es-MX')));

  useEffect(() => {
    let active = true;
    api.list().then(value => { if (active) setState(value); })
      .catch(() => { if (active) setError('No pudimos cargar el catálogo.'); });
    return () => { active = false; };
  }, [api]);

  function select(item: StoreRow, isMerchant = false) {
    if (dirty && !window.confirm('¿Descartar los cambios que todavía no guardaste?')) return;
    setMerchant(isMerchant);
    setRow(item);
    setDirty(false);
    setError('');
    setNotice('');
  }

  function change(item: StoreRow) {
    setRow(item);
    setDirty(true);
    setNotice('');
    setError('');
  }

  async function mutate(action: 'save' | 'remove' | 'publish' | 'withdraw' | 'refresh') {
    if (busy) return;
    if (action === 'refresh' && dirty && !window.confirm('¿Descartar tus cambios y cargar la última edición?')) return;
    if (action === 'remove' && !window.confirm('¿Eliminar este registro?')) return;
    if (action === 'withdraw' && !window.confirm('¿Retirar la ficha publicada y bloquear el enlace en las apps compatibles?')) return;
    setBusy(true);
    setError('');
    setNotice('');
    let confirmed = false;
    let message = '';
    const entity = merchant ? 'merchant' : 'product';
    let id = row.id;
    let expected: number | undefined;
    try {
      if (article && (action === 'save' || action === 'publish')) {
        const problem = articleError(row.data, action === 'publish');
        if (problem) throw new Error(problem);
      }
      if (action === 'save') {
        const payload = article ? draftRow(row) : row;
        const result = await api.save(entity, payload);
        if (result && typeof result === 'object' && 'id' in result && 'version' in result
          && typeof result.id === 'string' && typeof result.version === 'number') {
          id = result.id;
          expected = result.version;
          setRow({ ...payload, id, version: result.version });
        }
        message = article ? 'Borrador guardado. Revisa la ficha antes de publicarla.' : 'Cambios guardados.';
      } else if (action === 'remove') {
        await api.remove(entity, row);
        message = 'Registro eliminado.';
      } else if (action !== 'refresh') {
        if (dirty || !api.publish || revision === undefined) throw new Error('Actualiza la lista antes de publicar.');
        const next = await api.publish(row, revision, action === 'publish');
        expected = row.version + 1;
        message = (action === 'publish' ? 'Ficha publicada' : 'Ficha retirada') + ' · Revisión ' + next + '.';
      }
      confirmed = action !== 'refresh';
      const value = await api.list();
      setState(value);
      const current = (merchant ? value.merchants : value.products).find(item => item.id === id);
      if (article && expected !== undefined && current?.version !== expected) {
        setDirty(true);
        setError('La ficha volvió a cambiar después de guardar. Actualiza la lista y revisa la nueva versión.');
        return;
      }
      setRow(current ?? blankMerchant());
      if (!current) setMerchant(true);
      setDirty(false);
      setNotice(message);
    } catch (e) {
      setError(confirmed
        ? 'Los cambios se guardaron, pero no pudimos actualizar la lista. Actualiza antes de continuar.'
        : e && typeof e === 'object' && 'message' in e ? String(e.message) : 'No pudimos completar la operación.');
    } finally {
      setBusy(false);
    }
  }

  return <section className="store-catalog" aria-label="Catálogo editorial de Tienda">
    <div className="store-head">
      <div>
        <h1>Tienda</h1>
        <p>{state?.enabled ? 'Tienda pública habilitada.' : 'Tienda oculta al público.'}
          {v2 && <> Revisión {revision} de Amazon México.</>}</p>
        {v2 && <p className="muted">Catálogo anterior {state?.legacy_enabled ? 'habilitado' : 'deshabilitado'}.
          La visibilidad en Dopmi es independiente de las existencias en Amazon.</p>}
      </div>
      <button className="secondary" disabled={busy} onClick={() => void mutate('refresh')}>Actualizar lista</button>
    </div>
    <div className="store-layout">
      <div className="store-inventory">
        <h2>Comercios</h2>
        {state?.merchants.map(item => <button className="store-item" key={item.id}
          aria-pressed={item.id === row.id} disabled={busy}
          onClick={() => select(item, true)}>{String(item.data.name)}
          <small>{item.data.enabled ? 'Habilitado' : 'Deshabilitado'}</small></button>)}
        <button className="text-button" disabled={busy} onClick={() => select(blankMerchant(), true)}>Nuevo comercio</button>
        <h2>Productos</h2>
        {v2 ? <>
          <div className="store-actions">
            <button disabled={busy || !amazon} onClick={() => select(newArticle('food', amazon?.id))}>Nuevo alimento</button>
            <button className="secondary" disabled={busy || !amazon}
              onClick={() => select(newArticle('kit', amazon?.id))}>Artículo de kit</button>
          </div>
          {!amazon && <p className="muted">Registra Amazon México con los dominios www.amazon.com.mx y m.media-amazon.com para agregar fichas.</p>}
        </> : <button disabled={busy || !state?.merchants.length}
          onClick={() => select(blankProduct(state?.merchants[0]?.id))}>Nuevo producto</button>}
        <input type="search" aria-label="Buscar productos" placeholder="Marca, familia o ASIN"
          value={query} onChange={e => setQuery(e.target.value)}/>
        <small>{products?.length ?? 0} de {state?.products.length ?? 0} fichas</small>
        <div className="store-results">
          {products?.map(item => <button className="store-item" key={item.id}
            aria-pressed={item.id === row.id} disabled={busy} onClick={() => select(item)}>
            {item.data.brand} {item.data.name}
            <small>{[item.data.flavor, item.data.presentation].filter(Boolean).join(' · ')}</small>
            <small>{[status(item), item.data.asin].filter(Boolean).join(' · ')}</small>
          </button>)}
        </div>
        {v2 && state?.legacy_enabled && <button className="text-button" disabled={busy || !state.merchants.length}
          onClick={() => select(blankProduct(state.merchants[0]?.id))}>Nuevo producto del catálogo anterior</button>}
      </div>
      <form onSubmit={event => { event.preventDefault(); void mutate('save'); }}>
        <fieldset disabled={busy}>
          <legend>{merchant ? 'Editar comercio' : article ? 'Editar ficha de Amazon' : 'Editar producto del catálogo anterior'}</legend>
          {article && <div className="store-head">
            <p>{status(row)} · Versión {row.version}</p>
            {row.data.kind === 'food' && row.data.family_id && row.version > 0 &&
              <button className="text-button" type="button" disabled={dirty}
                onClick={() => select(newArticle('food', row.merchant_id, row))}>Nueva variante</button>}
          </div>}
          <StoreFields row={row} state={state} merchant={merchant} change={change}/>
          {error && <p className="notice" role="alert">{error}</p>}
          {notice && <p className="store-success" role="status">{notice}</p>}
          {dirty && article && <p className="muted">Guarda el borrador antes de publicar o retirar.</p>}
          <div className="store-actions">
            <button type="submit">{merchant ? 'Guardar comercio' : article ? 'Guardar borrador' : 'Guardar producto'}</button>
            {row.version > 0 && (article ? <>
              <button type="button" className="store-publish" disabled={dirty || !v2}
                onClick={() => void mutate('publish')}>Publicar ficha</button>
              {row.live && <button className="secondary" type="button" disabled={dirty}
                onClick={() => void mutate('withdraw')}>Retirar ficha</button>}
            </> : <button className="secondary" type="button" onClick={() => void mutate('remove')}>
              Eliminar {merchant ? 'comercio' : 'producto'}</button>)}
          </div>
          {article && !!row.history?.length && <details>
            <summary>Historial de publicaciones</summary>
            <p className="muted">Recuperar carga la edición en el formulario. Guárdala y publícala para hacerla visible.</p>
            {row.history.map(entry => <div key={entry.revision} className="store-head">
              <div>Revisión {entry.revision}<small>{entry.data.presentation} · {entry.data.asin}</small></div>
              <button type="button" className="text-button" disabled={dirty}
                onClick={() => change({ ...row, data: entry.data })}>Recuperar revisión {entry.revision}</button>
            </div>)}
          </details>}
        </fieldset>
      </form>
    </div>
  </section>;
}
