# Prueba de eventos Meta en producción del 1 de diciembre de 2026

DopMi 2.3.13 (454) envió desde un Samsung con Android 17 un primer mensaje manual de adopción y una ficha original a revisión. El servicio de producción correlacionó cada acción con su escritura de producto. Conversions API de Meta aceptó ambos eventos por separado en el conjunto DopMi 1839761860506617. Cada respuesta contenía `events_received=1`.

La cuenta ficticia habilitó «Medición publicitaria» desde la app a las 13:29:53 de Ciudad de México. El teléfono conservó esa preferencia tras reiniciar la app. «Analítica de uso» permaneció desactivada en ambos recorridos. Las dos cuentas controladas utilizaron dos chats privados y cada una envió su propio borrador a revisión. El servidor comprobó el consentimiento antes de cada entrega.

| Acción en el Samsung | Hora de la acción en producción (CDMX) | Resultado en Meta CAPI |
| --- | --- | --- |
| Primer mensaje manual del adoptante, con consentimiento | 13:33:16 | `Contact` aceptado a las 13:33:34 en el primer intento |
| Primer envío de la ficha a revisión, con consentimiento | 13:37:19 | `SubmitApplication` aceptado a las 13:37:37 en el primer intento |
| Primer mensaje manual del segundo usuario, sin consentimiento | 13:42:07 | Mensaje guardado. Cero eventos publicitarios para esa cuenta. |
| Primer envío de otra ficha, sin consentimiento | 13:43:07 | Ficha enviada a revisión. La cuenta conservó cero eventos publicitarios. |

La cuenta positiva revocó el permiso desde el Samsung. En el control negativo la segunda cuenta y el build 454 estaban habilitados para ambas acciones durante toda la prueba. Cada positivo utilizó un identificador de evento separado y el código que ofrecía el Administrador de eventos de Meta.

## Recepción visible en Meta

A las 14:14 de Ciudad de México, el resumen del conjunto DopMi, filtrado al 1 de diciembre, mostró una recepción de «Contactar» y una de «Enviar solicitud». Ambos aparecían activos, con «API de conversiones» como origen. La última recepción figuraba hacía 40 y 36 minutos, respectivamente. Al volver a leer el panel a las 14:19, figuraban hacía 46 y 41 minutos. En cada desglose de las 13:00 el panel registró un evento procesado por el servidor y uno para Android (`serverProcessedCount=1`, `androidProcessedCount=1`). Son dos desgloses de la misma recepción por evento. [Resumen del conjunto DopMi para el 1 de diciembre](https://eventsmanager.facebook.com/events_manager2/list/dataset/1839761860506617/overview?business_id=733426408896859&date=2026-12-01_2026-12-01)

En los dos conjuntos de anuncios Android en borrador, «Enviar solicitud» era la única opción disponible en el selector de evento de optimización. «Contactar» seguía pendiente de aparecer ahí. Google Play mostraba la compilación 452 al público y la 454 a los verificadores del canal cerrado `samsung-meta-qa`.

## Cierre de la prueba

Los propietarios retiraron los dos envíos desde «Retirar de revisión para editar». A las 13:47:04, producción confirmó que los dos habían regresado a borrador con sus identificadores y horas originales de envío. Ambos quedaron fuera de la cola de moderación y conservaron `published_at` vacío.

El último control encontró dos acuses marcados como prueba, cero filas de entrega ordinaria, cero ventanas abiertas y cero permisos Meta. El servicio eliminó de ambos acuses el identificador publicitario, las versiones del dispositivo y la reserva de entrega. La retención sigue activa. La medición general, el envío programado y la medición previa al registro siguen apagados. Los informes de adquisición propios de Android y de iOS y el registro de fichas atribuidas a campañas contabilizan cero resultados de estas cuentas. Las dos recepciones de prueba deben excluirse de los resultados de anuncios.

La migración de producción `20261201165404` y el worker `meta-ads-worker` v2 corresponden al commit `88e5e33c39f6b7741f24a9f4ffcfff2af84c6f18`. La prueba mantuvo los mismos RPC de envío de mensaje y transición de ficha que usa el producto. La ruta de prueba del worker comprobó el conjunto, la cuenta, la acción, el build y el identificador de cada evento.
