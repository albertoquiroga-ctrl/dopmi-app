import 'dart:async';

import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/core/meta_lifecycle_measurement.dart';
import 'package:dopmi_mobile/core/meta_lifecycle_provider.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/onboarding_analytics.dart';
import 'package:dopmi_mobile/features/profile/meta_lifecycle_privacy_control.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Exercise actual controller failures at the plugin storage boundary.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FailOffStore extends InMemorySharedPreferencesStore {
  _FailOffStore() : super.withData({});
  bool failOff = false;
  int offWrites = 0;
  Completer<void>? holdOn;
  final onStarted = Completer<void>();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key.contains('.metaLifecycle.') &&
        value is String &&
        value.contains('"consent":true') &&
        holdOn != null) {
      if (!onStarted.isCompleted) onStarted.complete();
      await holdOn!.future;
    }
    if (key.contains('.metaLifecycle.') &&
        value is String &&
        value.contains('"consent":false')) {
      offWrites++;
      if (failOff) return false;
    }
    return super.setValue(valueType, key, value);
  }
}

class _AvailableNative implements MetaLifecycleNative {
  _AvailableNative({this.context});

  final MetaLifecycleContext? context;
  int reads = 0;
  @override
  bool get available => true;
  @override
  Future<MetaLifecycleContext?> readContext() async {
    reads++;
    return context;
  }

  @override
  void cancel() {}
}

class _AcceptingTransport implements MetaLifecycleTransport {
  final events = <String>[];

  @override
  Future<bool> post(Uri uri, Map<String, String> fields) async {
    events.add(fields['event']!);
    return true;
  }

  @override
  void cancel() {}

  @override
  void dispose() {}
}

class _OnboardingController extends MetaLifecycleController {
  _OnboardingController(
    SharedPreferences prefs,
    MetaLifecycleNative native,
    MetaLifecycleTransport transport,
  ) : super(
        prefs,
        'test.onboarding',
        configured: true,
        appId: '1156849688851390',
        clientToken: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        readGate: () async => true,
        native: native,
        transport: transport,
      );

  int foregroundCalls = 0;

  @override
  Future<void> foreground() {
    foregroundCalls++;
    return super.foreground();
  }
}

