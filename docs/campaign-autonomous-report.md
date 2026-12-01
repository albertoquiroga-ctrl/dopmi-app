# Captación de publicadores — último corte verificado

Corte de resultados del **30/11/2026 a las 20:33 de Monterrey** (01/12/2026 02:33 UTC).
Reglas del seguimiento: [operación autónoma](campaign-autonomous-operations.md).
La rutina está activa en este chat todos los días a las **11:00 de Monterrey**.
Si el programador la despierta antes de esa hora, espera hasta las 11:00 para
iniciar el trabajo de campaña.
Los lunes incorpora la revisión semanal. ID operativo:
`dopmi-experimentar-y-captar-rescatistas`. Todavía no se acredita su primera
ejecución programada; la consulta inferior se hizo durante la configuración.

## Resultado observado

| Cohorte orgánica | Contactos documentados | Etiquetas no QA habilitadas | Fuentes Android consentidas retenidas | Primeras fichas enviadas | Primeras fichas aprobadas |
| --- | ---: | ---: | ---: | ---: | ---: |
| Piloto 60 | 60 | 60 | 1 | 1 | 1 |
| Ola 2 | 24 | 24 | 0 | 0 | 0 |
| Ola 3 | 20 | 48 | 1 | 1 | 1 |
| Total | **104** | **132** | **2** | **2** | **2** |

QA separada: una etiqueta original habilitada y cero fuentes/eventos observados.
Los tres hitos de mensajes están en cero para estas fuentes. No se consultó
contenido de mensajes, cuentas privadas ni identidad de quien publicó en la app.

Una ficha viene de R1/perfil personal del piloto; la otra de R3/DopMi en ola 3.
Ambas usan el mensaje de beneficio v1 y provienen de enlaces colocados en casos
de perros. Eso describe dos resultados: **no prueba que ese texto, perfil o
especie sea mejor**, ni que las cuentas de la app sean las autoras contactadas.
Los envíos/aprobaciones ocurrieron el 27nov; la relación por token coincide con
los ledgers privados. No se publicaron comentarios adicionales en esta revisión.

## Cobertura y madurez

- Cero fuentes han cumplido 336 h desde sus clics validados del 27nov; estos
  relojes cumplen el 11dic. Las fichas ya observadas no desaparecen por inmadurez,
  pero no hay cierre de ventana que permita comparar resultados finales.
- Los 104 contactos son envíos documentados a distintos momentos. Su visibilidad
  actual y las respuestas no se revisaron en esta consulta de servidor. Recuperar
  como tardíos los cortes públicos vencidos del 27–28nov, sin fabricar historia.
- En ola 3 quedan 28 lugares sin asignar y los mensajes/asignaciones congelados.
  Su corte social previo es 10 por perfil, 12 gatos/8 perros y 10 municipios
  declarados/10 zonas probables. Los esquemas anteriores conservan su propia
  clasificación; no imputar municipio confirmado a sus textos ambiguos.
- No hay conteo verificado de clics humanos/descargas, ni acceso nuevo a métricas
  pagadas de Vercel. iOS continúa agregado por brazo; Meta/Google carecen aquí de
  un benchmark concurrente de primera ficha verificado.
- Minutos y costos históricos no están medidos: no calcular un CPA total con
  ceros supuestos, ni usar instalaciones o respuestas como primeras fichas.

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

## Próxima ejecución

El martes 1 de diciembre, al terminar la revisión de las 11:00, informar en este
chat los comentarios nuevos verificados en la ejecución y las primeras fichas
aprobadas vinculadas a los enlaces del experimento desde el último corte agregado
(01/12 02:33:19.758133 UTC). Excluir QA, dar la hora del nuevo corte y distinguir
los conteos nuevos de los acumulados. Reportar los ceros verificados y señalar
cualquier cifra que no haya sido posible comprobar. Describir qué se observa por
mensaje y por perfil (personal o DopMi), qué sigue incierto y la siguiente hipótesis.

Revisar cortes públicos vencidos, obtener nuevo agregado sin repetir conversiones,
medir minutos y continuar bloques de la ola 3. Preparar una sola comparación
posterior a partir del [registro de hipótesis](campaign-hypotheses.json), conservando
control y trazabilidad. Auditar medición pagada antes de comparar canales.

Consulta PROD de sólo lectura a 02:33:19.758133 UTC y desglose por token a
02:33:41.315683 UTC. Recibos y cruce con ledgers quedan en
`.tools/campaign-placement-pilot/autonomous-marketing-20261130/`, fuera de Git.
