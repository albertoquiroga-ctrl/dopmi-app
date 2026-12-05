# H03 — protocolo de campo y análisis apareado

Preparado el 5 de diciembre de 2026. **Borrador operativo; no congelado ni
lanzado.** Concreta el análisis, el calendario y la revelación de asignaciones
del [diseño H03](campaign-hypotheses.json). La entrega es documental: mantiene
la ola 3 intacta y H03 sin etiquetas ni asignaciones de campo; no autoriza gasto.
Las decisiones nuevas
que siguen son propuestas operativas de Codex para el prerregistro final.

## Evidencia disponible y avance de este documento

La lectura local parte de `f7ae206ffd1a1cc81d2cfc41e2e23492895551e7`.
El [reporte vigente](campaign-autonomous-report.md) y los antecedentes del
4 de diciembre del registro H03 documentan dos tarjetas distintas en el
depurador de Facebook, con título y
descripción iguales. Eso no demuestra su presentación en comentarios de grupos
ni la atribución instalada. Los nueve grupos inspeccionados no equivalen a ocho
grupos con seis autoras nuevas elegibles cada uno. No se repitió la consulta
del depurador, una revisión social o una lectura de servidor al redactar esto.

El recurso de control tiene SHA-256
`d1e056c322282ce80e09230dc1adfe950f27236a242f99d6886f89018b4b9bfe`;
el neutral,
`c8428e3d566f553892ea2fb9fd1d4c15591e77e9b814b3a703d4635b94231a13`.
Son las huellas documentadas de los JPEG de QA de 800 × 533; las rutas de campo
y sus recursos se deben cotejar antes de congelar. No usar los tokens de QA
como enlaces de invitación.

Hoy quedan definidos una fórmula reproducible, un criterio operativo propuesto,
los campos mínimos del manifest y el orden para revelar cada par. Siguen
pendientes el inventario real, los identificadores de campo, las fechas
absolutas, los recibos de asignación y la aceptación física/de campo.

## Contraste y unidad

Sólo cambia el recurso visual completo: fotografía genérica de perro frente
a logotipo neutral DopMi, en publicaciones de rescates propios de gatos.
Conservar página DopMi, beneficio v1 literal, CTA, oferta, título, descripción,
dimensiones, formato del enlace y descarga directa en ambos brazos. El texto
alternativo debe describir fielmente cada recurso. No se aísla un mecanismo
psicológico de marca, fotografía, confianza o congruencia de especie.

El integrador comprobó que el contrato de producción admite `R3/pagina-a`
y `R4/pagina-b`; las dos tarjetas A/B de QA usan `pagina-a` y no son etiquetas
de campo registradas. Propuesta de traducción a congelar dentro del **nuevo
ID de experimento H03**, sin modificar las cohortes anteriores:

| Código técnico | Imagen en H03 | Texto y remitente |
| --- | --- | --- |
| `R3/pagina-a` | Perro, control | Beneficio v1, página DopMi |
| `R4/pagina-b` | Logotipo neutral | Beneficio v1, página DopMi |

`R4` no implica aquí orientación v2. Su significado necesita el ID de H03,
el manifest y la versión de texto. El registro y las rutas de campo todavía
deben implementar esa traducción y demostrar paridad de descarga, gramática,
parser y captura, con tokens propios de cada colocación. No equiparar los
nombres A/B de las tarjetas de QA a brazos válidos del backend ni reutilizar
sus tokens. Esta dependencia no se considera satisfecha por el depurador.

La asignación es por grupo: ocho grupos en cuatro pares, seis contactos nuevos
congelados por grupo, hasta 48 en total. No se ha comprobado ese inventario.
El par se forma con reglas, actividad, exposición previa y perfil geográfico
observados antes de asignar. Conservar certeza geográfica y fase por separado.
No cambiar criterios para completar el cupo. No reutilizar autoras de otras
olas ni reemplazar casos después de conocer su asignación o respuesta.

Compartir grupos, leer varios comentarios o reenviar enlaces puede producir
interferencia. Registrar cruces conocidos sin deducir identidades privadas.
Si la separación o medición no sostiene el contraste, el cierre será descriptivo.
La pregunta es rendimiento atribuido observable, no incremento total ni
probabilidad de conversión de la autora contactada.

## Fórmula del resultado y su incertidumbre

Para cada grupo `g`:

- `N_g`: contactos congelados y asignados. Debe ser 6; incluye no enviados,
  intentos inciertos, pendientes, ocultos y fallidos después de asignar.
  Los lugares todavía no asignados no entran al denominador.
- `F_g`: cuentas Android elegibles y consentidas retenidas con primera ficha
  original atribuida a esta cohorte y dentro de las ventanas siguientes.
  Una cuenta cuenta una sola vez según su primera fuente inmutable; no se
  reasigna entre enlaces/grupos ni se recupera una fuente retirada.
- `R_g = 100 × F_g / N_g`: primeras fichas observables por 100 asignaciones.

