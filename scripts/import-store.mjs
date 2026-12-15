// One-time importer for the bundled selection at the audited cut. Never a client fallback.
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {isDeepStrictEqual, parseArgs} from 'node:util';
import {exactMerchantUrl} from '../supabase/functions/_shared/store-catalog.mjs';

const source = '374d2874ef41fa85d623dd0745bd4ceb59e98ef1';
const fixture = name => readFileSync(new URL('../apps/mobile/lib/features/store/' + name + '.dart', import.meta.url), 'utf8');
function check(condition, message) {
  if (!condition) throw new Error(message);
}

// Strictly parse the three fixture formats at this cut without evaluating Dart.
function field(block, name) {
  const value = block.match(new RegExp('^\\s*' + name + ': ([\'"])(.*?)\\1,', 'm'))?.[2];
  check(value, 'No se encontró el campo ' + name);
  return value;
}

function combinations() {
  const variants = new Map();
  for (const [,block] of fixture('store_review_catalog').matchAll(/\.\.\._family\((.*?)\n  \),/gs)) {
    const family_id = field(block,'id');
    const name = field(block,'name');
    const brand = field(block,'brand');
    const species = field(block,'species');
    const age = block.includes('age: storeAllLifeStages,') ? 'all' : field(block,'age');
    const search_alias = block.includes('searchAlias:') ? 'croquetas ' + field(block,'searchAlias') : 'croquetas';
    const sizes = [...(block.match(/sizes: \[(.*?)\]/)?.[1] ?? '').matchAll(/'([^']+)'/g)].map(m => m[1]);
    const pack = name.match(/(\d+) \+ (\d+) kg/);
    const pack_kg = pack ? [Number(pack[1]),Number(pack[2])] : [];
    const recipes = [...block.matchAll(/\((?:'([^']+)'|null), \[([\d., ]+)\]\),/g)];
    for (const [index,[,flavor,weights]] of recipes.entries()) {
      for (const weight_kg of weights.split(',').map(Number)) {
        const grams = Math.round(weight_kg * 1000);
        const key = family_id + '-' + index + '-' + grams;
        check(!variants.has(key) && grams > 0, 'Combinación inválida ' + key);
        check(!pack || pack_kg[0] + pack_kg[1] === weight_kg, 'Composición incorrecta en ' + key);
        const presentation = pack?.[0] ?? (grams < 1000 ? grams + ' g' : weight_kg + ' kg');
        variants.set(key, {kind:'food', key, family_id, family_name:name, name, brand, species, age,
          sizes, size:sizes[0] ?? 'medium', ...(flavor ? {flavor} : {}), weight_kg, presentation, pack_kg,
          search_alias, position:0});
      }
    }
  }
  return variants;
}

export function validateListing({key,asin,image_url,external_url}) {
  check(exactMerchantUrl(image_url,'m.media-amazon.com') &&
    /^https:\/\/m\.media-amazon\.com\/images\/I\/[A-Za-z0-9._+-]+\.(jpg|png|webp)$/.test(image_url),
    'Imagen inválida en ' + key);
  const [prefix,query] = external_url.split('?');
  check(exactMerchantUrl(external_url,'www.amazon.com.mx') && external_url === prefix + '?' + query &&
    /^[A-Z0-9]{10}$/.test(asin) && prefix === 'https://www.amazon.com.mx/dp/' + asin,
    'Destino o ASIN inválido en ' + key);
  const fields = new Map();
  for (const token of query.replace(/^&/,'').split('&')) {
    const [name,value] = token.split('=');
    check(/^(th|linkCode|linkId|tag|ref_)=[A-Za-z0-9_-]+$/.test(token) && !fields.has(name),
      'Parámetro de afiliado inválido en ' + key);
    fields.set(name,value);
  }
  check(['linkCode','linkId','ref_'].every(name => fields.has(name)) &&
    fields.get('tag') === 'dopmi0b-20' && (fields.get('th') ?? '1') === '1', 'Revisa SiteStripe en ' + key);
}

export function buildManifest({rightsReference = ''} = {}) {
  const variants = combinations();
  const items = [];
  const images = new Map();
  const listing = /StoreReviewAmazonListing\(\s*'([^']+)',\s*'([^']+)',\s*productUrl:\s*'([^']+)',\s*\)/;
  function add(item,block) {
    const [,asin,image_url,external_url] = block.match(listing) ?? [];
    const data = {...item, asin, image_url, external_url};
    validateListing(data);
    images.set(image_url, [...(images.get(image_url) ?? []), item.key]);
    items.push(data);
  }
  for (const [,key,block] of fixture('store_review_amazon_listings').matchAll(/'([^']+)': (StoreReviewAmazonListing\(.*?\n  \)),/gs)) {
    check(variants.has(key),'No hay variante para ' + key);
    add(variants.get(key),block);
  }
  const foods = items.length;
  const families = new Set(items.map(item => item.family_id)).size;
  const kitCounts = {dog:0,cat:0};
  for (const [,block] of fixture('store_kit_item').matchAll(/\n  StoreKitItem\((.*?)\n  \),/gs)) {
    const species = block.match(/species: \{'(dog|cat)'\}/)?.[1];
    const key = field(block,'id');
    check(species && key.startsWith('kit-'),'Accesorio inválido ' + key);
    add({kind:'kit',key,name:field(block,'name'),brand:field(block,'brand'),presentation:field(block,'presentation'),
      species:[species],position:kitCounts[species]++},block);
  }
  const keys = new Set(items.map(item => item.key));
  const excluded = [...variants.keys()].filter(key => !keys.has(key));
  check(variants.size === 138 && excluded.length === 61 && foods === 77 && families === 38 &&
    kitCounts.dog === 4 && kitCounts.cat === 4 && keys.size === 85 &&
    new Set(items.map(item => item.asin)).size === 85, 'Inventario incompleto o duplicado. Revisa el corte ' + source);
  const sha256 = createHash('sha256').update(JSON.stringify(items)).digest('hex');
  check(sha256 === '6211ed6fdef41a63caee82c9908169802f8c0546dabe3e6cb9fce69827b260ba',
    'El contenido ya no corresponde al corte ' + source);
  const sharedImages = [...images.values()].filter(group => group.length > 1);
  return {source,sha256,foods,families,kitCounts,sharedImages,excluded,
    items:items.map(item => ({...item,image_rights_reference:rightsReference}))};
}

