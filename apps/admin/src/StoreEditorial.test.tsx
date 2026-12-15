import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import StoreCatalog, { createStoreCatalogApi, type StoreRow, type StoreState } from './StoreCatalog';
import { articleError, newArticle } from './storeEditorial';

const merchant = {
  id: 'merchant', version: 1,
  data: { name: 'Amazon México', domain: 'www.amazon.com.mx', image_domain: 'm.media-amazon.com', enabled: true },
};
const link = 'https://www.amazon.com.mx/dp/B0TEST0001?&linkCode=ll2&tag=dopmi0b-20&linkId=synthetic&ref_=as_li_ss_tl';
const food = {
  kind: 'food', key: 'adult-32', name: 'Adulto', brand: 'Alimento TEST', species: 'dog',
  age: 'all', size: 'medium', sizes: ['medium', 'large'], pack_kg: [20, 12], weight_kg: 32,
  family_id: 'adult', family_name: 'Adulto', presentation: '20 + 12 kg', position: 0,
  search_alias: 'paquete', asin: 'B0TEST0001', image_url: 'https://m.media-amazon.com/images/I/test.jpg',
  image_rights_reference: 'Evidencia TEST', external_url: link,
};
const product: StoreRow = {
  id: 'product', merchant_id: merchant.id, version: 5, live: true, data: food,
  history: [{ revision: 7, data: { ...food, search_alias: 'combo' } }],
};
const snapshot: StoreState = {
  enabled: true, revision: 8, legacy_enabled: false, merchants: [merchant], products: [product],
};

async function editor() {
  const api = {
    list: vi.fn().mockResolvedValue(snapshot), save: vi.fn().mockResolvedValue({ id: 'product', version: 6 }),
    publish: vi.fn().mockResolvedValue(9), remove: vi.fn(),
  };
  render(<StoreCatalog api={api}/>);
  fireEvent.click(await screen.findByRole('button', { name: /Alimento TEST/ }));
  return api;
}
const click = (name: string) => fireEvent.click(screen.getByRole('button', { name }));
const input = (name: string, value: string) => fireEvent.change(screen.getByLabelText(name), { target: { value } });