En el par `p`, `D_p = R_neutral,p − R_perro,p`. El contraste principal es
`D = (D_1 + D_2 + D_3 + D_4) / 4`, dando el mismo peso a cada par. Con todos
los grupos a seis asignaciones, equivale a
`100 × (F_neutral,total − F_perro,total) / 24`. Mostrar también cada `D_p`,
los numeradores y los 24 asignados por brazo; no ocultar concentración en un
solo grupo. `F_g` puede superar 6 por lectores: `R_g` no es una probabilidad.

Como diagnóstico de aleatorización, bajo sus supuestos, enumerar los 16
vectores de signos `s ∈ {−1,+1}^4` y calcular
`D(s) = (s_1 D_1 + s_2 D_2 + s_3 D_3 + s_4 D_4) / 4`.
El valor bilateral es `#{s: |D(s)| ≥ |D|} / 16`, incluyendo empates y la
asignación observada. Su mínimo es 0.125. No añadir aproximaciones normales,
tratar a los lectores como unidades aleatorizadas o convertirlo en prueba de
superioridad al 5%. Si todos los resultados son cero, `D = 0` y ese valor es 1;
no se demuestra equivalencia. No detener el reclutamiento por este diagnóstico.

Cada par se asigna conjuntamente. Si alguno nunca se incorpora por falta de
inventario, informar el número real de pares y el incumplimiento de capacidad:
no rellenar grupos ficticios. Si un par asignado pierde contactos, conservar
sus seis asignaciones por grupo. Datos de resultado, horas o ventanas no
recuperables son cobertura incierta, no ceros. No analizar sólo los pares
favorables o completos después de ver sus resultados. Si no se puede calcular
el contraste con cobertura comparable, publicar conteos y límites, sin aplicar
el criterio de decisión como si el resultado faltante fuera cero.

## Criterio material propuesto para decidir una confirmación

El piloto evalúa factibilidad; no elige un recurso ganador para producción.
Propuesta operativa previa al campo: considerar una confirmación independiente
del recurso neutral si, con los cuatro pares terminados y seguimiento equivalente,
produce **al menos una primera ficha observable adicional entre sus 24 contactos**
(`D ≥ 100/24`, aproximadamente 4.17 por 100) y su tiempo activo de campo por
contacto asignado no supera el del control. Ambas condiciones deben evaluarse
con datos completos, y acompañarse del desglose de aprobaciones a plazo común,
incidencias y entrega real de la tarjeta. Una sola ficha adicional puede
depender de azar o de un lector: superar este criterio sólo justifica estudiar
de nuevo la comparación, no valida eficacia ni sustituye el control.

El criterio representa un publicador observable adicional sin más trabajo de
campo por contacto; no es una mejora mínima detectable estadísticamente ni una
valoración monetaria del publicador. El tiempo prospectivo incluye selección,
publicación, orientación y revisión, con reglas de reparto comunes fijadas antes
de empezar. Preparación previa, costos fijos y esperas se informan por separado;
un costo desconocido no es cero. No llamar CPA total a una razón de costos
parciales. Si hay más trabajo, cobertura desigual o calidad no observable, no
declarar alcanzada la condición: conservar el control y preparar la siguiente
decisión con esos límites. Ocho grupos no bastan para fijar por sí solos la
muestra confirmatoria. Este criterio debe adoptarse o cambiarse, con motivo y
versión, **antes** de revelar la primera asignación de H03.

## Calendario relativo y contrato del reporte

Fijar `T0` y su equivalente UTC antes del primer contacto. Reclutar en
`[T0, T0 + 28 días)` o hasta el máximo operativo, sin extender según resultados.
Para un contacto con intento real registrado a `t_i`, usar estos intervalos
semiabiertos; no iniciar el reloj cuando el comentario se hace visible:

| Medida | Ventana |
| --- | --- |
| Clic admisible en el análisis principal | `[t_i, t_i + 168 horas)` |
| Primera ficha original de esa fuente | `[atribución, clic + 336 horas)` |
| Aprobación de esa misma ficha a 14 días | `[envío de ficha, envío de ficha + 336 horas)` |
| Respuesta pública | Revisiones a 72 h y 168 h desde el intento registrado; tardanza explícita |

Las guardas de elegibilidad, consentimiento y origen del backend se conservan.
Clics posteriores o aprobaciones tardías se presentan aparte, sin borrar datos,
romper enlaces ni cambiar el reloj del servidor. Fuente inmadura no elimina
una ficha ya observada. Las fuentes iOS agregadas no se suman a Android.

El cierre primario seguro es `último contacto + 21 días`: siete días para
clics y catorce más para su evento. No cerrarlo sólo porque maduró el último
clic ya observado, pues todavía puede inscribirse una fuente admisible posterior.
Respetando el reclutamiento, el máximo es `T0 + 49 días`; el corte de calidad
puede requerir hasta `T0 + 63 días`. Una desviación de calendario invalida esos
máximos como garantía: informar qué sigue pendiente y su ventana real.
Las fechas absolutas quedan sin fijar mientras no estén listos los gates.

