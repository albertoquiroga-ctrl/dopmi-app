import 'dart:async';

import 'package:dopmi_mobile/core/android_rescuer_acquisition.dart';
import 'package:dopmi_mobile/core/play_campaign_attribution.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The delayed store exercises consent changes during the persistent SDK claim.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

const _qa =
    'utm_medium=qa&utm_campaign=dopmi_ga4_play_first_open_v1&utm_source=dopmi_qa';
String _legacy(String variant) =>
    'utm_source=facebook&utm_medium=organic_comment'
    '&utm_campaign=dopmi_rescatistas_mty_$variant&utm_content=$variant';
final _now = DateTime.utc(2026, 12, 9, 18);
final _seconds = _now.millisecondsSinceEpoch ~/ 1000;
PlayInstall _install(String referrer, {int? click, int? installed}) => (
  referrer: referrer,
  clickedAtSeconds: click ?? _seconds - 600,
  installedAtSeconds: installed ?? _seconds - 300,
);

typedef _Tag = ({String source, String medium, String campaign});
const _qaTag = (
  source: 'dopmi_qa',
  medium: 'qa',
  campaign: 'dopmi_ga4_play_first_open_v1',
);

class _DelayedClaimStore extends InMemorySharedPreferencesStore {
  _DelayedClaimStore() : super.empty();
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (value == 'finished' && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late List<_Tag> events;
  late String? eligibleOwner;
  late int revision;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    events = [];
    eligibleOwner = 'first';
    revision = 1;
  });

  PlayCampaignAttribution service(
    Future<PlayInstall?> Function() read, {
    String namespace = 'prod',
    bool failAfterSdkCall = false,
  }) => PlayCampaignAttribution(
    prefs,
    namespace,
    readFreshInstall: read,
    now: () => _now,
    send: ({required source, required medium, required campaign}) async {
      events.add((source: source, medium: medium, campaign: campaign));
      if (failAfterSdkCall) throw StateError('ambiguous SDK receipt');
    },
  );

  Future<void> run(
    PlayCampaignAttribution attribution, {
    String owner = 'first',
  }) {
    final captured = revision;
    return attribution.record(
      owner: owner,
      stillEligible: () => eligibleOwner == owner && revision == captured,
    );
  }

  test('sends only three canonical values for each public variant and the exact QA triplet', () async {
    for (final variant in [
      'pagina-a',
      'pagina-b',
      'personal-a',
      'personal-b',
    ]) {
      await run(
        service(() async => _install(_legacy(variant)), namespace: variant),
      );
      expect(events.last, (
        source: 'facebook',
        medium: 'organic_comment',
        campaign: 'dopmi_rescatistas_mty_$variant',
      ));
    }
    await run(service(() async => _install(_qa)));
    expect(events.last, _qaTag);
    expect(events, hasLength(5));
  });

  test('leaves platform tags, placement tokens and malformed values out of manual attribution', () async {
    final organic = _legacy('pagina-a');
    final rejected = [
      '',
      'utm_source=google-play&utm_medium=organic',
      'utm_source=google&utm_medium=cpc&utm_campaign=search&gclid=example',
      '$organic&gclid=example',
      '$_qa&fbclid=example',
      '$_qa&utm_id=example',
      '$_qa&utm_medium=qa',
      '$_qa#fragment',
      _qa.replaceFirst(
        'dopmi_ga4_play_first_open_v1',
        'samsung_ga4_470_20261204_01',
      ),
      _qa.replaceFirst('dopmi_qa', 'name%40example.test'),
      _qa.replaceFirst('dopmi_qa', '%FF'),
      'utm_source=facebook&utm_medium=organic_comment&utm_campaign=dopmi_rescatistas_mty_p60_v1&utm_content=1234567890abcdef1234567890abcdef',
      organic.replaceFirst('utm_content=pagina-a', 'utm_content=personal-b'),
      List.filled(20, _qa).join('&'),
    ];
    for (var i = 0; i < rejected.length; i++) {
      await run(
        service(() async => _install(rejected[i]), namespace: 'case_$i'),
      );
    }
    expect(events, isEmpty);
  });

  test('clock and original install guard exclude updates, stale, unordered or future installs', () async {
    final samples = <PlayInstall?>[
      null, // Native original-install check rejected the package.
      _install(_qa, click: 0),
      _install(_qa, click: _seconds - 30, installed: _seconds - 60),
      _install(_qa, installed: _seconds + 1),
      _install(_qa, click: _seconds - 3600, installed: _seconds - 3600),
    ];
    for (var i = 0; i < samples.length; i++) {
      await run(service(() async => samples[i], namespace: 'case_$i'));
    }
    expect(events, isEmpty);
    await run(
      service(
        () async =>
            _install(_qa, click: _seconds - 3600, installed: _seconds - 3599),
      ),
    );
    expect(events, [_qaTag]);
  });

  test('does not read or reserve before consent; withdrawal during read prevents dispatch', () async {
    final result = Completer<PlayInstall?>();
    final started = Completer<void>();
    final attribution = service(() {
      started.complete();
      return result.future;
    });
    eligibleOwner = null;
    await run(attribution);
    expect(started.isCompleted, isFalse);
    expect(prefs.getKeys(), isEmpty);
    eligibleOwner = 'first';
    final attempt = run(attribution);
    await started.future;
    eligibleOwner = null;
    result.complete(_install(_qa));
    await attempt;
    expect(events, isEmpty);
  });

  test(
    'queued ON refresh reads anew and only the current consent epoch sends',
    () async {
      final started = Completer<void>();
      final firstRead = Completer<PlayInstall?>();
      var reads = 0;
      final attribution = service(() async {
        if (++reads == 1) {
          started.complete();
          return firstRead.future;
        }
        return _install(_qa);
      });
      final stale = run(attribution);
      await started.future;
      revision++;
      final fresh = run(attribution);
      firstRead.complete(_install(_legacy('pagina-a')));
      await Future.wait([stale, fresh]);
      expect(reads, 2);
      expect(events, [_qaTag]);
    },
  );

  test('preserves the owner reservation across a failed read, owner switch and restart', () async {
    var reads = 0;
    Future<PlayInstall?> read() async {
      if (++reads == 1) throw StateError('temporary Play outage');
      return _install(_qa);
    }

    await run(service(read));
    expect(events, isEmpty);
    eligibleOwner = 'second';
    await run(service(read), owner: 'second');
    expect(reads, 1);
    eligibleOwner = 'first';
    await run(service(read));
    expect(reads, 2);
    expect(events, [_qaTag]);
  });

  test('concurrent triggers and an ambiguous SDK error cannot duplicate the event after restart', () async {
    var reads = 0;
    Future<PlayInstall?> read() async {
      reads++;
      return _install(_qa);
    }

    final attribution = service(read, failAfterSdkCall: true);
    await Future.wait([run(attribution), run(attribution), run(service(read))]);
    await run(service(read));
    expect(events, [_qaTag]);
    // A second coordinator may already have started its own read. The
    // durable claim still permits just one SDK call and no replay on restart.
    expect(reads, inInclusiveRange(1, 2));
  });

  test('revalidates consent after persisting the SDK claim, then retries with a fresh read', () async {
    final previous = SharedPreferencesStorePlatform.instance;
    final delayed = _DelayedClaimStore();
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = delayed;
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = previous;
      SharedPreferences.resetStatic();
    });
    prefs = await SharedPreferences.getInstance();
    var reads = 0;
    final attribution = service(
      () async => _install(++reads == 1 ? _legacy('personal-b') : _qa),
    );
    final initial = run(attribution);
    await delayed.started.future;
    revision++;
    final refresh = run(attribution);
    delayed.release.complete();
    await Future.wait([initial, refresh]);
    expect(reads, 2);
    expect(events, [_qaTag]);
  });
}
