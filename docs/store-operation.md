# Tienda de Amazon · operación para Administración y R07

[Entrega #27](https://github.com/albertoquiroga-ctrl/dopmi-operaciones/issues/27). Sólo las versiones que solicitan el contrato 2 se actualizan con esta operación. Android 485 y 486, iOS 482 y aa771e00 usan el catálogo incluido en la app. Registrar la primera versión compatible de cada plataforma en #27 al comprobar su instalación.

## Alta o corrección

1. Abre **Administración → Tienda** con una cuenta administradora. Comprueba la revisión y el comercio Amazon México. Para agregar una presentación, abre la familia y elige **Nueva variante**. Para un alimento distinto o accesorio, comienza una ficha nueva.
2. Registra marca, nombre, presentación, especie, ASIN de la presentación exacta, enlace completo de SiteStripe de Amazon México, URL de la foto correspondiente y referencia de su autorización. Conserva la etiqueta dopmi0b-20, los demás parámetros y su orden. Sin referencia válida de imagen, mantén la ficha en borrador. Usa las [políticas de Afiliados](https://afiliados.amazon.com.mx/help/operating/policies) según la fuente, sin copiar archivos de Amazon ni fijar precios o existencias.
3. En alimentos completa etapa, tamaño principal, tamaños compatibles y peso. Usa la misma clave y nombre para las variantes de una familia. Añade sabor y alias cuando ayuden a encontrar el producto. En un paquete de 20 + 12 kg registra el total de 32 y los componentes 20 y 12. En accesorios selecciona los kits por especie y su posición. La posición menor aparece primero en cada kit y desempata pesos iguales en alimentos. La vista comienza por peso ascendente.
4. Guarda el borrador, comprueba la vista previa y selecciona **Publicar ficha**. Un enlace corregido se publica con la misma clave. Para otra presentación crea una variante. Si otra persona modificó el registro, actualiza y concilia las diferencias.
5. Comprueba el número de revisión del panel y en la app mantén pulsado el botón de actualizar para leer su descripción. Toca para actualizar, vuelve a primer plano o entra a la Tienda. El refresco automático es cada cinco minutos con la pantalla activa y red disponible. Comprueba búsqueda, detalle y foto. Para QA usa el receptor aislado, sin clics comerciales ni compras. Una ficha visible no garantiza existencias en Amazon.

## Retiro y recuperación

**Retirar ficha** revoca su enlace en la consulta del servidor. La próxima actualización quita la tarjeta. Para recuperar, elige una edición del historial, guárdala como borrador, revisa autorización y destino y publica explícitamente. Recuperar otra ficha o repetir la importación no reactiva retiradas. Si se revoca un destino retira la ficha antes de corregir el borrador.

Para una incidencia general, un administrador puede apagar sólo el contrato 2 mediante `dopmi_admin_store_activation(false, referencia, revisión_actual)`. El panel y los datos siguen disponibles para corregir y reactivar con la revisión nueva. Mantén las funciones anteriores y los permisos. Si falla el código, corrige la función con una migración posterior compatible o revierte el despliegue web a la versión conocida. No repitas migraciones, no borres el catálogo y no reintroduzcas el surtido empacado.

## Operación directa autorizada

Usa el cliente de Supabase con clave pública y una sesión administrativa vigente. Cada llamada requiere revisar `error` antes de continuar. Ejemplo de corrección en JavaScript con `client`, `clave` y `alias` ya definidos.

```js
async function rpc(name, params = {}) {
  const {data,error} = await client.rpc(name, params)
  if (error) throw error
  return data
}
const antes = await rpc('dopmi_admin_store_catalog')
const fila = antes.products.find(p => p.data.key === clave && p.data.kind === 'food')
if (!fila) throw Error('Verifica la clave')
const borrador = await rpc('dopmi_admin_save_store', {
  entity:'product', item_id:fila.id, expected_version:fila.version,
  merchant:fila.merchant_id, payload:{...fila.data,search_alias:alias}
})
// Después de revisar los datos guardados
const revision = await rpc('dopmi_admin_publish_store', {
  p_id:fila.id, p_version:borrador.version, p_revision:antes.revision, p_publish:true
})
const actual = await rpc('dopmi_store_catalog',{filters:{contract:2}})
if (actual.revision !== revision || !actual.items.some(p => p.id === clave && p.search_alias === alias))
  throw Error('Revisa la nueva publicación')
```

Para crear usa UUID nuevo, versión 0 y una clave comercial única permanente de hasta 100 letras ASCII, dígitos, guiones o guiones bajos. Copia sólo los campos comunes de una familia. Los ejemplos de [importación](store-import.md) muestran la estructura completa. Para retirar usa la versión de la fila recién consultada y `p_publish:false`. Para restaurar usa los datos de la edición elegida de `history` y la versión actual. Para verificar el destino sin abrirlo llama `dopmi_store_product_link` con `p_key`, `p_asin` y `p_revision` y coteja la URL completa. Un resultado nulo exige actualizar y revisar.

R07 registra clave, ASIN, revisión y diferencia comprobada. Una edición de datos termina aquí. Si cambia la navegación, el algoritmo o los tipos admitidos, tramita ese cambio como software por separado.
