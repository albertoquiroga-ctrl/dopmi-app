import 'dart:async';

import 'package:dopmi_mobile/core/meta_lifecycle_measurement.dart';
import 'package:dopmi_mobile/core/meta_lifecycle_provider.dart';
import 'package:dopmi_mobile/features/profile/meta_lifecycle_privacy_control.dart';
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
  int reads = 0;
  @override
  bool get available => true;
  @override
  Future<MetaLifecycleContext?> readContext() async {
    reads++;
    return null;
  }

  @override
  void cancel() {}
}

void main() {
  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pump();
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
      await tester.tap(find.byType(SwitchListTile));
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
