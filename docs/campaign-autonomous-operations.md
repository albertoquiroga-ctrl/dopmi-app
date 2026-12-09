# Operación autónoma del experimento de captación

Autorización humana: 30/11/2026. El titular pide programar la continuación de
comentarios, mejorar el experimento y crear/validar hipótesis con más autonomía
para identificar los canales y mensajes que consiguen publicadores. Esta guía
ejecuta ese alcance; conserva el [contrato de atribución](campaign-attribution-handoff.md),
el [diseño estadístico](superpowers/specs/2026-11-21-rescuer-acquisition-experiment-design.md)
y las asignaciones de la [ola 3](campaign-placement-wave3.md).

## Agenda y fuentes de verdad

El titular fijó un único seguimiento diario a las **11:00 de Monterrey**
(`America/Mexico_City`) para evitar que coincida con sus otras rutinas.
Los lunes el análisis semanal forma parte de la misma ejecución. Esta rutina
mantiene un solo proceso de escritura para los registros del experimento.
Comprobar el estado real de la programación antes de afirmar que está activa.
La ejecución local depende de que el equipo, la aplicación y los accesos estén
disponibles; una programación guardada no acredita una ejecución ni acceso futuro.

- [Reporte vigente](campaign-autonomous-report.md): último corte agregado real,
  cobertura, incertidumbre y siguiente acción. Reemplazar su resumen al consultar;
  conservar historia fechada en `docs/progress.md` y recibos privados.
- [Registro de hipótesis](campaign-hypotheses.json): prioridad, estado, contraste,
  requisitos y decisión. Actualizar con evidencia y versión, sin reescribir una
  hipótesis después de conocer su resultado para hacerla parecer predicha.
- Ledgers privados de las tres cohortes y exclusiones: fuente de asignación,
  deduplicación, textos, estados y enlaces; no reconstruirlos desde el reporte.
- `wave3-20261124/response-review-plan.private.json`: cortes públicos previstos
  a 72 y 168 horas. Sus rutas viven bajo `.tools/campaign-placement-pilot/`.
  Leer observaciones anteriores antes de añadir una; son datos personales privados.
- El 2 de diciembre se recuperó el operador desde el respaldo privado del chat.
  Si cambia el checkout, consultar `active-campaign-state.private.json` en la
  carpeta privada de visualizaciones de esta conversación. El archivo señala el
  operador activo, el último respaldo de cierre con sus hashes y el recibo del
  servidor. Verificar que los tres ledgers y el plan de revisiones coincidan
  con el último cierre antes de volver a contactar. Conservar una sola copia
  de trabajo y actualizar el respaldo y la referencia privada en cada cierre.
  Leer `directOutreachReceipts` en ese puntero al seleccionar casos de
  captación o de prueba. Los recibos dan vía, publicación, acuse y plazos
  de seguimiento. Deduplicar con los recibos y los ledgers de experimentos.
  El puntero `directLinkPool` contiene el inventario de enlaces ya comprobados.

## Ciclo diario

1. **Reconciliar.** Leer handoff, esta guía, reporte, hipótesis y último progreso.
   Verificar rama, HEAD/remoto y cambios ajenos. Para datos, leer primero los
   ledgers reales y conciliar los envíos comprobados con el último cierre del
   reporte. Una sola persona o agente escribe cada ledger.
   Preservar fuentes recientes, arreglos de producto, privacidad y consentimientos.
2. **Medir.** Consultar únicamente agregados autorizados en Supabase PROD por
   experimento, brazo y SO: fuentes retenidas consentidas, primera ficha única,
   primera aprobación, fichas adicionales y los tres hitos de mensajes separados.
   Separar QA, pendiente de revisión, dato ausente y cero observado. Guardar fecha,
   consulta/recibo y límites de cobertura. Reutilizar SQL de `tools/verification/`
   y hacer sólo lecturas para el reporte, sin insertar atribución por SQL.
3. **Revisar conversaciones públicas debidas.** Recuperar los cortes de 72 h/7 d
   vencidos como observaciones **tardías**, con hora prevista y real; nunca llenar
   retrospectivamente lo que no se vio. Si la hora de aniversario aún no llega,
   queda para una ejecución posterior. Registrar autor/lector/desconocido,
   interés/pregunta/agradecimiento/rechazo/sin respuesta/no observable y estado de
   moderación por separado. Un hilo inaccesible no es silencio ni eliminación.
   Atender preguntas recibidas con la misma política útil en todos los brazos.
   Respetar peticiones de no contacto y evitar recordatorios no solicitados.