El instrumento de lectura
[`android-campaign-placement-windows.sql`](../tools/verification/android-campaign-placement-windows.sql)
recibe etiqueta, hora de contacto y corte. El operador conserva localmente la
relación con grupo/par; no envía identificadores sociales al servidor. Debe
separar ventanas completas, pendientes de completar, aprobaciones a plazo y
posteriores. El reporte actual de ola 3 agrupa por token y usa `clicked_at`
para madurez, pero no implementa esos filtros por contacto ni el plazo común
de aprobación. No basta copiar sus totales para este análisis. La aceptación
del instrumento con las colocaciones de campo H03 sigue pendiente. El 5 de
diciembre la versión `84e80dc49903388342468a8b93f7ed356e8856b0` recuperó
las tres fichas históricas con su aprobación a plazo y excluyó la etiqueta QA.
La prueba sintética con PostgreSQL comprobó los límites exactos del clic,
del envío y de la aprobación. El control de CI de web y base de datos pasó
para el mismo commit. [Ejecución de verificación](https://github.com/albertoquiroga-ctrl/dopmi-app/actions/runs/47546676738)
Si la hora es desconocida, conservar la asignación y reportar
cobertura incierta; no ajustar una hora conveniente ni presentar cero.

## Manifest privado y revelación después de seleccionar

El manifest de campo todavía no existe como cohorte registrada. Su contrato
mínimo debe contener los siguientes campos, sin identidades sociales en Git:

| Nivel | Campos que se congelan y sus comprobantes |
| --- | --- |
| Cohorte | ID definitivo, versión/hash del protocolo, recursos/hash, texto/versiones, gramática de transporte, fechas, análisis y criterio material adoptado |
| Par | ID/orden del par, dos claves de grupo A/B ordenadas antes del sorteo, criterios de emparejamiento, hora/hash del inventario congelado y seis candidatas por grupo |
| Revelación | Método, entropía/semilla privada, resultado, hora posterior al congelado y anterior al primer contacto del par, recibo único y hash |
| Colocación | Token nuevo, brazo derivado del grupo, ID del par/grupo, clave privada de autora/post, elegibilidad, certeza geográfica y fecha del post con su precisión |
| Seguimiento | Hora de asignación/intento/comprobante, estado y certeza, tarjeta observada, revisión prevista/real, minutos activos y desviaciones; historial sin sobrescribir |

Para reducir el problema del manifiesto conocido, proponer esta secuencia,
como precisión prospectiva del método del borrador del 1 de diciembre:

1. Prerregistrar el algoritmo y bloquear el orden A/B y la composición de los
   cuatro pares. Antes de sortear cada par, congelar sus doce candidatas en
   un snapshot privado fechado, con hash y evidencia de elegibilidad previa.
2. **Después** de ese congelado, generar una sola semilla nueva de 256 bits
   con el generador criptográfico del sistema operativo para el par.
   Tomar el bit menos significativo del primer byte de la semilla.
   Bit 0 asigna neutral a A y perro a B; bit 1 invierte ambos. Una semilla por
   par evita conocer de antemano el brazo de candidatas aún no seleccionadas.
3. Guardar semilla, bit, hash del snapshot y hora en un recibo privado único
   antes de enviar. Vincularlo también con
   `SHA256(semilla || hash_snapshot_del_par)`, usando los 32 bytes decodificados
   del hash del snapshot para esa concatenación.
   Las colocaciones nuevas heredan ese brazo por grupo. No volver a sortear,
   cambiar el orden A/B o sustituir candidatas para mejorar la combinación.
4. Ante interrupción, recuperar el resultado existente y cotejar sus hashes;
   si no se puede demostrar cuál fue, detener el par y registrar la incidencia,
   sin inventar otro resultado ni apropiarse de tokens anteriores.

Esto especifica un mecanismo, no acredita que ya esté ejecutado u oculto.
La comprobación debe demostrar el orden congelado → generación → revelación
→ primer intento y revisar que no hubo un resultado previo descartado. No se
promete ocultación absoluta de todo el sistema por guardar un archivo privado.
Las semillas y el manifest reales no se generan en este documento.

## Qué falta antes del primer contacto

- Reconciliar el cierre operativo de la ola 3 sin reenviar sus intentos inciertos.
- Verificar los ocho grupos, participación de la página y seis candidatas nuevas
  por grupo al incorporar cada par, con fechas vigentes y deduplicación privada.
- Completar QA física elegible y aceptación del reporte por ventanas; las
  tarjetas del depurador no las sustituyen.
- Preparar rutas/etiquetas de campo nuevas, revisar transporte, recursos y
  privacidad con los permisos aplicables. La autorización del host de QA no
  se convierte por este documento en una autorización de producción.
- Adoptar la versión final, el criterio material, el método de revelación y las
  fechas absolutas; dejar hash y revisión independiente antes de asignar.

Hoy sólo se redactó este protocolo y se comprobó su aritmética con datos
sintéticos, sin artefactos de campaña ni resultados de personas. El estado de
H03 sigue siendo `planned_not_launched` en su registro.
