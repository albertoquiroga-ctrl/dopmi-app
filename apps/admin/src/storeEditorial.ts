import type { SupabaseClient } from '@supabase/supabase-js';

export type StoreData = Record<string, string | number | boolean | string[] | number[] | null>;
export type StoreRow = {
  id: string;
  version: number;
  merchant_id?: string;
  data: StoreData;
  live?: boolean;
  history?: { revision: number; data: StoreData }[];
};
export type StoreState = {
  enabled: boolean;
  legacy_enabled?: boolean;
  revision?: number;
  merchants: StoreRow[];
  products: StoreRow[];
};
type Entity = 'merchant' | 'product';
export type StoreCatalogApi = {
  list(): Promise<StoreState>;
  save(entity: Entity, row: StoreRow): Promise<unknown>;
  remove(entity: Entity, row: StoreRow): Promise<void>;
  publish?(row: StoreRow, revision: number, publish: boolean): Promise<number>;
};

export function createStoreCatalogApi(client: SupabaseClient): StoreCatalogApi {
  return {
    async list() {
      const { data, error } = await client.rpc('dopmi_admin_store_catalog');
      if (error) throw error;
      return data;
    },
    async save(entity, row) {
      const { data, error } = await client.rpc('dopmi_admin_save_store', {
        entity, item_id: row.id || null, expected_version: row.version,
        payload: row.data, merchant: row.merchant_id || null,
      });
      if (error) throw error;
      return data;
    },
    async remove(entity, row) {
      const { error } = await client.rpc('dopmi_admin_delete_store', {
        entity, item_id: row.id, expected_version: row.version,
      });
      if (error) throw error;
    },
    async publish(row, revision, publish) {
      const { data, error } = await client.rpc('dopmi_admin_publish_store', {
        p_id: row.id, p_version: row.version, p_revision: revision, p_publish: publish,
      });
      if (error) throw error;
      return data;
    },
  };
}

export const merchantDefaults = {
  name: '', domain: '', image_domain: '', enabled: false, permission_reviewed: false,
  rights_reviewed: false, links_reviewed: false, approval_reference: '',
};
export const legacyDefaults = {
  name: '', brand: '', species: 'dog', age: 'adult', size: 'small', weight_kg: 1,
  position: 0, image_url: '', image_rights_reference: '', external_url: '', published: false,
};

export function newArticle(kind: 'food' | 'kit', merchant_id?: string, source?: StoreRow): StoreRow {
  const id = crypto.randomUUID();
  const data: StoreData = {
    kind, key: kind + '-' + id, name: '', brand: '', presentation: '', position: 0,
    asin: '', image_url: '', image_rights_reference: '', external_url: '',
  };
  if (kind === 'kit') data.species = ['dog'];
  else {
    Object.assign(data, {
      species: 'dog', age: 'adult', size: 'medium', sizes: ['medium'],
      weight_kg: '', pack_kg: [], family_id: '', family_name: '', flavor: '', search_alias: '',
    });
    // Only family metadata may be reused. Every variant needs its own photo and destination.
    if (source) {
      for (const field of ['name', 'brand', 'family_id', 'family_name', 'age', 'species', 'size', 'sizes']) {
        data[field] = source.data[field] ?? data[field];
      }
    }
  }
  return { id, version: 0, merchant_id, data };
}

export function amazonPhoto(value: string) {
  return /^https:\/\/m\.media-amazon\.com\/images\/I\/[A-Za-z0-9._+\-]+\.(jpg|png|webp)$/.test(value);
}

// Check the supplied SiteStripe query without reconstructing the original link.
function destinationError(asin: string, link: string) {
  if (!/^[A-Z0-9]{10}$/.test(asin)) return 'El ASIN requiere 10 letras mayúsculas o números.';
  const match = /^https:\/\/www\.amazon\.com\.mx\/dp\/([A-Z0-9]{10})\?&?(.+)$/.exec(link);
  if (!match) return 'Usa el enlace completo de SiteStripe para Amazon México con la ruta /dp/ASIN.';
  if (match[1] !== asin) return 'El ASIN del enlace no coincide con esta presentación.';
  const fields = match[2].split('&');
  const params = new URLSearchParams(match[2]);
  if (params.get('tag') !== 'dopmi0b-20') return 'El enlace debe llevar la etiqueta de afiliado dopmi0b-20.';
  if (!fields.every(pair => /^(linkCode|tag|linkId|ref_|th)=[A-Za-z0-9_-]+$/.test(pair))
    || fields.length !== new Set(params.keys()).size
    || !['linkCode', 'tag', 'linkId', 'ref_'].every(key => params.has(key))
    || (params.get('th') ?? '1') !== '1') {
    return 'Revisa los parámetros de SiteStripe. Pega el enlace completo sin modificarlo.';
  }
}

export function articleError(item: StoreData, publishing: boolean) {
  const problem = destinationError(String(item.asin), String(item.external_url));
  if (problem) return problem;
  if (!amazonPhoto(String(item.image_url))) return 'Usa la URL HTTPS de la imagen en m.media-amazon.com para este ASIN.';
  if (publishing && String(item.image_rights_reference ?? '').trim().length < 10) {
    return 'Registra la autorización de la imagen con al menos 10 caracteres.';
  }
  if (item.kind === 'kit') {
    if (!Array.isArray(item.species) || !item.species.length) return 'Selecciona al menos un kit.';
  } else {
    if (!!item.family_name !== !!item.family_id) return 'Completa tanto la clave como el nombre de la familia.';
    if (Number(item.weight_kg) <= 0) return 'Indica un peso total mayor a cero.';
    const parts = item.pack_kg as number[];
    if (parts.length && (parts.length !== 2 || parts.some(n => n <= 0)
      || Math.abs(parts.reduce((sum, n) => sum + n, 0) - Number(item.weight_kg)) > 0.000001)) {
      return 'La suma de los costales debe coincidir con el peso total.';
    }
  }
}

export function isArticle(row: StoreRow) {
  return row.data.kind === 'food' || row.data.kind === 'kit';
}

export function draftRow(row: StoreRow) {
  const data = { ...row.data };
  if (data.kind === 'food') {
    for (const key of ['family_name', 'family_id', 'flavor', 'search_alias']) {
      if (!String(data[key] ?? '').trim()) delete data[key];
    }
  }
  return { ...row, data };
}
