import 'dart:convert';

import 'package:crypto/crypto.dart';

/// A local measurement for a single consented QA account.
class PlayReferrerQa {
  PlayReferrerQa({
    required this.actorSha256,
    required this.consentedActor,
    required this.consentRevision,
    required this.read,
    required this.report,
  });

  final String actorSha256;
  final String? Function() consentedActor;
  final int Function() consentRevision;
  final Future<String?> Function() read;
  final void Function(String) report;
  bool _pending = false;
  bool _finished = false;

  Future<void> run() async {
    if (_pending || _finished) return;
    final actor = consentedActor();
    if (actor == null ||
        sha256.convert(utf8.encode(actor)).toString() != actorSha256) {
      return;
    }
    final revision = consentRevision();
    _pending = true;
    String? referrer;
    try {
      referrer = await read();
    } catch (_) {
      // The native error can contain details that do not belong in the log.
    } finally {
      _pending = false;
    }

    if (actor != consentedActor() || revision != consentRevision()) return;
    _finished = true;

    const order = 'order=consent_then_play';
    if (referrer == null) {
      report('$order read=unavailable');
      return;
    }

    final parameters = _parse(referrer);
    bool matches(String key, String value) {
      final values = parameters[key];
      return values != null && values.length == 1 && values.single == value;
    }

    report(
      '$order source=${matches('utm_source', 'dopmi_qa')} '
      'medium=${matches('utm_medium', 'qa')} '
      'campaign=${matches('utm_campaign', 'samsung_ga4_470_20261204_01')}',
    );
  }

  static Map<String, List<String>> _parse(String referrer) {
    if (referrer.length > 512 || referrer.contains('#')) return const {};
    try {
      return Uri.parse('?$referrer').queryParametersAll;
    } on FormatException {
      return const {};
    } on ArgumentError {
      return const {};
    }
  }
}
