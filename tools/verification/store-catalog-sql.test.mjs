import {PGlite} from '@electric-sql/pglite';
import {readFile,readdir} from 'node:fs/promises';
import test from 'node:test';
import assert from 'node:assert/strict';

const admin='00000000-0000-0000-0000-000000000001';
const reader='00000000-0000-0000-0000-000000000002';
async function database() {
  const db=new PGlite();
  await db.exec(`create role anon; create role authenticated; create schema private; create schema auth;
    create table auth.users(id uuid primary key); insert into auth.users values('${admin}'),('${reader}');
    create function auth.uid() returns uuid language sql as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    create function public.dopmi_is_admin() returns boolean language sql as $$ select auth.uid()='${admin}'::uuid $$;`);
  const dir=new URL('../../supabase/migrations/',import.meta.url);
  let sql='';
  if(process.env.DOPMI_STORE_SQL_FILE) sql=await readFile(process.env.DOPMI_STORE_SQL_FILE,'utf8');
  for(const file of sql?[]:(await readdir(dir)).sort().reverse()) {
    const candidate=await readFile(new URL(file,dir),'utf8');
    if(candidate.includes('create table private.dopmi_store_settings')) {
      sql=candidate.match(/-- BEGIN DOPMI STORE CATALOG([\s\S]*?)-- END DOPMI STORE CATALOG/)?.[1] ?? candidate;
      break;
    }
  }
  assert.ok(sql, 'Store is verified from the tracked migration');
  await db.exec(sql);
  await db.exec(await readFile(new URL('20261215013114_store_amazon_catalog_v2.sql',dir),'utf8'));
  await db.exec(await readFile(new URL('20261215020020_store_singleton_publication.sql',dir),'utf8'));
  return db;
}
async function asUser(db,id) {await db.exec(`reset role; select set_config('request.jwt.claim.sub','${id}',false); set role authenticated;`);}
const merchant={name:'Comercio de prueba',domain:'shop.example',enabled:true,permission_reviewed:true,rights_reviewed:true,links_reviewed:true,approval_reference:'Permiso test documentado'};
const product={name:'Alimento prueba',brand:'Marca real',species:'dog',age:'adult',size:'small',weight_kg:10,position:0,image_url:'https://shop.example/image.jpg',image_rights_reference:'Licencia test documentada',external_url:'https://shop.example/alimento',published:true};
async function save(db,entity,payload,merchantId=null,id=null,version=0) {
 return (await db.query('select public.dopmi_admin_save_store($1,$2,$3,$4,$5) result',[entity,id,version,payload,merchantId])).rows[0].result;
}
test('PostgreSQL protects catalog, validates publication and serves exact current links only after server gate',async()=>{
 const db=await database();
 try {
  await asUser(db,reader);
  await assert.rejects(db.query('select public.dopmi_admin_store_catalog()'),/administrativo/);
  await assert.rejects(save(db,'merchant',merchant),/administrativo/);
  await assert.rejects(db.query('select * from private.dopmi_store_products'),/permission denied/);
  await asUser(db,admin);
  await assert.rejects(save(db,'merchant',{...merchant,permission_reviewed:false}),/Falta revisión/);
  const m=await save(db,'merchant',merchant);
  const requestId='00000000-0000-0000-0000-000000000099';
  const created=await save(db,'merchant',merchant,null,requestId,0);
  const retried=await save(db,'merchant',merchant,null,requestId,0);
  assert.deepEqual(retried,created);
  await assert.rejects(save(db,'merchant',{...merchant,name:'Different payload'},null,requestId,0),/registro cambió/);
  await db.exec(`reset role; create or replace function public.dopmi_is_admin() returns boolean language sql as $$ select auth.uid() in ('${admin}'::uuid,'${reader}'::uuid) $$;`);
  await asUser(db,reader);
  await assert.rejects(save(db,'merchant',merchant,null,requestId,0),/registro cambió/);
  await db.exec(`reset role; create or replace function public.dopmi_is_admin() returns boolean language sql as $$ select auth.uid()='${admin}'::uuid $$;`);
  await asUser(db,admin);
  await save(db,'merchant',merchant,null,requestId,1);
  await assert.rejects(save(db,'merchant',merchant,null,requestId,0),/registro cambió/);
  for(const external_url of ['http://shop.example/item','https://shop.example.evil/item','https://user@shop.example/item','https://shop.example:8443/item','https://shop.example/redirect?url=https://evil.test']) {
   await assert.rejects(save(db,'product',{...product,external_url},m.id),/dominio autorizado/);
  }
  await assert.rejects(save(db,'product',{...product,brand:''},m.id),/inválida/);
  await assert.rejects(save(db,'product',{...product,age:'all'},m.id),/inválida/);
  await assert.rejects(save(db,'product',{...product,size:'all'},m.id),/inválida/);
  await assert.rejects(save(db,'product',{...product,image_url:'https://cdn.example/photo.jpg'},m.id),/derechos/);
  const cdnMerchant=await save(db,'merchant',{...merchant,image_domain:'cdn.example'});
  const cdnProduct=await save(db,'product',{...product,image_url:'https://cdn.example/photo.jpg'},cdnMerchant.id);
  await save(db,'product',{...product,image_url:'https://cdn.example/photo.jpg',published:false},cdnMerchant.id,cdnProduct.id,cdnProduct.version);
  await assert.rejects(save(db,'product',{...product,image_url:'https://evil.example/photo.jpg'},cdnMerchant.id),/derechos/);
  const p=await save(db,'product',product,m.id);
  const productRequest='00000000-0000-0000-0000-000000000098';
  const idempotentProduct=await save(db,'product',{...product,published:false},m.id,productRequest,0);
  assert.deepEqual(await save(db,'product',{...product,published:false},m.id,productRequest,0),idempotentProduct);
  await assert.rejects(save(db,'product',{...product,published:false},cdnMerchant.id,productRequest,0),/registro cambió/);
  const q=await save(db,'product',{...product,weight_kg:2},m.id);
  await assert.rejects(save(db,'product',product,m.id,p.id,999),/registro cambió/);
  const preview=(await db.query('select public.dopmi_admin_store_catalog() data')).rows[0].data;
  assert.equal(preview.products.length,4);
  await asUser(db,reader);
  assert.deepEqual((await db.query('select public.dopmi_store_catalog() data')).rows[0].data,{enabled:false,items:[]});
  assert.equal((await db.query('select public.dopmi_store_product_link($1) url',[p.id])).rows[0].url,null);
  await db.exec("reset role; set role anon;");
  assert.deepEqual((await db.query('select public.dopmi_store_catalog() data')).rows[0].data,{enabled:false,items:[]});
  await assert.rejects(db.query('select public.dopmi_admin_store_catalog()'),/permission denied/);
  await db.exec("reset role; update private.dopmi_store_settings set enabled=true,activation_reference='Prueba local autorizada'; set role authenticated;");
  const visible=(await db.query('select public.dopmi_store_catalog($1) data',[{brand:'Marca real',sort:'weight_asc'}])).rows[0].data;
  assert.deepEqual(visible.items.map(item=>item.id),[q.id,p.id]);
  assert.equal('external_url' in visible.items[0],false);
  assert.equal((await db.query('select public.dopmi_store_catalog($1) data',[{species:'cat'}])).rows[0].data.items.length,0);
  assert.equal((await db.query('select public.dopmi_store_product_link($1) url',[p.id])).rows[0].url,product.external_url);
  await asUser(db,admin);
  await save(db,'merchant',{...merchant,enabled:false},null,m.id,m.version);
  await asUser(db,reader);
  assert.equal((await db.query('select public.dopmi_store_catalog() data')).rows[0].data.items.length,0);
  assert.equal((await db.query('select public.dopmi_store_product_link($1) url',[p.id])).rows[0].url,null);
  await assert.rejects(db.query('select public.dopmi_admin_delete_store($1,$2,$3)',['product',p.id,p.version]),/administrativo/);
  await asUser(db,admin);
  await db.query('select public.dopmi_admin_delete_store($1,$2,$3)',['product',p.id,p.version]);
  assert.equal((await db.query('select public.dopmi_admin_store_catalog() data')).rows[0].data.products.length,3);
 }finally{await db.close();}
});

