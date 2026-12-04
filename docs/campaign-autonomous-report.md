# Captación de publicadores — último corte verificado

## Revisión del 4 de diciembre de 2026

**Cero comentarios nuevos y cero primeras fichas aprobadas nuevas.** Las 48
asignaciones de la ola 3 están ocupadas. Se revisaron de nuevo los dos envíos
interrumpidos. Ambos posts y los registros de comentarios del perfil personal
y de DopMi se pudieron leer. Cada registro mostró un comentario de control
publicado ese día. Los dos enlaces buscados siguen sin acuse de publicación o
moderación. Se conservaron las asignaciones para seguimiento por lectura.

Las tres cohortes suman **130 envíos comprobados**. De ellos, 127 se observaron
publicados y tres tuvieron acuse de moderación, cada uno en su propia fecha de
verificación. Los dos intentos inciertos se llevan aparte. El número de
primeras fichas aprobadas atribuibles sigue en **tres**. Las tres estaban
publicadas en DopMi al verificar su estado hoy.

| Cohorte | Envíos comprobados | Publicación observada | Acuse de moderación | Intento incierto | Fuentes Android con consentimiento | Primeras fichas enviadas | Primeras aprobadas |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Piloto | 60 | 59 | 1 | 0 | 1 | 1 | 1 |
| Segunda ola | 24 | 22 | 2 | 0 | 0 | 0 | 0 |
| Tercera ola | 46 | 46 | 0 | 2 | 2 | 2 | 2 |
| **Total** | **130** | **127** | **3** | **2** | **3** | **3** | **3** |

El intervalo empieza el 3 de diciembre a las **11:30:12.469221** de Monterrey,
después del último cierre comprobado, y termina el 4 de diciembre a las
**11:29:34.413597** de Monterrey. En ese intervalo se registraron cero altas
de fuente, primeras fichas enviadas, aprobaciones o hitos de mensajes. La etiqueta de QA
sigue separada. En las fuentes consentidas atribuibles van cero saludos
automáticos, cero primeros mensajes escritos y una primera respuesta de
rescatista. Esa respuesta ya se había registrado ayer. Ninguna fuente llegó
todavía a las 336 horas desde el clic. Las primeras dos cumplen el plazo el
11 de diciembre y la tercera el 16. En iOS público la información se agrega por
variante, lo que limita la comparación por comentario a Android observable.

### Mensaje, remitente y antigüedad del post

Las tres aprobaciones proceden de enlaces que explican a la persona rescatista
que otras personas interesadas en adoptar pueden conocer a su mascota. Dos
se vinculan a la página DopMi y una al perfil personal. En la ola 3 se
comprobaron 23 comentarios por texto, con dos primeras fichas aprobadas
asociadas al beneficio y ninguna a la orientación. Como cualquier lector
puede abrir el enlace, estas cifras miden el rendimiento del comentario. El
número de eventos y los distintos tiempos de seguimiento dejan abierto qué
mensaje y qué perfil funcionan mejor.

Se compararon las primeras 24 horas de seguimiento de los 16 comentarios del
2 de diciembre. Los 16 entran en los denominadores aunque no tengan clic
medible. La única aprobación procede del comentario cuya etiqueta de edad
dejaba la publicación a ambos lados del umbral.

| Edad del post cuando se comentó | Comentarios | Primeras fichas enviadas en 24 h | Aprobadas en 24 h | Enviadas / aprobadas por 100 comentarios |
| --- | ---: | ---: | ---: | ---: |
| Menos de 24 h | 9 | 0 | 0 | 0 / 0 |
| 24 h o más | 6 | 0 | 0 | 0 / 0 |
| Indeterminada | 1 | 1 | 1 | 100 / 100 |

El valor por 100 de la tercera fila procede de un único comentario. La edad
del post se observa en Facebook y el seguimiento de 24 horas comienza después,
cuando se comenta. Esta comparación temprana deja abierta la hipótesis sobre
recencia. Los seis comentarios comprobados del 3 de diciembre alcanzaron
también 24 horas completas. Hubo cero envíos y aprobaciones en los tres de
posts recientes y en los tres de posts anteriores. En conjunto, entre los 22
comentarios con seguimiento comparable, hubo **0 de 12** en posts de menos
de 24 horas, **0 de 9** en los de 24 horas o más y **1 de 1** en el de edad
indeterminada.

### Preparación de la prueba visual en publicaciones de gatos

