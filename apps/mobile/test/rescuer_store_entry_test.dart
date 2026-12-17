import 'dart:async';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/core/config/adoption_only_build.dart';
import 'package:dopmi_mobile/core/measurement.dart';
import 'package:dopmi_mobile/core/navigation.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/communication/notification_activity_repository.dart';
import 'package:dopmi_mobile/features/identity/experience_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:dopmi_mobile/features/rescue/rescue_repository.dart';
import 'package:dopmi_mobile/features/rescue/rescuer_home_screen.dart';
import 'package:dopmi_mobile/features/store/store_promotion.dart';
import 'package:dopmi_mobile/features/store/store_repository.dart';
import 'package:dopmi_mobile/features/store/store_review_amazon_listings.dart';
import 'package:dopmi_mobile/features/store/store_review_repository.dart';
import 'package:dopmi_mobile/features/store/store_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'community_test.dart' show FakeCommunity;
import 'fake_identity_repository.dart';
import 'measurement_test.dart' show AnalyticsSpy, DiagnosticsSpy;
import 'notification_activity_dde1_test.dart' show ActivityNotifications;
import 'rescue_test.dart' show FakeRescue;
import 'rescuer_home_screen_test.dart' show HomeRescue;
import 'store_screen_test.dart'
    show StoreFake, storeFixtureProducts, revealStoreProduct;

StoreReviewRepository _publicStore() => StoreReviewRepository(
  currentUser: () => 'one',
  changes: const Stream.empty(),
  preview: false,
);

Future<ProviderContainer> startRescuerStore(
  WidgetTester tester, {
  StoreRepository? store,
  Future<StoreCatalog>? catalog,
  AnalyticsSpy? analytics,
  RescueRepository? rescue,
  bool mismatchedActor = false,
  bool large = false,
  bool rescuer = true,
  Future<bool> Function(Uri)? openLink,
  NotificationActivityRepository? notifications,
}) async {
  tester.view.physicalSize = large
      ? const Size(320, 640)
      : const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues({});
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final repository = store ?? StoreFake();
  final initialLocation = rescuer ? '/rescuer' : '/profile';
  final legal = legalVersionsForEnvironment(
    AppConfig.environment().environment,
  )!;
  final identity = FakeIdentityRepository()
    ..user = const Identity('one', 'fixture@example.test', verified: true)
    ..profile = Profile(
      id: 'one',
      name: 'Ana',
      phone: '',
      city: '',
      mode: rescuer ? 'rescuer' : 'donor',
      intent: rescuer ? 'rescue' : 'adopt',
      status: 'active',
      termsVersion: legal.terms,
      privacyVersion: legal.privacy,
      adultConfirmed: false,
    );
  final measurement = analytics == null
      ? null
      : await tester.runAsync(() async {
          final controller = MeasurementController(
            await SharedPreferences.getInstance(),
            'store-visit',
            analytics,
            DiagnosticsSpy(),
          );
          await controller.owner('one');
          await controller.setAnalytics(true);
          return controller;
        });
  final container = ProviderContainer(
    overrides: [
      identityRepositoryProvider.overrideWithValue(identity),
      if (measurement != null)
        measurementControllerProvider.overrideWith((_) => measurement),
      communityRepositoryProvider.overrideWithValue(FakeCommunity()),
      if (notifications != null)
        notificationActivityRepositoryProvider.overrideWithValue(notifications),
      rescueRepositoryProvider.overrideWithValue(rescue ?? FakeRescue()),
      storeRepositoryProvider.overrideWithValue(repository),
      if (catalog != null) storeCatalogProvider.overrideWith((_) => catalog),
      if (openLink != null) storeLinkOpenerProvider.overrideWithValue(openLink),
      if (mismatchedActor)
        storeActorProvider.overrideWith((ref) => Stream.value('other')),
      routerInitialLocationProvider.overrideWithValue(initialLocation),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await identity.changes.close();
    if (repository is StoreFake) await repository.changes.close();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const DopmiApp()),
  );
  await tester.pumpAndSettle();
  expect(container.read(routerProvider).state.uri.path, initialLocation);
  return container;
}

Future<void> openRescuerStore(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Ver más'));
  await tester.pumpAndSettle();
  expect(find.text('Ver más').hitTestable(), findsOneWidget);
  await tester.tap(find.text('Ver más'));
  await tester.pumpAndSettle();
  expect(find.byType(StoreScreen), findsOneWidget);
}

