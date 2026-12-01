# Operación autónoma del experimento de captación

Autorización humana: 30/11/2026. El titular pide programar la continuación de
comentarios, mejorar el experimento y crear/validar hipótesis con más autonomía
para identificar los canales y mensajes que consiguen publicadores. Esta guía
ejecuta ese alcance; conserva el [contrato de atribución](campaign-attribution-handoff.md),
el [diseño estadístico](superpowers/specs/2026-11-21-rescuer-acquisition-experiment-design.md)
y las asignaciones de la [ola 3](campaign-placement-wave3.md).

## Agenda y fuentes de verdad

Un único seguimiento recurrente en este chat, todos los días a las **10:00,
America/Mexico_City**. Los lunes realiza además el análisis semanal dentro de la
misma ejecución. Es una elección operativa de Codex, no un horario impuesto por
el titular. No crear otro proceso que escriba sobre los mismos ledgers.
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

## Ciclo diario

1. **Reconciliar.** Leer handoff, esta guía, reporte, hipótesis y último progreso.
   Verificar rama, HEAD/remoto y cambios ajenos. Para datos, leer primero los
   ledgers reales; el último corte conocido es 104 envíos, no una cuenta que se
   incremente por recordar tareas. Una sola persona/agente escribe cada ledger.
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
   Atender preguntas recibidas con la misma política útil en todos los brazos;
   sin privados ni recordatorios no solicitados. Respetar peticiones de no contacto.
4. **Continuar contactos pertinentes.** Agotar primero el saldo elegible de la
   ola 3 con sus mensajes, tokens y reglas congelados. Próximo bloque completo
   reservado: 6, de perros. Balancear por asignación, sin elegir el brazo con más
   resultados tempranos. Tanda operativa predeterminada: hasta cuatro bloques
   completos (16 contactos) por ejecución, sin mínimo ni cuota a cumplir; terminar
   antes si no hay casos elegibles o aparece una restricción. Conservar ambas
   identidades, criterio de 0–6 días, área declarada/probable autorizada, autoría
   propia y deduplicación de todas las olas. Registrar municipio desconocido como
   tal; no convertir esquemas históricos sin `geographicStatus` en declarados.
   Verificar cada envío asentado antes de contar; ante timeout comprobar sin
   reenviar. Pendientes de moderación permanecen en el denominador. No eludir
   restricciones cambiando perfil, grupo o cuenta, ni responder captchas sin la
   intervención exigida. Usar sólo el control de navegador autorizado y disponible.
5. **Aprender.** Actualizar hipótesis con lo observado y su limitación. Si falta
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

Una falta de conexión no detiene el análisis/preparación independiente. Registrar
qué no pudo consultarse y el último dato válido; evitar repetir en cada ejecución
la misma solicitud de acceso o una tarea ya completada. No inventar nuevos envíos
cuando el navegador no está disponible. No solicitar otra vez una mascota real
de QA si el titular aún no la tiene ni fabricar fichas para medir marketing.

## Análisis semanal y reglas de decisión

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
