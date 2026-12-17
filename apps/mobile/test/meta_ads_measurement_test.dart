import 'dart:async';
import 'dart:convert';

import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/core/measurement.dart';
import 'package:dopmi_mobile/core/meta_ads_measurement.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/communication/chat_photo_repository.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:dopmi_mobile/features/profile/account_privacy_screen.dart';
import 'package:dopmi_mobile/features/profile/ios_meta_ads_control.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_identity_repository.dart';
import 'measurement_test.dart' show AnalyticsSpy, DiagnosticsSpy;

const _channel = MethodChannel('io.dopmi.app/meta_ads_measurement');
const _iosChannel = MethodChannel('io.dopmi.app/ios_meta_ads');
const _actor = '00000000-0000-4000-8000-000000000001';
const _other = '00000000-0000-4000-8000-000000000002';
const _eligibility = 'dopmi_meta_ads_action_eligible';
const _adopterMessageSignals = [
  'adopter_first_manual_message',
  'adopter_first_reply',
];
const _context = {
  'advertising_id': '00000000-0000-4000-8000-000000000003',
  'os_version': '16',
  'app_version': '2.3.5',
  'app_build': 399,
};

Map<String, Object> _session(String owner, {String? token}) => {
  'access_token': token ?? 'token-$owner',
  'refresh_token': 'refresh-$owner',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': {
    'id': owner,
    'aud': 'authenticated',
    'created_at': '2026-10-08T00:00:00Z',
    'app_metadata': {},
    'user_metadata': {},
  },
};