void expectRescuerNavigation(WidgetTester tester) {
  final bar = tester.widget<DopmiBottomBar>(find.byType(DopmiBottomBar).last);
  expect(bar.rescuer, isTrue);
  for (final label in ['Inicio', 'Casos', 'Publicar', 'Mensajes', 'Perfil']) {
    expect(find.bySemanticsLabel(label), findsOneWidget);
  }
  expect(find.bySemanticsLabel('Tienda'), findsNothing);
  expect(find.bySemanticsLabel('Adoptar'), findsNothing);
}

void main() {
  final enabledBuild = !adoptionOnlyBuild || storeAmazonAvailable;
  const profileTitle = 'Croquetas con amor';
  const profileCopy =
      'Encuentra el alimento ideal para tu perro o gato en Amazon MX.';
  for (final large in [false, true]) {
    testWidgets(
      'profile banner opens the internal catalog and returns to Mi perfil (large: $large)',
      (tester) async {
        final container = await startRescuerStore(
          tester,
          rescuer: false,
          large: large,
          store: _publicStore(),
        );
        if (adoptionOnlyBuild) {
          expect(find.text('Sé un Guardián'), findsNothing);
          expect(find.text('Pagos y suscripciones'), findsNothing);
        }
        final action = find.text('Ver más');
        if (large) {
          await tester.scrollUntilVisible(
            action,
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
        }
        expect(find.text(profileTitle), findsOneWidget);
        expect(find.text(profileCopy), findsOneWidget);
        expect(action.hitTestable(), findsOneWidget);
        final photo = find.descendant(
          of: find.byType(StorePromotion),
          matching: find.byType(Image),
        );
        if (!large) {
          expect(
            tester.getTopLeft(photo).dx,
            greaterThan(tester.getTopRight(find.text(profileTitle)).dx),
          );
          expect(
            tester.getTopLeft(find.text(profileTitle)).dy,
            greaterThan(
              tester
                  .getBottomLeft(find.byTooltip('Editar información básica'))
                  .dy,
            ),
          );
        }
        final router = container.read(routerProvider);
        for (final target in [action, if (!large) photo]) {
          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/store');
          expect(find.text('Tienda DopMi'), findsOneWidget);
          expect(
            container.read(experienceProvider).value,
            AccountExperience.donor,
          );
          router.pop();
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/profile');
          expect(find.text(profileTitle), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
      skip: !enabledBuild,
    );
  }

  testWidgets('profile banner keeps the private preview warning', (
    tester,
  ) async {
    final container = await startRescuerStore(
      tester,
      rescuer: false,
      store: StoreReviewRepository(
        currentUser: () => 'one',
        changes: const Stream.empty(),
      ),
    );
    expect(
      find.text('Catálogo TEST privado. Los enlaces abren Amazon México.'),
      findsOneWidget,
    );
    expect(find.text(profileCopy), findsNothing);
    expect(find.text(profileTitle), findsNothing);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump();
  }, skip: !enabledBuild);

  for (final state in ['disabled', 'error', 'mismatched']) {
    testWidgets('profile banner is hidden for $state catalog or account', (
      tester,
    ) async {
      await startRescuerStore(
        tester,
        rescuer: false,
        mismatchedActor: state == 'mismatched',
        store: StoreFake()
          ..enabled = state != 'disabled'
          ..fail = state == 'error',
      );
      expect(find.text(profileTitle), findsNothing);
      expect(find.text('Ver más'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('profile banner stays hidden in adoption builds without Amazon', (
    tester,
  ) async {
    await startRescuerStore(tester, rescuer: false);
    expect(find.byType(StorePromotion), findsNothing);
    expect(find.text(profileTitle), findsNothing);
  }, skip: enabledBuild);

  for (final (rescuer, fromApproval, query, name, expectedVariant, id, asin)
      in [
        (
          true,
          false,
          'Costco 18,1 kg',
          'Mature Dog',
          'Pollo, arroz y huevo · 18.1 kg',
          'kirkland-mature-dog-0-18100',
          'B077M4LJ8Z',
        ),
        (
          false,
          false,
          'Kirkland 15.87 kg',
          'Nature’s Domain',
          'Salmón y camote · 15.87 kg',
          'kirkland-natures-domain-0-15870',
          'B07BCQNR3N',
        ),
        (
          true,
          true,
          'Campi 20 kg',
          'CanPro MAX Adulto',
          '20 kg',
          'campi-canpro-max-0-20000',
          'B0GP21TN2X',
        ),
      ]) {
    testWidgets(
      'catalog opens the selected Amazon presentation directly for $name',
      (tester) async {
        final opened = <Uri>[];
        final analytics = AnalyticsSpy();
        final container = await startRescuerStore(
          tester,
          analytics: analytics,
          rescuer: rescuer,
          notifications: fromApproval
              ? (ActivityNotifications()..approval = true)
              : null,
          store: StoreReviewRepository(
            currentUser: () => 'one',
            changes: const Stream.empty(),
            preview: false,
          ),
          openLink: (link) async {
            opened.add(link);
            return true;
          },
        );
        await tester.pumpAndSettle();
        int views() => analytics.events
            .where(
              (event) => event == FirebaseProductAnalytics.storeCatalogViewed,
            )
            .length;
        expect(
          views(),
          0,
        ); // The rescuer banner and donor tab are not catalog visits.
        final router = container.read(routerProvider);
        expect(
          container.read(experienceProvider).value,
          rescuer ? AccountExperience.rescuer : AccountExperience.donor,
        );
        if (fromApproval) {
          Future<void> openApprovalStore() async {
            final bell = find.byTooltip('Notificaciones');
            expect(bell, findsOneWidget);
            await tester.ensureVisible(bell);
            await tester.tap(bell);
            await tester.pumpAndSettle();
            expect(router.state.uri.path, '/notifications');
            final action = find.text('Ver croquetas en Tienda');
            await tester.ensureVisible(action);
            await tester.tap(action);
            await tester.pumpAndSettle();
            expect(router.state.uri.path, storeApprovalLocation);
          }

          expect(router.state.uri.path, '/rescuer');
          await openApprovalStore();
          expect(views(), 1);
          expect(
            analytics.events.where(
              (event) =>
                  event == FirebaseProductAnalytics.approvalCatalogViewed,
            ),
            hasLength(1),
          );
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/notifications');
          await tester.tap(find.byTooltip('Regresar'));
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/rescuer');
          await openApprovalStore();
        } else {
          Future<void> openGeneralStore() async {
            if (rescuer) {
              await openRescuerStore(tester);
            } else {
              await tester.tap(find.bySemanticsLabel('Tienda'));
              await tester.pumpAndSettle();
            }
          }

          await openGeneralStore();
          expect(router.state.uri.path, '/store');
          expect(views(), 1);
          container.invalidate(storeCatalogProvider);
          await tester.pumpAndSettle();
          expect(views(), 1);
          router.go(rescuer ? '/rescuer' : '/profile');
          await tester.pumpAndSettle();
          container.invalidate(storeCatalogProvider);
          await tester.pumpAndSettle();
          expect(views(), 1);
          await openGeneralStore();
        }
        expect(views(), 2);
        await tester.enterText(
          find.byKey(const ValueKey('store-search')),
          query,
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final item = find.text(name);
        await revealStoreProduct(tester, item);
        await tester.tap(item);
        await tester.pumpAndSettle();
        final selectedVariant = find.byKey(
          const ValueKey('store-selected-variant'),
        );
        expect(
          tester.widget<Semantics>(selectedVariant).properties.value,
          expectedVariant,
        );

        final offer = find.text('Ver producto en Amazon México');
        expect(find.textContaining('percibo dinero'), findsNothing);
        expect(
          find.text(
            'Como afiliado de Amazon, DopMi recibe comisiones por compras elegibles. Mismas que ayudan al mantenimiento de la app y promoción de las mascotas en busca de un hogar.',
          ),
          findsOneWidget,
        );
        expect(find.text('Gracias por tu compra.'), findsOneWidget);
        expect(opened, isEmpty);
        expect(
          analytics.events,
          isNot(contains(FirebaseProductAnalytics.approvalAmazonOutbound)),
        );
        await tester.ensureVisible(offer);
        await tester.pumpAndSettle();
        await tester.tap(offer);
        await tester.pumpAndSettle();
        expect(find.text('Tu compra continúa en Amazon'), findsNothing);
        expect(
          tester.widget<Semantics>(selectedVariant).properties.value,
          expectedVariant,
        );
        expect(views(), 2);
        if (fromApproval) {
          expect(
            analytics.events.last,
            FirebaseProductAnalytics.approvalAmazonOutbound,
          );
          expect(analytics.eventParameters.last, {
            'asin': asin,
            'store_mode': 'rescuer',
            'store_surface': 'approval',
          });
        }
        expect(opened.single.path, '/dp/$asin');
        expect(
          opened.single.toString(),
          storeReviewAmazonListings[id]!.productUrl,
        );
        expect(tester.takeException(), isNull);
      },
      skip:
          !enabledBuild ||
          (fromApproval && adoptionOnlyBuild && !storeAmazonPublicAvailable),
    );
  }

  testWidgets(
    'catalog loaded behind a root overlay is counted only after the app and Store are visible',
    (tester) async {
      final completion = Completer<StoreCatalog>();
      final analytics = AnalyticsSpy();
      final container = await startRescuerStore(
        tester,
        analytics: analytics,
        catalog: completion.future,
      );
      container.read(routerProvider).go('/store');
      await tester.pump();
      final nav = Navigator.of(
        tester.element(find.byType(StoreScreen)),
        rootNavigator: true,
      );
      unawaited(
        nav.push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Otra pantalla')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      completion.complete(
        const StoreCatalog(
          enabled: true,
          amazonProductLinks: true,
          products: storeFixtureProducts,
        ),
      );
      await tester.pumpAndSettle();
      expect(analytics.events, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      nav.pop();
      await tester.pumpAndSettle();
      expect(analytics.events, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(analytics.events, [FirebaseProductAnalytics.storeCatalogViewed]);
    },
    skip: !enabledBuild,
  );

  testWidgets('Store is visible below the greeting without scrolling', (
    tester,
  ) async {
    await startRescuerStore(tester, store: _publicStore());
    expect(find.text(profileTitle), findsOneWidget);
    expect(find.text('Ver más').hitTestable(), findsOneWidget);
    expect(find.text(profileCopy), findsOneWidget);
    expect(find.byType(StorePromotion), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(StorePromotion)).dy,
      greaterThan(tester.getBottomLeft(find.byType(RescuerGreeting)).dy),
    );
    expect(
      tester.getBottomLeft(find.byType(StorePromotion)).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byType(RescuerHomeDashboard)).dy,
      ),
    );
    expect(tester.takeException(), isNull);
  }, skip: !enabledBuild);

  testWidgets('Store remains available when the home dashboard fails', (
    tester,
  ) async {
    await startRescuerStore(tester, rescue: HomeRescue()..failLoad = true);
    expect(find.text('Ver más').hitTestable(), findsOneWidget);
    await openRescuerStore(tester);
    expectRescuerNavigation(tester);
    expect(tester.takeException(), isNull);
  }, skip: !enabledBuild);

  testWidgets(
    'product detail keeps the approved copy and routes the chosen pack',
    (tester) async {
      final opened = <Uri>[];
      final container = await startRescuerStore(
        tester,
        rescuer: false,
        store: StoreReviewRepository(
          currentUser: () => 'one',
          changes: const Stream.empty(),
          preview: false,
        ),
        openLink: (link) async {
          opened.add(link);
          return true;
        },
      );
      await tester.tap(find.bySemanticsLabel('Tienda'));
      await tester.pumpAndSettle();
      final card = find.byKey(
        const ValueKey('store-family-pro-plan-dog-small-0-1000'),
      );
      await revealStoreProduct(tester, card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('Tienda Dopmi'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.text('Adulto razas pequeñas'))
            .style
            ?.fontFamily,
        'Inter',
      );
      final copy = find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.byType(Text),
      );
      expect(tester.widgetList<Text>(copy).map((text) => text.data), [
        'Pro Plan',
        'Adulto razas pequeñas',
        'Sabor',
        'Pollo',
        'Presentación',
        '1 kg',
        '3.5 kg',
        '7.5 kg',
        '9.5 kg',
        'Ver producto en Amazon México',
        'Gracias por tu compra.',
        'Como afiliado de Amazon, DopMi recibe comisiones por compras elegibles. Mismas que ayudan al mantenimiento de la app y promoción de las mascotas en busca de un hogar.',
      ]);
      final pack = find.text('3.5 kg');
      await tester.ensureVisible(pack);
      await tester.pumpAndSettle();
      await tester.tap(pack);
      await tester.pumpAndSettle();
      final offer = find.text('Ver producto en Amazon México');
      await tester.ensureVisible(offer);
      await tester.pumpAndSettle();
      await tester.tap(offer);
      await tester.pumpAndSettle();
      expect(
        opened.single.toString(),
        storeReviewAmazonListings['pro-plan-dog-small-0-3500']!.productUrl,
      );
      await tester.tap(find.bySemanticsLabel('Perfil'));
      await tester.pumpAndSettle();
      expect(container.read(routerProvider).state.uri.path, '/profile');
      await tester.tap(find.bySemanticsLabel('Tienda'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('store-product-detail')), findsNothing);
      expect(find.text('Tienda DopMi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    skip: !enabledBuild,
  );

  testWidgets(
    'leaving the kit through Profile restores the catalog on return',
    (tester) async {
      final container = await startRescuerStore(
        tester,
        rescuer: false,
        store: StoreReviewRepository(
          currentUser: () => 'one',
          changes: const Stream.empty(),
          preview: false,
        ),
      );
      final router = container.read(routerProvider);
      await tester.tap(find.bySemanticsLabel('Tienda'));
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('store-kit-entry'));
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(
        find.text('Kit de adopción para perros').hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.bySemanticsLabel('Perfil'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');
      await tester.tap(find.bySemanticsLabel('Tienda'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/store');
      expect(find.byKey(const ValueKey('store-kit-screen')), findsNothing);
      expect(find.text('Tienda DopMi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    skip: !enabledBuild,
  );

  testWidgets(
    'rescuer home opens shared Store and Back retains home and five tabs',
    (tester) async {
      final container = await startRescuerStore(tester, store: _publicStore());
      await openRescuerStore(tester);
      expect(container.read(routerProvider).state.uri.path, '/store');
      expect(find.byType(StoreScreen), findsOneWidget);
      expect(find.text('Tienda DopMi'), findsOneWidget);
      expectRescuerNavigation(tester);
      expect(
        container.read(experienceProvider).value,
        AccountExperience.rescuer,
      );
      container.read(routerProvider).pop();
      await tester.pumpAndSettle();
      expect(container.read(routerProvider).state.uri.path, '/rescuer');
      expect(find.text(profileTitle), findsOneWidget);
      expect(find.text(profileCopy), findsOneWidget);
      expectRescuerNavigation(tester);
      expect(tester.takeException(), isNull);
    },
    skip: !enabledBuild,
  );

  for (final entry in {
    'Inicio': '/rescuer',
    'Casos': '/my-cases',
    'Perfil': '/profile',
  }.entries) {
    testWidgets('Store can return through rescuer ${entry.key}', (
      tester,
    ) async {
      final container = await startRescuerStore(tester);
      await openRescuerStore(tester);
      await tester.tap(find.bySemanticsLabel(entry.key));
      await tester.pumpAndSettle();
      expect(container.read(routerProvider).state.uri.path, entry.value);
      expect(
        container.read(experienceProvider).value,
        AccountExperience.rescuer,
      );
      expectRescuerNavigation(tester);
      expect(tester.takeException(), isNull);
    }, skip: !enabledBuild);
  }

  for (final state in ['disabled', 'error', 'mismatched']) {
    testWidgets('home hides Store when catalog/actor is $state', (
      tester,
    ) async {
      final store = StoreFake()
        ..enabled = state != 'disabled'
        ..fail = state == 'error';
      await startRescuerStore(
        tester,
        store: store,
        mismatchedActor: state == 'mismatched',
      );
      expect(find.text(profileTitle), findsNothing);
      expect(find.text('Ver más'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('adoption-only without Amazon does not expose the banner', (
    tester,
  ) async {
    await startRescuerStore(tester);
    expect(find.byType(StorePromotion), findsNothing);
    expect(find.text(profileTitle), findsNothing);
  }, skip: enabledBuild);

  testWidgets('rescuer banner remains reachable at 320px and 200% text', (
    tester,
  ) async {
    await startRescuerStore(tester, large: true, store: _publicStore());
    await tester.scrollUntilVisible(
      find.text(profileTitle),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(profileCopy), findsOneWidget);
    await tester.ensureVisible(find.text('Ver más'));
    await tester.pumpAndSettle();
    expect(find.text('Ver más').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Ver más'));
    await tester.pumpAndSettle();
    expect(find.byType(StoreScreen), findsOneWidget);
    expectRescuerNavigation(tester);
    expect(tester.takeException(), isNull);
  }, skip: !enabledBuild);

  testWidgets('private preview retains TEST warning instead of buying copy', (
    tester,
  ) async {
    final container = await startRescuerStore(
      tester,
      store: StoreFake()
        ..preview = true
        ..expiresAt = DateTime.now().add(const Duration(hours: 1))
        ..externalLinksEnabled = false,
    );
    await tester.scrollUntilVisible(
      find.text('Vista previa de Tienda'),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Catálogo TEST privado. No permite compras reales.'),
      findsOneWidget,
    );
    expect(find.text(profileCopy), findsNothing);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump();
  }, skip: !enabledBuild);
}
