import { useState } from 'react';
import { amazonPhoto, isArticle, legacyDefaults, merchantDefaults, type StoreRow, type StoreData, type StoreState } from './storeEditorial';

const labels: Record<string, string> = {
  name: 'Nombre', domain: 'Dominio autorizado', image_domain: 'Dominio autorizado para imágenes (opcional)',
  enabled: 'Comercio habilitado', permission_reviewed: 'Permiso comercial comprobado',
  rights_reviewed: 'Derechos comprobados', links_reviewed: 'Enlaces comprobados',
  approval_reference: 'Referencia de la revisión comercial', brand: 'Marca real', species: 'Especie',
  age: 'Edad', size: 'Tamaño', weight_kg: 'Peso en kg', position: 'Orden editorial',
  image_url: 'URL de imagen', image_rights_reference: 'Referencia de derechos de imagen',
  external_url: 'Enlace exacto al comercio', published: 'Producto publicado',
};
const choices: Record<string, [string, string][]> = {
  species: [['dog', 'Perro'], ['cat', 'Gato']],
  age: [['puppy', 'Cachorro'], ['adult', 'Adulto'], ['senior', 'Senior']],
  size: [['small', 'Chico'], ['medium', 'Mediano'], ['large', 'Grande']],
};

function Preview({ data }: { data: StoreData }) {
  const [failed, setFailed] = useState('');
  const url = String(data.image_url);
  return <section className="store-preview" aria-label="Vista previa del borrador">
    {amazonPhoto(url) && url !== failed
      ? <img src={url} referrerPolicy="no-referrer" alt={String(data.presentation)}
          onError={() => setFailed(url)} />
      : <span>{failed && failed === url ? 'Revisa la foto' : 'Sin foto'}</span>}
    <div>
      <small>Vista previa · Amazon México</small>
      <strong>{data.brand} {data.name || 'Nueva presentación'}</strong>
      <div>{[data.flavor, data.presentation].filter(Boolean).join(' · ')}</div>
      <small>{data.asin || 'ASIN pendiente'}</small>
    </div>
  </section>;
}

export default function StoreFields({ row, state, merchant, change }: {
  row: StoreRow; state?: StoreState; merchant: boolean; change: (value: StoreRow) => void;
}) {
  const d = row.data;
  function patch(values: StoreData) {
    change({ ...row, data: { ...d, ...values } });
  }
  function field(key: string, title = labels[key], required = false, type = 'text') {
    const options = choices[key];
    if (options) {
      const allStages = key === 'age' && isArticle(row);
      return <label key={key}>{title}<select value={String(d[key])}
        onChange={e => {
          const value = e.target.value;
          const sizes = d.sizes as string[];
          if (key === 'size' && sizes?.length && !sizes.includes(value)) patch({ size: value, sizes: [...sizes, value] });
          else patch({ [key]: value });
        }}>
        {options.map(([value, label]) => <option key={value} value={value}>{label}</option>)}
        {allStages && <option value="all">Todas las etapas</option>}
      </select></label>;
    }
    if (type === 'checkbox') return <label key={key} className="store-check">
      <input type="checkbox" checked={!!d[key]} onChange={e => patch({ [key]: e.target.checked })}/>{title}
    </label>;
    return <label key={key}>{title}<input type={type} required={required} value={String(d[key] ?? '')}
      min={type === 'number' ? 0 : undefined} step={key === 'weight_kg' ? 'any' : undefined}
      max={key === 'position' ? 999999 : undefined}
      onChange={e => patch({ [key]: type === 'number' && e.target.value !== '' ? Number(e.target.value) : e.target.value })}/>
    </label>;
  }
  function checks(key: 'species' | 'sizes') {
    const values = d[key] as string[];
    return <fieldset className="store-checks">
      <legend>{key === 'species' ? 'Kits de adopción' : 'Tamaños compatibles'}</legend>
      {(key === 'species' ? choices.species : choices.size).map(([value, name]) =>
        <label key={value} className="store-check"><input type="checkbox" checked={values.includes(value)}
          onChange={e => {
            const next = e.target.checked ? [...values, value] : values.filter(x => x !== value);
            if (key === 'sizes' && next.length && !next.includes(String(d.size))) patch({ sizes: next, size: next[0] });
            else patch({ [key]: next });
          }}/>{name}</label>)}
    </fieldset>;
  }
  const store = !merchant && <label>Comercio<select value={row.merchant_id ?? ''} required
    disabled={isArticle(row) && row.version > 0}
    onChange={e => change({ ...row, merchant_id: e.target.value })}>
    <option disabled value="">Selecciona un comercio</option>
    {state?.merchants.map(item => <option key={item.id} value={item.id}>{String(item.data.name)}</option>)}
  </select></label>;

  if (!isArticle(row)) return <div className="store-fields">
    {store}
    {Object.entries(merchant ? merchantDefaults : legacyDefaults).map(([key, initial]) =>
      field(key, labels[key], false, typeof initial === 'boolean' ? 'checkbox' : typeof initial === 'number' ? 'number' : 'text'))}
  </div>;

  const kit = d.kind === 'kit';
  const parts = d.pack_kg as number[];
  const families = new Map(state?.products.filter(p => p.data.family_id)
    .map(p => [String(p.data.family_id), p.data.family_name]));
  return <>
    <Preview data={d}/>
    <div className="store-fields">
      {store}
      {field('brand', 'Marca', true)}
      {field('name', 'Nombre', true)}
      {field('presentation', 'Presentación', true)}
      {kit ? checks('species') : <>
        {field('species')}
        {field('age', 'Etapa de vida')}
        {field('size', 'Tamaño principal')}
        {checks('sizes')}
        {field('weight_kg', 'Peso total en kg', true, 'number')}
        {field('flavor', 'Sabor')}
        <label className="store-check"><input type="checkbox" checked={parts.length > 0}
          onChange={e => patch({ pack_kg: e.target.checked ? [0, 0] : [] })}/>Paquete de dos costales</label>
        {parts.map((kg, index) => <label key={index}>Costal {index + 1} en kg
          <input type="number" required step="any" min="0" value={kg || ''}
            onChange={e => patch({ pack_kg: parts.map((value, i) => i === index ? Number(e.target.value) : value) })}/>
        </label>)}
        <label>Clave de familia<input list="store-families" value={String(d.family_id ?? '')}
          onChange={e => {
            const id = e.target.value;
            patch({ family_id: id, family_name: families.get(id) ?? (id ? d.family_name ?? '' : '') });
          }}/>
        </label>
        <datalist id="store-families">{[...families].map(([id, name]) =>
            <option key={id} value={id}>{name}</option>)}</datalist>
        {field('family_name', 'Nombre de familia')}
        {field('search_alias', 'Alias de búsqueda')}
      </>}
      {field('position', kit ? 'Posición en el kit' : 'Posición entre pesos iguales', true, 'number')}
    </div>
    <p className="muted">{kit ? 'La posición menor aparece primero en cada kit.' :
      'El peso define el orden. La posición menor aparece primero cuando hay empate.'}</p>
    <div className="store-links">
      {field('asin', 'ASIN', true)}
      {field('external_url', 'Enlace completo de SiteStripe', true, 'url')}
      {field('image_url', 'URL de imagen', true, 'url')}
      {field('image_rights_reference')}
      <small>Clave permanente · {d.key}</small>
    </div>
  </>;
}