describe('Amazon México', () => {
  it('guards the exact ASIN, the original affiliate query and the two bag weights', () => {
    expect(articleError(food, true)).toBeUndefined();
    for (const external_url of [link + '&tag=dopmi0b-20', link + '&next=url', link.replace('TEST', 'TE5T'),
      link.replace('https:', 'http:'), link.replace('dopmi0b-20', 'other'), link.replace('ll2', 'll%32')]) {
      expect(articleError({ ...food, external_url }, false)).toBeTruthy();
    }
    expect(articleError({ ...food, pack_kg: [20, 11] }, true)).toMatch(/peso/);
    expect(articleError({ ...food, image_rights_reference: '' }, false)).toBeUndefined();
    expect(articleError({ ...food, image_rights_reference: '' }, true)).toMatch(/autorización/);
  });

  it('saves a draft before publishing, sends versions and never opens the commercial link', async () => {
    const api = await editor();
    expect(screen.queryByRole('link')).not.toBeInTheDocument();
    expect(screen.getByLabelText('Costal 2 en kg')).toHaveValue(12);
    input('Alias de búsqueda', 'dos costales');
    expect(screen.getByRole('button', { name: 'Publicar ficha' })).toBeDisabled();
    const stored = { ...product, version: 6, data: { ...food, search_alias: 'dos costales' } };
    api.list.mockResolvedValueOnce({ ...snapshot, products: [stored] });
    click('Guardar borrador');
    await screen.findByText(/Borrador guardado/);
    expect(api.save).toHaveBeenCalledWith('product', expect.objectContaining({ version: 5, data: stored.data }));
    expect(api.publish).not.toHaveBeenCalled();
    api.list.mockResolvedValueOnce({ ...snapshot, revision: 9, products: [{ ...stored, version: 7 }] });
    click('Publicar ficha');
    expect(await screen.findByRole('status')).toHaveTextContent('Ficha publicada · Revisión 9');
    expect(api.publish).toHaveBeenCalledWith(stored, 8, true);
  });

  it('withdraws without deleting and only restores history to the draft', async () => {
    const api = await editor();
    vi.spyOn(window, 'confirm').mockReturnValueOnce(true);
    api.list.mockResolvedValueOnce({ ...snapshot, revision: 9, products: [{ ...product, version: 6, live: false }] });
    click('Retirar ficha');
    await screen.findByText(/Ficha retirada/);
    expect(api.remove).not.toHaveBeenCalled();
    expect(api.publish).toHaveBeenCalledWith(product, 8, false);
    click('Recuperar revisión 7');
    expect(screen.getByLabelText('Alias de búsqueda')).toHaveValue('combo');
    expect(screen.getByRole('button', { name: 'Publicar ficha' })).toBeDisabled();
    expect(api.publish).toHaveBeenCalledTimes(1);
    expect(api.save).not.toHaveBeenCalled();
    vi.restoreAllMocks();
  });

  it('cannot publish a draft that changed immediately after the save', async () => {
    const api = await editor();
    api.list.mockResolvedValueOnce({ ...snapshot, products: [{ ...product, version: 7 }] });
    input('Alias de búsqueda', 'nuevo');
    click('Guardar borrador');
    expect(await screen.findByRole('alert')).toHaveTextContent('volvió a cambiar');
    expect(screen.getByRole('button', { name: 'Publicar ficha' })).toBeDisabled();
  });

  it('preserves work on a conflict and never retries against a newer version', async () => {
    const api = await editor();
    api.save.mockRejectedValueOnce({ code: '40001', message: 'El registro cambió.' });
    input('Alias de búsqueda', 'mi cambio');
    click('Guardar borrador');
    expect(await screen.findByRole('alert')).toHaveTextContent('El registro cambió');
    expect(screen.getByLabelText('Alias de búsqueda')).toHaveValue('mi cambio');
    expect(api.list).toHaveBeenCalledTimes(1);
  });

  it('keeps the family but requires independent variant assets and identity', async () => {
    await editor();
    click('Nueva variante');
    expect(screen.getByLabelText('Clave de familia')).toHaveValue('adult');
    expect(screen.getByLabelText('ASIN')).toHaveValue('');
    expect(screen.getByLabelText('URL de imagen')).toHaveValue('');
    expect(screen.getByLabelText('Peso total en kg')).toHaveValue(null);
    expect(screen.getByLabelText('Enlace completo de SiteStripe')).toHaveValue('');
    expect(screen.queryByRole('button', { name: 'Publicar ficha' })).not.toBeInTheDocument();
  });

  it('creates an accessory for both kits without any food metadata', async () => {
    const api = await editor();
    click('Artículo de kit');
    expect(screen.queryByLabelText('Peso total en kg')).not.toBeInTheDocument();
    fireEvent.click(screen.getByLabelText('Gato'));
    input('Marca', 'TEST');
    input('Nombre', 'Plato');
    input('Presentación', 'Una pieza');
    input('ASIN', 'B0TEST0002');
    input('URL de imagen', food.image_url);
    input('Enlace completo de SiteStripe', link.replace('0001', '0002'));
    api.list.mockResolvedValueOnce({ ...snapshot, products: [{ ...product, version: 6 }] });
    click('Guardar borrador');
    await screen.findByText(/Borrador guardado/);
    const payload = api.save.mock.calls[0][1].data;
    expect(payload).toMatchObject({ kind: 'kit', species: ['dog', 'cat'], key: expect.stringMatching(/^kit-/) });
    for (const field of ['age', 'size', 'sizes', 'weight_kg', 'pack_kg', 'published']) {
      expect(payload).not.toHaveProperty(field);
    }
  });

  it('maps draft, publication and withdrawal to the authorized RPC arguments', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: 9, error: null });
    const api = createStoreCatalogApi({ rpc } as unknown as SupabaseClient);
    await api.save('product', product);
    expect(rpc).toHaveBeenCalledWith('dopmi_admin_save_store', {
      entity: 'product', item_id: 'product', expected_version: 5, payload: food, merchant: 'merchant',
    });
    await api.publish!(product, 8, false);
    expect(rpc).toHaveBeenCalledWith('dopmi_admin_publish_store', {
      p_id: 'product', p_version: 5, p_revision: 8, p_publish: false,
    });
    expect(newArticle('food').data.key).not.toEqual(newArticle('food').data.key);
  });
});
