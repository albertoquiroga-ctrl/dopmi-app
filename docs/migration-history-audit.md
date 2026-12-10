# Auditoría del historial de migraciones

## 10 de diciembre de 2026 — Visibilidad por respuesta sobre una mascota

Producción registró `20261210221736 / adoption_response_visibility_20261210`. Corresponde a `20261210201500_adoption_response_visibility.sql` del producto `3e21ff89cd2a85911dc3a45c46f7e8d18e1e4c5e`, con SHA-256 del archivo Git `259e10988c237da77c2c4f13c37047e86335e788c3a27bf57a7676bf6b268330`. El integrador aplicó la migración una vez. La lectura posterior cotejó los cuerpos de las 20 funciones con el archivo publicado y confirmó la presencia del índice. [Recibo de aplicación](https://github.com/albertoquiroga-ctrl/dopmi-operaciones/issues/19#issuecomment-7602341086) · [Comprobación independiente](https://github.com/albertoquiroga-ctrl/dopmi-operaciones/issues/19#issuecomment-7602345226)

## 1 de diciembre de 2026 — Control de Meta previo al registro

Producción registró **20261201213116 / separate_meta_lifecycle_gate**, que corresponde
a `20261201212758_separate_meta_lifecycle_gate.sql`, SHA-256
`43e8da05905d09e94e575645448418b13530bbf7f9831754f5e77ee53131763a`.
A las 15:31:32 CDMX, los controles de eventos de adopción y de medición previa al
registro estaban apagados. La entrega programada estaba inactiva y la purga estaba
activa. Los clientes anónimos y autenticados conservan acceso a la consulta de
estado booleana. La tabla de configuración sigue siendo privada.

La regresión local reprodujo que abrir los eventos de adopción también abría la
medición previa al registro. Tras la migración, PostgreSQL y PGlite verificaron las
16 aserciones de estados y permisos, las 37 del recorrido de prueba y las 111
del envío de eventos. La CLI de Supabase verificó las 16 aserciones en una base
local desechable.

## 25/11/2026 CDMX — Reportes de adopción en PROD

Autorización humana de esta conversación: «Dale». Fuentea8601c25/CI45717438879
cuatroSUCCESS. Aplicada en `ysaoeuidcvgtlmphmeyb` una sola migración confirmada:
**20261126030428 / adoption_detail_reports_20261125** (fechaUTC26; CDMX25).
Mapea `20261125222901_adoption_detail_reports.sql`, SHA256
`8e8e3d2ce1c8d2646c1163211a8f7375aefef18d4b1e26f8dd63123dc232eb05`.
Wrapper transaccional revisado SHA256
`e8eb7b09e1bbfc7b807a59e60776437e2b1f8d0962ba65fc2082294f03c54aa5`.
Postflight confirmó SQL guardado exacto, historia76→77 con prefijo76 intacto
(`cabd8b8e970d585faca91f2560a7b733`), funciones anteriores intactas
(`e0cc31586a0089bc08b40bccc91d575e`), RLS/ACL correctas, inicio único y cero vistas.
Sin reparaciones, renombrados ni replay. Una llamada inicial perdió el transporte;
reconciliación comprobó ausencia de objetos, historia76 exacta y mutex libre antes
del intento confirmado. No se presume fallo/éxito sólo por el error de transporte.
No otras funciones, conversaciones, finanzas, flags o campañas modificadas.


## 22/11/2026 — Eventos Meta de adopción aplicados en PROD, medición cerrada

Fuente `b471bdafbac8e092915601c4155d04ffe3979f50`,
[CI45080438018](https://github.com/albertoquiroga-ctrl/dopmi-app/actions/runs/45080438018)
con cuatro SUCCESS: ios, flutter, identity-and-adoption-backend y web-and-database.
Una aplicación `apply_migration` en `ysaoeuidcvgtlmphmeyb` como
**20261122232424 / meta_production_adoption_events_20261122**.
Mapea `20261122222303_meta_production_adoption_events.sql`, 18561 B/SHA256
`a887670ec4fe8940725fe27187bf67a2149d9c0fc4d50579841258d5dea30ddf`.
Wrapper de 44077 B/SHA256
`8c64747539c36204e871e520cc842873beadfd736f101edbdeabd5a849e635fb`;
SQL concatenado en historia: 44077 B/MD5 `f1aa7597c5d536c9601de9b4220e67d9`
exactos. No renombrar, reparar ni reaplicar para igualar el timestamp local.

Lectura independiente a las 23:36 UTC: historia 75, 347 funciones y 94 tablas;
todas las comprobaciones postflight TRUE. Las 74 entradas previas conservan MD5
`bf001b9255ec180600bd968295d77f58`. Las 335 funciones anteriores conservan
OID/cuerpos/ACL/owner/proconfig/SECURITY DEFINER y demás atributos;
las 91 tablas y `profiles` conservan columnas, defaults, restricciones, índices,
triggers, políticas, RLS, ACL y propietarios. Fingerprints previos de funciones
`545252f697e3a26dc2f9f67e0819d2fa` y tablas `fad2e1fcc12878a56b32d8520e477262`
intactos. `is_adoption_reply` sigue nullable y sin default/backfill.

Doce funciones y tres tablas privadas nuevas; RLS sin políticas públicas ni
CRUD directo de cliente o worker. Las RPC de producto quedan autenticadas;
gate/claim/ACK/purga, sólo servicio. `dopmi_send_message_meta_v2` delega a V3
conservando `message/signals`; el submit conserva la transición canónica y
excluye correcciones privadas. La preferencia propia fija en servidor la adenda
`meta-ads-2026-11-22`, independiente del consentimiento general. Gate OFF,
preferencias 0 y outbox 0 comprobados; recepción de eventos PROD pendiente.

`meta-ads-worker` v1, ID `b0161e74-5a33-41d0-b8c7-3788a03fefe7`, ACTIVE y
verify_jwt=false con autorización propia. Recibo operativo: POST sin credencial 401,
GET 405 y POST autorizado con gate cerrado 200/0 entregados/0 omitidos/0 fallidos.
Par Vault dedicado configurado. Instalador cron SHA256
`9d1518bf03025e03486776c51dad3e7348a18f1d855b2a044edd56e71015b90f`:
`dopmi-meta-ads-purge` activo cada 15 min; `dopmi-meta-ads-worker` pausado,
frecuencia cada 2 min. Readiness independiente confirma los tres jobs anteriores,
extensiones y privilegios intactos, pareja Vault única/URL PROD correcta y
gate OFF/preferencias 0/outbox 0. La purga se programa independientemente de la entrega.

Evidencia privada en `.tools/meta-production-20261122`: recibos del servidor,
postflight, instalación y verificaciones. SQL: 111 pgTAP en PGlite/PostgreSQL 17.6/CLI;
wrapper 24/24 y control cron 15/15 locales; estos últimos usan adaptadores sintéticos,
no acreditan entrega real. Codemagic `6b037b2b3b42a788f941ec41` terminó14SUCCESS;
2.3.11(439) disponible interna en Play, artefacto/firma/perfilPROD comprobados.
QA Samsung, recepción visible de ambos eventos PROD y publicación pública del
mismo binario siguen pendientes antes de activar los pilotos.

## 22/11/2026 — Señales de valor de adopción confirmadas en PROD

Fuente `a24408beeb664d48f15b1bd90e9a8c578602659e`, CI45065888007 cuatroSUCCESS.
Una aplicación `apply_migration` en `ysaoeuidcvgtlmphmeyb`:
**20261122204434 / confirmed_adoption_value_signals_20261122**.
Mapea la fuente local `20261122194736_confirmed_adoption_value_signals.sql`,
11051B/SHA256 `669dd8fa5b3bfd809d85cffa270ac37a3d07c6a557d37021076f80f3a5ddd23d`.
Wrapper41802B/SHA256 `61bafe61bce76184fa05776f281ae0ee5aaf5ec090f616a610563e4ae2bc708e`;
SQL concatenado en historia41802B/MD5 `9751b40c90518f4032ba2c633779622b` exactos.
No renombrar/reparar/reaplicar para igualar el timestamp local.

Readback20:44:44UTC:74migraciones, las73 anteriores exactas; seis funciones nuevas,
tres cuerpos anteriores con OID/defaults/ACL conservados, resto de funciones y
esquema/RLS sin cambios. Columna nullable `is_adoption_reply` sin default/backfill;
NULL conserva incertidumbre histórica. Nuevas RPC sólo autenticadas y helpers
privados sin acceso de cliente. RuntimeSQL, cron3activos y registro actual de
campañas idénticos al preflight. Al corte había60filas noQA habilitadas en ese
registro; son configuración, no contactos/instalaciones/actividad. Esta operación
no activa ni apaga campañas o servicios.

Reserva única/recibo y diez comprobaciones postflightPASS en
`.tools/qa-analytics-quality-20261122/server`. Fuente23pruebasPostgreSQL real y
wrapper18pruebaslocales, revisión independiente sinP1/P2. Sin llamadas de negocio
ni eventos de QA en PROD para comprobarlo. La recepción GA y distribución móvil
son comprobaciones separadas.

## 21/11/2026 CDMX — Elección explícita de Analítica en PROD

Fuenteaf0e2274f13a51c10a13e8579fd932f35f1ebf58, CI44878177593 cuatroSUCCESS.
Tras autorización del titular, una aplicación `apply_migration` en
ysaoeuidcvgtlmphmeyb como **20261121223246 /
usage_analytics_explicit_choice_20261121**. Mapea la fuente local
`20261121062012_usage_analytics_choice.sql`,4673B/SHA256
`4028bc86dfe2e3f1f227112c7d197ae9bd1bc71962681bf790ec4c3434a13080`.
No renombrar la fuente, reparar historia ni reaplicar para igualar timestamps.

Wrapper aprobado18468B/SHA256
`7bb6e22e4ea329760e46977da0ebefe84bff73279c701b114a30085d00fd9412`:
transacción única con guardas antes/después. Ensayo local12/12PASS; fuente nueva
12/12 con PostgreSQL real, incluidas contenciones de primera elección. Postflight
remoto: cuatro conjuntos/16condicionesPASS, historia71→72 y prefijo71 MD5
`7c11e252392ec5fd42f47a3ed8f4e871` intacto. Cuerpos/OID/ACL existentes,
relaciones y contratos legacy cotejados; recibos inicialmente vacíos, sin backfill.

La tabla nueva `private.dopmi_usage_analytics_choices` tiene RLS sin políticas y
ningún CRUD cliente; la RPC nueva `public.dopmi_choose_usage_analytics` es
SECURITY DEFINER deliberada, sólo authenticated y con actor activo/confirmado.
Esos objetos aparecen en dos categorías de asesor: RLS sin política (INFO) y
función definer autenticada (WARN). Son avisos nuevos intencionales con ACL
verificadas, no hallazgos que puedan atribuirse todos a historia previa ni una
afirmación de ausencia de avisos. Recibos privados en
`.tools/analytics-choice-20261121/server/{apply.receipt,postflight.authorized.actual,security-advisors.actual}.private.json`.
Este registro acredita SQL aplicado; no instalación, elección real de un usuario
ni aceptación del candidato móvil.

## 20/11/2026 CDMX — Adopciones en perfiles sin sello

Corrección solicitada por el titular sobre el release 2.3.8 (418).
Fuente `5fa23089810ee9befe9373ec836a3e7a75a1c0fc`.
Archivo `20261121012608_public_profile_adoptions.sql`, 1278 bytes,
SHA256 `43c969cc77573dee2bed7dfd1b5f7676f9950ff05be41e42aad2a441ff905dbe`.
Una aplicación MCP como `20261121013358 / public_profile_adoptions_20261120`.
Postflight confirmó historia 69→70 con prefijo íntegro, OID 17774 y permisos
de la función preservados. Coincidieron los hashes del resto de funciones,
las fichas del propietario, sus ediciones privadas y su cuenta.

La función de respaldo añade `adoptions` con estado publicado y dueño
coincidente mediante la proyección pública existente. Las siete regresiones
pasaron localmente y en el trabajo de base de datos de CI 44850391244.
El trabajo de integración Auth/Storage/adopciones también aprobó. Móvil
conserva las fuentes de 418; sus trabajos repetidos del pipeline seguían en curso
al comprobar esta aplicación. Revisión de código y seguridad sin bloqueos.
API pública devuelve una ficha y Samsung 418 muestra la foto en el perfil,
la abre en el detalle correcto y permite regresar.

## 29/10/2026 — Foundation PROD aplicada y verificada, sin LIVE activado

Autoridad técnica: beta de producción limpia solicitada por titular; ejecución
aditiva necesaria, sin cobros/flags nifixtures. Fuente75d5963a/CI40798988780
cuatroSUCCESS, revisiónestática exacta sinP1/P2. Preflight03:00:22UTC coincide48
historia/MD5/bytes, Auth/Storage/perfiles/donaciones0, cincoextensiones/sincron.
Payload70fuentes547687B/SHA256ba7347dc82126d4b056a84ded099ffdbaf63197a44a7c8d7e9a23a944a5a2af5,
manifest5bc8135a…3d5ff4/amboslegales exactos. Una reserva03:05:13UTC y un applySUCCESS:
20261029030514/codex_production_beta_schema_20261028. Historia48→49;48anteriores
MD5/bytes exactos. MD5 statements::text nuevo6855a6ca78cc868c42940526f9c5986d,
549515B (representaciónJSONdehistory, distinta delpayloadSQL).
Postflight03:05:27UTC:43tablasRLStrue/151funciones/bucketsprivados; Auth/perfiles/
donaciones/Storage/medios/colas/cohorte/grants/productos/destinos0. ModoSQLTEST,
video/Tienda/preview/enlacesOFF, cincoextensiones/sincron. No bootstrapadmin,
credenciales, seed, cobros o migraciónDEV. Recibos privados production-delta/
apply.reserved y postflight.actual. No reaplicar/repair/renombrar.

ConnectPROD posterior (28/octCDMX,03:40UTC29oct): fuente1c7c4fae/CI40810594540
cuatroSUCCESS, código/seguridad independientes cerrados y33focalesPASS. Archivo
20261029012454_connect_account_webhook_context.sql4464B/SHA2562dea63d6ca42cfbc6a0eb3bce4a971fa542e0d6d71a3ba07af3885ac8491fcb1,
exacto GitLF. Preflight49/queue0/Auth0/donaciones0/SQLTEST/dispatcherMD5
1211fed6f787a1efbb64de1bbed205c0. Una reserva/applySUCCESS:
20261029034038/production_connect_account_webhook_context; postflight03:40:55UTC
historia50/prior49exactas, dispatcherOID35105/ACLpostgres+servicepreservados,
nuevoMD542ee8b93847ee06b742239c3cba69cb8, helperinvoker/search_pathvacío/EXECanon,
authyservicerevocados. Conteos0/SQLTEST. HistorynuevoMD55085b9b99467c0b803a9b45c809fadfa,
4470Brepresentación. Sinwebhooks/Edge/secretos/flags/cobros enestaoperación.
Recibo privado connect-production-apply.reserved; no reaplicar.

Worker PROD29oct: un apply autorizado14:20UTC, SQL e7d4c4cc…e25823, abortó
con P0001 al resolver/consultar secuencia cron. Observer14:21:30UTC confirma
rollback completo: historia50/prefijo y digest exactos, sin pg_cron/pg_net/job,
finanzas0 y modoTEST. Vault nuevo y Edge ya guardados se conservan. No entrada de
historia aplicada ni HTTP; no repetir el apply consumido. Paquete fallido archivado
privadamente en worker-production/failed-attempt1. Fuente pg_cron sin OWNEDBY
explica defecto del resolvedor; error combinado no mide permisos por separado.
Correctivo OID+dependencia DEFAULT/ACL reales mantiene pausa/currval y requiere
su nuevo permiso de ejecución, aún pendiente. No grants ni reparación de historia.

Actualización29oct18:45UTC: titular pidió continuar producción después del paquete
correctivo concreto presentado; recibo apply-correction1 registra esa autoridad.
Una reserva/aplicación SUCCESS:20261029184515/dopmi_production_worker_paused_install,
SQL33f3e03ad16017be2586a21972c6cedd0be3721fca639efc535db3a9053fce98;
historia51/prior50MD5e30f83080cb38df825518a90539a029d exactos, cuerpo exacto,
statementsMD5283a2c7485d796f2329fc1a0c4da476c. pg_cron1.6.4/pg_net0.20.4,
único job1PAUSADO/* * * * */runs0/HTTP0/finanzas0. SecuenciaOID35266/relkindS,
dependenciaDEFAULT válida/SELECTtrue/USAGEfalse; pg_get_serial_sequenceNULL
no indica falta de SELECT. Vault metadata exacta y secreto existente preservados;
sin grants nuevos, HTTP, extracción token, cobros ni modoLIVE. Postflight18:45:16UTC
y comparación SQL exacta inspeccionados independientemente por seguridad/proceso.
Recibos worker-production/correction1-*.actual.private.json; no reaplicar.

29oct22:13UTC, preparación cerrada F1: owner actualizó sólo el binding de entorno
TEST→production, SQL44907632…e30a6c del manifestb985f22c…c12682 revisado. No DDL ni
schema_migrations: historia51/hashf577674c…16ce1 exactos. Antes se añadieron11variables
no secretas con masterLIVE/Guardian/native/walletsFALSE,4credenciales previas intactas.
Postflight22:13:08:job1pausado/comando exacto,10tablas operativas0/HTTP0/admin0/
aceptacionesLIVE0. No afirmar activación financiera o conciliación. Recibos
financial-activation/{closed-preparation.execution.reserved,closed-postflight.actual}.private.json.

## 28/10/2026 — Producción restaurada: cotejo48; delta preparado sin aplicar

PRODysaoeuidcvgtlmphmeyb fue restaurado una vez; healthy. InventarioSQL23:07UTC:
48migraciones/Auth0/Storage0/40tablas, cincoextensiones/sincron. Cotejo posterior por
SQLEditor:47MD5normalizados coinciden; h10_auth_reference_cleanup20260928221656
difiere sólo en comentarios/formato frenteaGit20260928223000. Sus dos sentencias
FK son idénticas y pg_get_constraintdef confirma ambas ONDELETESETNULL. No reparar,
renombrar ni repetir estas48migraciones. SQLMCPtuvo timeout300s+sonda25s; no se
reintentó para obtener el cotejo, que cerró porGUI. Receiptprivado production-history-content-compared.

Delta propuesto70fuentes:67ausentes+B2modo+2legales, 547687B,
SHA256ba7347dc82126d4b056a84ded099ffdbaf63197a44a7c8d7e9a23a944a5a2af5.
Unatxexterna y63wrappers retirados reversiblemente; revisiónestática independiente
sinP1/P2. Conserva SETLOCALlock2s/statement30s de fuentemensual hastaCOMMIT.
Manifest5bc8135a…3d5ff4/preflight48historia exacta+vacíos/guardas RLS/defaultsTEST/OFF.
Sólo preparado; no apply ni historia49 acreditados. B2fuente83e6e6fc/CI40793197789
cuatroSUCCESS; nuevasdoslegales aún requieren CI del próximo candidato antes de aplicar.
No bootstrapadmin, fixtures, cronDEV, datos/medios/credenciales copiados desdeDEV.

## 27/10/2026 — PendingStripe de nuevos casos aplicado en DEV

Fuente f82134f59f21bf09774d22f1128d059bea5a4477, CI40528719305 cuatroSUCCESS.
Plataforma20261027164055/codex_f693_pending_stripe_support_cases_v1 corresponde a
Git20261027133656_pending_stripe_support_cases.sql:30329B/LF,
SHA2568049d2859c701abe954fe963a6d7e39f3746f06df0f29bbab4d05943fa633fdf.
Payloadguardado289958B/SHA2567d6a4c234a1a32403dccc41adb09fddc590806fb092e2cb09224a57135f73cc9,
MD5remotof418713546b8e4d633fc847fc3eb2ed7. Historia85→86;85anteriores exactas.
Postflight16:46:18UTC19TRUE; funciones9/ACL/auditoría/defaults/filas protegidas,
OFF/jobs/legado preservados. No reparar, renombrar o reaplicar.

V1rechazada42883 y V2timeout quedaron conciliadas sin aplicación. Un reinicioDEV
observado16:28UTC recuperó lecturas;16:32:59 confirmóhistoria85antesV3. No másrestart.
Inventario posterior:32versiones+1 (Guardian132); demáscampos/EZBR exactos, sin
nuevodeployEdge. Querymaterializedreadonly19TRUE en1.824s. Auditoría histórica
compara todascolumnas previas, excluyendo sólo3aditivas tras exigiruser/user/NULL;
no filtra filas ni relaja checksfinancieros. Recibos privados pending-stripe-dev-v2/,
pending-stripe-dev-v3/ y pending-stripe-release/. CredencialStream sólo reemplazada
con autorización propia;34metadatos/otros33intactos y serviciosOFF.

## 27/10/2026 — Soporte, recibos y tarjeta nativa agrupados en DEV

Autoridad técnica continua24/25oct, fuente b50ed67696dae532bccde80aa4736283a3059508,
CI40492133689 cuatroSUCCESS. Un apply reservado y exitoso:
codex_f693_support_ledger_native_card_v1, plataforma **20261027115406**. Corresponde
a tres fuentes Git aditivas, sin renombrar/reparar/reaplicar historia:

- 20261027081500_support_other_topic.sql:3958B/SHA256141f3800…f0c4d2.
- 20261027103000_received_ledger_presentation_receipts.sql:4726B/454a725b…11c62f.
- 20261027141000_independent_native_saved_card.sql:8592B/fcf941af…5865a5.

Payload agrupado101938B/SHA2562519c0fdd47d44e7c1424bf89ea166f7c796338be3d0355ca4a907e87d916bce;
MD5 remoto **2fdee303005a34a3c0c29cc3c98938cb** idéntico. Historia84→85,84anteriores
exactas; postflight11:54:22UTC nueveTRUE: catálogo, filas protegidas, configuraciónOFF,
jobs y legado conservados. Proyección externa excluye sólo refund_checked_at;
checksum completo antes/después dentrotransacción no excluye campos.

Después un deploy guardian-client130→131 ACTIVE, mismoID/JWTmanualpreexistentefalse,
28fuentesLFexactas al bundlee82c2993…41dd666 y otras31funciones intactas. Sólo cuatro
deltas reales revisados: index,guardian-client,native-saved-card y payments.mjs (fix
Connect ya canónico en payments108).34metadatos iguales11:59:23UTC, video/cleanupOFF,
Tienda/enlacesOFF, job6pausado. Código/seguridad independientes cerraron los readbacks.
Sin smokeStripe, cobros, ON, build o aceptación atribuida. Evidencia y reservas únicas:
.tools/integral20d21-20261018/f693/dev-operation/v3/.

## 24/10/2026 — Historial privado de método de pago aplicado en DEV

Autoridad: objetivo vigente del titular para cierre integral autónomo; paquete
concreto revisado por código/seguridad, una reserva y un apply exitoso.
Proyecto ohqxranynackjignryep, fuente f348383fdb539bcf16d3234c630a7824984ee766 /
CI40072205329 cuatroSUCCESS. Nombre codex_historical_payment_method_snapshots_v1;
plataforma **20261024071929** corresponde al archivo local
20261024063200_historical_payment_method_snapshots.sql (SHA2568a804729…28b71e).
Payload guardado y transportado idénticos: **33422bytes/c9daa01d…3057d7f**.
Historia83→84/digest4317577e75af67521be77d9c53f78991; las83 entradas anteriores,
incluidos nombres y statements, intactas. No replay/repair/rename ni ajuste manual.

Preflight07:17:41UTCreadytrue; aplicación única reservada, success y postflight
07:20:01UTC con11true: funciones/ACL/tabla privada/trigger/0snapshots antes de
Edge/flags/jobs/legado/historia exactos. Después se desplegaron sólo payments79,
payment-worker97,stripe-webhook97,guardian-client90: GET de6/31/30/28archivos
idénticos a bundles revisados, mismos IDs/auth/verify_jwt=false. Las otras28
funciones y todos los campos de negocio protegido siguen iguales (07:22:58UTC).
34digests iguales/OFF reobservados07:29:18UTC; limpieza/job6 pausados.

Sólo snapshot opcional del Charge TEST conciliado para su donante; receptor
siempre sin tarjeta, historial antiguo nullable. Sin backfill, proveedor,
cobros, edición financiera, flags o crons. Aplicación no acredita Play/dispositivo.
Revisión independiente posterior de RAW/SQL/GET/baseline cerrada sin hallazgos.
Evidencia única: historical-payment-method/dev-operation/execution dentro de
.tools/integral20d21-20261018; binding operativo b7710d3f…3c16ad conservado.

## 22/10/2026 — Tienda privada TEST inerte aplicada en DEV

Permiso específico call_67887b8d301242bcb9fad43aed9e4cab; unapply_migration codex_store_private_test_preview_inert_v1 success, plataforma20261023030801→fuente local20261023013846_store_private_test_preview.sql (GitSHA256d2172d1a080d2a5e0c4d1a26b1e82fd28c3d81744687be25822eb7a57bff7bf7). Paquete fuente932f5fa40a8c000c469eef5de519040fc0cb34a4302980216a729e91fa7f63bd/13730B; transporte añadió exactamenteCRLFEOF, query/statementremoto48fd1bc1325e03d2b18449f2c4d44d007f147bf761dd87ade7a921b0a65090e0/13732B. Cuerpo/tokenssin cambios y recibos UTF8exactos conservados; no igualar ambos hashes ni reaplicar. Historia82→83,82anteriores íntegros, digestactual71cb57b4fba470db5eddc632c8d52a0a. Preflight03:07:38UTC readytrue/postflight03:08:26UTC14true/historyreadback03:11:15UTC. CuatrotablasprivadasRLS/tresfuncionesexactas, preview/enlacesOFF/grants-productos-destinos0; comercial/video/job6OFF intactos. Código/seguridad independientes cerrados. No reparación/replay/rename, Edge, grant, seed, ON, build, dinero ni aceptación. Recibos store-private-preview-design/dev-operation/execution.

## 19/10/2026 — Base integral 20d21 aplicada en DEV, funciones apagadas

Autorización: continuación nocturna del titular para ejecutar el plan integral; dinero TEST y activación comercial/proveedor separados. Una sola `apply_migration` exitosa, nombre `codex_integral_video_store_foundation_20d21`; plataforma asignó **20261019062129**, correspondiente al archivo local `20261019041400_integral_video_store_foundation.sql`. SQL canónico SHA256 `e082efcf5644a6ea418af37a9508edf9a99027b8922c41c1c9dac2d9b62b2750` (44,655 bytes). Sin replay, repair ni rename. Preflight inmediato 81 filas; postflight 82, las 81 versiones/nombres/MD5 de statements/bytes intactas, una nueva; 22 cuerpos, RLS de siete tablas, permisos RPC, índice y triggers cotejados. SQL Video/Tienda OFF. Flags Edge `DOPMI_VIDEO_ENABLED=false` y `DOPMI_VIDEO_CLEANUP_ENABLED=false` guardados y comprobados antes de desplegar.

Sólo se desplegaron `video-media` v1 y `video-cleanup` v1, autenticación manual revisada y `verify_jwt=false`; recuperación remota acredita respectivamente tres/cuatro archivos con bytes exactos. Las 30 funciones anteriores conservan id/versión/hash/config frente al preflight inmediato. El snapshot más antiguo tenía versiones inferiores con hashes iguales: se conserva su rechazo y conciliación; no se atribuye causa o actor. Cinco smokes HTTP PASS: lista pública vacía/deshabilitada, carga cerrada, cleanup GET405 y bearer ausente/incorrecto401; catálogo ejecutado como `anon` devuelve deshabilitado/vacío. No proveedor, scheduler, catálogo comercial ni dinero activados. Evidencia privada y reserva de intento único: `.tools/integral20d21-20261018/overnight-dev/`; recibo de build en `overnight-release/dev-release-ready.private.json`. Esto acredita despliegue DEV apagado, no Stream real, dispositivo ni aceptación.

## Retención social soportada — DEV17/10/2026, primer run verificado

Readback posterior: primera ejecución del job5 desde el envío, **run90561 succeeded**,17oct23:17:00.360091–00.433803UTC, después del COMMIT22:38:30UTC. Query vinculada: ocho controles catálogo y tres ejecución true; historia20261017223822/79, otros4jobs/digestec53927d0145b1e417e4b30b8c334c84 intactos. Vencidos actuales0/0/0, antes3/0/1: conteos no acreditan IDs concretos eliminados. Root mantuvo cola única hasta lectura; sin invocación manual ni reprogramación. Evidencia privada first-scheduled-run.private.json y raw en paqueteV5. Este resultado supersede los pendientes de primera ejecución conservados debajo.

Proyecto `ohqxranynackjignryep`, autorización humana específica V5 SQL SHA256
`26d8c9f196212f2a7df8eee5c1ff67277ea52baafc805f425ced0621e8a5f6e6`.
Una llamada `apply_migration`, nombre `codex_social_operational_retention_v5_supported_api`,
registro remoto **20261017223822**, historia78→79. No replay/rename/repair/dbpush.
V3d81d…937c previamente rechazada42501 por LOCKcron.job y conciliada sin objetos;
su autorización/reserva quedan consumidas e intactas. V5 usa API nombrada oficial,
mutex cooperativo, detección de upsert mediante ID==currval y digest de otrosjobs;
no eleva permisos ni garantiza exclusión frente a actores no coordinados.

Fuente operacional DOPA17 privada `retention-review.sql` SHA256
`21f5579976eb8411f28cde34d390a0670c4e6047c10c3934dd28c2ed813a85e5`:
función+ACL+tres índices preservados byte por byte, sin integrar ni alterar
el archivo ajeno original20261010003248_social_verification_retention.sql.
Payload y manifiesto exactos en `.tools/b5-social-preparation-20261017/v5-supported-api/`.
No renombrar fuentes para hacer coincidir timestamps.

Preflight12true, historia exacta78, APIcron1.6.4/TEMP/observabilidad confirmadas.
Postflight ocho checks true: historia79 y anterior conservada, función exacta
postgres-only/search_path vacío, tres índices_expiry y job**5** exacto/activo.
Otros cuatro jobs conservan digest**ec53927d0145b1e417e4b30b8c334c84**.
Job horario `17 * * * *` GMT; primer run posterior al commit confirmado22:38:30UTC
esperado23:17UTC=17:17CDMX. **Aún no ejecutado/verificado**; no purga manual.
Root conserva la cola única hasta comprobar el mismo job y los otrosjobs.

## Entrega dde1 — aplicación DEV 8/10/2026 México

Preflight: siete cuerpos existentes coinciden con últimas definiciones del repo
anterior al delta, MD5 prosrc sin whitespace; definer/search_path vacío y ACL
conservados. Último remoto20261007034858; columnas, siete RPC, bucket/cohorte/consumo
nuevos ausentes. Backend632/632, pgTAP295/295 y delta18/18; pagos505/505 PGlite y
PostgreSQL real6/6 rollback. Aplicadas una vez por MCP, exclusivamente DEV
`ohqxranynackjignryep`, sin replay/repair/rename/dbpush/producción.

| Fuente local | Registro DEV | SHA256 archivo al aplicar | SHA256 blob candidato7e1a94c |
|---|---|---|---|
| 20261009000716_rescuer_inbox_active_selector_dde1.sql | 20261009030600 | 431ad1ad39344a0ecba60b012c5be12f08c47246df5bf32a53d9e5d614df0d71 | db0456ff709d65b49baa76d2a54fae1a596a4debbe21cc2145a73b1efde03f75 |
| 20261009000910_rescuer_public_contacts_dde1.sql | 20261009030606 | 4e33eaac5fb5a73bed23da8e82ba0c7ff280c92dc2f9c395e8c397732bb5bf7b | 659943bec669ba7468c9644fbadf0b7e64aec3c41e107c5b9f5869fcffdd3ec9 |
| 20261009001315_unified_payment_activity_dde1.sql | 20261009030608 | 7ab8a0b649213d0f4e0789844d09c59939092720c1b22887935ed1dd52f1048c | e091a507fcddae9ad4cb16b0a7f0056575755fb88a9088ed6e6b12fef18aa2a4 |
| 20261009001935_private_chat_photos_dde1.sql | 20261009030613 | ee79b9dc14b9189c9ba7e745a5aca051f4fc96834840491063f1589a398194ce | ee79b9dc14b9189c9ba7e745a5aca051f4fc96834840491063f1589a398194ce |
| 20261009002443_notification_events_dde1_retimestamp.sql | 20261009030615 | bff196bae039f73043900ad8bcbac07bc19517b07bff92428c7f3ef55f093495 | 317b1a89d441e6289f5663f7ea5a24908feb1d5495103541b38f96ec1c879ccb |

Hashes separados deliberadamente: archivos locales al aplicar preservaban CRLF salvo chat; Git guarda LF. Comparación normalizada LF coincide5/5 con el candidato. Contactos quitó solamente una línea vacía final antes del commit (hash local actual08e6c11…, al aplicar4e33eaa…); cuerpos SQL/semántica desplegada intactos, sin replay ni repair.

Postflight:22/22 cuerpos coinciden con SQL fuente; todos SECURITY DEFINER y
search_path vacío. Helpers privados sin EXECUTE anon/auth; RPC públicas sólo auth
salvo proyecciones públicas ya previstas. Cohorte/consumo RLStrue, SELECT revocado
anon/auth/service, ambas cero filas. Bucket chat privado/JPEG5MiB/cero objetos.
Cero perfiles con consentimiento/publicación de contacto activados. No matrícula
QA ni eventos históricos reconstruidos. HTTP DEV anónimo8/8 rechazos401/403 reales sin escrituras; AuthDEV y candidato
instalado siguen pendientes, no inferidos de DDL ni checks de catálogo.

Asesores post-DDL:44 tablas con [RLS sin políticas](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy),
incluidas las dos tablas privadas RPC-only con SELECT revocado comprobado;
105 [funciones definer autenticadas](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable),
incluidas siete nuevas RPC con actor/ownership probados localmente. Son avisos
esperados del modelo existente, no habilitación general de lectura. Ningún hallazgo
anónimo nuevo ni FK nueva sin índice; avisos históricos quedan fuera de este delta.

6/10, followup de conflicto bccd: el REST dirigido reprodujo timeout con versión vencida; PostgREST14 reintenta indefinidamente un40001 manual (troubleshooting oficial Supabase). Preflight contrastó las dos definiciones nuevas y el historial remoto20261006041524. Local20261006044300_rescuer_version_conflict.sql cambia exclusivamente el error de versión vencida de close_adoption/archive_support_case aPT409; diez casos SQL del delta aprobados antes del despliegue. Aplicada una vez enDEV como20261006044234/rescuer_version_conflict. Postflight: ambas usanPT409, sin40001, definer/ACLauthenticated=true/anon=false conservados. No replay/repair, APIs anteriores ni producción modificados.

## Actualización Rescatista bccd — preflight 5/10/2026 México

Local `20261006035705_rescuer_update_bccd.sql`, DEV `ohqxranynackjignryep`.
Preflight:65 antecedentes remotos, último `20261005052137/case_size889`;
nueva tabla de vistas y dashboardV2 ausentes. Siete cuerpos existentes comparados
contra PostgreSQL local reconstruido con todas las migraciones previas (incluidos
los patches de funciones): coincidencia completa. PostgreSQL remoto17.6.
Backend local598/598 más10 pruebas nuevas dirigidas aprobadas. Docker local
no disponible; concurrencia y PostgreSQL real se comprobarán en el gate final.
SQL aditivo; conserva APIs295, autorización, revisión y reglas financieras.
Aplicada una vez mediante MCP como `20261006041254/rescuer_update_bccd`.
Postflight:12 cuerpos nuevos coinciden con PostgreSQL reconstruido localmente;
nueve RPC sólo authenticated y tres helpers privados sin EXECUTE cliente.
Siete tablas privadas con RLS y SELECT anon/authenticated revocado; cero vistas y
cero consentimientos al activarse, sin reconstrucción histórica. Sin replay,
repair, renombrado, dbpush ni despliegue a producción. Flujos autenticados DEV,
concurrencia y aceptación instalada siguen pendientes.

Asesores: RLS privado sin políticas33→40 y RPC autenticadas87→96 corresponden a
las siete tablas RPC-only y nueve operaciones autorizadas. No se añaden RPC anon.
Se corrigió el único FK nuevo sin índice, owner de support_archives, con una
migración aditiva posterior `20261006041500_rescuer_archive_owner_index.sql`;
preflight índice ausente, aplicación única, postflight definición owner_id
comprobada. Los avisos históricos permanecen fuera del alcance de esta entrega.
Referencias: [tablas privadas](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy),
[RPC autorizadas](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable),
[índices FK](https://supabase.com/docs/guides/database/database-linter?lint=0001_unindexed_foreign_keys).


## Soporte privado — 2/10/2026, loop291

Local `20261002231534_private_support_requests.sql` → DEV
`ohqxranynackjignryep` `20261002233059/private_support_requests`.
Preflight:50 antecedentes remotos (último public_rescuer_metrics), tabla y tres
RPC ausentes, require_actor/is_admin actuales inspeccionados contra fuente.
Aplicada una vez por MCP, sin db push, replay, repair, rename ni producción.
Tres cuerpos desplegados comparados con archivo local normalizando whitespace:
coinciden. SECURITY DEFINER/search_path vacío, anonEXECUTEfalse,
authenticatedEXECUTEtrue. Tabla privada RLS=true, SELECT anon/authenticated/
service_role=false; cero solicitudes. DO remoto acredita rechazo sin actor de
submit, receipt e inbox, sin datos de usuarios ni solicitud persistida.

Gate previo434/434; cliente5/analyze limpio. No prueba Auth/REST autenticada ni
app instalada. Asesores antes27/16/70/1 y después28/16/73/1: una tabla privada
sin políticas públicas y tres RPC autenticadas deliberadas. Aislamiento
intencional y guardas reales cubiertas; avisos previos siguen sin resolver.
Referencias: [RLS privado](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy),
[RPC autorizadas](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable).

## H10 eliminación y producción — 28/9/2026

Test: `20260928205058_h10_terms_account_deletion.sql` → `20260928211754` y
`20260928211922_h10_account_deletion_content_retention.sql` → `20260928212147`.
La corrección local `20260928223000_h10_auth_reference_cleanup.sql` se aplicó por
MCP como test `20260928221654` y producción `20260928221656`. Cambia únicamente
las dos FK privadas de revisión a `ON DELETE SET NULL`, de modo que la evidencia
moderada sobreviva sin impedir retirar la identidad del revisor.

Producción `ysaoeuidcvgtlmphmeyb` se creó limpia y recibió secuencialmente las 47
migraciones existentes mediante MCP; sus versiones remotas `20260928220554`–
`20260928220743` corresponden al contenido local por nombre y orden. No usar esos
timestamps para reparar test ni renombrar archivos. Tras el despliegue: cero
usuarios/perfiles/aportaciones/adopciones/objetos Storage y ningún secreto Stripe.

## H10 credenciales Apple — 28/9/2026

Local `20260928154523_h10_apple_credentials.sql` → remoto `20260928155742`.
Antes se comprobó ausencia de tabla/RPC y presencia de auth.identities.provider_id;
historial remoto conserva las tres migraciones H9. Aplicación aditiva por MCP,
sin replay/repair/push. Después: tabla privada RLS, RPC sólo service_role, cero
credenciales. No altera perfiles, pagos ni firmas existentes.
Local original carecía de las tres correcciones H9; aplicadas sólo localmente
tras confirmar el defecto de notificación anterior. Suite PostgreSQL:254 aprobadas.


## Adición H8.6 — 26 de septiembre de 2026

Migración local `20260927033610_moderated_rescuer_profiles.sql`, aplicada por MCP como versión remota `20260927033251` con nombre `moderated_rescuer_profiles`. Es aditiva: tabla RPC-only para perfil público, auditoría privada, bucket privado y funciones versionadas de dueño/administración. No reutiliza legado ni cambia firmas consumidas por el build 253. La consulta posterior confirmó objetos, bucket privado, ausencia de lectura cruda anónima y denegación anónima de la RPC administrativa. PostgreSQL local fue reconstruido desde todas las migraciones y aprobó 243 pruebas; no se usó `db push`, reparación ni renombrado.

Migración correctiva local `20260927035600_public_case_guardian_progress.sql`, remota `20260927034007`: conserva la firma pública y reemplaza el agregado incompleto de donaciones por `dopmi_expense_funding`, que incluye asignaciones confirmadas de Guardián. La suite financiera detectó el defecto y sus 338 pruebas aprobaron después del arreglo. La definición remota contiene la fuente canónica y no consulta tablas privadas directamente.

## H8 descubrimiento — 26 de septiembre de 2026 (México)

Migración local `20260927020621_community_saved_reports.sql`, remota `20260927021744`: añade favoritos privados UUID de casos/rescatistas, búsqueda privada de conversaciones, marcadores de adopciones retiradas sin contenido y reportes con resolución administrativa auditada. No cambia firmas consumidas por el build 253. La migración siguiente `20260927021820_community_table_boundaries.sql`, remota `20260927021850`, registra políticas restrictivas para las tres tablas RPC-only. Ninguna concede lectura cruda a `authenticated`.

La base local se reconstruyó desde cero y las cuatro suites pgTAP aprobaron 213 pruebas. En remoto se comprobaron tablas, privilegios de RPC y denegación de SELECT. Los avisos de funciones autenticadas `SECURITY DEFINER` corresponden a puntos API deliberados con identidad/visibilidad comprobadas, `search_path` vacío y grants explícitos.

Migración local `20260927022451_public_case_favorite_state.sql`, remota `20260927022716`: conserva la firma de `dopmi_rescue_public` y añade únicamente el booleano `saved`, calculado para la identidad activa. Anónimo obtiene `false`; no se exponen el UUID del usuario ni las filas de favoritos. Las pruebas pgTAP aumentaron a 217 e incluyen guardar/reconsultar/reportar un caso aprobado.

Migración local `20260927022858_moderated_case_updates.sql`, remota `20260927023747`: crea un ciclo aditivo de avances y un bucket privado separado. Borrador, fotos y retroalimentación sólo se consultan por RPC autorizadas; el público recibe cuerpo/fotos/fecha del snapshot aprobado, sin propietario ni moderación. PostgreSQL local completo: 224 pruebas. Remoto: bucket privado, falta de SELECT crudo y ejecución de la RPC propietaria comprobados. `private.dopmi_case_update_reviews` conserva el aviso informativo de RLS sin políticas porque no se expone al API y sus grants están revocados.

Migración local `20260927024050_public_rescuer_and_impact.sql`, remota `20260927024547`: añade dos lecturas aditivas. `dopmi_rescuer_public` agrega exclusivamente perfil, publicaciones, casos y avances aprobados. `dopmi_personal_impact` exige sesión y limita cantidades a aportaciones confirmadas asignadas de la identidad activa; no entrega otro donante, Stripe, mensajes, documentos ni evidencia privada. Remoto: perfil anónimo permitido, impacto anónimo denegado e impacto autenticado permitido. PostgreSQL local completo: 230 pruebas.

Migración local `20260927030310_public_case_progress.sql`, remota `20260927025431`: conserva firma/permisos de `dopmi_rescue_public` y añade `target_cents`, además de restaurar sus agregados públicos `funded_cents` y `transferred_cents`. La meta suma sólo gastos aprobados públicamente; la asignación/transferencia suma cantidades sin identidad de donante ni identificadores del procesador. Remoto comprobado con cinco casos y PostgreSQL local completo: 232 pruebas. Los asesores no añadieron hallazgos; permanecen avisos generales ya documentados de RPC públicas deliberadas y tablas privadas sin grants.

Migración local `20260927031520_rescuer_dashboard.sql`, remota `20260927030616`: añade un resumen exclusivamente autenticado y acotado por `auth.uid()`. Devuelve estados/conteos propios, notificaciones no leídas y agregados financieros etiquetados; la actividad excluye donante, cargos, transferencias y cuenta bancaria. Acceso remoto del propietario comprobado y `anon` carece de `EXECUTE`. PostgreSQL local completo: 234 pruebas.

Migración local `20260927032540_case_adoption_link.sql`, remota `20260927031531`: añade `rescue_case_id` a adopciones con FK y unicidad parcial. `dopmi_save_adoption` conserva firma y sólo acepta un caso aprobado del propietario; no altera estados de revisión de ninguna entidad. La consulta directa sigue protegida por RLS. Remoto: columna/privilegios comprobados; PostgreSQL local completo: 236 pruebas, incluido rechazo de un segundo borrador vinculado.

Antes del cambio se reconsultaron las 22 entradas remotas y la ausencia de columnas/RPC nuevas. Migración local `20260927013712_adoption_discovery.sql`, aplicada por MCP como `20260927014731`: añade personalidad y coordenadas redondeadas a publicaciones, más `dopmi_discovery` sin cambiar `dopmi_catalog` ni otra firma consumida por el build 253. La RPC sólo devuelve distancia calculada cuando el cliente aporta ubicación completa; nunca devuelve coordenadas. No se ejecutó `db push`, renombrado ni reparación del historial.

Reproducción desde cero y `supabase test db`: cuatro archivos, 198 pruebas aprobadas. Verificación remota: dos perros juguetones, dos perros dentro de 10 km del punto de prueba en Monterrey, distancia presente y cero claves de coordenadas. El asesor conserva los avisos documentados de funciones públicas `SECURITY DEFINER`; `dopmi_discovery` es una lectura pública deliberada de publicaciones aprobadas, con filtros validados y `search_path` vacío.

La migración local `20260927015519_adoption_support_cards.sql`, aplicada por MCP como `20260927015643`, añade una lectura pública acotada para intercalar casos. Sólo devuelve casos aprobados de rescatistas verificados con un gasto aprobado, pagable y con capacidad real restante. Se comprobó contra el proyecto de pruebas; no crea ni asigna aportaciones.

## Renovación H7 — 25 de septiembre de 2026 (México)

Consultadas de nuevo las 21 entradas remotas previas: todas sus sentencias coinciden con los archivos locales normalizando CRLF/LF y espacios extremos. Se conservan los siete antecedentes sin fila CLI. Snapshot privado en `.tools/legacy-backup/migrations.json`; no se reejecutó ni reparó historial remoto.

Nueva migración local `20260926010602_archive_legacy_surface.sql`, aplicada por MCP como `20260926011355`. Total posterior: 29 archivos locales y 22 entradas remotas. Traslada legado a esquema privado, retira accesos/políticas antiguas y desactiva tres Cron. Copia lógica restaurada en PostgreSQL local con PostGIS antes del cambio. Permisos actuales comparados antes/después sin diferencias. Ver `legacy-retirement.md`.

Intentos iniciales se revirtieron completamente: Auth no permite alterar su trigger con el rol conectado y Cron no admite UPDATE directo; la versión aplicada retira el cuerpo de la rutina antigua y usa `cron.alter_job`. No se modificaron propietarios de objetos de plataforma. Un error de delimitación al transportar el SQL se corrigió leyendo el archivo probado literalmente; ninguna versión fallida quedó aplicada.

## Adición del 25 de septiembre de 2026: reintento de visibilidad de anulación

Nueva migración local `20260925171348_guardian_void_visibility_retry.sql`, aplicada como versión remota `20260925171711` tras desplegar el colector corregido. Reparación acotada de la cola, sin modificar esquema, reservas ni evidencia financiera. No se reparó ni reejecutó historial previo. El total pasa a 27 archivos locales y 20 entradas remotas; la correspondencia histórica inferior sigue vigente. Suite completa de 366 pruebas aprobada, con reparación idempotente y exclusiones de autorización, lease activo, error ajeno y límites de reintento.

Antes de desplegar, las funciones remotas payment-worker v11, stripe-webhook v11 y guardian-client v3 coincidían con el repositorio salvo guardian-collection.mjs modificado en este arreglo. Después: v12/v12/v4, respectivamente, comparadas archivo por archivo con el paquete esperado; se preservan los demás archivos. La lectura actual de versiones sustituye los números del corte histórico inferior.

## Comprobación directa — 25 de septiembre de 2026

Proyecto `ohqxranynackjignryep`, rama `codex/stripe-transfer-delivery`, migraciones del código `e16e1da` (sin cambios lógicos posteriores). Se consultó `supabase_migrations.schema_migrations` directamente: **19 filas** con una sentencia por fila; las 19 coinciden con el archivo local correspondiente tras normalizar CRLF/LF y espacios al principio/final. Sus timestamps difieren; se añade abajo `payment_delivery`, ausente en la comparación documental inicial. Las siete migraciones `202609130001`–`202609130007` no tienen fila de historial.

Se reprodujeron las 26 migraciones en PGlite y se compararon catálogos con el proyecto real, sin modificarlo:

- 30 tablas con los mismos estados RLS, 372 columnas (tipo, nulabilidad y default), 258 restricciones, 110 índices y nueve políticas sobre las tablas de Dopmi: coinciden.
- 84 funciones presentes. Coinciden `security_definer`, configuración y ACL tras reproducir los permisos predeterminados reales de Supabase (`pg_default_acl`). 79 definiciones coinciden normalizando saltos de línea. Las cinco funciones de identidad restantes coinciden quitando espacios y el comentario explicativo de `admin_list_users`; se inspeccionaron sus cuerpos, no se asumió equivalencia por nombre.
- Comprobación adicional completada: coinciden cuatro triggers (definición y estado), ACL de las 30 tablas, cinco ACL de columnas y las 14 políticas `dopmi_%` de Storage. Esta comparación no audita objetos heredados ajenos a Dopmi ni sustituye los recorridos de autenticación y archivos.
- La ejecución adicional por `service_role`, y por `anon` en `dopmi_can_write_photo`, proviene de esos defaults de plataforma; no es divergencia frente a ejecutar las migraciones sobre Supabase. La función conserva sus comprobaciones de identidad/propiedad y devuelve `false` sin sesión. El aislamiento de las nueve RPC Guardián de servidor y las tres consultas privadas también pasó en el smoke HTTP remoto.

**Decisión por migración:** conservar las 19 versiones remotas y sus archivos locales, con la correspondencia explícita de la tabla. Para las primeras siete, conservar el antecedente de aplicación por SQL Editor y la evidencia del catálogo. No ejecutar `db push`, renombrar archivos ni realizar `migration repair` sobre este proyecto compartido: el historial CLI todavía no está alineado, aunque los objetos examinados concuerden. Una futura alineación debe preservar la exportación del historial y renovar esta comparación antes de marcar versiones como aplicadas. La auditoría del esquema examinada queda acreditada; H5.A incluye además la comparación del código de funciones Edge desplegadas.

Snapshots de trabajo (sin datos de usuarios ni credenciales): `.tools/h5-audit/migrations-remote.json`, `catalog-local.json`, `catalog-remote.json`, `schema-local.json` y `schema-remote.json`; se mantienen fuera de Git. No se alteró esquema ni historial remoto.

## Comparación documental inicial

Las funciones Edge recuperadas también coinciden archivo por archivo con el código local normalizando CRLF/LF: `guardian-client` v2 (14 archivos), `stripe-webhook` v10 (14), `payments` v8 (3), `payment-return` v7 (1), y `payment-worker` v10 (15) comprobado tras su despliegue. H5.A queda resuelto como auditoría/correspondencia; no representa reparación del historial CLI ni aceptación de pagos.

Corte: 25 de septiembre de 2026. Comparación de archivos del repositorio en `8e6663d` con las versiones remotas **registradas en `docs/progress.md`**. No es una consulta nueva de `supabase_migrations.schema_migrations` ni prueba de que el SQL remoto sea diferente.

Hay 26 archivos locales; en 18 nombres, el timestamp del archivo difiere del timestamp registrado para su aplicación remota. Las primeras migraciones también tienen antecedentes de aplicación por SQL Editor sin historial CLI. El próximo agente debe resolver la correspondencia antes de cualquier `db push` o reparación del historial. **No renombrar ni ejecutar de nuevo migraciones para hacer coincidir números.**

| Nombre | Versión del archivo en Git | Versión remota documentada |
| --- | --- | --- |
| `payment_delivery` | `202609230001` | `20260923145807` |
| `refund_reversal` | `20260923190407` | `20260923190919` |
| `fix_payment_reconcile_candidates` | `20260923215745` | `20260923215929` |
| `guardian_atomic_reservations` | `20260923224118` | `20260923225013` |
| `guardian_capacity_preview` | `20260923233000` | `20260923234106` |
| `guardian_subscription_registry` | `20260924021815` | `20260924024539` |
| `guardian_settlement` | `20260924031643` | `20260924034146` |
| `guardian_initial_checkout` | `20260924035436` | `20260924041103` |
| `guardian_monthly_schedule` | `20260924134958` | `20260924141312` |
| `guardian_monthly_collection` | `20260924142301` | `20260924143909` |
| `guardian_payment_recovery` | `20260924151905` | `20260924160254` |
| `guardian_owner_requests` | `20260924160633` | `20260924161814` |
| `guardian_request_processing` | `20260924163547` | `20260924171515` |
| `guardian_mobile_state` | `20260924174516` | `20260924180505` |
| `guardian_activation_cancel` | `20260924182953` | `20260924184639` |
| `guardian_payment_method` | `20260924191102` | `20260924193738` |
| `guardian_cycle_history` | `20260924201240` | `20260924202605` |
| `guardian_anniversary_review` | `20260924204840` | `20260924214410` |
| `guardian_refund_reversals` | `20260924220619` | `20260924222351` |
| `guardian_initial_dispute_review` | `20260925190500` | `20260925190650` |

## Procedimiento de comprobación

1. Confirmar el proyecto `ohqxranynackjignryep`, la rama de continuación y acceso de solo lectura. Consultar la ayuda de la CLI instalada antes de utilizar sus comandos.
2. Leer las versiones/nombres/SQL disponibles del historial remoto. Contrastar con las 26 migraciones locales, `progress.md` y el esquema real: tablas, funciones, definiciones, restricciones, índices, RLS y grants. Que dos nombres se parezcan no acredita que ejecutaron el mismo SQL.
3. Distinguir SQL equivalente con identificador distinto, migración aplicada fuera de CLI y diferencia real de esquema. Para las primeras migraciones, no asumir que sigue faltando historial solo porque así era el 13 de septiembre.
4. Preparar un plan explícito por migración. Si hace falta `migration repair`, usarlo solo después de demostrar qué SQL está aplicado y conservar el registro original; no usarlo para ocultar diferencias. Una reparación de historial no ejecuta el SQL faltante.
5. Si se necesita corregir el esquema, crear una migración nueva y probarla primero localmente/CI. No editar el contenido histórico ya desplegado ni resetear el proyecto compartido.
6. Registrar fecha, proyecto, versión local/remota, resultado de comparación, acción y evidencia sin secretos. Actualizar este documento con la tabla de resultados.

Este traspaso no ejecutó reparación ni cambio de esquema. La discrepancia se deja como trabajo técnico de continuidad, con evidencia suficiente para investigarla sin repetir migraciones a ciegas.
## H9 — 27 de septiembre de 2026

Dos migraciones aditivas aplicadas por MCP después de reproducir los fallos en Auth/REST/Storage locales:

- `20260927153539_h9_case_update_review_notification.sql` → remoto `20260927154149`. La segunda decisión sobre un avance actualiza su notificación y conserva ambas revisiones auditadas.
- `20260927154019_h9_moderated_media_visibility.sql` → remoto `20260927154152`. Fotos de avances, avatar aprobado y actividad pública respetan visibilidad vigente del caso/verificación.

Antes: cuerpos remotos de las tres funciones de visibilidad coincidieron por MD5 con las migraciones originales; definición de revisión comparada. Después: los cuatro cuerpos coinciden exactamente normalizando CRLF a LF (hashes 7bd109951cc78d100788ddb619eedfc2, 243c968cf30d76fa29d2554ba850eccc, 8c358d9b8ebc416e378409c494680c8b, 06f26759f44bae4f492791dffab81696). Firmas, grants y search_path vacío conservados; sin push/repair ni replay histórico. URLs previamente firmadas conservan su vigencia breve (60 segundos); el cambio impide nuevas firmas/accesos autorizados cuando el contenido deja de ser público.

Adición H9: `20260927154814_h9_preserve_approved_avatar.sql` conserva el avatar del snapshot aprobado cuando el propietario edita otro borrador. Niega escritura/borrado de esa ruta, permite cargar una ruta nueva. Integración Storage real: intento de borrado por dueño y lectura pública posterior aprobados. Aplicación remota y verificación de cláusula/grant realizadas por MCP; no cambia firma.

## H10 — 28 de septiembre de 2026

Después de consultar el historial remoto y sin ejecutar `db push` ni repair:

- local `20260928205058_h10_terms_account_deletion.sql` → remoto
  `20260928211754_h10_terms_account_deletion`;
- local `20260928211922_h10_account_deletion_content_retention.sql` → remoto
  `20260928212147_h10_account_deletion_content_retention`.

La segunda migración sustituye únicamente la rutina servidor de eliminación para
archivar y anonimizar publicaciones, redactar mensajes propios y conservar los
mensajes del otro participante. Ambas se reprodujeron en la suite PGlite antes
de aplicarse; 402 pruebas completas pasaron después. Se conserva la
correspondencia explícita; no se renombraron migraciones históricas.

## Paridad de personalidad · 30 de septiembre de 2026 (México)

Proyecto de desarrollo `ohqxranynackjignryep`. Local
`20261001042203_adoption_personality_parity.sql` → remoto
`20261001042909_adoption_personality_parity`, aplicado por MCP tras pruebas
PGlite. No push, repair, renombrado ni repetición histórica.

Antes: cuerpos locales/remotos de save y discovery idénticos en UTF-8,
normalizando CRLF; hashes MD5 `936ee5be7b3eab329b14ac2324793892` y
`f722fd54426b62a0fac4085d24ef8424`. Restricción remota confirmó seis claves.
Después: hashes `740811926f07ae14edfdb56b83c66850` y
`0d1e3a6346439b562326d2bbb285ae46` coinciden con la migración nueva.
Firmas, SECURITY DEFINER, search_path vacío y ACL conservados. Consulta remota
de los doce rasgos aceptada. Se conserva cada valor anterior; omitir personalidad
preserva sus datos y una lista vacía los limpia. Guardar cambios devuelve toda
la publicación a borrador y exige aprobación antes de discovery.

Asesores antes/después conservan categorías y conteos: RLS sin políticas27,
RPC SECURITY DEFINER anon15/authenticated68 y protección de contraseñas1.
No se concedieron accesos nuevos. pgTAP local pendiente: Docker no disponible.

## Preflight del loop 42 — Impacto mensual, 1/10/2026

- Acceso MCP de lectura comprobado en desarrollo `ohqxranynackjignryep`; producción no consultada ni modificada. Historial remoto conserva `20260927024547_public_rescuer_and_impact` y termina en `20261001042909_adoption_personality_parity`. No push, repair ni replay.
- Cuerpo local y remoto de `public.dopmi_personal_impact()` idénticos normalizando CRLF: MD5 `55b06e7880046036bea6fdeecdb05277`. Definición remota MD5 `718c6b460232701b0938d954b3b40efc`; stable/SECURITY DEFINER/search_path vacío conservados. EXECUTE anon=false/authenticated=true comprobado por consulta separada.
- Brecha confirmada: la RPC sólo agrega dopmi_donations confirmadas. Guardian no aparece aunque tenga asignaciones. El helper remoto private.dopmi_guardian_funded(uuid,boolean) suma allocated_cents menos reversed_cents, igual que el SQL local de refund_reversals; reservas amount_cents no equivalen a apoyo. Metadatos remotos confirman donor_id en ciclos, allocated/reversed en asignaciones y created_at en settlements. No se consultaron ni exportaron filas privadas de donantes.
- Siguiente implementación: migración nueva que agregue ambas fuentes por caso, filtre identidad vigente/caso público, use neto de asignación mensual confirmado y conserve contrato/copy público. Probar donante distinto, reserva sin pago, reverso parcial/completo, suma con puntual y retiro de publicación antes de aplicación remota. Dinero y Stripe no se modifican. PGlite de payments.test.mjs ya carga todas las migraciones; reutilizar ese gate y añadir prueba de consulta, sin sustituir PostgreSQL real por assertions textuales.

## Loop 42 — Impacto mensual confirmado, 1/10/2026

- Migración creada con CLI2.118.0 después de consultar migration new --help: `20261001110103_personal_guardian_impact.sql`. Reemplaza únicamente la lectura de impacto, conservando firma JSON, stable/SECURITY DEFINER/search_path vacío y ACL. Unión por caso de donaciones confirmadas y asignaciones Guardian con settlement existente, identidad del ciclo y neto allocated_cents-reversed_cents positivo. No usa reservas ni exige plan vigente para ver apoyo histórico; no modifica cobros/transferencias/reglas económicas.
- Dos pruebas PGlite nuevas ejecutan SQL real: reserva sin pago vacía, mensual4314, suma con puntual4400, reverso1000/completo sin duplicar puntual, donante distinto y administrador sin acceso ajeno, caso retirado invisible, identidad suspendida y anon denegados. Todos los campos coinciden con contrato existente y sólo snapshot público. Suite payments350 y gate npm test412 aprobados. Primer intento con test-name-pattern falló por cierre temprano de PGlite/hook del archivo con imports await; corrida completa sin filtro ejecutó ambas pruebas y350 aprobadas, luego gate412. No fallo de SQL ocultado.
- Aplicada sólo en desarrollo `ohqxranynackjignryep` por MCP como `20261001110332_personal_guardian_impact`; historial consultado después confirma versión/nombre. Cuerpo local/remoto MD5 `42ca8e2dbd60424e1158710eec421017` idéntico. EXECUTE anon=false/authenticated=true, stable/definer/search_path verificados. Ejecución remota sin identidad produce42501 comprobada en transacción rollback. No se exportaron identidades, aportaciones ni casos privados; no se atribuye prueba de dinero real.
- Asesores antes/después mantienen categorías/conteos27 RLS privado sin políticas,15 RPC públicas,68 RPC autenticadas y1 protección de contraseñas; ningún permiso nuevo. Docker CLI29.7.2 existe pero daemon Linux no disponible (pipe dockerDesktopLinuxEngine inexistente), pgTAP local continúa pendiente. PGlite412 no equivale a dispositivo ni aceptación instalada.
- Referencia Irlanda cierre `a3c969cd9103fd46dc5cd886999912526ce75efb` sin cambios respecto preflight. No nuevos PNG: contrato preservado, usa composición capturada del loop41. Pendiente siguiente loop entrada Impacto/presentación según estado real y Perfil activo hacia feed; después rutas/gestos/retornoStripe restantes y candidato final Codemagic autorizado. No cierre integral ni publicación atribuidos.

## Loop 58 — totales reales en Mis casos

- Referencia Irlanda inicio/cierre a3c969cd9103fd46dc5cd886999912526ce75efb. Preflight remoto confirmó inexistencia de dopmi_my_cases(integer) y ausencia de columnas target/funded/transferred en dopmi_rescue_records. Historial consultado sin replay/rename y archivo legado preservado. Changelog.md obtenido por HTTP tras formato no soportado en web; documentación oficial database/functions consultada, sin cambio de API pertinente al RPC existente.
- Nueva migración local20261001121739_owned_case_funding: dopmi_my_cases(integer), stable/SECURITY DEFINER/search_path vacío, auth.uid/actor_active y owner_id en PostgreSQL. Retorna20 casos propios por página, total exacto y registros completos propios; agrega objetivo de gastos aprobados/cerrados con snapshot, asignado/transferido netos con dopmi_expense_funding existente. Reservas no son apoyo; reversos Guardian reducen el neto. No admin bypass, metadatos editables, mutation, cobro o transferencia.
- RescueRepository.mine('case',parentnull) usa RPC en una lectura por página; otras entidades conservan consulta actual. Error denegado propaga a LiveSection, nunca se sustituye por falso vacío. Dos pruebas de transporte Dart verifican endpoint/page_number/totales/fotos/datos propios y403 sin fallback. Tres pruebas SQL reales prueban reserva0, mensual4314+puntual4400, reverso1000/completo, transferencia con evidencia, paginación23 registros, otros propietarios/staff/suspensión/anon, páginas inválidas y ACL.
- Gates: analyze limpio;13 dirigidas móvil; payments353 y npm test415 aprobados; configuración12. Docker Linux continúa no disponible (pipe dockerDesktopLinuxEngine), pgTAP local bloqueado. No gate instalado atribuido. Funciones de financiación local/remota MD5 idéntico: expense_funding0e0a1a630e6e95cf32dc2a6088da8853 y public_casesca71a751aa3fc2952fbba1863ea5d5b8. No se cambian sus cuerpos.
- Aplicada sólo DEVohqxranynackjignryep por MCP como20261001122304_owned_case_funding. Nueva definición MD5a3ef9bd271d845f693df0379611c8339 coincide con PGlite; stable/definer/search_path y EXECUTEanon=false/auth=true comprobados remotos. Ejecución como authenticated sin identidad denegada42501 dentro de transacción rollback. No consulta/exportación de expedientes privados ni prueba de dinero real.
- Asesores27 RLS privado/15 RPC anon/1 contraseñas permanecen; RPC authenticated68→69 añade aviso esperado de nueva función propietaria con definer. Su autorización interna está probada; no se declara ausencia de avisos. Correspondencia añadida a migration-history-audit.md. Sin PNG nuevo por contrato de presentación conservado del loop57; no aprobación visual integral RC. Próximo loop navegación rescatista56px/iconbox28/font9 frente a72/40/11 actual, con reflujo/touch accesibles. Codemagic final pendiente del objetivo completo.

## Paridad85 — necesidades planeadas, 1/10/2026
Local20261001123000_case_planned_needs.sql → dev20261001184124/case_planned_needs. Aplicada una vez por MCP tras comparar cuerpos previos e historial; helper/save/validate bodyMD5 coinciden con SQL local. Array sintético/legado y permiso helper verificados por SQL remoto;418PGlite locales. No replay/rename, no producción ni Auth/REST remoto acreditados.

## Paridad94 — nombre opcional, 1/10/2026
Local20261001194500_optional_case_name.sql → DEVohqxranynackjignryep20261001193350/optional_case_name. Aplicada una vez tras comparar validate previo MD5 6e816a1e05430d518938b7440c6d4f68 e historial. validate nuevo MD5 14a02a6b34f343dd0b7fe7812521b3cd coincide local, search_path vacío/securitydefiner, EXECUTEauthenticatedfalse. SQL remoto sintético comprueba que nombre vacío llega al requisito de foto y que ausencia de historia sigue rechazada. No datos privados consultados ni fixture persistida;419PGlite93 prueba submitconStorage. No Auth/REST/app/dispositivo remoto acreditado, no producción, rename/replay.


## Paridad100 — mínimo nuevo Guardian, 1/10/2026
Local20261001203000_guardian_minimum_fifty.sql → DEV20261001201058/guardian_minimum_fifty. Historial y hashes previos verificados antes de aplicar una vez; guards/hashes posteriores activation7e5cab881e0af229d7d20beaebf6a2dc/request736ad31bb7d8f109a26c61971932e2f2 y ACL sin cambio comprobados. Backend423 local99;38 Guardian móvil100/analyze. No Auth/REST/cobro remoto ni producción/repair/replay/rename.

## Paridad180 — total financiero de rescatista con Guardian, 2/10/2026
Local20261002090000_rescuer_dashboard_guardian_totals.sql → DEVohqxranynackjignryep20261002070428/rescuer_dashboard_guardian_totals. Preflight MCP proyecto ACTIVE_HEALTHY, historial anterior termina20261001201058/guardian_minimum_fifty y cuerpo dashboardMD5 6abcd69ce5daeec08d0028d8763c6bc4 coincide archivo local previo. Migración aplicada una vez después de425 pruebas backend aprobadas; sin replay/repair/rename ni acceso a producción. Cuerpo nuevo77b1594f1cdb1afb90a52ce45506b118 coincide SQL local. SECURITY DEFINER/search_path vacío, anonEXECUTEfalse/authenticatedtrue preservados. DO remoto comprueba rechazo de consulta sin actor, sin cuentas/fixtures persistidas. Asesores antes/después conservan categorías/conteos27/15/69/1; no afirmar JSON idéntico ni resolver avisos preexistentes por esta migración. Agrega neto Guardian por gasto propio usando helper vigente con reversos, no reservas ni derechos de cobro. No Auth/REST/pago/dispositivo real verificado por ese chequeo. pgTAP local sigue bloqueado: docker info confirma pipe dockerDesktopLinuxEngine ausente; DOPMI_LOCAL_CONFIG no existe. Reciente actividad de Guardian aún pendiente del siguiente ciclo.

## Paridad181 — actividad mensual de rescatista, 2/10/2026
Local20261002093000_rescuer_dashboard_guardian_activity.sql → DEVohqxranynackjignryep20261002071411/rescuer_dashboard_guardian_activity. Preflight cuerpo77b1594f1cdb1afb90a52ce45506b118/historial180/ACL comprobados. Nueva definición619e456c2403d104ac50c939f06ac8e7 coincide local tras aplicar una vez. Conserva securitydefiner/search_path vacío/anonfalse/authenticatedtrue y DO confirma rechazo sin actor. Asesores categorías/conteos27/15/69/1 conservados, no resolver avisos previos. recent_activity union puntual confirmado + Guardian liquidado neto positivo por gasto propio; estado según transferencia registrada/jobattention; omite reservas/reversiones totales y no devuelve datos de donante/Stripe/ciclo interno. 427 pruebas backend/6 móvil/analyze limpio, no Auth/REST/dispositivo ni cobro remoto verificado. No producción/replay/repair/rename; pgTAP local sigue pendiente por bloqueo reconsultado180.

## 2/10/2026 — métricas públicas de rescatista (loop241)

Migración local20261002120000_public_rescuer_metrics.sql aplicada por MCP al DEVohqxranynackjignryep como20261002175856/public_rescuer_metrics. SQL desplegado comparado con archivo local normalizando espacios/CRLF: coincide. Antes del cambio se consultaron49antecedentes remotos, ausencia de nueva RPC, columnas publicadas/vinculación y grants existentes; las dos migraciones recientes20261002070428/20261002071411 coinciden normalizadas con los archivos locales090000/093000. No se reparó historial ni se ejecutó db push.

Nueva RPC pública dopmi_rescuer_public_metrics(uuid): nueve totales, guardada por disponibilidad del perfil existente. Sólo casos/gastos actualmente visibles y publicaciones con published_at establecido; historial de adopción se agrega sin exponer identidad de anuncios retirados o ediciones privadas. Mascotas vinculadas a casos se deduplican. Dinero procede de dopmi_expense_funding, incluyendo neto Guardian confirmado y reversiones existentes. No devuelve donante, procesador, evidencia o datos privados. No cambia colección ni flags.

Reproducción completa tools/verification npm test428/428 exit0 (25.8s), prueba nueva con neto9200, historial publicado/archivado, borrador excluido, vinculación y revocación por suspensión. Prueba remota con SET LOCAL ROLE anon: perfil público devuelve9claves agregadas, sin claves privadas; perfil inexistente devuelveNULL. Grants anon/authenticated comprobados. No acepta dispositivo, UI o cobros reales; PROD no se tocó.


## 2/10/2026 — adjuntos privados de soporte (loop300)

Migración local20261002234156_private_support_media.sql aplicada una vez por MCP
al DEVohqxranynackjignryep como20261003000209/private_support_media. Preflight
verificó último antecedente20261002233059, ausencia de bucket/columna/helper,
RLS Storage activo y guards actor/admin con mismos MD5b9044d4aaca74210a2f32273f2d894a2/
cff9cb1931895a7d0c04a8c0743ac7a7. No db push, replay, repair ni renombrado.

Cuatro cuerpos SQL remotos comparados normalizando espacios con archivo local:
coinciden. SECURITY DEFINER/search_path vacío en los cuatro; RPCs de solicitud
anonEXECUTE=false/authenticated=true. Helper público anonEXECUTE=true requerido
por política restrictiva y devuelvefalse sin actor, comprobado con ruta sintética.
Bucket privado5MB/JPEG y siete políticas select/insert/delete restrictivas y
update siempre denegado verificadas. Submit y bandeja rechazan42501 sin actor
por ejecución remota en rollback; no se crearon solicitudes/objetos reales.

SQL local tenía gate completo436/436 aprobado loop296. Esta verificación remota
no equivale a Auth/REST/Storage real ni selección Android; falta ese recorrido.
PROD no consultado/modificado, no dinero real, legado no tocado ni Codemagic.

## 2/10/2026 — partes explícitas del nombre privado (loop308)

Local20261003002324_private_account_name_parts.sql aplicado una vez por MCP al
DEVohqxranynackjignryep como20261003003548/private_account_name_parts. Preflight
historial20261003000209 confirmado, tabla/RPC ausentes y require_actorMD5
b9044d4aaca74210a2f32273f2d894a2 intacto. No repair/dbpush/replay/rename.
Tres cuerpos remotos (getter/save/trigger) coinciden normalizados con SQL local.
SECURITY DEFINER/search_path vacío en tres; públicos EXECUTE anonfalse/authtrue,
helper privado anony/authfalse. RLS de tabla true, SELECT anon/authfalse y trigger
AFTER UPDATE OF display_name verificados. Ejecución remota rollback comprueba
getter/save rechazados sin identidad; ninguna cuenta/nombre real editado.
Gate local437/437 loop306 y cliente39/39 loop307. No Auth/REST/dispositivo ni
persistencia de nombre real acreditados. Producción y legado sin cambios.

## 2/10/2026 — foto privada de cuenta y cleanup (loop313)

Local20261003003833_private_account_photo.sql aplicada una vez por MCP a
DEVohqxranynackjignryep como20261003010703/private_account_photo. Preflight
confirmó antecedente20261003003548, ausencia de tabla/RPC/bucket, StorageRLStrue
y require_actorMD5b9044d4aaca74210a2f32273f2d894a2. Sin dbpush/repair/replay/rename.
Tres cuerpos SQL remotos coinciden normalizados con local; SECURITY DEFINER y
search_path vacío. Getter/save EXECUTE anonfalse/authtrue; helperanontrue pero
false sin actor. TablaRLStrue/directSELECTanon/authfalse, bucketprivado5MBJPEG
y siete políticas de lectura/insert/delete/update verificadas. DO en rollback
comprueba helperfalse y getter/save42501 sin identidad, sin fixture persistida.

account-deletion versión4 previa comparada con local: sólo dos buckets nuevos,
dependencias Apple idénticas. Desplegada5 para ambos; Deno check encontró tipo
ReturnType/createClient incompatible, corregido a SupabaseClient explícito y
check aprobado --node-modules-dir=none. Backend439/439 aprobado27.84s antes de
actualizar6. Versión6 ACTIVE/verify_jwttrue y tres archivos leídos de servidor
coinciden normalizados con local. No eliminación real ni Auth/REST/Storage ni
selección instalada acreditadas; PROD/legado/dinero real sin cambios.


## Lectura privada de métodos Guardian — loop352, 2/10/2026 México

Local `20261003000100_guardian_payment_method_read.sql` → DEV
`ohqxranynackjignryep` `20261003045529/guardian_payment_method_read`.
Preflight54migraciones (última private_account_photo20261003010703), función nueva
inexistente, registry/customer/subscription y profile account_status comprobados.
Aplicada una vez por MCP, sin dbpush/replay/repair/rename ni producción.
Cuerpo desplegado inspeccionado: coincide con SQL local; SECURITY DEFINER y
search_path vacío. EXECUTEanonfalse/authenticatedfalse/service_roletrue.
DO remoto comprueba rechazo42501 sin actor; no usuarios/tarjetas mutados.

Edge guardian-client14→15ACTIVE conserva verify_jwt=false de14 y autenticación
explícita getUser/actorconfirmado, flags y testkeyguard. Preflight archivos14:
sólo index/guardian-runtime/guardian-client difieren por lectura nueva; quince
archivos15 comparados contra bundle local normalizandoCRLF:0diferencias.
POST methods sinAuthorization y tokeninválido:401sign_in_required reales.
Gate previo453/45329.46s y Denocheck exit0. No lectura AuthREST autenticada,
Stripe real/card/default/billetera/device acreditada todavía. No CM/push.


## Selección de tarjeta guardada Guardian — loop357, 2/10/2026 México

Local `20261003050000_guardian_saved_method_selection.sql` → DEV
`20261003051924/guardian_saved_method_selection`. Preflight último remote
20261003045529, columna inexistente y seis fragmentos antiguos del cuerpo
real presentes. Aplicada una vez por MCP. Cuerpo posterior contiene los seis
fragmentos nuevos; selected_method_id existe. EXECUTEanonfalse/authfalse/
service_roletrue conservados; sin repair/replay/rename/dbpush/producción.

Guardian-client15→16, payment-worker22→23, stripe-webhook22→23 ACTIVE,
verify_jwt=false previo preservado: Auth getUser, worker secret y firma webhook
continúan en sus entrypoints. Worker/webhook se desplegaron antes del cliente.
Overlay mínimo: sólo guardian-method.mjs en worker/webhook sobre 14/13 archivos
originales conservados; cliente tres archivos356 sobre12 originales352.
Los módulos guardian-method originales de los tres consumidores coincidían.
Los quince/quince/catorce archivos devueltos tras deploy coinciden con overlay
normalizandoCRLF:0mismatches. No se afirma igualdad completa con todo el árbol
local: conservar bundles remotos evita publicar cambios ajenos.

Gate460/46028.54s356, Deno check tresentrypoints limpio7.82s357 y smoke remoto
18/18pass6.02s: rechazo anónimo cliente/worker/RPC, webhook sin firma400,
return200. No authmutación real/defaultStripe/UI/cron/dispositivo acreditados.
Sin cambiosflags/usuarios/Stripewrite/producción/Codemagic/push.


## Loop363 — eliminación de método guardado, 2/10/2026

Local20261003060000_guardian_saved_method_removal.sql aplicada una vez por MCP en DEVohqxranynackjignryep como20261003055326/guardian_saved_method_removal. Antes:latest51924/columnaausente y cinco fragmentos del cuerpo real presentes; módulos guardian-method iguales en los tres consumidores. Después:remove_saved existe, guardsremoved/refused y proyecciónaction presentes; EXECUTEanon/authfalse/service_roletrue. Sin repair/rename/replay/dbpush/PROD.

Overlays mínimos:payment-worker23→24 ystripe-webhook23→24 sólo guardian-method;guardian-client16→17 index/client/method. Otros14/13/12 archivos preservados, verify_jwtfalse previo y guardsAuth/worker-secret/webhooksignature intactos. GetEdge posterior comparó15/14/15 archivos normalizandoCRLF,0mismatches, todosACTIVE. Gate475/362 yDeno limpio; smoke18/18real5.61s (cliente/worker/RPCrechazan anónimo, webhook400sin firma, return200). No Stripe removereal/Authmutación/cron/teléfono ni cambiosflags. NoCM/push.


## Loop369 — alta independiente y cliente compartido, 3/10/2026

DEVohqxranynackjignryep: local20261003070000_saved_card_setup→remote20261003065211/saved_card_setup; local20261003071000_saved_card_customer_coherence→remote20261003065233/saved_card_customer_coherence. Preflightlatest55326/tablas y snapshotausentes, cuatrofragmentos realesactivationpresentes; luego fragmentoguardsavedcardconfirmado antes71000. Aplicadas una vez porMCP; snapshot/locks/guards/RLS/ACL comprobados. Worker25/webhook25/client18ACTIVE, bundles17/16/16sin diferencias contraoverlay. Sin reparación/renombrado/replay/dbpush/PROD. SQL completo503local/368;21smokeremoto369sin tokensusuarios.


## Loop376 local, not deployed

20261003080000_saved_card_methods is local only; no remote timestamp assigned. PostgreSQL/PGlite full gate522/52222.95s passed. Before remote application compare deployed definitions and last history; do not repair, replay or rename timestamps.


## Loop378 — saved-card methods deployed in DEV

Local20261003080000_saved_card_methods→remote20261003075406/saved_card_methods. Preflight latest65233/tableabsent/two patch anchors present; applied once by MCP. RLS/ACL/ownerstate and both setup/activation guards verified. Worker26/webhook26/client19 ACTIVE,18/17/17files match intended overlays. Smoke23/23real7.84s. No repair/replay/rename/dbpush/PROD or authenticated positive/device acceptance. Supersedes loop376 local-only status above.


## Loop384 local, not deployed

20261003090000_native_saved_wallet is local only; no remote timestamp assigned. PostgreSQL/PGlite full gate549/54925.75s passed. Before applying remotely, compare latest deployed history and shared RPC definitions/patch anchors, completion constraints, existing setup-id uniqueness and grants. Do not repair, rename, replay or db push. Worker/client integration precedes any native job creation.


### Loop386 — billeteras nativas desplegadas en DEV, 3/10/2026

Base9df629e. Preflight remoto ohqxranynackjignryep: latest75406/saved_card_methods, wallet_type/RPC nativos ausentes, cero grupos SetupIntent duplicados, constraint original compatible y13anchors exactos en tres definiciones reales. Local20261003090000_native_saved_wallet aplicado una vez por MCP como20261003092721/native_saved_wallet. Postflight confirma columna, índice único, RLS, separación receipt normal y guardia lease liberado; server anon/authfalse/service_roletrue, ownstate anonfalse/authtrue. Sin repair/rename/replay/dbpush/PROD.

Overlays conservan bundles remotos: payment-worker26→27/19files, stripe-webhook26→27/18files, guardian-client19→20/18files ACTIVE. Sólo runtime/native-module y entrypoints afectados/clienthandler; resto de archivos preservados y verify_jwtfalse previo, AuthgetUser/worker-secret/firma intactos. GetEdge posterior:0mismatch/0extra normalizando CRLF en cada bundle. Smoke actualizado incluye dos RPC nativos;25/25real6.6366561s,061747exit0. Backend557/385 y Deno tresentrypoints previos cubren código idéntico. No flags/secrets/usuarios/Stripewrite/app/device/CM/push nuevos. No wallet real ni autorizaciónSDK acreditadas; configuración PK/MerchantID pendiente. Sigue cliente nativo y aceptación; objetivo global activo, Codemagic sólo final.


Loop433: local20261003110000_canceled_guardian_saved_methods no desplegada. Helperprivada + patchexacto2guards en dopmi_saved_card_method_server(text,jsonb); PGlite580 aprobado. Antesremote comparar definiciónvigente/anchors/grants y latesthistory. No timestampremoto, no replay/rename/repair/dbpush.


Loop435 supersede local-only433: 20261003110000_canceled_guardian_saved_methods aplicadaDEV ohqxranynackjignryep porMCP como20261003130559/canceled_guardian_saved_methods. Preflight latest092721/native_saved_wallet, helperausente/2anchors; postflight2guards/privilegiospreservados. Transactionfixture canceledprepare/reactivationwriteblocked aprobada yrollback0usuarios/wallets/plans/jobs. No replay/rename/repair/dbpush. Conciliación collection in-flight sigueauditoría pendiente; no Stripe/deviceacceptance atribuida.


Loop436 local20261003131000_canceled_wallet_collection_guard no desplegada: reemplazahelper433 con guardcollectioninflight y nuevaactivationhelper/parcheexacto2guards. PGlite587 aprobado; preflight remotos latest130559/helperprevia/2activationanchors antes apply. No timestampremotoasignado ni replay/rename/repair.


Loop437 supersede local-only436: local20261003131000_canceled_wallet_collection_guard aplicadaDEV porMCP como20261003131548/canceled_wallet_collection_guard. Preflight latest130559/helpermd5previoexacto/2activationanchors. Postflight helpercollection md5 939ccd4012f6a0d977d788ce2bb79a2c yactivation f59fc9925e6e5b045df51b29892626d6 coincidenfuentes587; RPC2guards ypermisosprivadospreservados. No replay/rename/repair/dbpush ni aceptaciónStripe/device atribuida.

## Actualización Irlanda 889 — 4/10/2026 México

Local `20261005044111_adoption_update889.sql` → DEV
`20261005051550/adoption_update889`, proyecto `ohqxranynackjignryep`.
Preflight: última migración `20261003131548/canceled_wallet_collection_guard`;
seis cuerpos actuales comparados con sus últimas fuentes locales, todos iguales
normalizando espacios. Restricciones previas: personalidad18/fotos5; age_band y
coexistence ausentes; nuevos RPC inexistentes. Permisos previos conservados.
Aplicada una vez mediante MCP, sin dbpush, replay, repair ni renombrado.
Postflight: nueve cuerpos desplegados iguales al SQL local, helpers privados sin
EXECUTE anon/authenticated y seis RPC nuevos/actualizados sólo authenticated;
discovery conserva lectura pública. No cambios financieros ni flags de dinero.
Backend local594/594 y prueba dirigida adicional de rechazo de gasto aprobado
pasaron. Concurrencia PostgreSQL y recorridos positivos DEV/nativos pendientes;
la aplicación de SQL no acredita esos recorridos.

Actualización dependiente mínima del mismo lote889: local20261005051804_case_size889
→ DEV20261005052137/case_size889. Campo case.public_data.size opcional explícito,
validado small/medium/large; payload legacy sin size conserva valor guardado.
Preflight helpercase_fields y save_rescue iguales a sus fuentes anteriores;
postflight ambos cuerpos iguales y ACL privada/cliente conservada. Prueba dirigida
local de persistencia/cliente anterior/enum/aislamiento pasó. Aplicación única,
sin inferir edad/tamaño, cambiar revisión/finanzas, replay/repair/dbpush.


### bccd cierre Apoyar aditivo, 6/10/2026

Local20261006142000_support_close_version_conflict→remote20261006142458.
Preflight DEV ohqxranynackjignryep latest06044234, wrapperausente y definición
real de dopmi_transition_rescue idéntica a migración heredada130006;40001 por
versión es de aplicación. Wrapper delega cierre existente y captura únicamente
serialization_failure→PT409. SQL local dirigido aprobado; aplicación MCP una
vez, postflight definer/search_pathvacío/authtrue/anonfalse. REST409 sin cambios
1304ms verificado. RPC295 y guardas financieras no modificadas; sin repair,
rename, replay, dbpush o PROD.


## 9ced070 — embudos reales desplegados en DEV, 6/10/2026

Migración local `20261007033748_rescuer_funnel_9ced.sql` aplicada una vez
por MCP en DEV `ohqxranynackjignryep`, registrada remotamente como
`20261007034858 / rescuer_funnel_9ced`. Preflight: última versión
`20261006142458`, cuerpo de `dopmi_record_adoption_view` igual al canónico
anterior; permisos anon=false / authenticated=true y nuevas tablas/RPC ausentes.

Postflight 7/10 03:49Z: RLS en ambas tablas privadas; cliente sin SELECT
y sin EXECUTE del helper temporal. Nuevo RPC anon=false / authenticated=true;
registro existente incluye escritura diaria conservando consentimiento y autor.
Inicio real de cobertura diaria: `2026-10-07T03:48:58.342396Z`, sin backfill.
MD5 del nuevo RPC: `525753f85f1bff0ad1dca000678b977a`. PGlite focalizado 6/6
aprobado; PostgreSQL real y recorrido cliente siguen pendientes de gate/QA.
No repair, replay, rename, db push, cambios de flags, Edge ni dinero live.


## 2026-10-09 — Verificación social DEV

Proyecto ohqxranynackjignryep. SQL local 20261009205039_social_verification.sql
aplicado una vez vía MCP como social_verification; versión remota 20261009210425.
SHA256 con LF: f6b68d0cec66600c806b0aac97000dfcd8c9ec0e9a3d43e7f7117fee67a222d8.
Fuente a941815. La diferencia de timestamp es un mapeo documentado: no renombrar,
reparar ni reaplicar. Postflight: cuatro tablas RLS, sin SELECT anon/authenticated,
cinco RPC sin EXECUTE anon/authenticated, cuerpos comparados con SQL local y cero
filas. Tres funciones Edge ACTIVE v1, activación funcional cerrada. Producción
intacta. Evidencia y límites: [meta-social-verification.md](meta-social-verification.md).

## Paridad d304 — DEV17oct, V5

Proyecto ohqxranynackjignryep; candidato c3b9eb0539645a6ec3858fffdd44d5dc7c66203c/CI39059678920. Entrada única **20261017203236**, nombre codex_d304_case_impact_native_wallet_privacy; SQLcompuesto81ef935a4f4e31bc96860b2fcb20b912ba524094037a533d679b7636e85b0143. Mapea las siete fuentes siguientes, sin renombrarlas/reparar/replay. Preflight77historia/22funciones, postflight78/43funciones+ACL+5RLS/12checks true. V4 fue rechazado/rollbackconciliado sinentrada y no se ejecutó de nuevo; V5 tiene autorización propia y COLLATE C explícito en guarda. Evidencia privada v5/operation-completed.private.json.

| Fuente local | SHA256 al aplicar | Registro DEV común |
|---|---|---|
| 20261017160820_case_oneoff_allocations.sql | 775c6afbd72fb0562727ef947829914b80f9f8ba59b2bd6b80b9328eb1ecc7b9 | 20261017203236 |
| 20261017161936_guardian_registration_method_change.sql | 6ed0520a3bb1b895e4d4fa3d0068b24af9effdb6c9bfc28b5191c0b4fd5fbbc2 | 20261017203236 |
| 20261017162026_monthly_impact_coverage.sql | b5480b10f1474e5381df858566efe06e99772c2c76805a9533f030ae93fd920f | 20261017203236 |
| 20261017162330_case_contribution_notification_photo.sql | 136fdc15faea869c3b39072ccd83a146f166b8c2018b5056f6fec546490bed53 | 20261017203236 |
| 20261017163841_account_deletion_financial_links.sql | 9fda09a22c88853d6b10c4a578e506cc7a800b37abac13573365774e5c8c101d | 20261017203236 |
| 20261017165709_case_received_allocations.sql | b108d28d43beef0cf7ad8800c3123bd252703a24163eeb6b596ed0ebdb199e25 | 20261017203236 |
| 20261017171338_native_guardian_wallet_method_guard.sql | c080fa03dc4453a3b9fd33353a82e4cccb80f14cdd1286ec1dbc434dafae78b7 | 20261017203236 |

## Atribución y restauración PROD — 20/11/2026

Proyecto `ysaoeuidcvgtlmphmeyb`, fuente
`ee3ef773798ff876430bc800c705e2a8ab7b0331`, CI44823640872 cuatroSUCCESS.
Entrada remota única **20261120221225**, nombre
`production_restored_campaign_attribution_20261120`. Estas cuatro fuentes ya
están desplegadas por esa operación; no aplicar sus archivos individualmente,
renombrar, reparar historia, replay ni dbpush para igualar timestamps.

| Fuente local | SHA256 al aplicar | Registro PROD común |
|---|---|---|
| 20261112232613_android_rescuer_acquisition.sql | 5ff1c867187c6677702a73999c9ce1dc71706c728be9737ea85755eb7f8bc609 | 20261120221225 |
| 20261117214500_rescuer_seal_profile.sql | 07c064ce2ba256b4a1683e5dc579d70712bbe4e83a03b438d18173a8a36f4f65 | 20261120221225 |
| 20261120205535_android_acquisition_message_events.sql | e153c3cc8e4328c373f1042a30ebbc4fa91fd72f84e80ce2f11740c54403a972 | 20261120221225 |
| 20261120210928_adoption_measurement_consent_revision.sql | 7ab0b386312d500698375c751b7a68bb201fe59f0820142e9524db7d535a4c06 | 20261120221225 |

Payload agrupado33172B, SHA256
`ba4c84170687826ac61fe650470da8fd145dbb380deb793d8d2f4eb5e64b826e`.
Se retiraron sólo los BEGIN/COMMIT exteriores de las fuentes para conservar una
transacción, con guardas previas de historia,12cuerpos, permisos y ausencias.
Ensayo aislado positivo/negativo y carreras PostgreSQL reales aprobados antes
de aplicar. El ensayo no se usó como prueba de igualdad de la historia remota.

Preflight20nov22:01:47UTC:68entradas, MD5 del historial
`f2d3664b9eae41b4f88b1e4a91de816b`;12cuerpos exactos y mensajes RLS/cliente
SELECTonly. Postflight22:13:45UTC:69entradas, prefijo68sin cambios;
MD5 de statements::text del registro nuevo
`6155eaa108952c2e86f598237d0000d7` (representación33199B, distinta del payload).
28cuerpos/configuración/SECDEF/volatilidad coinciden con el esperado aislado;
12OID/ACL existentes exactos,2tablas privadasRLS sin CRUD directo cliente,
12columnas/5triggers esperados. RPC públicos nuevos sólo authenticated;
helpers privados, mensajes mantienen lectura por participantes. Sin mutación
de Edge, cron, flags financieros o datos de usuarios/fixtures en esta operación.
Recibos privados: production-attribution-20261120/manifest,
preflight.actual y postflight.actual/expected. Esto acredita SQL desplegado,
no la instalación ni atribución automática del candidato Play418 todavía.

## Piloto iOS CPP personal-a PROD — 20/11/2026

Fuente55061f99f48c0b0b8e54ee628bc8faab553d0763, CI44860327579 cuatroSUCCESS.
Proyecto ysaoeuidcvgtlmphmeyb. Registro remoto único **20261121034107**, nombre
`ios_cpp_personal_a_acquisition_20261120`; corresponde a la fuente local
`20261121022319_ios_cpp_acquisition.sql`, SHA256
`0f9f388cb5f918c8ca18eebaa4e7dbac05a6df7f2fdc6e442a16df918a9af774`.
No aplicar otra vez, renombrar timestamps, reparar historia ni ejecutar dbpush.

Payload con una transacción y guardas antes/después del DDL, SHA256
`5d411e8f5e946df239a6469bf1ab514feb7a725de6aa841de3f444bac3655639`.
El ensayo en bases UUID vacías rechazó historia/catálogo errados y un MD5 nuevo
errado después del DDL, revirtiendo todo; caso positivo aprobado. Fixture local
327funciones previas: sólo fingerprints/conteos adaptados para probar lógica;
no se intentó reconstruir ni alinear el catálogo333 de PROD.

Postflight21nov03:41:19UTC: historia71, prefijo70MD5
`4ba9473c12cb2bb5d90a554e3cbc0a22` intacto. Las333funciones previas conservan
OID/owner/ACL/config/SECDEF/volatilidad/cuerpo, fingerprint
`9c72a62cb9557de983027e96807c6e7e`. StatementsMD5 del registro nuevo
`7248d2ea2488e67fb0ed5671ee39b29b`. Cinco cuerpos nuevos normalizados LF y
permisos exactos al manifiesto aislado; RPC sólo authenticated, helpers privados
sin EXECUTE cliente. Dos tablas privadas RLS, cero políticas/CRUD cliente,
7+3columnas y cuatro triggers habilitados. Fuentes/eventos iniciales0.
No backfill, publicación QA, envío de mensajes, cambios financieros o replay.
Recibos privados production-ios-cpp.postflight.actual.private.json,
production-ios-cpp.rehearsal.private.json y supabase-apply.private.json.
Esto acredita esquema desplegado; no aceptación de instalación/App Store/iPhone.

## Etiquetas por comentario Android PROD — 21/11/2026 CDMX

Fuente1544a85236ee96a89eda576bda35fb2a5b9b140c, CI44966371479 cuatroSUCCESS.
Archivo20261121233958_android_campaign_placements.sql, SHA256
39f549f08aee7a2b9147beb700c97728e89da0cc104b2b370fc2ced7355ae07e, aplicado
una sola vez por MCP como **20261122004520 / android_campaign_placements_pilot60_20261121**.
No replay, dbpush, renombrado ni reparación para igualar timestamps.

Preflight22nov00:44:31UTC:72migraciones/339funciones exactas al corte anterior,
registro ausente. Postflight00:45:40UTC:73entradas/prefijo72 intacto y339funciones
previas conservanOID/cuerpo/ACL/configuración/SECDEF. StatementsMD5 nuevo
618efbf52b3eba4ca47dfb2513d61495. Fuentes y eventos Android/iOS conservan los
ocho conteos/hashes previos, excluyendo sólo la columna nullable nueva al comparar.

Postflight00:46:37UTC:31/31condicionesPASS;61tokens exactos al manifiesto,
60noQA deshabilitados y1QA habilitado. Dos tablas privadasRLS sin políticas ni
CRUD de anon/authenticated/service_role; FK/cascadas/índices/trigger exactos,
dos cuerpos nuevos con hashesLF esperados yRPC sóloauthenticated. HTTP anónimo
real401/42501. Sin fuentes etiquetadas ni recibos rellenados como QA/backfill.
Advisors añade exactamente dos avisos INFO de RLS privado sin políticas y el
RPC authenticated SECURITY DEFINER deliberado; demás hallazgos conservados.

Recibos privados en .tools/campaign-placement-pilot: supabase-apply,
prod-immediate-before, prod-after-catalog, prod-data-before/after,
prod-postflight.actual, advisors-comparison y prod-after.verified.
Esto acredita esquema y autorización; instalación limpia, primera ficha y
disponibilidad pública del cliente se comprueban por separado antes del piloto.

## 28/11/2026 CDMX — Expediente administrativo de reportes en PROD

Fuente de producto94bf86dbab5cce3b64769d825d63ff24617ad374. El archivo preparado
20261122222843_admin_report_context.sql se integró conservando la analítica automática
vigente; SHA256 del blob Git/LF1c82a2eb8e7d4908474b43eb52b346537cca3cee546ad80a9a4edbcfcd3bfb40.
Aplicado una sola vez como **20261128194347 / admin_report_context_20261128**.
No renombrar el archivo, reparar la historia ni repetir la migración.

Reserva nueva exclusiva del encargo, preflight de78migraciones/365funciones y
paquete transaccional revisado32801B, SHA256
878a631b1d074496f8877fb5a0eb3f70bbc9001e3df21156f8630759b51b27b5.
Bloqueo asesor y de reportes; hash transaccional conserva todos los campos
anteriores. El backfill usa created_at real y no dispara el trigger UPDATE OF
status de push. No resoluciones, sanciones, mensajes o reportes reales de QA.

Readback: SQL remoto exacto al paquete; historia78→79 con prefijo78 idéntico.
Funciones365→375; de las anteriores sólo cambian las tres intencionales:
dopmi_report_content, dopmi_review_adoption y dopmi_admin_resolve_report.
Las funciones de estadísticas y registro automático quedan idénticas. Nuevas
tres tablas privadas con RLS y sin CRUD de anon/authenticated/service_role;
siete helpers privados sin EXECUTE de esos roles y tres RPC públicas sólo
authenticated, con dopmi_is_admin real. Logs/actions/suspensiones vacíos al corte.
Reporte legacy conserva fecha y versión1; defaults futuros de hilos/mensajes
clock_timestamp, timestamps existentes intactos y escritura directa denegada.
Data API real: detalle anónimo rechazado HTTP401/42501, sin leer un reporte real.

Delta Advisors revisado: tres INFO de [RLS privado sin políticas](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy)
deliberados por acceso exclusivo vía RPC; tres WARN de [SECURITY DEFINER autenticado](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable)
con guardas, cutoff, ACL y pruebas negativas revisadas; índices nuevos con INFO
de [índice aún sin uso](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index).
No se alteran guardas ni índices para ocultar avisos. No constituye auditoría global.
Recibos privados: .tools/report-detail-fix-20261128/{reserved,server.verified,public.verified}.private.json.

## 26/11/2026 CDMX — Actividad automática de adopciones en PROD

Fuente de producto0e3f3a9d46a90876223020a6d53f682327c8208d. Archivo
20261126202302_automatic_adoption_detail_activity.sql, SHA256 del blob Git/LF
d4375b122e2b6c4c5aaab7fb1b237cd5207b3782121a1ebe8c2772e6c57d5063.
El checkout Windows/CRLF tiene SHA256377426d7…6748bb0; coincide al normalizar LF.
Aplicado una sola vez mediante MCP como **20261126205952 /
automatic_adoption_detail_activity_20261126**, con guard transaccional de historia
y catálogo previos y bloqueo asesor. No replay, push, renombrado ni repair.

Postflight: historia77→78; prefijo77 íntegro. De363funciones previas sólo cambia
intencionalmente dopmi_admin_adoption_report; añade registrador operativo y
borrado por eliminación. SQL remoto exacto al paquete con guard. Once condiciones
de catálogo PASS: RLS, ACL, autenticación, seguridad de funciones, cascadas,
unicidad, trigger y ausencia de backfill. Registrador/retirada consentidos previos
intactos. Recibos privados en .tools/automatic-report-20261126/server.*.

Comprobación real de Data API: nuevo RPC presente y llamada anónima rechazada
HTTP401/42501; sin sesión de usuario ni observaciones creadas por la prueba.

Advisors posteriores del delta: [RLS sin políticas](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy)
INFO en la tabla privada es deliberado: no hay CRUD directo y el acceso pasa por
funciones autorizadas. [RPC SECURITY DEFINER autenticado](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable)
WARN es intencional, revisado con actor de sesión, cuenta activa, publicación
vigente ajena, search_path vacío y ACL restringida. [Índice aún sin uso](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index)
INFO corresponde a la tabla recién creada vacía; se conserva para FK/borrado por
cuenta. No se alteran políticas o índices para silenciar estos avisos. Hallazgos
de otras áreas quedan fuera del delta, sin afirmar una auditoría global nueva.