4. **Captar y experimentar en la misma jornada.** Procurar **16 invitaciones
   nuevas verificadas en total** en la revisión de las 11, contando los
   contactos del experimento y los de captación directa. Como punto de partida,
   buscar ocho comentarios y ocho invitaciones por Messenger. Si una vía se
   queda corta, dedicar el saldo a la otra en los casos elegibles. El volumen
   depende de los casos que cumplan las condiciones y del acceso de la página.

   **Captación directa.** En Facebook, priorizar perros de Nuevo León,
   empezando por el oriente del área metropolitana. Buscar avisos recientes
   de personas responsables que pidan adopción o un hogar temporal.
   Comprobar que la mascota sigue buscando hogar. Si el aviso también busca
   adopción, invitar a publicar gratis en DopMi. Si pide temporal y deja
   abierta la adopción, reconocer la urgencia y plantear la opción con
   «Si también estás buscando una familia definitiva…». Respetar los avisos
   que sólo admitan temporal o indiquen que la mascota aún no puede darse en
   adopción. Ofrecer difusión para encontrar adoptantes cuanto antes y evitar
   prometer un plazo. Registrar el tipo de solicitud en el recibo y contar la
   invitación dentro de la meta diaria. Mantener los criterios de cada A/B.
   Usar la página DopMi donde esté habilitada. Basta una vía permitida para
   invitar. Usar comentarios pertinentes donde lo permitan las reglas.
   Usar Messenger cuando la publicación invite a escribir por ese caso o el
   grupo y el canal permitan claramente la invitación. El botón de mensaje y
   los teléfonos para adopciones no habilitan prospección. Personalizar el
   texto, identificar a DopMi y explicar en una frase cómo publicar gratis.
   Cuando proceda compartir un enlace, reservar antes del envío un token libre
   de `directLinkPool` para esa vía. Registrar token, publicación, vía, hora
   e intento en el registro privado del día antes de enviar. Cotejar todos los
   recibos y el registro del día para elegir el siguiente token libre. Un
   envío incierto conserva su reserva. Si el caso permite la invitación pero
   restringe enlaces, explicar cómo publicar y registrar la cobertura disponible.
   Si faltan casos para 16, ampliar la búsqueda dentro de los grupos permitidos
   de Nuevo León. Alternar ofertas de adopción con «hogar temporal» y usar el filtro de
   publicaciones recientes cuando esté disponible. En Messenger, comprobar
   el compositor de DopMi antes de enviar o asignar.

   **Experimento.** Reservar primero los casos y grupos que correspondan al
   diseño vigente. En comentario frente a Messenger, ambos canales deben
   estar permitidos para cada caso, con asignación por grupo y antigüedad,
   una sola vía por autora y atribución verificada. Mantener intactas las
   asignaciones incluso si falla una entrega. Mantener la captación directa
   en otros casos y fuera de los grupos o franjas reservados cuando pueda
   alterar la exposición del A/B. Si falta un bloque o la atribución, avanzar
   ese requisito y continuar la captación con el inventario disponible.

   Deduplicar por autora y rescate antes de elegir la vía en ambas listas
   y todas las olas. Mantener un operador y verificar cada acuse. Conservar
   el municipio como desconocido cuando corresponda y la evidencia de
   cada caso en el registro privado. Registrar actividad directa y A/B
   por separado, con minutos de trabajo activo, acuses e incertidumbre.
   Verificar cada envío asentado antes de contar; ante timeout comprobar sin
   reenviar. Pendientes de moderación permanecen en el denominador. No eludir
   restricciones cambiando perfil, grupo o cuenta, ni responder captchas sin la
   intervención exigida. Usar sólo el control de navegador autorizado y disponible.
   En el recibo privado llevar un conteo de publicaciones únicas evaluadas por
   grupo, duplicadas, descartadas por motivo, elegibles por especie y enviadas.
   Si la tanda queda corta, indicar cuántas candidatas quedaron por especie, qué
   grupos se alcanzaron a revisar y por qué terminó la búsqueda. Si sólo se
   recorrió parte del inventario, indicar hasta dónde se llegó. Conservar el
   punto de reanudación para la siguiente revisión de las 11.
   Los 48 lugares de la ola 3 ya tienen asignación. Recuperar por lectura
   los comprobantes pendientes y continuar sus seguimientos. Los enlaces
   de esa ola y los de QA se reservan para sus colocaciones originales.
   En Chrome, el último bloque del 3 de diciembre obtuvo cuatro comprobantes
   al activar con Intro el botón visible «Publicar comentario». Se usó esta
   opción sólo en asignaciones que conservaban su estado previo al primer
   intento. Si se interrumpe la conexión después de iniciar un envío, consultar
   en lectura el hilo, el registro de comentarios del remitente y, cuando esté
   disponible, la actividad del grupo. Mantener el intento como incierto hasta
   encontrar evidencia de envío o de su estado.
