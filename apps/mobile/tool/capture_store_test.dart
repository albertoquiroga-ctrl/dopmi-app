// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';

import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/store/store_repository.dart';
import 'package:dopmi_mobile/features/store/store_review_repository.dart';
import 'package:dopmi_mobile/features/store/store_screen.dart';
import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';

import '../test/fake_identity_repository.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/community_test.dart' show FakeCommunity;
import '../test/store_screen_test.dart' show StoreFake;
import 'capture_design_test.dart' show saveCapture;

void main() {
  if (const bool.fromEnvironment('CAPTURE_AMAZON_STORE')) {
    testWidgets(
      'capture the Amazon Store and direct link',
      _captureAmazonStore,
      variant: TargetPlatformVariant({TargetPlatform.android}),
    );
    return;
  }

  testWidgets('capture Store widgets using test-only editorial fixtures', (
    tester,
  ) async {
    await _prepareStoreCapture(tester);
    final out = Directory('../../.tools/integral20d21-20261018/store');
    await tester.runAsync(() => out.create(recursive: true));
    for (final variant in [
      ('normal', 377.0, 852.0, 1.0, false),
      ('samsung115', 377.0, 852.0, 1.15, false),
      ('large', 320.0, 640.0, 2.0, false),
      ('preview-normal', 377.0, 852.0, 1.0, true),
      ('preview-samsung115', 377.0, 852.0, 1.15, true),
      ('preview-large', 320.0, 640.0, 2.0, true),
    ]) {
      tester.view.physicalSize = Size(variant.$2, variant.$3);
      tester.platformDispatcher.textScaleFactorTestValue = variant.$4;
      SharedPreferences.setMockInitialValues({});
      final identity = FakeIdentityRepository()
        ..user = const Identity('one', 'fixture@example.test', verified: true);
      await identity.setExperience('donor');
      final repo = StoreFake();
      if (variant.$5) {
        repo.preview = true;
        repo.expiresAt = DateTime.now().add(const Duration(hours: 1));
        repo.externalLinksEnabled = false;
        repo.products = repo.products
            .map(
              (product) => StoreProduct(
                id: product.id,
                name: '${product.name} TEST',
                brand: '${product.brand} TEST',
                species: product.species,
                age: product.age,
                size: product.size,
                weightKg: product.weightKg,
                imageUrl: '',
                merchantName: 'Dopmi TEST',
                assetKey: 'croquetas-banner-pet',
              ),
            )
            .toList(growable: false);
      }
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ProviderScope(
            overrides: [
              identityRepositoryProvider.overrideWithValue(identity),
              routerInitialLocationProvider.overrideWithValue('/store'),
              storeRepositoryProvider.overrideWithValue(repo),
              communityRepositoryProvider.overrideWithValue(FakeCommunity()),
            ],
            child: const DopmiApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(
        () => saveCapture(key, '${out.path}/store-${variant.$1}-fixture.png'),
      );
      await tester.ensureVisible(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filtros').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Aplicar filtros'), findsOneWidget);
      await tester.runAsync(
        () => saveCapture(
          key,
          '${out.path}/store-filters-${variant.$1}-fixture.png',
        ),
      );
      for (final label in ['Aplicar filtros', 'Limpiar filtros']) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text(label).hitTestable(), findsOneWidget);
        await tester.runAsync(
          () => saveCapture(
            key,
            '${out.path}/store-filters-${variant.$1}-${label == 'Aplicar filtros' ? 'apply' : 'clear'}-fixture.png',
          ),
        );
      }
      await tester.tap(find.text('Limpiar filtros').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await tester.scrollUntilVisible(
        find.text(variant.$5 ? 'Alimento uno TEST' : 'Alimento uno'),
        180,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(
        find
            .text(variant.$5 ? 'Alimento uno TEST' : 'Alimento uno')
            .hitTestable(),
        findsOneWidget,
      );
      await tester.runAsync(
        () => saveCapture(
          key,
          '${out.path}/store-${variant.$1}-product-fixture.png',
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await repo.changes.close();
      await identity.changes.close();
    }
  });
}

Future<void> _prepareStoreCapture(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  for (final family in ['Inter', 'Fraunces', 'MaterialIcons']) {
    final loader = FontLoader(family)
      ..addFont(
        rootBundle.load(
          family == 'MaterialIcons'
              ? 'fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/$family.ttf',
        ),
      );
    await tester.runAsync(loader.load);
  }
}

Future<void> _captureAmazonStore(WidgetTester tester) async {
  await _prepareStoreCapture(tester);
  final out = Directory(
    const String.fromEnvironment(
      'STORE_CAPTURE_OUT',
      defaultValue: '../../.tools/store-amazon-review',
    ),
  );
  await tester.runAsync(() => out.create(recursive: true));
  for (final (name, size, scale) in [
    ('normal', const Size(377, 852), 1.0),
    ('rescuer', const Size(390, 844), 1.0),
    ('compact', const Size(360, 800), 1.0),
    ('large', const Size(320, 640), 2.0),
  ]) {
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    SharedPreferences.setMockInitialValues({});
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
        mode: name == 'rescuer' ? 'rescuer' : 'donor',
        intent: name == 'rescuer' ? 'rescue' : 'adopt',
        status: 'active',
        termsVersion: legal.terms,
        privacyVersion: legal.privacy,
        adultConfirmed: false,
      );
    addTearDown(identity.changes.close);
    // A sanitized RPC capture allows visual QA without credentials or clicks.
    const snapshot = String.fromEnvironment('STORE_RPC_CAPTURE');
    final StoreRepository repo;
    if (snapshot.isEmpty) {
      repo = StoreReviewRepository(
        currentUser: () => identity.user?.id,
        changes: const Stream.empty(),
        preview: false,
      );
    } else {
      final capture = jsonDecode(File(snapshot).readAsStringSync()) as Map;
      repo = RpcStoreRepository(
        commercial: true,
        currentUser: () => identity.user?.id,
        changes: const Stream.empty(),
        rpc: (name, params) async {
          if (name == 'dopmi_store_catalog') return capture['catalog'];
          expect(params['p_revision'], capture['catalog']['revision']);
          return capture['links'][params['p_key']];
        },
      );
    }
    final opened = <Uri>[];
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: [
            identityRepositoryProvider.overrideWithValue(identity),
            routerInitialLocationProvider.overrideWithValue('/store'),
            storeRepositoryProvider.overrideWithValue(repo),
            if (snapshot.isEmpty)
              storePreviewImageProvider.overrideWithValue(
                storeReviewAmazonArtworkFor,
              ),
            storeLinkOpenerProvider.overrideWithValue((uri) async {
              opened.add(uri);
              return true;
            }),
            communityRepositoryProvider.overrideWithValue(FakeCommunity()),
          ],
          child: const DopmiApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final storeContext = tester.element(find.byType(StoreScreen));
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/welcome-pets.png'),
        storeContext,
      ),
    );
    await tester.pumpAndSettle();

    const disclosure =
        'Como Afiliado de Amazon, percibo dinero con las compras elegibles. Estas comisiones ayudan al mantenimiento de la app y promoción de las mascotas en busca de un hogar.';
    Future<void> capture(String screen) async {
      expect(find.textContaining('percibo dinero'), findsNothing);
      expect(
        find.text(disclosure),
        screen.startsWith('detail') ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.runAsync(
        () => saveCapture(key, '${out.path}/$screen-$name.png'),
      );
    }

    expect(find.byTooltip('Ordenar por peso'), findsNothing);
    expect(find.text('Tienda DopMi'), findsOneWidget);
    expect(find.text('El amor continúa en casa.'), findsOneWidget);
    expect(
      find.text(
        'Desde su llegada hasta su cuidado diario, encuentra aquí lo que necesitas a través de Amazon MX.',
      ),
      findsOneWidget,
    );
    await capture('hero');
    if (name == 'rescuer') {
      expect(find.bySemanticsLabel('Casos'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      continue;
    }
    final kit = find.byKey(const ValueKey('store-kit-entry'));
    if (name == 'normal' && snapshot.isEmpty) {
      final catalog = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      Future<void> showProducts(String label) async {
        await Scrollable.ensureVisible(
          tester.element(find.text(label)),
          alignment: .02,
        );
        await tester.pumpAndSettle();
      }

      Future<void> top() async {
        catalog.jumpTo(0);
        await tester.pumpAndSettle();
      }

      Future<void> filters(String prefix) async {
        await tester.tap(find.byTooltip('Filtros'));
        await tester.pumpAndSettle();
        await capture(prefix);
        final clear = find.text('Limpiar filtros');
        await tester.ensureVisible(clear);
        await tester.pumpAndSettle();
        await capture('$prefix-bottom');
        await tester.tap(clear);
        await tester.pumpAndSettle();
      }

      await filters('filters');
      await showProducts('Alimento para perros');
      await capture('dogs');
      await top();
      await tester.tap(find.byKey(const ValueKey('store-species-cat')));
      await tester.pumpAndSettle();
      await capture('cats');
      await filters('filters-cats');
      await tester.tap(kit);
      await tester.pumpAndSettle();
      expect(find.text('Kit de adopción para gatos'), findsOneWidget);
      await capture('kit-cats');
      final lastCat = find.byKey(
        const ValueKey('store-kit-amazon-kit-cat-litter-box'),
      );
      await tester.ensureVisible(lastCat);
      await tester.pumpAndSettle();
      await capture('kit-cats-bottom');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await showProducts('Alimento para gatos');
      await capture('cats-grid');
      final firstCat = find
          .byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key as ValueKey<String>).value.startsWith(
                  'store-family-',
                ),
          )
          .first;
      await tester.tap(firstCat);
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text(disclosure)),
        alignment: .95,
      );
      await tester.pumpAndSettle();
      await capture('detail-cat');
      await tester.tap(find.byTooltip('Cerrar opciones'));
      await tester.pumpAndSettle();
      await top();
      await tester.tap(find.byKey(const ValueKey('store-species-dog')));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
    }
    await tester.ensureVisible(kit);
    await tester.pumpAndSettle();
    await tester.tap(kit.hitTestable());
    await tester.pumpAndSettle();
    final title = find.text('Kit de adopción para perros');
    final before = tester.getTopLeft(title);
    expect(
      find.textContaining('Cada artículo se compra por separado.'),
      findsOneWidget,
    );
    await capture('kit');
    if (name == 'large') {
      // At 200% the introduction can fill the first viewport.
      final firstAction = find.byKey(
        const ValueKey('store-kit-amazon-kit-dog-collar'),
      );
      await tester.scrollUntilVisible(
        firstAction,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(
        tester.element(firstAction),
        alignment: .65,
      );
      await tester.pumpAndSettle();
      expect(firstAction.hitTestable(), findsOneWidget);
    } else {
      await tester.drag(find.byType(ListView), const Offset(0, -450));
      await tester.pumpAndSettle();
    }
    expect(find.text('Comprar ahora'), findsWidgets);
    expect(tester.getTopLeft(title), before);
    await capture('kit-scroll');
    // At 200% text the last card must be laid out before the final
    // scroll extent is known.
    final last = find.byKey(const ValueKey('store-kit-amazon-kit-dog-carrier'));
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(last, 240, scrollable: scrollable);
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(scrollable).position;
    list.jumpTo(list.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(list.extentAfter, 0);
    expect(tester.getTopLeft(title), before);
    expect(last.hitTestable(), findsOneWidget);
    await capture('kit-bottom');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Tienda DopMi'), findsOneWidget);
    final search = find.byKey(const ValueKey('store-search'));
    await tester.ensureVisible(search);
    if (name == 'normal' && snapshot.isEmpty) {
      await tester.enterText(search, 'Alimento de prueba');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await capture('empty');
    }
    await tester.enterText(search, 'Pro Plan pequeñas');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final product = find.text('Adulto razas pequeñas');
    await tester.scrollUntilVisible(
      product,
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    if (name == 'normal') await capture('search');
    await tester.tap(product.hitTestable());
    await tester.pumpAndSettle();
    final detailAction = find.text('Ver producto en Amazon México');
    expect(find.text('Gracias por tu compra.'), findsOneWidget);
    await capture('detail');
    final support = find.text(disclosure);
    await Scrollable.ensureVisible(tester.element(support), alignment: .95);
    await tester.pumpAndSettle();
    expect(support.hitTestable(), findsOneWidget);
    await capture('detail-footer');
    if (detailAction.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(detailAction);
      await tester.pumpAndSettle();
      await capture('detail-scroll');
    }
    await tester.tap(detailAction.hitTestable());
    await tester.pumpAndSettle();
    expect(opened.single.host, 'www.amazon.com.mx');
    expect(find.byKey(const ValueKey('store-product-detail')), findsOneWidget);
    expect(find.text('Tu compra continúa en Amazon'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }
}
