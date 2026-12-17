import 'dart:async';

import 'package:flutter/services.dart';

import 'ios_ad_measurement_notice.dart';

/// No account, device, message, or listing identifier crosses this boundary.
class IosAggregateMeasurement {
  const IosAggregateMeasurement();
  static const _channel = MethodChannel('io.dopmi.app/skan');

  bool get available => showIosAggregateMeasurement;

  void record(String event) => _post('record', event);
  void cancel() => _post('cancel', null);

  void _post(String method, String? event) {
    if (!showIosAggregateMeasurement) return;
    unawaited(
      _channel.invokeMethod<void>(method, event).catchError((Object _) {
        // Attribution is optional, including when running an older host.
      }),
    );
  }
}
