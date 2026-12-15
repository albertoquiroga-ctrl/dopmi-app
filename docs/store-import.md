# Importación inicial de Tienda

Este procedimiento sólo migra la selección de Amazon de `374d2874ef41fa85d623dd0745bd4ceb59e98ef1`. Para las altas y correcciones posteriores usa **Administración → Tienda** o sus RPC. El lector móvil no ejecuta este importador.

## Inventario local

Desde la raíz y con Node 24.2 o posterior, ejecuta `node scripts/import-store.mjs`. Con `--manifest` imprime el inventario JSON completo en la terminal, sin consultar la red. El script reconstruye las claves de los tres fixtures del corte y une cada presentación con su ficha exacta. Valida el contenido por SHA-256 antes de contactar la base.

- De 138 combinaciones, 77 corresponden a 38 familias con ficha de Amazon. Las 61 restantes aparecen en `excluded`.
- Se conservan cuatro accesorios por kit y 85 ASIN distintos en total. Se mantienen los parámetros originales de SiteStripe, la etiqueta de Dopmi y la foto correspondiente a cada ficha.
- Nupec Cachorro razas pequeñas de 2 kg (`B0153V47YU`) y 8 kg (`B0153V48QC`) comparten la imagen `51k6mawMGIL._AC_SL1000_.jpg` en el corte. Coteja ambas con la fuente autorizada y registra el resultado antes de publicar. Si hay una diferencia, corrige la ficha en el panel y publica desde ahí.
- La huella del contenido sin la referencia de derechos es `6211ed6fdef41a63caee82c9908169802f8c0546dabe3e6cb9fce69827b260ba`. No acredita por sí misma la autorización de uso de las fotos, la disponibilidad en Amazon ni la aprobación móvil.

## Simulación y carga inicial

1. Comprueba el entorno y la migración de contrato 2. En el administrador identifica o crea el comercio de Amazon México con los dominios `www.amazon.com.mx` y `m.media-amazon.com`. Conserva su UUID. Guarda el estado previo y la revisión del catálogo en el respaldo privado de la operación.
2. Proporciona al proceso `SUPABASE_PUBLISHABLE_KEY` y `DOPMI_ADMIN_ACCESS_TOKEN` del mismo entorno mediante el gestor de credenciales. Usa la clave pública y una sesión vigente de una cuenta administradora. No uses una clave de servicio. Si existe una referencia documental que cubre las 85 fotos, proporciona `DOPMI_STORE_IMAGE_RIGHTS_REFERENCE` desde la primera carga. Se conserva en los datos administrativos. En su ausencia sólo se pueden cargar borradores y completar los derechos por ficha en el panel.
3. Elige explícitamente `test` (`ohqxranynackjignryep`) o `prod` (`ysaoeuidcvgtlmphmeyb`). Este ejemplo usa TEST y la variable de PowerShell `$comercio` con el UUID real de ese entorno.

```powershell
node scripts/import-store.mjs --remote test --merchant $comercio
node scripts/import-store.mjs --remote test --merchant $comercio --apply
```

La primera orden simula y la segunda guarda sólo las fichas faltantes como borradores. Comprueba `inserted`, `published`, `revision`, `applied` y `enabled`. El importador no activa la Tienda.

4. Con los permisos comerciales, la revisión de enlaces y derechos acreditados, y la imagen compartida cotejada, simula la publicación del lote idéntico. Comprueba el resultado antes de aplicar.

```powershell
node scripts/import-store.mjs --remote test --merchant $comercio --publish
node scripts/import-store.mjs --remote test --merchant $comercio --publish --apply
```

El proceso lee `dopmi_admin_store_catalog` y aplica el lote mediante una sola llamada a `dopmi_admin_import_store` con la revisión observada. Vuelve a leer todas las fichas y contrasta el recibo. Repetir la simulación del lote idéntico debe devolver cero inserciones y cero publicaciones. Cualquier diferencia de datos, comercio, ASIN o retirada detiene la carga. Las publicaciones de otras fichas se conservan.

## Comprobación y recuperación

Si se interrumpe la red, vuelve a simular y consulta la revisión antes de reintentar. Si hubo cambios concurrentes o una corrección editorial, concilia las claves señaladas en el panel. No borres fichas para repetir la carga. Para corregir contenido ya publicado, recupera la edición deseada en un borrador y revisa la presentación, el enlace y los derechos antes de publicarlo explícitamente. Respeta las retiradas posteriores.

Tras la activación administrativa autorizada, verifica `dopmi_store_catalog` con `filters={"contract":2}` desde una sesión ordinaria. Comprueba la revisión, las familias y los kits visibles. Contrasta la respuesta de `dopmi_store_product_link` con la URL original usando la clave, ASIN y revisión actuales, sin abrir el comercio. Registra el comprobante por separado de la actualización instalada del móvil.

## Registro de la transferencia de producción del 14/dic/2026

Base vacía antes de empezar. La migración preservó tablas y firmas previas y separó la activación Amazon. Se usó una transacción del operador PostgreSQL con la tabla temporal `dopmi_first_store_import(contents jsonb)` y [el comprobador de carga inicial](../tools/verification/store-bootstrap.sql). El operador queda registrado en `import_reference` sin atribuirle una sesión humana. La transacción valida también la huella del JSON normalizado, aborta ante catálogo previo y no activa lectores. No volver a ejecutarla en PROD.

Se conservó la selección comercial autorizada del titular del 16/11 y el corte de #24, #25 y #27. La referencia de imagen usada en las 85 fichas fue «Referencia externa de la ficha Amazon México por ASIN del catálogo autorizado 374d2874. Decisión 16/11/2026 y traslado #27, sin copia de imagen.» La autorización telefónica está documentada en [decisiones](product-decisions.md). No se obtuvo una nueva licencia ni se consultó Creators API. Se preservaron los enlaces externos exactos. La foto compartida de Nupec coincide con ambas fichas desde 4e002987 y en 374d2874. La consulta actual de sus páginas sin afiliación agotó el tiempo, por lo que se comprobó continuidad documental y no la carga actual del comercio.

La revisión 1 contiene 85 filas cotejadas individualmente contra el manifiesto. La revisión 2 habilitó exclusivamente el contrato 2. Se comprobaron las 77 presentaciones, los ocho accesorios y los 85 destinos del lector mediante SQL con rol authenticated y sujeto efímero. El contrato antiguo siguió deshabilitado. Para operar después de la transferencia sigue la [guía del panel](store-operation.md).