void main() {
  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pump();
  }

  for (final choice in ['accept', 'defaults', 'decline', 'turn Meta off']) {
    testWidgets(
      'first installation diagnostics from onboarding: $choice',
      (tester) async {
        final previous = SharedPreferencesStorePlatform.instance;
        SharedPreferences.setMockInitialValues({});
        addTearDown(() {
          SharedPreferencesStorePlatform.instance = previous;
          SharedPreferences.resetStatic();
        });
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final prefs = await SharedPreferences.getInstance();
        final native = _AvailableNative(
          context: MetaLifecycleContext.fromMap({
            'platform': 'android',
            'package_name': 'com.mycompany.dopmi',
            'advertising_id': '81000000-0000-4000-8000-000000000001',
            'tracking_authorized': true,
            'app_version': '2.3.27',
            'app_build': 493,
            'os_version': '16',
            'install_eligible': true,
          }),
        );
        final transport = _AcceptingTransport();
        final controller = _OnboardingController(prefs, native, transport);
        addTearDown(controller.dispose);
        await controller.initialize();
        final draft = OnboardingMeasurementDraft();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              installationPreferencesProvider.overrideWithValue(prefs),
              metaLifecycleControllerProvider.overrideWithValue(controller),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => OnboardingAnalytics(
                  header: const SizedBox.shrink(),
                  draft: draft,
                  onContinue: (_) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: SingleChildScrollView(
                          child: MetaLifecyclePrivacyControl(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final optIn = find.byKey(
          const ValueKey('onboarding-local-diagnostics'),
        );
        expect(optIn, findsNothing);
        await tap(tester, 'Ver detalles y personalizar');
        expect(tester.widget<CheckboxListTile>(optIn).value, isFalse);
        if (choice != 'defaults') {
          await tester.ensureVisible(optIn);
          await tester.tap(optIn);
          await tester.pump();
        }
        expect(draft.localDiagnostics, choice != 'defaults');
        expect(controller.localDiagnosticsEnabled, isFalse);
        expect(native.reads, 0);
        if (choice == 'turn Meta off') {
          final meta = find.byKey(const ValueKey('onboarding-meta'));
          await tester.ensureVisible(meta);
          await tester.tap(meta);
          await tester.pump();
          expect(draft.localDiagnostics, isFalse);
          expect(tester.widget<CheckboxListTile>(optIn).onChanged, isNull);
        }
        await tap(
          tester,
          choice == 'decline'
              ? 'Continuar sin medición'
              : 'Aceptar y continuar',
        );
        await tester.pumpAndSettle();
        final optedIn = choice == 'accept';
        final measure = optedIn || choice == 'defaults';
        expect(draft.localDiagnostics, optedIn);
        expect(controller.localDiagnosticsEnabled, optedIn);
        expect(controller.foregroundCalls, measure ? 1 : 0);
        expect(native.reads, measure ? 1 : 0);
        expect(
          transport.events,
          measure ? ['MOBILE_APP_INSTALL', 'CUSTOM_APP_EVENTS'] : isEmpty,
        );
        final acceptedInstall = find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.semanticsLabel == 'Instalación, Respuestas aceptadas, 1',
        );
        expect(acceptedInstall, optedIn ? findsOneWidget : findsNothing);
      },
      variant: const TargetPlatformVariant({TargetPlatform.android}),
      skip: kIsWeb,
    );
  }

  for (final succeeds in [true, false]) {
    testWidgets(
      'onboarding disposal during consent persistence (success: $succeeds)',
      (tester) async {
        final previous = SharedPreferencesStorePlatform.instance;
        final blockedWrite = Completer<void>();
        final storage = _FailOffStore()..holdOn = blockedWrite;
        SharedPreferences.resetStatic();
        SharedPreferencesStorePlatform.instance = storage;
        addTearDown(() {
          SharedPreferencesStorePlatform.instance = previous;
          SharedPreferences.resetStatic();
        });
        final prefs = await SharedPreferences.getInstance();
        final native = _AvailableNative();
        final transport = _AcceptingTransport();
        final controller = _OnboardingController(prefs, native, transport);
        addTearDown(controller.dispose);
        await controller.initialize();
        final draft = OnboardingMeasurementDraft();
        var continued = false;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              installationPreferencesProvider.overrideWithValue(prefs),
              metaLifecycleControllerProvider.overrideWithValue(controller),
            ],
            child: MaterialApp(
              home: OnboardingAnalytics(
                header: const SizedBox.shrink(),
                draft: draft,
                onContinue: (_) => continued = true,
              ),
            ),
          ),
        );
        await tap(tester, 'Ver detalles y personalizar');
        await tap(tester, 'Diagnóstico local de instalaciones y aperturas');
        await tap(tester, 'Aceptar y continuar');
        await storage.onStarted.future;
        expect(draft.localDiagnostics, isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
        if (succeeds) {
          blockedWrite.complete();
        } else {
          blockedWrite.completeError(StateError('synthetic storage error'));
        }
        await tester.pumpAndSettle();
        expect(controller.consent, succeeds);
        expect(controller.localDiagnosticsEnabled, isFalse);
        expect(controller.foregroundCalls, 0);
        expect(native.reads, 0);
        expect(transport.events, isEmpty);
        expect(draft.localDiagnostics, isFalse);
        expect(draft.busy, isFalse);
        expect(continued, isFalse);
        expect(tester.takeException(), isNull);
      },
      variant: const TargetPlatformVariant({TargetPlatform.android}),
      skip: kIsWeb,
    );
  }

  testWidgets(
    'failed OFF remains visible and can persist OFF without re-enabling',
    (tester) async {
      final previous = SharedPreferencesStorePlatform.instance;
      final storage = _FailOffStore();
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = storage;
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = previous;
        SharedPreferences.resetStatic();
      });
      final controller = MetaLifecycleController(
        await SharedPreferences.getInstance(),
        'production.fixture',
        configured: true,
        appId: '1156849688851390',
        clientToken: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        readGate: () async => false,
        native: _AvailableNative(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.setConsent(true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            metaLifecycleControllerProvider.overrideWithValue(controller),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: MetaLifecyclePrivacyControl()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      storage.failOff = true;
      await tap(tester, 'Instalaciones y aperturas con Meta');
      await tester.pumpAndSettle();
      expect(controller.consent, isFalse);
      expect(find.textContaining('se apagó para esta sesión'), findsOneWidget);
      expect(find.text('Volver a guardar desactivado'), findsOneWidget);
      storage.failOff = false;
      await tap(tester, 'Volver a guardar desactivado');
      await tester.pumpAndSettle();
      expect(storage.offWrites, 2);
      expect(controller.consent, isFalse);
      expect(find.textContaining('se apagó para esta sesión'), findsNothing);
    },
  );

  testWidgets(
    'local counts require Android, measurement consent and a session opt-in',
    (tester) async {
      const localLabel = 'Diagnóstico local de instalaciones y aperturas';
      const consentLabel = 'Instalaciones y aperturas con Meta';
      const versionLabel = 'Versión 2.3.27 (493)';
      final previous = SharedPreferencesStorePlatform.instance;
      SharedPreferences.setMockInitialValues({});
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = previous;
        SharedPreferences.resetStatic();
      });
      final native = _AvailableNative();
      var gateReads = 0;
      final controller = MetaLifecycleController(
        await SharedPreferences.getInstance(),
        'test.fixture',
        configured: true,
        appId: '1156849688851390',
        clientToken: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        readGate: () async {
          gateReads++;
          return true;
        },
        native: native,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            metaLifecycleControllerProvider.overrideWithValue(controller),
            configProvider.overrideWithValue(
              const AppConfig(
                url: '',
                key: '',
                redirect: '',
                releaseName: '2.3.27',
                buildNumber: '493',
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: MetaLifecyclePrivacyControl()),
            ),
          ),
        ),
      );
      expect(find.text(localLabel), findsNothing);
      await controller.setConsent(true);
      await tester.pumpAndSettle();
      expect(controller.localDiagnosticsEnabled, isFalse);
      expect(find.text(versionLabel), findsNothing);
      if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) {
        expect(find.text(localLabel), findsNothing);
        return;
      }

      Finder count(String label) => find.byWidgetPredicate(
        (widget) => widget is Text && widget.semanticsLabel == label,
      );
      await tap(tester, localLabel);
      expect(find.text(versionLabel), findsOneWidget);
      expect(
        count('Apertura, Contexto del dispositivo ausente, 0'),
        findsOneWidget,
      );
      expect(count('Instalación, Instalación no elegible, 0'), findsOneWidget);
      expect(count('Apertura, Instalación no elegible, 0'), findsNothing);
      expect(gateReads, 0);
      expect(native.reads, 0);

      await controller.foreground();
      await tester.pump();
      expect(
        count('Apertura, Contexto del dispositivo ausente, 1'),
        findsOneWidget,
      );
      expect(native.reads, 1);
      await tap(tester, localLabel);
      expect(find.text(versionLabel), findsNothing);
      expect(controller.consent, isTrue);
      await tap(tester, localLabel);
      expect(
        count('Apertura, Contexto del dispositivo ausente, 0'),
        findsOneWidget,
      );
      expect(native.reads, 1);

      await tap(tester, consentLabel);
      await tester.pumpAndSettle();
      expect(find.text(localLabel), findsNothing);
      expect(find.text(versionLabel), findsNothing);
      await controller.setConsent(true);
      await tester.pumpAndSettle();
      expect(find.text(localLabel), findsOneWidget);
      expect(controller.localDiagnosticsEnabled, isFalse);
      expect(find.text(versionLabel), findsNothing);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'allow finishing after background does not reopen identifier access',
    (tester) async {
      final previous = SharedPreferencesStorePlatform.instance;
      final storage = _FailOffStore()..holdOn = Completer<void>();
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = storage;
      final native = _AvailableNative();
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = previous;
        SharedPreferences.resetStatic();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      });
      final controller = MetaLifecycleController(
        await SharedPreferences.getInstance(),
        'production.fixture',
        configured: true,
        appId: '1156849688851390',
        clientToken: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        readGate: () async => true,
        native: native,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            metaLifecycleControllerProvider.overrideWithValue(controller),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: MetaLifecyclePrivacyControl()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Instalaciones y aperturas con Meta');
      await storage.onStarted.future;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      controller.background();
      storage.holdOn!.complete();
      await tester.pumpAndSettle();
      expect(
        controller.consent,
        isTrue,
        reason: 'the choice can finish saving',
      );
      expect(
        native.reads,
        0,
        reason: 'only a real resume may start measurement',
      );
    },
  );
}
