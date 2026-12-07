import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dopmi_mobile/core/play_referrer_qa.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const actor = 'synthetic-qa-actor';
  final actorSha256 = sha256.convert(utf8.encode(actor)).toString();

  test('reports only the three exact matches after consent', () async {
    final logs = <String>[];
    final probe = PlayReferrerQa(
      actorSha256: actorSha256,
      consentedActor: () => actor,
      consentRevision: () => 12,
      read: () async =>
          'utm_source=dopmi_qa&utm_medium=qa&utm_campaign='
          'samsung_ga4_470_20261204_01&utm_content=unreported-fixture',
      report: logs.add,
    );

    await probe.run();
    await probe.run();

    expect(logs, [
      'order=consent_then_play source=true medium=true campaign=true',
    ]);
  });

  test('does not read without consent or for another account', () async {
    String? consentedActor;
    var reads = 0;
    final probe = PlayReferrerQa(
      actorSha256: actorSha256,
      consentedActor: () => consentedActor,
      consentRevision: () => 12,
      read: () async {
        reads++;
        return null;
      },
      report: (_) => fail('an ineligible account produced a diagnostic'),
    );

    await probe.run();
    consentedActor = 'different-actor';
    await probe.run();
    expect(reads, 0);
  });

  test('discards a read when the consent revision changes', () async {
    final logs = <String>[];
    final read = Completer<String?>();
    var revision = 12;
    final probe = PlayReferrerQa(
      actorSha256: actorSha256,
      consentedActor: () => actor,
      consentRevision: () => revision,
      read: () => read.future,
      report: logs.add,
    );

    final pending = probe.run();
    revision++;
    read.complete('utm_source=dopmi_qa');
    await pending;
    expect(logs, isEmpty);
  });

  test(
    'reports duplicates as a mismatch and failed reads as unavailable',
    () async {
      Future<String> capture(Future<String?> Function() read) async {
        final logs = <String>[];
        await PlayReferrerQa(
          actorSha256: actorSha256,
          consentedActor: () => actor,
          consentRevision: () => 12,
          read: read,
          report: logs.add,
        ).run();
        return logs.single;
      }

      expect(
        await capture(
          () async => 'utm_source=dopmi_qa&utm_source=dopmi_qa&utm_medium=qa',
        ),
        'order=consent_then_play source=false medium=true campaign=false',
      );
      expect(
        await capture(() async => throw StateError('unreported-fixture')),
        'order=consent_then_play read=unavailable',
      );
    },
  );
}