const storefront = {...merchant,name:'Amazon México',domain:'www.amazon.com.mx',image_domain:'m.media-amazon.com'};
const food = {kind:'food',key:'test-only-bundle',name:'Alimento 20 + 12 kg',brand:'Prueba',species:'dog',
  family_id:'test',family_name:'Alimento de prueba',age:'all',size:'medium',sizes:['medium','large'],search_alias:'dos costales',
  weight_kg:32,pack_kg:[20,12],presentation:'20 + 12 kg',position:3,asin:'B00000TEST',
  image_url:'https://m.media-amazon.com/images/I/fixture.jpg',image_rights_reference:'Prueba aislada',
  external_url:'https://www.amazon.com.mx/dp/B00000TEST?&linkCode=ll2&tag=dopmi0b-20&linkId=test&ref_=as_li_ss_tl'};
const read = async (db,sql,params=[]) => (await db.query('select public.'+sql+' as result',params)).rows[0].result;
const catalog = db => read(db,'dopmi_store_catalog($1)',[{contract:2}]);
const adminList = db => read(db,'dopmi_admin_store_catalog()');
const publish = (db,id,version,revision,show=true)=>read(db,'dopmi_admin_publish_store($1,$2,$3,$4)',[id,version,revision,show]);
const activate = (db,revision,on=true)=>read(db,'dopmi_admin_store_activation($1,$2,$3)',[on,'Entorno de prueba aislado',revision]);
const link = (db,item,revision)=>read(db,'dopmi_store_product_link($1,$2,$3)',[item.key,item.asin,revision]);
const batch = (db,id,items,revision,show=true)=>read(db,'dopmi_admin_import_store($1,$2,$3,$4)',[id,items,revision,show]);

