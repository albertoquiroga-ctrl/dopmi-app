import test from 'node:test';
import assert from 'node:assert/strict';
import {buildManifest,importSelection,validateListing} from '../../scripts/import-store.mjs';

const {items,sharedImages,excluded} = buildManifest({rightsReference:'Prueba aislada'});
const merchant = 'test';
const amazon = {domain:'www.amazon.com.mx',image_domain:'m.media-amazon.com',enabled:true,
  permission_reviewed:true,rights_reviewed:true,links_reviewed:true,approval_reference:'Prueba aislada'};
const state = products => ({merchants:[{id:merchant,data:amazon}],revision:6,enabled:false,products});
const row = data => ({merchant_id:merchant,data,live:true,history:[{revision:6,data}]});

test('initial import keeps the verified packages, photos, aliases, original affiliate URLs and kit order',()=>{
  assert.equal(new Set(items.map(item=>item.asin)).size,85);
  assert.equal(new Set(items.filter(item=>item.kind==='food').map(item=>item.family_id)).size,38);
  assert.equal(excluded.length,61);
  assert.ok(excluded.every(key=>!items.some(item=>item.key===key)));
  assert.deepEqual(sharedImages,[['nupec-puppy-small-0-2000','nupec-puppy-small-0-8000']]);
  const find = asin => items.find(item=>item.asin===asin);
  assert.deepEqual(find('B0G7LC9T95').pack_kg,[20,12]);
  assert.equal(find('B0G7LC9T95').weight_kg,32);
  assert.equal(find('B0BVP3889G').weight_kg,20);
  assert.deepEqual(find('B0BVP3889G').pack_kg,[]);
  assert.match(find('B0CXYTC8WM').search_alias,/original costal/);
  assert.equal(find('B07NLKSWRD').weight_kg,25);
  assert.equal(find('B00AN6LTEC').brand,"Hill's Prescription Diet");
  assert.equal(find('B00AN6LTEC').external_url,
    'https://www.amazon.com.mx/dp/B00AN6LTEC?&linkCode=ll2&tag=dopmi0b-20&linkId=95ca940339cea6edeb78cdf178cdd3f5&ref_=as_li_ss_tl');
  assert.equal(find('B00AN6LTEC').image_url,'https://m.media-amazon.com/images/I/71Y+c+xuNOL._AC_SL1500_.jpg');
  for(const species of ['dog','cat']) {
    const kit = items.filter(item=>item.kind==='kit' && item.species.includes(species));
    assert.deepEqual(kit.map(item=>item.position),[0,1,2,3]);
    assert.ok(kit.every(item=>!('age' in item || 'weight_kg' in item)));
  }
});

test('preflight rejects unsafe or mismatched destinations even before contacting the database',()=>{
  const {external_url} = items[0];
  for(const change of [
    {asin:'B000000000'}, {image_url:'https://m.media-amazon.com.invalid/images/I/pic.jpg'},
    {external_url:external_url.replace('dopmi0b-20','another-20')},
    {external_url:external_url+'&tag=dopmi0b-20'}, {external_url:external_url+'&next=x'},
    {external_url:external_url.replace('www.amazon.com.mx','amazon.com.mx')},
  ]) assert.throws(()=>validateListing({...items[0],...change}));
});

test('dry run and repeat do not write, publishing a mix of drafts and new items makes one atomic call', async()=>{
  let db = state([{...row(items[0]),live:false,history:[]},row(items[1])]);
  let writes = 0;
  async function rpc(name,args) {
    if(name==='dopmi_admin_store_catalog') return db;
    assert.equal(name,'dopmi_admin_import_store');
    assert.deepEqual(args,{p_items:items,p_revision:6,p_publish:true,p_merchant:merchant});
    writes++;
    db = {...state(items.map(row)),revision:7};
    return {inserted:83,published:84,revision:7};
  }
  const opts = {items,merchant,publish:true};
  assert.deepEqual(await importSelection(rpc,opts),{inserted:83,published:84,revision:6,enabled:false,applied:false});
  assert.equal(writes,0);
  assert.equal((await importSelection(rpc,{...opts,apply:true})).revision,7);
  assert.equal((await importSelection(rpc,{...opts,apply:true})).applied,false);
  assert.equal(writes,1);
});

test('preflight blocks edits, withdrawals, duplicate ASIN and undocumented rights without writing',async()=>{
  const live = row(items[0]);
  const rpc = products => async name => {
    assert.equal(name,'dopmi_admin_store_catalog');
    return state(products);
  };
  for (const change of [{live:false},{data:{...items[0],position:3}},{merchant_id:'elsewhere'},
    {data:{...items[0],key:'new-key'}},{history:[{data:items[1]}]}]) {
    await assert.rejects(importSelection(rpc([{...live,...change}]),{merchant,items,apply:true,publish:true}),/Conciliar/);
  }
  await assert.rejects(importSelection(rpc([]),{merchant,items:buildManifest().items,apply:true,publish:true}),/imágenes/);
});

test('successful receipt alone cannot pass the post-import check',async()=>{
  const rpc = async name=>name==='dopmi_admin_store_catalog' ? state([]) : {inserted:85,published:0,revision:6};
  await assert.rejects(importSelection(rpc,{merchant,items,apply:true}),/resultado cambió/);
});