5. **Escuchar y aprender.** Al abrir el reporte, retomar la decisión anterior
   y comprobar su predicción cuando venza el plazo. Durante la captación,
   leer el caso antes de usar la invitación asignada. Si la autora pregunta
   cómo publicar, responder a su duda concreta con el siguiente paso que pueda
   dar en DopMi. En el registro privado distinguir lo que dijo o hizo de lo
   que inferimos. Resumir en el reporte sólo los patrones observados y cuántos
   hilos pudieron leerse. Una objeción expresa, una conversación sin respuesta
   visible y un hilo inaccesible se registran por separado.
   Actualizar hipótesis con lo observado y su limitación. Si falta
   señal, investigar cobertura/consentimiento y el recorrido, sin imputar que un
   lector o autora concreta instaló/publicó. Si sólo hay fuentes inmaduras,
   mantener seguimiento. Si hay fuentes maduras sin ficha, investigar fricción
   de publicación; no afirmar su causa sin evidencia. Mantener los experimentos
   activos intactos mientras se preparan mejoras para cohortes nuevas.
6. **Registrar y comunicar.** Medir minutos activos de búsqueda, comentarios,
   orientación, revisión y análisis desde ahora; registrar desconocido para el
   esfuerzo histórico no medido. Actualizar reporte/hipótesis/progreso con el
   delta real, controles y siguiente acción. Información social, capturas y
   relaciones con tokens quedan fuera de Git. Los commits documentales usan
   `[skip ci]`; comprobar push/remoto. Informar avances y bloqueos concretos,
   distinguiendo programado, ejecutado y verificado.
   Cerrar cada revisión con una decisión que pueda retomarse al día siguiente:
   qué se observó, qué se hará, qué resultado se espera y cuándo se comprobará.
   Aplicar las mejoras operativas compatibles con el protocolo en la primera
   oportunidad. Por ejemplo, retomar un grupo con casos elegibles por hora y
   verificar si rinde contactos nuevos. Un cambio de mensaje, perfil o enlace
   se prueba en una cohorte con control. Si aún falta seguimiento, anotar qué
   evidencia se espera y cuándo estará disponible.

Una falta de conexión no detiene el análisis/preparación independiente. Registrar
qué no pudo consultarse y el último dato válido; evitar repetir en cada ejecución
la misma solicitud de acceso o una tarea ya completada. No inventar nuevos envíos
cuando el navegador no está disponible. No solicitar otra vez una mascota real
de QA si el titular aún no la tiene ni fabricar fichas para medir marketing.

## Análisis semanal y reglas de decisión

La captación directa tiene su propio registro `resc_mty_20261209_direct_v1`.
`R3` identifica comentario y `R4` Messenger dentro de ese registro. El campo
UTM de compatibilidad de Play es común a las tandas históricas. Determinar
la vía desde el registro servidor por token, nunca desde ese campo. En Android
consultar la primera ficha con su plazo desde el clic validado y unir por
token al recibo de envío. Los 64 enlaces registrados son capacidad. Los acuses
y los intentos del registro privado dan los denominadores. En iOS la etiqueta
de App Store sólo ofrece campaña agregada por vía. Para cortes con plazos por
contacto se puede usar la [consulta de colocaciones](../tools/verification/android-campaign-placement-windows.sql)
con el identificador, token y hora del envío correspondientes.

Publicar por cohorte y mensaje: contactos asignados/enviados, visibilidad observada
y cobertura de revisión, respuestas públicas, fuentes atribuibles, primeras fichas,
aprobaciones/pendientes, horas y gasto conocido. Desglosar identidad, especie,
fase y certeza geográfica como exploración; no convertir cada celda pequeña en
otra prueba. Mantener una sensibilidad de municipio declarado donde sea válido.
Los textos R2/R4 de las dos primeras olas difieren de orientación v2 en la tercera.

**Tres relojes:** contacto, clic/inscripción y evento. En Android el backend mide
336 horas desde el clic validado; en CPP iOS desde inscripción servidor. Edad de
un comentario y madurez de una fuente son cosas distintas. Para cerrar una
cohorte fijar prospectivamente una ventana de adquisición y esperar 336 horas
tras su último clic elegible; registrar clics tardíos aparte sin romper enlaces.
Los cortes públicos de 72 h/7 d no sustituyen esta ventana. La ola 3 sigue siendo
exploratoria; no inventar a posteriori una fecha confirmatoria que no se congeló.

**Antigüedad de la publicación original (H06).** Al seleccionar cada caso
guardar en el registro privado la fecha/hora o etiqueta que muestra Facebook,
cuándo se leyó y la zona horaria si está comprobada. Al verificar el envío
unir ese dato a la hora real del comentario por su colocación. Si Facebook
sólo da una fecha o redondea una etiqueta, conservar el rango posible. En la
comparación principal clasificar sólo los rangos íntegramente por debajo de
24 horas o íntegramente desde 24 horas dentro de la elegibilidad vigente.
Reportar aparte los casos ambiguos, las fechas ausentes y los envíos fallidos.
La hora de un repost o la última actividad del hilo no fecha el post original.