test('Amazon revision isolates drafts, rejects stale writes and revokes cached links including after recovery',async()=>{
  const db=await database();
  try {
    await asUser(db,admin);
    const m=await save(db,'merchant',storefront);
    await assert.rejects(save(db,'merchant',{...storefront,approval_reference:'\t'.repeat(12)}),/revisión/);
    const create=d=>save(db,'product',d,m.id);
    for(const invalid of [
      {external_url:food.external_url+'&tag=dopmi0b-20'}, {external_url:food.external_url.replace('dopmi0b','other')},
      {external_url:food.external_url+'&next=elsewhere'}, {external_url:food.external_url.replace('www.','')},
      {asin:'B00000FAKE'}, {image_url:'https://shop.example/a.jpg'}, {pack_kg:[32]}, {pack_kg:[21,12]},
      {brand:'\t'}, {name:'\n'}, {presentation:'\t'}, {family_name:'\t'}, {size:'small'}, {age:'unknown'}, {kind:'kit'}, {published:true}, {position:1.5}, {search_alias:false}
    ]) await assert.rejects(create({...food,...invalid}));
    const p=await create(food);
    await assert.rejects(create({...food,key:'other'}),/ASIN/);
    await assert.rejects(create({...food,key:'bad',asin:'B00000FAKE'}),/ASIN/);
    await assert.rejects(save(db,'product',product,m.id,p.id,1),/clave/);
    await assert.rejects(read(db,'dopmi_admin_delete_store($1,$2,$3)',['product',p.id,1]),/Retira/);
    await asUser(db,reader);
    await assert.rejects(adminList(db),/administrativo/);
    await assert.rejects(publish(db,p.id,1,0),/administrativo/);
    await assert.rejects(batch(db,m.id,[food],0),/administrativo/);
    await assert.rejects(activate(db,0),/administrativo/);
    await assert.rejects(db.query('select * from private.dopmi_store_editions'),/permission denied/);
    assert.deepEqual(await catalog(db),{contract:2,amazon_product_links:true,enabled:false,revision:0,items:[],kit_items:[]});
    await asUser(db,admin);
    await activate(db,0);
    assert.equal((await catalog(db)).enabled,true);
    assert.equal((await catalog(db)).items.length,0);
    await assert.rejects(publish(db,p.id,1,0),/catálogo cambió/);
    await assert.rejects(publish(db,p.id,1,null),/revisión/);
    assert.equal(await publish(db,p.id,1,1),2);
    assert.equal(await link(db,food,2),food.external_url);
    assert.equal(await link(db,{...food,asin:'B00000FAKE'},2),null);
    const draft={...food,search_alias:'nuevo alias',external_url:food.external_url.replace('linkId=test','linkId=new')};
    await save(db,'product',draft,m.id,p.id,2);
    await assert.rejects(save(db,'product',food,m.id,p.id,2),/registro cambió/);
    await asUser(db,reader);
    assert.equal((await catalog(db)).items[0].search_alias,food.search_alias);
    assert.equal(await link(db,food,2),food.external_url);
    assert.deepEqual(await read(db,'dopmi_store_catalog()'),{enabled:false,items:[]});
    await db.exec("reset role; select set_config('request.jwt.claim.sub','',false); set role anon;");
    assert.equal((await catalog(db)).enabled,false);
    await assert.rejects(link(db,food,2),/permission denied/);
    await asUser(db,admin);
    await publish(db,p.id,3,2);
    assert.equal(await link(db,food,2),null);
    assert.equal(await link(db,food,3),draft.external_url);
    await publish(db,p.id,4,3,false);
    assert.equal(await link(db,food,4),null);
    assert.equal((await catalog(db)).items.length,0);
    await assert.rejects(batch(db,m.id,[draft],4),/retirada/);
    const row=(await adminList(db)).products[0];
    assert.equal(row.live,false);
    assert.deepEqual(row.history.map(e=>e.data),[draft,food]);
    await save(db,'product',row.history[1].data,m.id,p.id,row.version);
    assert.equal(await link(db,food,4),null);
    await publish(db,p.id,6,4);
    assert.equal(await link(db,food,5),food.external_url);
    await activate(db,5,false);
    assert.equal(await link(db,food,6),null);
    await assert.rejects(read(db,'dopmi_store_catalog($1)',[{contract:99}]),/incompatible/);
  } finally { await db.close(); }
});