Future<void> _restore(SupabaseClient client, String owner) async =>
    await client.auth.recoverSession(jsonEncode(_session(owner)));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  void native(Future<Object?> Function(MethodCall) callback) {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, callback);
  }

  late SupabaseClient client;
  late MetaAdsMeasurement measurement;
  late List<http.Request> requests;
  late bool consent;
  late bool failMeasured;
  late bool missingV3;
  String? measuredFailureCode;
  late bool missingPreference;
  late bool eligibleTarget;
  late bool iosGate;
  late bool iosConsent;
  late bool rejectIosChange;
  Completer<void>? settingStarted;
  Completer<void>? settingAllowed;
  Completer<void>? refreshStarted;
  Completer<void>? refreshAllowed;

  setUp(() async {
    requests = [];
    consent = false;
    failMeasured = false;
    missingV3 = false;
    measuredFailureCode = null;
    missingPreference = false;
    eligibleTarget = true;
    iosGate = true;
    iosConsent = false;
    rejectIosChange = false;
    settingStarted = null;
    settingAllowed = null;
    refreshStarted = null;
    refreshAllowed = null;
    client = SupabaseClient(
      'http://127.0.0.1:54321',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final name = request.url.pathSegments.last;
        if (name == 'token') {
          refreshStarted?.complete();
          await refreshAllowed?.future;
          return http.Response(
            jsonEncode(_session(_actor)),
            200,
            request: request,
          );
        }
        if (name.startsWith('dopmi_meta_ios_') ||
            name == 'dopmi_set_meta_ios_preference') {
          if (name == 'dopmi_set_meta_ios_preference') {
            if (rejectIosChange) {
              return http.Response(
                '{"code":"denied","message":"rejected"}',
                403,
                request: request,
              );
            }
            iosConsent = (jsonDecode(request.body) as Map)['enabled'] == true;
          }
          final value = switch (name) {
            'dopmi_meta_ios_enabled' => iosGate,
            'dopmi_meta_ios_action_eligible' =>
              iosGate && iosConsent && eligibleTarget,
            _ => iosConsent,
          };
          return http.Response(jsonEncode(value), 200, request: request);
        }
        if (name == 'dopmi_set_meta_ads_preference') {
          settingStarted?.complete();
          await settingAllowed?.future;
          consent = (jsonDecode(request.body) as Map)['enabled'] == true;
        }
        if ((failMeasured && name == 'dopmi_send_message_meta_v2') ||
            (missingV3 && name == 'dopmi_send_message_v3') ||
            (missingPreference && name == 'dopmi_meta_ads_preference')) {
          return http.Response(
            '{"code":"PGRST202","message":"function not found"}',
            404,
            request: request,
          );
        }
        if (measuredFailureCode != null &&
            (name == 'dopmi_send_message_meta_v2' ||
                name == 'dopmi_transition_adoption_meta')) {
          return http.Response(
            jsonEncode({
              'code': measuredFailureCode,
              'message': 'Synthetic rejected or uncertain write',
            }),
            503,
            request: request,
          );
        }
        final payload = name == _eligibility
            ? consent && eligibleTarget
            : name.contains('preference')
            ? consent
            : name == 'dopmi_send_message_meta_v2' ||
                  name == 'dopmi_send_message_v3'
            ? {
                'message': {'id': 'ok'},
                'signals': _adopterMessageSignals,
              }
            : {'id': 'ok'};
        return http.Response(jsonEncode(payload), 200, request: request);
      }),
    );
    await _restore(client, _actor);
    measurement = MetaAdsMeasurement(client);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_iosChannel, null);
    await client.dispose();
  });

  List<String> routes() =>
      requests.map((request) => request.url.pathSegments.last).toList();

  Future<Object?> act(
    String kind, {
    Future<void> Function(String)? prepare,
    MeasurementController? analytics,
  }) {
    final community = SupabaseCommunityRepository(
      client,
      metaAds: measurement,
      beforeAttributableAction: prepare,
      readMeasurement: () => analytics,
    );
    return switch (kind) {
      'text' => community.sendMessage('thread', 'msg', 'body'),
      'photo' => SupabaseChatPhotoRepository(
        client,
        metaAds: measurement,
        beforeAttributableAction: prepare,
        readMeasurement: () => analytics,
      ).send('thread', 'msg', 'body', 'attachment'),
      'submit' => community.transition(
        Adoption({'id': 'post', 'version': 3}),
        'submit',
      ),
      _ => throw ArgumentError.value(kind),
    };
  }

  Future<MeasurementController> analyticsController(
    AnalyticsSpy analytics, {
    required bool enabled,
  }) async {
    SharedPreferences.setMockInitialValues({
      'dopmi.analyticsOwner': enabled ? 'dopmi.test.$_actor.analytics' : '',
      'dopmi.test.$_actor.analytics': enabled,
    });
    final controller = MeasurementController(
      await SharedPreferences.getInstance(),
      'test',
      analytics,
      DiagnosticsSpy(),
    );
    addTearDown(controller.dispose);
    await controller.prepareStartup();
    await controller.owner(_actor);
    return controller;
  }

  for (final (ads, usage) in [(true, false), (false, true), (true, true)]) {
    test(
      'Store exit keeps Meta ${ads ? 'on' : 'off'} separate from usage analytics ${usage ? 'on' : 'off'}',
      () async {
        final firebase = AnalyticsSpy();
        final controller = await analyticsController(firebase, enabled: usage);
        expect(await measurement.setPreference(_actor, ads), ads);
        requests.clear();
        native(
          (_) async => fail('Store exits must not request an advertising ID'),
        );

        controller.prepareAmazonStoreOutbound(_actor)?.call('B07BCQNR3N');
        await Future<void>.value();

        expect(routes(), isEmpty);
        expect(firebase.events, usage ? ['store_amazon_outbound'] : isEmpty);
        expect(
          firebase.eventParameters,
          usage
              ? [
                  {'asin': 'B07BCQNR3N'},
                ]
              : isEmpty,
        );
      },
    );
  }

  group('iOS app events', () {
    late SharedPreferences storage;
    late List<String> calls;
    late bool att;
    late Map<String, Object> fields;

    MetaAdsMeasurement open() =>
        MetaAdsMeasurement.ios(client, storage, 'test');

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      storage = await SharedPreferences.getInstance();
      measurement = open();
      att = true;
      calls = [];
      fields = {..._context, 'platform': 'ios', 'att_authorized': true};
      binding.defaultBinaryMessenger.setMockMethodCallHandler(_iosChannel, (
        call,
      ) async {
        calls.add(call.method);
        if (call.method == 'getAdvertisingContext') return fields;
        return att;
      });
      native((_) async => fail('Android channel in iOS'));
    });

    test(
      'only the iOS profile supplies the account service on iPhone',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        const config = AppConfig(
          url: 'https://test.invalid',
          key: 'test',
          redirect: '',
          iosMetaAdsEnabled: true,
        );
        final container = ProviderContainer(
          overrides: [
            configProvider.overrideWithValue(config),
            identityRepositoryProvider.overrideWithValue(
              SupabaseIdentityRepository(client, config, storage),
            ),
          ],
        );
        try {
          final service = container.read(metaAdsMeasurementProvider);
          expect(service, isNotNull);
          expect(service, same(container.read(iosMetaAdsProvider)));
          expect(
            service,
            isNot(same(container.read(metaAdsPreferenceServiceProvider))),
          );
          expect(await service!.preference(_actor), isFalse);
          expect(routes(), ['dopmi_meta_ios_preference']);
          expect(calls, isEmpty);
        } finally {
          container.dispose();
        }
      },
    );

    test('Android consent and no iOS choice never read IDFA', () async {
      consent = true;
      await act('text');
      expect(routes(), ['dopmi_send_message_v3']);
      expect(calls, isEmpty);
    });

    test('closed gate or denied ATT cannot opt in', () async {
      iosGate = false;
      expect(await measurement.setPreference(_actor, true), isFalse);
      expect(calls, isEmpty);
      iosGate = true;
      att = false;
      expect(await measurement.setPreference(_actor, true), isFalse);
      await act('photo');
      expect(calls, ['requestAuthorization']);
      expect(iosConsent, isFalse);
      expect(routes().last, 'dopmi_send_message_v3');
    });

    for (final action in ['text', 'photo', 'submit']) {
      test('eligible $action uses iOS only after opt-in and ATT', () async {
        expect(await measurement.setPreference(_actor, true), isTrue);
        measurement = open();
        requests.clear();
        fields['extra'] = 'not allowed';
        await act(action);
        expect(routes(), [
          'dopmi_meta_ios_action_eligible',
          action == 'submit'
              ? 'dopmi_transition_adoption_meta'
              : 'dopmi_send_message_meta_v2',
        ]);
        expect(jsonDecode(requests.last.body)['advertising_context'], {
          ..._context,
          'platform': 'ios',
          'att_authorized': true,
        });
        expect(calls.where((m) => m == 'requestAuthorization'), hasLength(1));
        expect(consent, isFalse);
      });
    }

    test(
      'missing native permission, zero ID and stale grants fail closed',
      () async {
        await measurement.setPreference(_actor, true);
        eligibleTarget = false;
        calls.clear();
        await act('text');
        expect(calls, isNot(contains('getAdvertisingContext')));
        eligibleTarget = true;
        fields['att_authorized'] = false;
        await act('text');
        fields['att_authorized'] = true;
        fields['advertising_id'] = '00000000-0000-0000-0000-000000000000';
        await act('text');
        expect(
          routes().where((r) => r == 'dopmi_send_message_v3'),
          hasLength(3),
        );
        expect(routes(), isNot(contains('dopmi_send_message_meta_v2')));
      },
    );

    test('account switch never borrows another local choice', () async {
      await measurement.setPreference(_actor, true);
      await _restore(client, _other);
      requests.clear();
      calls.clear();
      await act('text');
      expect(calls, isEmpty);
      expect(routes(), ['dopmi_send_message_v3']);
    });

    test('withdrawal during the IDFA lookup drops the context', () async {
      await measurement.setPreference(_actor, true);
      final reading = Completer<void>();
      final finish = Completer<void>();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(_iosChannel, (
        call,
      ) async {
        if (call.method == 'getAdvertisingContext') {
          reading.complete();
          await finish.future;
          return fields;
        }
        return true;
      });
      final pending = act('text');
      await reading.future;
      expect(await measurement.setPreference(_actor, false), isFalse);
      finish.complete();
      await pending;
      expect(routes().last, 'dopmi_send_message_v3');
      expect(routes(), isNot(contains('dopmi_send_message_meta_v2')));
    });

    testWidgets('iOS control is optional and withdrawal skips ATT', (
      tester,
    ) async {
      final identity = FakeIdentityRepository()
        ..user = const Identity(_actor, 'fixture@example.test', verified: true);
      addTearDown(identity.changes.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            identityRepositoryProvider.overrideWithValue(identity),
            iosMetaAdsProvider.overrideWithValue(measurement),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: IosMetaAdsControl(compact: true),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tap(find.text('Medición opcional con Meta'));
      await tester.pumpAndSettle();
      final tile = find.byType(SwitchListTile);
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      expect(calls, isEmpty);
      await tester.tap(find.text('Medición de adopciones con Meta en iOS'));
      await tester.pumpAndSettle();
      expect(iosConsent, isTrue);
      expect(calls.first, 'requestAuthorization');
      calls.clear();
      att = false;
      await tester.tap(find.text('Medición de adopciones con Meta en iOS'));
      await tester.pumpAndSettle();
      expect(iosConsent, isFalse);
      expect(calls, isEmpty);
    });

    test('ATT withdrawal closes account grant without prompting', () async {
      await measurement.setPreference(_actor, true);
      calls.clear();
      att = false;
      await measurement.reconcileIosPermission();
      await act('text');
      expect(iosConsent, isFalse);
      expect(calls, ['isAuthorized']);
      expect(routes().last, 'dopmi_send_message_v3');
    });

    test(
      'failed revocation blocks collection across restart and retries',
      () async {
        await measurement.setPreference(_actor, true);
        rejectIosChange = true;
        await expectLater(
          measurement.setPreference(_actor, false),
          throwsA(isA<PostgrestException>()),
        );
        measurement = open();
        calls.clear();
        await act('text');
        expect(routes().last, 'dopmi_send_message_v3');
        expect(calls, isEmpty);
        rejectIosChange = false;
        await measurement.reconcileIosPermission();
        expect(iosConsent, isFalse);
      },
    );
  });

  test('Android flag does not authorize iOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final disabled = ProviderContainer();
    addTearDown(disabled.dispose);
    expect(disabled.read(metaAdsMeasurementProvider), isNull);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final ios = ProviderContainer(
      overrides: [
        configProvider.overrideWithValue(
          const AppConfig(
            url: '',
            key: '',
            redirect: '',
            metaAdsMeasurementEnabled: true,
          ),
        ),
      ],
    );
    addTearDown(ios.dispose);
    expect(ios.read(metaAdsMeasurementProvider), isNull);
    expect(requests, isEmpty);
  });

  test('declining preference keeps V3 contract and never reads AAID', () async {
    native((_) async => fail('native call without permission'));
    await SupabaseCommunityRepository(
      client,
      metaAds: measurement,
    ).sendMessage('thread', 'msg', 'body');
    expect(routes(), [_eligibility, 'dopmi_send_message_v3']);
    expect(jsonDecode(requests.last.body), {
      'thread_id': 'thread',
      'message_id': 'msg',
      'message_body': 'body',
      'attachment_path': null,
    });
  });

  test('granted but ineligible actions do not read AAID', () async {
    consent = true;
    eligibleTarget = false;
    native((_) async => fail('native call for an ineligible action'));
    await SupabaseCommunityRepository(
      client,
      metaAds: measurement,
    ).sendMessage('thread', 'msg', 'body');
    expect(routes(), [_eligibility, 'dopmi_send_message_v3']);
  });

  test('a measured operation without a session makes no RPC', () async {
    final guest = SupabaseClient(
      'http://127.0.0.1:54321',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((_) async => fail('guest product request')),
    );
    addTearDown(guest.dispose);
    native((_) async => fail('guest AAID request'));
    await expectLater(
      SupabaseCommunityRepository(
        guest,
        metaAds: MetaAdsMeasurement(guest),
      ).sendMessage('thread', 'msg', 'body'),
      throwsStateError,
    );
  });

  test('older backends do not report a prior grant', () async {
    missingPreference = true;
    expect(await measurement.preference(_actor), isFalse);
    expect(routes(), ['dopmi_meta_ads_preference']);
  });

  test(
    'a skipped revocation reports failure rather than false success',
    () async {
      settingStarted = Completer<void>();
      settingAllowed = Completer<void>();
      final pending = measurement.setPreference(_actor, false);
      await settingStarted!.future;
      await expectLater(
        measurement.setPreference(_actor, false),
        throwsStateError,
      );
      await expectLater(
        measurement.setPreference(_other, false),
        throwsStateError,
      );
      settingAllowed!.complete();
      expect(await pending, isFalse);
      expect(routes(), ['dopmi_set_meta_ads_preference']);
    },
  );

  testWidgets(
    'without capture the privacy control only permits revocation',
    (tester) async {
      consent = true;
      var nativeRequests = 0;
      native((_) async {
        nativeRequests++;
        return null;
      });
      final identity = FakeIdentityRepository()
        ..user = const Identity(_actor, 'fixture@example.test', verified: true);
      addTearDown(identity.changes.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            configProvider.overrideWithValue(
              AppConfig(
                url: '',
                key: '',
                redirect: '',
                metaAdsMeasurementEnabled:
                    defaultTargetPlatform == TargetPlatform.iOS,
              ),
            ),
            identityRepositoryProvider.overrideWithValue(identity),
            metaAdsPreferenceServiceProvider.overrideWithValue(measurement),
          ],
          child: const MaterialApp(home: AccountPrivacyScreen()),
        ),
      );
      await tester.pumpAndSettle();
      const label = 'Medición de anuncios con Meta';
      final title = find.text(label);
      await tester.scrollUntilVisible(
        title,
        150,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      final control = find.widgetWithText(SwitchListTile, label);
      expect(tester.widget<SwitchListTile>(control).value, isTrue);
      expect(title.hitTestable(), findsOneWidget);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(consent, isFalse);
      expect(control, findsNothing);
      expect(nativeRequests, 0);
      expect(
        routes().where((rpc) => rpc == 'dopmi_set_meta_ads_preference'),
        hasLength(1),
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  test(
    'explicit grant routes text, photo and submit with exact context',
    () async {
      expect(await measurement.setPreference(_actor, true), isTrue);
      native((call) async {
        expect(call.method, 'getAdvertisingContext');
        return {..._context, 'unapproved': 'must not be forwarded'};
      });
      final community = SupabaseCommunityRepository(
        client,
        metaAds: measurement,
      );
      final photos = SupabaseChatPhotoRepository(client, metaAds: measurement);
      final post = Adoption({'id': 'post', 'version': 3});
      await community.sendMessage('thread', 'msg1', 'text');
      await photos.send('thread', 'msg2', '', 'attachment');
      await community.transition(post, 'submit');
      await community.transition(post, 'archive');

      expect(routes(), [
        'dopmi_set_meta_ads_preference',
        _eligibility,
        'dopmi_send_message_meta_v2',
        _eligibility,
        'dopmi_send_message_meta_v2',
        _eligibility,
        'dopmi_transition_adoption_meta',
        'dopmi_transition_adoption',
      ]);
      final textArgs = jsonDecode(requests[2].body) as Map;
      final photoArgs = jsonDecode(requests[4].body) as Map;
      final submissionArgs = jsonDecode(requests[6].body) as Map;
      expect(jsonDecode(requests[1].body), {
        'p_event_kind': 'first_adoption_message',
        'p_target_id': 'thread',
      });
      expect(jsonDecode(requests[5].body), {
        'p_event_kind': 'first_adoption_submission',
        'p_target_id': 'post',
      });
      expect(textArgs['attachment_path'], isNull);
      expect(photoArgs['attachment_path'], 'attachment');
      expect(submissionArgs['action'], 'submit');
      for (final args in [textArgs, photoArgs, submissionArgs]) {
        expect(args['advertising_context'], _context);
      }
    },
  );

  test('missing or deleted AAID does not use measured endpoints', () async {
    consent = true;
    native(
      (_) async => {
        ..._context,
        'advertising_id': '00000000-0000-0000-0000-000000000000',
      },
    );
    await SupabaseCommunityRepository(
      client,
      metaAds: measurement,
    ).sendMessage('thread', 'msg', 'body');
    expect(routes(), [_eligibility, 'dopmi_send_message_v3']);
  });

  test('missing wrapper falls back once without context', () async {
    consent = true;
    failMeasured = true;
    native((_) async => _context);
    await SupabaseCommunityRepository(
      client,
      metaAds: measurement,
    ).sendMessage('thread', 'msg', 'body');
    expect(routes(), [
      _eligibility,
      'dopmi_send_message_meta_v2',
      'dopmi_send_message_v3',
    ]);
    expect(
      (jsonDecode(requests.last.body) as Map).keys,
      unorderedEquals([
        'thread_id',
        'message_id',
        'message_body',
        'attachment_path',
      ]),
    );
    expect(requests.last.headers['authorization'], 'Bearer token-$_actor');
  });

  test('withdrawing consent during device lookup drops context', () async {
    consent = true;
    final requested = Completer<void>();
    final result = Completer<Object?>();
    native((_) {
      requested.complete();
      return result.future;
    });
    final pending = SupabaseCommunityRepository(
      client,
      metaAds: measurement,
    ).sendMessage('thread', 'msg', 'body');
    await requested.future;
    expect(await measurement.setPreference(_actor, false), isFalse);
    result.complete(_context);
    await pending;
    expect(routes(), [
      _eligibility,
      'dopmi_set_meta_ads_preference',
      'dopmi_send_message_v3',
    ]);
  });

  for (final kind in ['text', 'photo']) {
    for (final granted in [
      (meta: false, analytics: false),
      (meta: true, analytics: false),
      (meta: false, analytics: true),
      (meta: true, analytics: true),
    ]) {
      test(
        '$kind preserves V3 signals with independent consent $granted',
        () async {
          consent = granted.meta;
          final analytics = AnalyticsSpy();
          final controller = await analyticsController(
            analytics,
            enabled: granted.analytics,
          );
          native((_) async {
            expect(consent, isTrue);
            return _context;
          });

          expect(await act(kind, analytics: controller), {'id': 'ok'});

          expect(routes(), [
            _eligibility,
            granted.meta
                ? 'dopmi_send_message_meta_v2'
                : 'dopmi_send_message_v3',
          ]);
          expect(
            analytics.events,
            granted.analytics ? _adopterMessageSignals : isEmpty,
          );
        },
      );
    }

    test(
      '$kind falls back through missing wrappers to its original contract',
      () async {
        consent = true;
        failMeasured = true;
        missingV3 = true;
        final analytics = AnalyticsSpy();
        final controller = await analyticsController(analytics, enabled: true);
        native((_) async => _context);

        expect(await act(kind, analytics: controller), {'id': 'ok'});

        expect(routes(), [
          _eligibility,
          'dopmi_send_message_meta_v2',
          'dopmi_send_message_v3',
          kind == 'text' ? 'dopmi_send_message' : 'dopmi_send_message_v2',
        ]);
        final args = jsonDecode(requests.last.body) as Map;
        expect(args.containsKey('advertising_context'), isFalse);
        expect(args.containsKey('attachment_path'), kind == 'photo');
        expect(analytics.events, isEmpty);
      },
    );
  }

  for (final kind in ['text', 'photo', 'submit']) {
    test(
      '$kind prepares attribution before reading the advertising context',
      () async {
        consent = true;
        var prepared = false;
        native((_) async {
          expect(prepared, isTrue);
          return _context;
        });

        await act(
          kind,
          prepare: (owner) async {
            expect(owner, _actor);
            expect(requests, isEmpty);
            prepared = true;
          },
        );

        expect(prepared, isTrue);
        expect(routes().first, _eligibility);
        for (final request in requests) {
          expect(request.headers['authorization'], 'Bearer token-$_actor');
        }
      },
    );

    test('$kind rejects an actor change while preparing attribution', () async {
      consent = true;
      final started = Completer<void>();
      final release = Completer<void>();
      native((_) async => fail('AAID read after attribution owner changed'));
      final pending = act(
        kind,
        prepare: (_) async {
          started.complete();
          await release.future;
        },
      );
      final rejected = expectLater(pending, throwsStateError);
      await started.future;
      await _restore(client, _other);
      release.complete();

      await rejected;

      expect(requests, isEmpty);
    });

    for (final code in ['42501', 'PGRST205', '40001', 'PGRST000']) {
      test('$kind never retries a measured write after $code', () async {
        consent = true;
        measuredFailureCode = code;
        native((_) async => _context);

        await expectLater(act(kind), throwsA(isA<PostgrestException>()));

        expect(routes(), [
          _eligibility,
          kind == 'submit'
              ? 'dopmi_transition_adoption_meta'
              : 'dopmi_send_message_meta_v2',
        ]);
      });
    }
  }

  test(
    'expired session refresh cannot send using a different account',
    () async {
      final expired = base64Url
          .encode(utf8.encode('{"exp":1}'))
          .replaceAll('=', '');
      await client.auth.setInitialSession(
        jsonEncode(_session(_actor, token: 'e30.$expired.fixture')),
      );
      expect(client.auth.currentSession?.isExpired, isTrue);
      refreshStarted = Completer<void>();
      refreshAllowed = Completer<void>();
      native((_) async => fail('must not read AAID from an expired session'));
      final pending = SupabaseCommunityRepository(
        client,
        metaAds: measurement,
      ).sendMessage('thread', 'msg', 'body');
      final rejected = expectLater(pending, throwsStateError);
      await refreshStarted!.future;
      await _restore(client, _other);
      refreshAllowed!.complete();
      await rejected;
      expect(routes(), ['token']);
    },
  );

  test(
    'switching accounts during device lookup discards the operation',
    () async {
      consent = true;
      final requested = Completer<void>();
      final result = Completer<Object?>();
      native((_) {
        requested.complete();
        return result.future;
      });
      final pending = SupabaseCommunityRepository(
        client,
        metaAds: measurement,
      ).sendMessage('thread', 'msg', 'body');
      final rejected = expectLater(pending, throwsStateError);
      await requested.future;
      await _restore(client, _other);
      result.complete(_context);
      await rejected;
      expect(routes(), [_eligibility]);
    },
  );
}
