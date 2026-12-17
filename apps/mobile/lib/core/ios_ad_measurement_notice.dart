import 'package:flutter/foundation.dart';

bool get showIosAdMeasurement =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.iOS &&
    const bool.fromEnvironment('IOS_META_ADS_MEASUREMENT');

bool get showIosAggregateMeasurement =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.iOS &&
    const bool.fromEnvironment('IOS_SKAN_MEASUREMENT');

// Local acknowledgement of the Apple-specific wording, independent of the
// older cross-device Firebase choice.
const iosAggregateChoiceKey = 'dopmi.iosAggregate.2026-12-17';

const iosAggregateNotice =
    'Con Analítica de uso activa en instalaciones nuevas, Apple puede informar '
    'de forma agregada sobre la apertura, el envío de una ficha y el primer '
    'mensaje manual del adoptante para medir campañas. No se comparte el '
    'contenido ni el identificador publicitario por esta vía.';

const iosAdNotice =
    'Si lo permites en Dopmi y autorizas el rastreo en iOS, compartimos con '
    'Meta el identificador publicitario, las versiones de iOS y Dopmi, y el '
    'tipo y la hora de tu primer mensaje manual como adoptante o del primer '
    'envío de una ficha a revisión para medir y mejorar nuestros anuncios. '
    'No compartimos el contenido de los mensajes ni las fotos. Puedes '
    'continuar sin aceptar o retirar este permiso en Cuenta y privacidad.';