La comparación propuesta mantiene la página de DopMi, el mensaje de beneficio
y la descarga directa. Sólo cambia la imagen de la tarjeta que despliega
Facebook. Se prepararon dos páginas de prueba con la fotografía de perro del
control y un nuevo diseño neutral con el logotipo. Ambos JPEG miden 800 × 533.
Las dos rutas conservan el destino de tienda y usan etiquetas exclusivas de
prueba. La revisión independiente cotejó 552 respuestas del transporte previo
con el código de la landing pública. [Cambio en revisión](https://github.com/albertoquiroga-ctrl/dopmi-landing-mockup/pull/2)

El titular autorizó publicar exclusivamente las dos páginas y sus dos imágenes
en `qa-h03.dopmi.org`. Se creó un proyecto de QA aislado en el plan gratuito
existente. El proyecto principal conserva la protección de sus vistas previas.
En las 52 comprobaciones anónimas del sitio pasaron las dos páginas, las dos
imágenes, el transporte móvil y el rechazo de rutas ajenas. En la primera
versión algunas rutas internas devolvían 404 con los bytes del recurso de
prueba. Se pausó el sitio de QA y se sustituyó esa versión. La revisión de la
corrección incluyó 54 lecturas en tres dominios de Vercel. En todos se obtuvo
la respuesta de rechazo o la pantalla de acceso de Vercel.

El depurador de contenido compartido de Facebook recuperó ambas páginas con
HTTP 206 y mostró una miniatura distinta de 524 × 274 en cada tarjeta. Cada
una conservó su URL canónica, la imagen correspondiente y el mismo título y
descripción. Meta señaló la ausencia de `fb:app_id` en ambas. Los enlaces
sirven para comprobar las tarjetas y se excluyen de los resultados de campaña.
[Control con perro](https://qa-h03.dopmi.org/descargar/qa-h03/b0f9793c8528045f36f336782af7b297) · [Logotipo neutral](https://qa-h03.dopmi.org/descargar/qa-h03/057db05426789fe0c2dc1943083d7ff5)

Se cotejaron las tres cohortes con los nueve grupos recorridos el 3 de
diciembre. En cinco constaban invitaciones ya publicadas en posts de gatos.
En cuatro había al menos una desde la página de DopMi. Es historial de
contactos ya usados. En la revisión de hoy se consultó la información pública
de los nueve grupos. En dos que carecían de antecedentes de gatos se encontraron
ofertas de gatitos fechadas el 2 de diciembre. Se preservó ese hallazgo como
pista de reclutamiento. Sigue por verificar que haya seis casos nuevos
elegibles y que pueda participar la página en cada uno de los ocho grupos
que requiere el piloto. Antes de formar los pares se volverán a comprobar
las reglas, la vigencia de las ofertas y los contactos anteriores.

El plan prevé cuatro pares de grupos. Con este tamaño puede estimarse la
factibilidad y el rendimiento observado. Una prueba bilateral exacta entre
cuatro pares tiene un valor p mínimo de 0.125. [Diseño de H03](campaign-hypotheses.json)

### Seguimiento público

A las 11:00 no había seguimientos de 72 horas o siete días vencidos y pendientes
de atención. Las dos lecturas de hoy correspondían a la conciliación de intentos
inciertos. Los cuatro siguientes plazos de 72 horas vencen hoy entre las 11:33 y
las 11:35 y quedan para la siguiente revisión diaria. El inventario de esta
jornada se dedicó a valorar la factibilidad de la próxima cohorte. No se
asignaron nuevos contactos ni se enviaron recordatorios.

## Contexto pagado recuperado

Se leyeron los cierres del chat «Revisar campañas de Google y Facebook» del
24nov, hasta las 15:48 CDMX. Son evidencia reportada en ese chat, **no una nueva
consulta de Meta/Google al 30nov**:

- Google Ads reportó 141 conversiones de Google Play del 17–23nov. Miden
  instalaciones atribuidas, no las primeras fichas del experimento orgánico.
- Cuatro campañas Meta revisadas reportaron $773.72 MXN del 17–23nov e
  instalaciones atribuidas «—». No son cero descargas ni el gasto completo de
  la cuenta; ese gasto no se combina con las fichas orgánicas para calcular CPA.
- La reparación de señales de instalación/apertura y Analytics se reportó
  implementada, con publicación y recepción real pendientes. El siguiente ciclo
  debe comprobar el estado posterior antes de usar esa señal o sugerir activación.

Se recuperó este contexto sólo en lectura, sin enviar instrucciones al otro chat
ni cambiar campañas. La prioridad de comparación pagada es verificar primero
objetivos, cobertura, recepción y deduplicación de **primeras fichas**.

## Siguiente revisión · 5 de diciembre, 11:00 de Monterrey

Revisar los cuatro hilos que ya habrán cumplido 72 horas, registrar las dudas
que aparezcan y obtener otro corte de primeras fichas. Para la prueba visual,
comprobar en cuántos grupos puede comentar la página y cuántas personas
distintas ofrecen gatos en adopción y cumplen los criterios. Ese inventario
permitirá decidir si se pueden formar los cuatro pares previstos. Aún se
requiere una mascota real disponible para completar la prueba en teléfono del
enlace individual. Registrar cualquier cambio de diseño antes de asignar.
[Guía operativa](campaign-autonomous-operations.md)