test('the pinned commercial inventory survives PostgreSQL publication in one revision, including exact destinations',async()=>{
  const {buildManifest}=await import('../../scripts/import-store.mjs');
  const {items}=buildManifest({rightsReference:'Prueba aislada'});
  const db=await database();
  try {
    await asUser(db,admin);
    const m=await save(db,'merchant',storefront);
    await assert.rejects(batch(db,m.id,[items[0],{...items[1],image_rights_reference:''}],0),/derechos/);
    assert.equal((await adminList(db)).products.length,0);
    assert.equal((await batch(db,m.id,items,0,false)).inserted,85);
    const ids=(await adminList(db)).products.map(p=>p.id).sort();
    assert.deepEqual(await batch(db,m.id,items,0),{inserted:0,published:85,revision:1});
    assert.deepEqual(await batch(db,m.id,items,1),{inserted:0,published:0,revision:1});
    assert.deepEqual((await adminList(db)).products.map(p=>p.id).sort(),ids);
    await activate(db,1);
    await asUser(db,reader);
    const remote=await catalog(db);
    assert.equal(remote.revision,2);
    assert.equal(remote.items.length,77);
    assert.equal(remote.kit_items.length,8);
    assert.equal(new Set(remote.items.map(p=>p.family_id)).size,38);
    for(const item of items){
      const {kind,key,image_rights_reference,external_url,...visible}=item;
      const row=(kind==='kit'?remote.kit_items:remote.items).find(p=>p.id===key);
      assert.deepEqual(row,JSON.parse(JSON.stringify({...visible,id:key,merchant_name:storefront.name})),key);
      assert.equal(await link(db,item,2),external_url,key);
    }
    await asUser(db,admin);
    const [p]=(await adminList(db)).products;
    await save(db,'product',{...p.data,position:999},m.id,p.id,p.version);
    await assert.rejects(batch(db,m.id,items,2),/Conciliar/);
    await save(db,'merchant',{...storefront,enabled:false},null,m.id,1);
    assert.equal((await catalog(db)).kit_items.length,0);
    assert.equal(await link(db,items[0],3),null);
  } finally { await db.close(); }
});

test('operator bootstrap preserves editor provenance, refuses to overwrite and leaves both storefronts off', async()=>{
  const {buildManifest}=await import('../../scripts/import-store.mjs');
  const manifest={...buildManifest({rightsReference:'Imágenes de prueba aislada'}),approval_reference:'Comercio de prueba aislada'};
  const bootstrap=await readFile(new URL('./store-bootstrap.sql',import.meta.url),'utf8');
  const db=await database();
  try {
    await db.exec('create temporary table dopmi_first_store_import(contents jsonb)');
    await db.query('insert into dopmi_first_store_import values ($1)',[manifest]);
    await asUser(db,reader);
    await assert.rejects(db.exec(bootstrap),/operador|permission denied/);
    await db.exec("reset role; select set_config('request.jwt.claim.sub','',false)");
    await db.exec("update dopmi_first_store_import set contents=jsonb_set(contents,'{items,0,name}',to_jsonb('Otro'::text))");
    await assert.rejects(db.exec(bootstrap),/Corte de importación/);
    await db.query('update dopmi_first_store_import set contents=$1',[manifest]);
    await db.exec(bootstrap);
    await assert.rejects(db.exec(bootstrap),/Ya existe/);
    await asUser(db,admin);
    const list=await adminList(db);
    assert.equal(list.enabled,false);
    assert.equal(list.legacy_enabled,false);
    assert.equal(list.products.length,85);
    const row=list.products[0];
    await activate(db,1);
    assert.equal((await catalog(db)).items.length,77);
    await publish(db,row.id,row.version,2,false);
    assert.equal(await link(db,row.data,3),null);
  } finally {await db.close();}
});