En cada franja reportar primeras fichas originales enviadas a revisión y
aprobaciones por separado por cada 100 comentarios enviados, incluyendo los
que no generaron una fuente. Mostrar numeradores, denominadores y seguimiento
comparable por cohorte. Revisar grupo, especie, perfil y mensaje antes de
interpretar diferencias. La comparación es observacional. Mantener el orden
de descubrimiento y comentar al reunir el bloque, sin retrasar casos ni
descartar los más antiguos que siguen dentro de los 0–6 días de calendario.

No cerrar por el primer `p < 0.05`, perseguir significancia aumentando N hasta
ganar, cambiar la asignación diaria, ni llamar empate a datos insuficientes.
Las fichas por token pueden ser de lectores: reportar rendimiento de conteos por
contactos, no una tasa binaria de conversión de autoras identificadas. Para
inferir efectos usar la unidad real, dependencia por grupo y el plan congelado;
con pocos eventos/grupos presentar conteos e incertidumbre adecuada, sin ajustar
un modelo con muchas variables. Una confirmación posterior necesita muestra
independiente, efecto práctico, tamaño/duración, multiplicidad y cierre definidos
antes de reclutar. Los pilotos sirven para planearla, no para garantizar potencia.

## Autonomía para la siguiente prueba

Codex puede priorizar hipótesis, clasificar evidencia, preparar textos/versiones,
calcular muestras, congelar un plan y crear una cohorte nueva de marketing sin
consultar cada decisión rutinaria. Elegir una sola comparación nueva principal
por ola y conservar un control. Cada ola registra ID, transporte, manifest/semilla,
asignación previa, población, fechas de adquisición, métrica, efecto relevante,
análisis, límites de reclutamiento y motivo de cierre. Un límite operativo no es
un tamaño que garantice significancia. Mantener controles concurrentes en vez
de comparar versiones de semanas distintas como si fueran aleatorias.

Antes de lanzar: completar/reconciliar la ola vigente y su aprendizaje operativo;
verificar el instrumento de la nueva superficie, rutas y enlaces reales, registro
habilitado y los gates técnicos/QA del contrato. Preservar el saldo de la ola 3
tal como está; sus 48 lugares no se convierten en otro mensaje. Cambios de enlaces
o previews requieren rutas/versiones nuevas, revisión independiente y validación
del transporte/privacidad y despliegue desde la base reciente. Preparar cambios
reversibles dentro del alcance de captación; no promover un binario antiguo ni
afirmar QA física por deducirla de estos resultados de campo.

Se mantienen las autorizaciones específicas de producto, despliegue, accesos,
consentimiento y dinero. No crear gasto ni cambiar presupuestos, pujas u objetivos
de anuncios, aceptar condiciones, instalar SDKs, publicar textos legales o ampliar
recopilación por interpretar autonomía como permiso para esas acciones. Si la
prueba elegida depende de ello, terminar su preparación revisable y registrar el
paso concreto pendiente; continuar con las pruebas ya medibles.

## Canales y eficiencia

Comparar primero descriptivamente orgánico, Meta y Google con la misma primera
ficha y calidad, período/mercado/SO y cobertura compatibles. Leer campañas
existentes cuando haya acceso autorizado y guardar IDs/fechas/fuente de las
métricas privadamente; no sumar conversiones de paneles con el servidor ni
suponer que un SDK, instalación o evento Contact representa un publicador.
Reutilizar contexto pertinente del chat de campañas en lectura, con fecha y fuente;
un cierre de otro chat no es una consulta actual del proveedor ni autorización
para enviarle instrucciones o activar sus cambios. La revisión de la señal pagada
se prepara en paralelo a los contactos vigentes, sin esperar a terminar pruebas de copy.

`CPA_total = (gasto + horas × valor_hora + costos_operativos) / primeras_fichas`

Con cero fichas no hay CPA finito. Si no hay valor/hora o costos históricos,
mostrar horas/gasto conocidos y sensibilidad, sin inventarlos ni llamar gratis
al trabajo orgánico. No reasignar dinero automáticamente por un ranking.
Comparar canales observados no demuestra incremento: una prueba causal requiere
control/asignación y medición común como plantea el diseño de 21nov.

Facebook orgánico dispone del transporte registrado Android, aún con QA física
del token p60 pendiente. iOS público sigue agregado por brazo; no prometer ficha
individual por comentario. Instagram y paid no heredan automáticamente el
transporte `facebook/organic_comment`: preparar primero medición comparable y
cohortes propias. Mientras esa cobertura falte, clasificar el contraste como
pendiente o descriptivo, sin anunciar un canal ganador.