function compare(state,merchant,items,publish) {
  check(Number.isSafeInteger(state.revision) && Array.isArray(state.products), 'Se requiere el contrato administrativo actualizado');
  const shop = state.merchants.find(row => row.id === merchant)?.data;
  check(shop?.domain === 'www.amazon.com.mx' && shop.image_domain === 'm.media-amazon.com',
    'Selecciona el comercio Amazon México y verifica los dominios');
  if (publish) {
    check(shop.enabled && shop.permission_reviewed && shop.rights_reviewed && shop.links_reviewed &&
      shop.approval_reference?.trim().length >= 10, 'Falta autorización del comercio');
    check(items.every(item => item.image_rights_reference?.trim().length >= 10), 'Falta autorización de las imágenes');
  }
  const conflicts = [];
  let inserted = 0, published = 0;
  for (const item of items) {
    const row = state.products.find(row => row.data.key === item.key);
    const duplicate = state.products.some(other => other.data.key !== item.key &&
      (other.data.asin === item.asin || (other.live && other.history[0].data.asin === item.asin)));
    if (duplicate) conflicts.push(item.key + ' (ASIN en otra ficha)');
    else if (!row) {
      inserted++;
      if (publish) published++;
    } else if (row.merchant_id !== merchant || !isDeepStrictEqual(row.data,item)) {
      conflicts.push(item.key + ' (edición existente)');
    } else if (row.live) {
      if (!isDeepStrictEqual(row.history[0]?.data,item)) conflicts.push(item.key + ' (publicación distinta)');
    } else if (row.history.length) conflicts.push(item.key + ' (retirada)');
    else if (publish) published++;
  }
  check(!conflicts.length,'Conciliar antes de importar: ' + conflicts.join(', '));
  return {inserted,published};
}

export async function importSelection(rpc,{merchant,items,publish=false,apply=false}) {
  const list = () => rpc('dopmi_admin_store_catalog',{});
  const before = await list();
  const planned = compare(before,merchant,items,publish);
  const plan = {revision:before.revision,enabled:before.enabled,...planned};
  if (!apply || !(planned.inserted || planned.published)) return {...plan,applied:false};
  const receipt = await rpc('dopmi_admin_import_store',{
    p_merchant:merchant,p_items:items,p_revision:before.revision,p_publish:publish,
  });
  const after = await list();
  const remaining = compare(after,merchant,items,publish);
  check(!remaining.inserted && !remaining.published &&
    receipt.revision === after.revision && receipt.revision === before.revision + Number(planned.published > 0) &&
    receipt.inserted === planned.inserted && receipt.published === planned.published && before.enabled === after.enabled,
    'El resultado cambió. Relee el catálogo antes de volver a importar');
  return {...receipt,enabled:after.enabled,applied:true};
}

function client(project) {
  const {SUPABASE_PUBLISHABLE_KEY:key,DOPMI_ADMIN_ACCESS_TOKEN:session} = process.env;
  function role(token) {
    try { return JSON.parse(Buffer.from(token.split('.')[1],'base64url')).role; }
    catch { return null; }
  }
  check(key?.startsWith('sb_publishable_') || role(key) === 'anon','Falta una clave pública de Supabase');
  check(role(session) === 'authenticated','Falta la sesión de una cuenta administradora');
  return async (name,args) => {
    const res = await fetch('https://' + project + '.supabase.co/rest/v1/rpc/' + name,{
      method:'POST',redirect:'error',signal:AbortSignal.timeout(90_000),
      headers:{apikey:key,Authorization:'Bearer ' + session,'Content-Type':'application/json'},
      body:JSON.stringify(args),
    });
    if (!res.ok) throw new Error(name + ' HTTP ' + res.status + '. Revisa permisos, datos y revisión antes de reintentar.');
    return res.json();
  };
}

async function main() {
  const {values:options} = parseArgs({options:{
    manifest:{type:'boolean'},remote:{type:'string'},merchant:{type:'string'},
    apply:{type:'boolean'},publish:{type:'boolean'},
  }});
  const {items,excluded,...summary} = buildManifest({
    rightsReference: options.remote ? (process.env.DOPMI_STORE_IMAGE_RIGHTS_REFERENCE ?? '').trim() : '',
  });
  if (!options.remote) {
    check(!options.apply && !options.publish && !options.merchant,'Selecciona --remote test o --remote prod');
    console.log(JSON.stringify(options.manifest ? {...summary,excluded,items} : {...summary,excluded:excluded.length},null,2));
    return;
  }
  check(!options.manifest && ['test','prod'].includes(options.remote) && options.merchant,
    'Usa --remote test|prod --merchant UUID [--publish] [--apply]');
  const project = options.remote === 'test' ? 'ohqxranynackjignryep' : 'ysaoeuidcvgtlmphmeyb';
  console.log({...summary,project});
  console.log(await importSelection(client(project),{...options,items}));
}

if (import.meta.main) main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
