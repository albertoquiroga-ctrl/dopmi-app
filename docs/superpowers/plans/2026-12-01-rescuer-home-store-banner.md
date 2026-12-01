# Banner Tienda en Inicio de Rescatista — 1/dic/2026

Petición: destacar arriba de Inicio una entrada a la Tienda compartida, explicando
que las comisiones ayudan a sostener Dopmi y conectar mascotas con adoptantes.
No prometer plazos, prioridad individual ni donaciones de un porcentaje.

Base documental: 312e72d354de827dc39abd043a25bbb7b23876cb; producto móvil
3363437fd4a388ec77d6fcacd5c952cd1cfd1efe. Referencia Irlanda congelada
d9f9aa430ffc4b1d9df76e49e7efbe9f0e5cae1c, reconsultada el 1/dic.
Conservar enlaces SiteStripe c6a6c609, consentimientos y candidato cerrado454;
no absorber el PR8 de medición de salidas ni cambios ajenos.

1. Probar visibilidad inicial, instancia única, independencia de un fallo del
   tablero, navegación compartida y modo Rescatista.
2. Mover la tarjeta existente debajo del saludo y fuera del tablero remoto;
   ajustar sólo su texto y llamada a la acción. Mantener los gates de catálogo,
   actor, preview TEST, rutas, identidad y cinco pestañas de Rescatista.
3. Verificar fuentes grandes, capturas del primer viewport y Tienda compartida;
   revisión independiente de UI/UX/código/seguridad y gates Flutter/configuración.
4. Congelar candidato/CI. Si procede distribuir QA, conservar el track cerrado454,
   verificar perfiles actuales y abrir cinco minutos antes de cada envío único.
   Sin promoción pública, SQL, credenciales, pagos ni servicios nuevos.

La prueba instalada y la aceptación del titular se registran por separado de
la implementación, pruebas locales y publicación. La tarea de capturas de App
Store sigue esperando el retorno del acceso manual de Apple; este cambio no la
da por terminada ni reemplaza las capturas públicas.

## Evidencia del candidato

Fuente c5124603af60ef1e001384f6e531027e3b78c352, tag
codex/rescuer-home-store-banner-20261201-v1.11PASS/1SKIP perfil PROD/Amazon,
48PASS configuración, analyze limpio, capturador2PASS/cincoPNG; revisión
independiente de código/visual sin P1/P2 después de fortalecer los tests de gates.
CI46729770729: Flutter/web-base/backend SUCCESS. iOS inicial cancelado sin
ejecutor por capacidad macOS; único reintento201 en attempt2/job142954192935
cancelado también sin ejecutor por la misma capacidad, mismo código. Tres
ejecuciones verdes originales conservadas con tiempos cotejados. Ambos
observadores terminales; CI completa y compilación iOS no acreditadas.

Siguiente acción de Codex: comprobar disponibilidad nueva de ejecutor y acreditar
sólo iOS del mismo candidato, sin otro POST por demora. El titular tiene pendiente elegir el orden entre la
QA Meta454 instalada y un interno mayor; se conserva454 mientras no responda.
Distribución, prueba instalada y aceptación de este banner siguen pendientes.

## Continuación autorizada y recuperación de CI

El titular autorizó reintentar iOS y, al aprobar, publicar esta misma versión en
Play interno y TestFlight; acepta reemplazar454 para probar el banner. Supersede
la espera de elección de orden anterior, sin autorizar promoción pública.

Attempt3 del mismo run46729770729, job143004819637, volvió a cancelarse sin
ejecutor/pasos. Anotaciones verificadas: capacidad macOS ARM64. Aplicando la guía
de diagnóstico, la única variable que cambia es ios.runs-on:macos-26-intel.
Conserva macOS26/Xcode26 y cada paso/gate; la hipótesis se verificará con el nuevo
flujo completo, sin omitir los cuatro trabajos. Referencias oficiales:
https://docs.github.com/en/actions/reference/runners/github-hosted-runners y
https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md.

El árbol apps/mobile permanece57455aa91da8c991d9ca264f74a4e8acd510bcd0, idéntico
al producto c5124603; no se altera UI, dependencias, servicios, permisos o firma.
Congelar tag codex/rescuer-home-store-banner-20261201-v2 y enlazar la nueva CI
exacta antes de cualquier envío. Helpers de distribución revisados con caché
ligada a build/fuente/tipo/SHA256; siete pruebas offline PASS. Deben actualizarse
sus vínculos a fuente/CI nuevas antes de crear ventanas o reservar envíos.
