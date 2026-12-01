# Salidas de la Tienda hacia Amazon México

`store_amazon_outbound` registra una salida cuando alguien con Analítica de uso
vigente confirma «Ir a Amazon México» en la tienda pública y el sistema acepta
la apertura externa. `asin` identifica la presentación de croquetas o
el artículo de kit. Es el único parámetro del evento. Una persona puede generar
más de una salida.

Las primeras observaciones corresponderán a la primera versión distribuida que
incluya este evento. Registra la versión, el número de build y la fecha del
primer despliegue antes de leer los resultados.

## Informe en Google Analytics

1. Abre la propiedad de producción con una cuenta que ya tenga acceso. Ubica
   `asin` en **Administrar → Definiciones personalizadas**. Si falta, una
   persona con permisos de edición existentes puede registrarlo como dimensión
   con ámbito **Evento**. Google indica una espera de 24 a 48 horas antes de
   que se pueda usar en informes. [Dimensiones de evento](https://support.google.com/analytics/answer/14239696?hl=es)
2. En **Explorar → Forma libre**, importa la dimensión registrada para `asin`,
   **Nombre del evento** y la métrica **Número de eventos**. Pon el ASIN en
   filas y el número de eventos en valores. Filtra el nombre exacto
   `store_amazon_outbound` y ordena de mayor a menor. Para ver Android e iOS
   por separado, agrega **Plataforma** como columna. [Exploraciones de GA4](https://support.google.com/analytics/answer/7579450?hl=es)
3. Usa días completos posteriores al registro de la dimensión y al despliegue
   del primer binario que emite el evento. El resultado cuenta salidas
   consentidas. Consulta los pedidos y las comisiones en los informes de
   Amazon Afiliados.
4. Busca el ASIN para identificar el producto y su presentación en el
   catálogo móvil. [Enlaces de croquetas](../apps/mobile/lib/features/store/store_review_amazon_listings.dart) · [Catálogo de croquetas](../apps/mobile/lib/features/store/store_review_catalog.dart) · [Artículos de kits](../apps/mobile/lib/features/store/store_kit_item.dart)

## Consulta agregada por API

Con un cliente que ya tenga acceso de lectura a la propiedad, verifica
`customEvent:asin` en `properties/PROPERTY_ID/metadata`. Usa el siguiente cuerpo
en `POST /v1beta/properties/PROPERTY_ID:runReport` de GA4 Data API para
consultar los 25 ASIN con más salidas. Ajusta la fecha inicial al primer corte
descrito arriba. [Dimensiones personalizadas en la API](https://developers.google.com/analytics/devguides/reporting/data/v1/advanced) · [Método runReport](https://developers.google.com/analytics/devguides/reporting/data/v1/rest/v1beta/properties/runReport)

```json
{
  "dateRanges": [{"startDate": "7daysAgo", "endDate": "yesterday"}],
  "dimensions": [{"name": "customEvent:asin"}],
  "metrics": [{"name": "eventCount"}],
  "dimensionFilter": {
    "filter": {
      "fieldName": "eventName",
      "stringFilter": {
        "matchType": "EXACT",
        "value": "store_amazon_outbound",
        "caseSensitive": true
      }
    }
  },
  "orderBys": [{"metric": {"metricName": "eventCount"}, "desc": true}],
  "limit": "25"
}
```
