import 'dart:async';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/adoption/location_service.dart';
import 'package:dopmi_mobile/features/adoption/swipe_tutorial.dart';
import 'package:dopmi_mobile/features/adoption/swipe_tutorial_store.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:dopmi_mobile/features/rescue/rescue_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'community_test.dart' show FakeCommunity;
import 'fake_identity_repository.dart';
import 'nearby_location_test.dart'
    show mapConfig, locationProfile, FakeNearbyService;
import 'rescue_test.dart' show FakeRescue;

class TutorialCatalog extends FakeCommunity {
  int reads = 0;
  @override
  Future<DataPage<Adoption>> discovery(Json filters, int page) {
    reads++;
    return super.discovery(filters, page);
  }
}

void main() {
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<({SwipeTutorialStore receipts, TutorialCatalog catalog})> start(
    WidgetTester tester, {
    bool maps = false,
    bool production = false,
    bool accepted = true,
    FakeNearbyService? locationService,
    String mode = 'donor',
    String route = '/adoptions',
  }) async {
    SharedPreferences.setMockInitialValues({});
    final receipts = SwipeTutorialStore(await SharedPreferences.getInstance());
    final catalog = TutorialCatalog();
    final identity = FakeIdentityRepository()
      ..user = const Identity('one', 'one@example.test', verified: true)
      ..profile = accepted && !production
          ? locationProfile(mode)
          : Profile(
              id: 'one',
              name: 'Ana',
              phone: '',
              city: '',
              mode: 'donor',
              intent: 'adopt',
              status: 'active',
              termsVersion: accepted ? productionTermsVersion : '',
              privacyVersion: accepted ? productionPrivacyVersion : '',
              adultConfirmed: accepted,
            );
    final container = ProviderContainer(
      overrides: [
        identityRepositoryProvider.overrideWithValue(identity),
        communityRepositoryProvider.overrideWithValue(catalog),
        rescueRepositoryProvider.overrideWithValue(FakeRescue()),
        swipeTutorialStoreProvider.overrideWithValue(receipts),
        routerInitialLocationProvider.overrideWithValue(route),
        if (maps) configProvider.overrideWithValue(mapConfig),
        if (!maps)
          configProvider.overrideWithValue(
            AppConfig(
              url: 'https://example.test',
              key: 'test',
              redirect: 'test',
              environment: production ? 'production' : 'test',
            ),
          ),
        if (maps)
          locationServiceProvider.overrideWithValue(
            locationService ?? FakeNearbyService(),
          ),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await identity.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const DopmiApp()),
    );
    await frames(tester);
    return (receipts: receipts, catalog: catalog);
  }

  testWidgets(
    'app teaches before loading any real pet; skip opens unchanged catalog',
    (tester) async {
      final state = await start(tester);
      expect(find.byType(SwipeTutorial), findsOneWidget);
      expect(state.catalog.reads, 0);
      expect(state.catalog.seen, isEmpty);
      expect(state.receipts.done, isFalse);
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byTooltip('Cerrar práctica'));
      await frames(tester);
      expect(find.byType(SwipeTutorial), findsNothing);
      expect(state.catalog.reads, greaterThan(0));
      expect(find.text('Luna'), findsWidgets);
      expect(state.receipts.done, isTrue);
    },
  );

  testWidgets(
    'location explanation resolves before the tutorial even if declined',
    (tester) async {
      final state = await start(tester, maps: true);
      expect(find.text('Mascotas cerca de ti'), findsOneWidget);
      expect(find.byType(SwipeTutorial), findsNothing);
      expect(state.receipts.seen, isFalse);
      expect(state.receipts.done, isFalse);
      await tester.tap(find.byKey(const ValueKey('nearby-location-dismiss')));
      await frames(tester);
      expect(find.text('Mascotas cerca de ti'), findsNothing);
      expect(find.byType(SwipeTutorial), findsOneWidget);
      expect(state.catalog.reads, 0);
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byTooltip('Cerrar práctica'));
      await frames(tester);
      expect(find.text('Activar ubicación'), findsWidgets);
      expect(state.catalog.reads, 0);
    },
  );

  testWidgets('unaccepted terms cannot trigger the tutorial', (tester) async {
    final state = await start(tester, accepted: false);
    expect(find.byType(SwipeTutorial), findsNothing);
    expect(state.receipts.seen, isFalse);
    expect(state.receipts.done, isFalse);
    expect(state.catalog.reads, 0);
  });

  testWidgets('background and resume keep step two while GPS refreshes', (
    tester,
  ) async {
    final service = FakeNearbyService()
      ..pending = Future.value(const ApproximateLocation(25.69, -100.32));
    await start(tester, maps: true, locationService: service);
    await tester.tap(find.byKey(const ValueKey('nearby-location-allow')));
    await frames(tester);
    await tester.pump(const Duration(seconds: 3));
    for (final action in ['Guardar', 'Descartar']) {
      await tester.ensureVisible(find.byTooltip(action));
      await tester.tap(find.byTooltip(action));
      await frames(tester);
    }
    expect(find.text('Paso 2 de 2'), findsOneWidget);
    final refresh = Completer<ApproximateLocation>();
    service.pending = refresh.future;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Paso 2 de 2'), findsOneWidget);
    refresh.complete(const ApproximateLocation(25.69, -100.32));
    await frames(tester);
    expect(find.text('Paso 2 de 2'), findsOneWidget);
    expect(service.permissionRequests, contains(false));
  });

  for (final production in [false, true]) {
    testWidgets('practice reset only in test config. Production $production', (
      tester,
    ) async {
      final state = await start(
        tester,
        route: '/account-privacy',
        production: production,
      );
      expect(find.text('Privacidad de medición'), findsOneWidget);
      const label = 'Práctica Adoptar completada';
      if (production) {
        expect(find.text(label), findsNothing);
        return;
      }
      for (final next in [true, false]) {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await frames(tester);
        expect(state.receipts.done, next);
        expect(state.receipts.seen, next);
      }
    });
  }
  for (final scenario in ['rescuer', 'detail', 'owner']) {
    testWidgets('$scenario does not teach the discovery gesture', (
      tester,
    ) async {
      final state = await start(
        tester,
        mode: scenario == 'rescuer' ? 'rescuer' : 'donor',
        route: scenario == 'rescuer'
            ? '/home'
            : scenario == 'owner'
            ? '/adoptions?owner=other'
            : '/adoptions/post',
      );
      expect(find.byType(SwipeTutorial), findsNothing);
      expect(state.receipts.seen, isFalse);
    });
  }
}
