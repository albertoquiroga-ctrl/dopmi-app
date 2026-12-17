import 'dart:async';

import 'package:dopmi_mobile/core/measurement.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/store/store_kit_item.dart';
import 'package:dopmi_mobile/features/store/store_repository.dart';
import 'package:dopmi_mobile/features/store/store_review_amazon_listings.dart';
import 'package:dopmi_mobile/features/store/store_review_repository.dart';
import 'package:dopmi_mobile/features/store/store_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'community_test.dart' show FakeCommunity;
import 'measurement_test.dart' show AnalyticsSpy, DiagnosticsSpy;

const _affiliateLinkLabel = 'Enlace de afiliado';
const _affiliateDisclosure =
    'Como Afiliado de Amazon, percibo dinero con las compras elegibles.';

const _kitDisclosure =
    'Como afiliado de Amazon, DopMi recibe comisiones por compras elegibles.\n'
    'Mismas que ayudan al mantenimiento de la app y promoción de las mascotas en busca de un hogar.';

void _expectKitIntroduction(WidgetTester tester) {
  final firstLine = find.text('Cada artículo se compra por separado.');
  final style = tester.widget<Text>(firstLine).style!;
  expect(style.fontSize, 13);
  expect(style.fontWeight, FontWeight.w700);
  expect(tester.widget<Text>(find.text(_kitDisclosure)).style?.fontSize, 10);
  final list = find.ancestor(of: firstLine, matching: find.byType(ListView));
  expect(tester.getTopLeft(firstLine).dy - tester.getTopLeft(list).dy, 12);
}

const storeFixtureProducts = [
  StoreProduct(
    id: 'a',
    name: 'Alimento uno',
    brand: 'Marca A',
    species: 'dog',
    age: 'adult',
    size: 'small',
    weightKg: 10,
    imageUrl: 'https://shop.example/a.jpg',
    merchantName: 'Comercio de prueba',
  ),
  StoreProduct(
    id: 'b',
    name: 'Alimento dos',
    brand: 'Marca B',
    species: 'dog',
    age: 'puppy',
    size: 'large',
    weightKg: 2,
    imageUrl: 'https://shop.example/b.jpg',
    merchantName: 'Comercio de prueba',
  ),
  StoreProduct(
    id: 'c',
    name: 'Alimento felino',
    brand: 'Marca A',
    species: 'cat',
    age: 'adult',
    size: 'small',
    weightKg: 1,
    imageUrl: 'https://shop.example/c.jpg',
    merchantName: 'Comercio de prueba',
  ),
];

const _foodVariants = [
  StoreProduct(
    id: 'salmon-1500',
    name: 'Adulto salmón',
    brand: 'Marca A',
    species: 'dog',
    age: 'adult',
    size: 'medium',
    sizes: ['medium', 'large'],
    weightKg: 1.5,
    imageUrl: '',
    merchantName: 'Comercio de prueba',
    familyId: 'adult',
    familyName: 'Alimento adulto',
    flavor: 'Salmón',
  ),
  StoreProduct(
    id: 'pollo-15000',
    name: 'Adulto pollo',
    brand: 'Marca A',
    species: 'dog',
    age: 'adult',
    size: 'medium',
    weightKg: 15,
    imageUrl: '',
    merchantName: 'Comercio de prueba',
    familyId: 'adult',
    familyName: 'Alimento adulto',
    flavor: 'Pollo',
  ),
];

Future<void> revealStoreProduct(WidgetTester tester, Finder product) async {
  final viewport = find.descendant(
    of: find.byType(StoreScreen),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    ),
  );
  await tester.scrollUntilVisible(product, 160, scrollable: viewport.first);
  await tester.pumpAndSettle();
}

class _DeferredAmazonStore extends StoreReviewRepository {
  _DeferredAmazonStore({required super.currentUser, required super.changes})
    : super(preview: false);

  Completer<Uri?>? nextLink;

  @override
  Future<Uri?> productLink(String productId) =>
      nextLink?.future ?? super.productLink(productId);
}

class StoreFake implements StoreRepository {
  bool enabled = true, fail = false;
  bool preview = false, externalLinksEnabled = true;
  DateTime? expiresAt;
  int catalogCalls = 0;
  String? actor = 'one';
  List<StoreProduct> products = storeFixtureProducts;
  Uri? link = Uri.parse('https://shop.example/exact');
  final linked = <String>[];
  final changes = StreamController<String?>.broadcast();
  @override
  String? get userId => actor;
  @override
  Stream<String?> get actorChanges => changes.stream;
  @override
  Future<StoreCatalog> catalog() async {
    catalogCalls++;
    if (fail) throw StateError('offline');
    return StoreCatalog(
      enabled: enabled,
      products: products,
      preview: preview,
      expiresAt: expiresAt,
      externalLinksEnabled: externalLinksEnabled,
    );
  }

  @override
  Future<Uri?> productLink(String productId) async {
    linked.add(productId);
    return link;
  }

  void switchActor(String? next) {
    actor = next;
    changes.add(next);
  }
}

Future<MeasurementController> _storeMeasurement(
  AnalyticsSpy analytics, {
  required bool consent,
}) async {
  SharedPreferences.setMockInitialValues({});
  final controller = MeasurementController(
    await SharedPreferences.getInstance(),
    'test',
    analytics,
    DiagnosticsSpy(),
  );
  await controller.owner('play-tester');
  if (consent) await controller.setAnalytics(true);
  return controller;
}

void expectSelectedChoice(WidgetTester tester, Finder choice) {
  final button = tester.widget<OutlinedButton>(
    find.descendant(of: choice, matching: find.byType(OutlinedButton)),
  );
  expect(button.style!.foregroundColor!.resolve({}), const Color(0xffc1511c));
  expect(button.style!.side!.resolve({})!.color, const Color(0xffeb6425));
}

void main() {
  final amazonStoreModes =
      ValueVariant<({bool preview, bool? consent, bool launchSucceeds})>({
        (preview: true, consent: true, launchSucceeds: true),
        (preview: false, consent: true, launchSucceeds: true),
        (preview: false, consent: false, launchSucceeds: true),
        (preview: false, consent: true, launchSucceeds: false),
        (preview: false, consent: null, launchSucceeds: true),
      });

  testWidgets('catalog loads nearby rows with smaller Amazon photos', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(377, 852);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = StoreReviewRepository(
      currentUser: () => 'tester',
      changes: const Stream.empty(),
      preview: false,
    );
    final catalog = await repository.catalog();
    final groups = groupStoreProducts(
      filterStoreProducts(catalog.products, species: 'dog'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeRepositoryProvider.overrideWithValue(repository),
          storePreviewImageProvider.overrideWithValue(
            storeReviewAmazonArtworkFor,
          ),
          communityRepositoryProvider.overrideWithValue(FakeCommunity()),
        ],
        child: const MaterialApp(home: Scaffold(body: StoreScreen())),
      ),
    );
    await tester.pumpAndSettle();

    final farCard = find.byKey(ValueKey('store-family-${groups.last.id}'));
    expect(farCard, findsNothing);
    final gridPhotos = tester.widgetList<Image>(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is NetworkImage,
      ),
    );
    expect(
      gridPhotos.map((widget) => (widget.image as NetworkImage).url),
      contains(matches(r'\._AC_SL480_\.jpg$')),
    );
    await revealStoreProduct(tester, farCard);
    expect(
      find
          .descendant(of: farCard, matching: find.byType(InkWell))
          .hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets(
    'dog kit keeps its header fixed and each action beside its photo',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(377, 852);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = StoreReviewRepository(
        currentUser: () => 'tester',
        changes: const Stream.empty(),
        preview: false,
      );
      final opened = <Uri>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeRepositoryProvider.overrideWithValue(repo),
            communityRepositoryProvider.overrideWithValue(FakeCommunity()),
            storeLinkOpenerProvider.overrideWithValue((uri) async {
              opened.add(uri);
              return true;
            }),
          ],
          child: const MaterialApp(home: StoreScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('store-kit-entry'));
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      final title = find.text('Kit de adopción para perros');
      _expectKitIntroduction(tester);
      expect(tester.widget<Text>(title).style?.fontFamily, 'Inter');
      final position = tester.getTopLeft(title);
      for (final label in [
        'Collar ajustable',
        'Talla XCH',
        'Correa fija de cuerda',
        '1.60 m',
        'Platos de acero inoxidable',
        '2 platos',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      final collar = find.byKey(
        const ValueKey('store-kit-amazon-kit-dog-collar'),
      );
      final firstImage = find
          .descendant(of: find.byType(ListView), matching: find.byType(Image))
          .first;
      expect(
        tester.getTopRight(firstImage).dx,
        lessThan(tester.getTopLeft(collar).dx),
      );
      expect(
        find.descendant(of: collar, matching: find.text('Comprar ahora')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(collar)
            .style
            ?.foregroundColor
            ?.resolve({}),
        const Color(0xffc1511c),
      );
      await tester.tap(collar);
      await tester.pumpAndSettle();
      expect(
        opened.single.toString(),
        storeReviewKitItems
            .firstWhere((item) => item.id == 'kit-dog-collar')
            .listing
            .productUrl,
      );
      final list = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(list.maxScrollExtent, greaterThan(0));
      list.jumpTo(list.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title), position);
      expect(find.text(_affiliateDisclosure), findsNothing);
      expect(
        find
            .byKey(const ValueKey('store-kit-amazon-kit-dog-carrier'))
            .hitTestable(),
        findsOneWidget,
      );
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      final largeTitle = tester.getTopLeft(title);
      final last = find.byKey(
        const ValueKey('store-kit-amazon-kit-dog-carrier'),
      );
      await tester.scrollUntilVisible(
        last,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(last.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(title), largeTitle);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Tienda DopMi'), findsOneWidget);
    },
  );

  testWidgets(
    'cat kit labels and opens the exact affiliate link and blocks a revoked request',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(377, 852);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final opened = <Uri>[];
      final changes = StreamController<String?>.broadcast();
      addTearDown(() => unawaited(changes.close()));
      String? actor = 'play-tester';
      final repository = _DeferredAmazonStore(
        currentUser: () => actor,
        changes: changes.stream,
      );
      final analytics = AnalyticsSpy();
      final measurement = await tester.runAsync(
        () => _storeMeasurement(analytics, consent: true),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeRepositoryProvider.overrideWithValue(repository),
            measurementControllerProvider.overrideWith((_) => measurement),
            communityRepositoryProvider.overrideWithValue(FakeCommunity()),
            storeLinkOpenerProvider.overrideWithValue((uri) async {
              opened.add(uri);
              return true;
            }),
          ],
          child: const MaterialApp(home: Scaffold(body: StoreScreen())),
        ),
      );
      await tester.pumpAndSettle();
      final hero = find.byKey(const ValueKey('store-hero'));
      final headline = find.text('El amor continúa en casa.');
      final copy = find.text(
        'Desde su llegada hasta su cuidado diario, encuentra aquí lo que necesitas a través de Amazon MX.',
      );
      expect(tester.widget<Text>(headline).style?.fontWeight, FontWeight.w600);
      expect(tester.widget<Text>(copy).style?.fontWeight, FontWeight.normal);
      expect(tester.getTopLeft(headline).dy - tester.getTopLeft(hero).dy, 20);
      expect(tester.getBottomLeft(hero).dy - tester.getBottomLeft(copy).dy, 20);
      final photo = find.descendant(of: hero, matching: find.byType(Image));
      expect(tester.getSize(photo).height, tester.getSize(hero).height);
      expect(find.text('Precio y pago en Amazon México'), findsNothing);
      final affiliateNotice = find.text(_affiliateDisclosure);
      expect(affiliateNotice, findsNothing);
      expect(find.textContaining('productos ·'), findsNothing);
      final cats = find.byKey(const ValueKey('store-species-cat'));
      await tester.ensureVisible(cats);
      await tester.tap(cats);
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('store-kit-entry'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('store-kit-screen')), findsOneWidget);
      expect(find.text('Kit de adopción para gatos'), findsOneWidget);
      expect(affiliateNotice, findsNothing);
      _expectKitIntroduction(tester);
      expect(opened, isEmpty);
      expect(
        find.byKey(const ValueKey('store-kit-amazon-kit-dog-leash')),
        findsNothing,
      );
      final list = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      list.jumpTo(list.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        find
            .byKey(const ValueKey('store-kit-amazon-kit-cat-litter-box'))
            .hitTestable(),
        findsOneWidget,
      );
      expect(affiliateNotice, findsNothing);
      list.jumpTo(0);
      await tester.pumpAndSettle();
      final collar = find.byKey(
        const ValueKey('store-kit-amazon-kit-cat-collar'),
      );
      await tester.ensureVisible(collar);
      await tester.pumpAndSettle();
      final collarCard = find
          .ancestor(of: collar, matching: find.byType(DecoratedBox))
          .first;
      expect(
        find.descendant(
          of: collarCard,
          matching: find.text('Compra en Amazon México'),
        ),
        findsOneWidget,
      );
      expect(opened, isEmpty);
      await tester.tap(collar);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('store-kit-screen')), findsOneWidget);
      expect(find.text('Tu compra continúa en Amazon'), findsNothing);
      final collarListing = storeReviewKitItems
          .singleWhere((item) => item.id == 'kit-cat-collar')
          .listing;
      expect(opened.single.path, '/dp/B0D8LZRS6H');
      expect(opened.single.toString(), collarListing.productUrl);
      expect(analytics.events, [
        FirebaseProductAnalytics.storeCatalogViewed,
        FirebaseProductAnalytics.amazonStoreOutbound,
      ]);
      expect(analytics.eventParameters, [
        null,
        {'asin': collarListing.asin},
      ]);
      final nextLink = Completer<Uri?>();
      repository.nextLink = nextLink;
      await tester.tap(collar);
      await tester.pumpAndSettle();
      expect(find.text('Abriendo Amazon México…'), findsOneWidget);
      actor = null;
      changes.add(null);
      await tester.pumpAndSettle();
      nextLink.complete(collarListing.productUri);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('store-kit-screen')), findsNothing);
      expect(opened, hasLength(1));
      expect(analytics.events, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Amazon Store sends the selected presentation to the launcher', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final mode = amazonStoreModes.currentValue!;
    final preview = mode.preview;
    final analytics = AnalyticsSpy();
    final consent = mode.consent;
    final measurement = consent == null
        ? null
        : await tester.runAsync(
            () => _storeMeasurement(analytics, consent: consent),
          );
    if (preview) addTearDown(measurement!.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(377, 852);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final opened = <Uri>[];
    final launchResult = Completer<bool>();
    final repository = StoreReviewRepository(
      currentUser: () => 'play-tester',
      changes: const Stream.empty(),
      preview: preview,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeRepositoryProvider.overrideWithValue(repository),
          measurementControllerProvider.overrideWith((_) {
            if (consent == null) throw StateError('analytics unavailable');
            return measurement;
          }),
          storePreviewImageProvider.overrideWithValue(
            storeReviewAmazonArtworkFor,
          ),
          communityRepositoryProvider.overrideWithValue(FakeCommunity()),
          storeLinkOpenerProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return launchResult.future;
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: StoreScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(preview ? 'Vista previa de Tienda' : 'Tienda DopMi'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('store-search')),
      'Pedigree adulto razas pequeñas',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final product = find.text('Adulto razas pequeñas').first;
    await revealStoreProduct(tester, product);
    await tester.tap(product);
    await tester.pumpAndSettle();
    expect(
      find.text('Vista previa TEST'),
      preview ? findsOneWidget : findsNothing,
    );
    expect(find.text(_affiliateDisclosure), findsNothing);
    final thanks = find.text('Gracias por tu compra.');
    final disclosure = find.text(
      'Como afiliado de Amazon, DopMi recibe comisiones por compras elegibles. Mismas que ayudan al mantenimiento de la app y promoción de las mascotas en busca de un hogar.',
    );
    expect(tester.widget<Text>(thanks).style?.fontSize, 13);
    expect(tester.widget<Text>(disclosure).style?.fontSize, 10);
    final size = find.byKey(
      const ValueKey('store-variant-pedigree-mini-0-10000'),
    );
    await tester.ensureVisible(size);
    await tester.tap(size);
    await tester.pumpAndSettle();
    final image = find.byKey(
      const ValueKey('store-product-image-pedigree-mini-0-10000'),
    );
    expectSelectedChoice(tester, size);
    final detailPhoto = tester.widget<Image>(image).image as NetworkImage;
    final originalPhoto =
        storeReviewAmazonListings['pedigree-mini-0-10000']!.imageUri!;
    expect(
      detailPhoto.url,
      storeAmazonImageAtSize(originalPhoto, 768).toString(),
    );
    expect(opened, isEmpty);
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    final openAmazon = find.text('Ver producto en Amazon México');
    await tester.ensureVisible(openAmazon);
    await tester.pumpAndSettle();
    expect(openAmazon.hitTestable(), findsOneWidget);
    await tester.tap(openAmazon);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('store-product-detail')), findsOneWidget);
    expect(find.text('Tu compra continúa en Amazon'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Ver producto en Amazon México'),
          )
          .onPressed,
      isNull,
    );
    expect(opened, hasLength(1));
    expect(
      analytics.events,
      isNot(contains(FirebaseProductAnalytics.amazonStoreOutbound)),
    );
    launchResult.complete(mode.launchSucceeds);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final listing = storeReviewAmazonListings['pedigree-mini-0-10000']!;
    expect(opened.single.path, '/dp/B00DUAMJDS');
    expect(opened.single.toString(), listing.productUrl);
    expect(
      find.textContaining('No pudimos abrir el comercio'),
      mode.launchSucceeds ? findsNothing : findsOneWidget,
    );
    final measured = !preview && consent == true;
    expect(analytics.events, [
      if (measured) FirebaseProductAnalytics.storeCatalogViewed,
      if (measured && mode.launchSucceeds)
        FirebaseProductAnalytics.amazonStoreOutbound,
    ]);
    expect(analytics.eventParameters, [
      if (measured) null,
      if (measured && mode.launchSucceeds) {'asin': listing.asin},
    ]);
  }, variant: amazonStoreModes);

  testWidgets(
    'restored ON accounts count when visible; a later opt-in never backfills an OFF visit',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      const actor = 'play-tester';
      SharedPreferences.setMockInitialValues({
        'dopmi.test.$actor.analytics': true,
      });
      final analytics = AnalyticsSpy();
      final measurement = (await tester.runAsync(
        () async => MeasurementController(
          await SharedPreferences.getInstance(),
          'test',
          analytics,
          DiagnosticsSpy(),
        ),
      ))!;
      final repo = StoreReviewRepository(
        currentUser: () => actor,
        changes: const Stream.empty(),
        preview: false,
      );
      final show = ValueNotifier(true);
      addTearDown(show.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeRepositoryProvider.overrideWithValue(repo),
            measurementControllerProvider.overrideWith((_) => measurement),
            communityRepositoryProvider.overrideWithValue(FakeCommunity()),
          ],
          child: MaterialApp(
            home: ValueListenableBuilder<bool>(
              valueListenable: show,
              builder: (_, value, _) =>
                  value ? const StoreScreen() : const SizedBox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(analytics.events, isEmpty);
      await tester.runAsync(() => measurement.owner(actor));
      await tester.pumpAndSettle();
      expect(analytics.events, [FirebaseProductAnalytics.storeCatalogViewed]);
      show.value = false;
      await tester.pumpAndSettle();
      await tester.runAsync(() => measurement.setAnalytics(false));
      show.value = true;
      await tester.pumpAndSettle();
      await tester.runAsync(() => measurement.setAnalytics(true));
      await tester.pumpAndSettle();
      expect(analytics.events, hasLength(1));
      show.value = false;
      await tester.pumpAndSettle();
      show.value = true;
      await tester.pumpAndSettle();
      expect(analytics.events, [
        FirebaseProductAnalytics.storeCatalogViewed,
        FirebaseProductAnalytics.storeCatalogViewed,
      ]);
    },
  );

  test('variant matching combines flavor, presentation and breed size', () {
    expect(
      filterStoreProducts(
        _foodVariants,
        species: 'dog',
        size: 'large',
        query: 'Marca A salmon 1,5kg',
      ).map((product) => product.id),
      ['salmon-1500'],
    );
    expect(
      filterStoreProducts(
        _foodVariants,
        species: 'dog',
        query: '1500 g',
      ).map((product) => product.id),
      ['salmon-1500'],
    );
    expect(
      filterStoreProducts(
        _foodVariants,
        species: 'dog',
        flavor: 'Salmón',
        weightKg: 15,
      ),
      isEmpty,
    );
    final groups = groupStoreProducts([
      ..._foodVariants,
      storeFixtureProducts.first,
    ]);
    expect(groups.map((group) => group.name), [
      'Alimento adulto',
      'Alimento uno',
    ]);
    expect(groups.first.variants.map((product) => product.id), [
      'salmon-1500',
      'pollo-15000',
    ]);
  });

  Future<void> open(
    WidgetTester tester,
    StoreFake repo, {
    Future<bool> Function(Uri)? opener,
    Widget? child,
    double scale = 1,
  }) async {
    addTearDown(repo.changes.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeRepositoryProvider.overrideWithValue(repo),
          communityRepositoryProvider.overrideWithValue(FakeCommunity()),
          storeLinkOpenerProvider.overrideWithValue(
            opener ?? (_) async => true,
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: child ?? const StoreScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMerchant(WidgetTester tester) async {
    final action = find.widgetWithText(
      FilledButton,
      'Ver en Comercio de prueba',
    );
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'private TEST catalog labels the preview and cannot open an external link while closed',
    (tester) async {
      final repo = StoreFake()
        ..preview = true
        ..expiresAt = DateTime.now().add(const Duration(hours: 1))
        ..externalLinksEnabled = false;
      var opened = 0;
      await open(
        tester,
        repo,
        opener: (_) async {
          opened++;
          return true;
        },
      );
      expect(find.text('Vista previa de Tienda'), findsOneWidget);
      expect(find.text('El amor continúa en casa.'), findsNothing);
      expect(find.text(_affiliateLinkLabel), findsNothing);
      expect(
        find.textContaining('Catálogo TEST. No permite compras reales.'),
        findsOneWidget,
      );
      expect(find.text(_affiliateDisclosure), findsNothing);
      await revealStoreProduct(tester, find.text('Alimento dos'));
      await tester.tap(find.text('Alimento dos'));
      await tester.pumpAndSettle();
      expect(repo.linked, isEmpty);
      expect(opened, 0);
      expect(find.text('Salida de prueba no habilitada'), findsWidgets);
      await tester.tap(find.byTooltip('Cerrar opciones'));
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'foreground rechecks access and preserves selection only for the same catalog mode',
    (tester) async {
      final repo = StoreFake()
        ..preview = true
        ..expiresAt = DateTime.now().add(const Duration(hours: 1))
        ..externalLinksEnabled = false;
      await open(tester, repo);
      await tester.tap(find.text('Gatos'));
      await tester.pumpAndSettle();
      await revealStoreProduct(tester, find.text('Alimento felino'));
      expect(find.text('Alimento felino'), findsOneWidget);
      final before = repo.catalogCalls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(repo.catalogCalls, greaterThan(before));
      expect(find.text('Alimento felino'), findsOneWidget);
      repo.enabled = false;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Alimento felino'), findsNothing);
      expect(find.text('Vista previa de Tienda'), findsNothing);
      expect(
        find.text('La Tienda Dopmi todavía no está disponible.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'preview expiry rechecks availability and clears rendered inventory',
    (tester) async {
      final repo = StoreFake()
        ..preview = true
        ..expiresAt = DateTime.now().add(const Duration(seconds: 5));
      await open(tester, repo);
      expect(find.text('Vista previa de Tienda'), findsOneWidget);
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      repo.enabled = false;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Alimento dos'), findsNothing);
      expect(
        find.text('La Tienda Dopmi todavía no está disponible.'),
        findsOneWidget,
      );
    },
  );
  for (final reason in ['account', 'foreground']) {
    testWidgets('open private filters are removed on $reason access change', (
      tester,
    ) async {
      final repo = StoreFake()
        ..preview = true
        ..expiresAt = DateTime.now().add(const Duration(hours: 1));
      await open(tester, repo);
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      repo.enabled = false;
      if (reason == 'account') {
        repo.switchActor('ordinary');
      } else {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Marca A'), findsNothing);
      expect(
        find.text('La Tienda Dopmi todavía no está disponible.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'open private detail observes revocation while catalog is offstage',
    (tester) async {
      final repo = StoreFake()
        ..preview = true
        ..expiresAt = DateTime.now().add(const Duration(hours: 1));
      await open(tester, repo);
      final item = find.text('Alimento dos');
      await revealStoreProduct(tester, item);
      await tester.tap(item);
      await tester.pumpAndSettle();
      final detail = find.byKey(const ValueKey('store-product-detail'));
      expect(detail, findsOneWidget);

      repo.enabled = false;
      repo.switchActor('ordinary');
      await tester.pumpAndSettle();
      expect(detail, findsNothing);
      expect(item, findsNothing);
      expect(
        find.text('La Tienda Dopmi todavía no está disponible.'),
        findsOneWidget,
      );
      expect(repo.linked, isEmpty);
    },
  );
  testWidgets('storefront keeps the profile paw and separate heading visible', (
    tester,
  ) async {
    await open(tester, StoreFake());
    final title = tester.widget<Text>(find.text('Tienda DopMi'));
    expect(title.style?.fontFamily, 'Inter');
    expect(title.style?.fontSize, 28);
    final paw = find.byWidgetPredicate(
      (widget) =>
          widget is SvgPicture &&
          widget.bytesLoader is SvgAssetLoader &&
          (widget.bytesLoader as SvgAssetLoader).assetName ==
              'assets/profile/logo-paw-naranja.svg',
    );
    expect(tester.getSize(paw), const Size(40, 40));
    final wordmark = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == 'assets/dopmi-wordmark.png',
    );
    expect(wordmark, findsNothing);
    final bannerPhoto = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == 'assets/welcome-pets.png',
    );
    expect(bannerPhoto, findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Tienda DopMi')).dy,
      greaterThan(tester.getBottomLeft(paw).dy),
    );
    expect(find.byTooltip('Regresar'), findsNothing);
    expect(find.text('Perros'), findsOneWidget);
    expect(find.text('Gatos'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('Perros')).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('store-search'))).dy,
      ),
    );
    expect(find.byType(ChoiceChip), findsNothing);
    final titlePosition = tester.getTopLeft(find.text('Tienda DopMi'));
    final catalogScroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(catalogScroll.maxScrollExtent, greaterThan(0));
    catalogScroll.jumpTo(catalogScroll.maxScrollExtent);
    await tester.pump();
    expect(tester.getTopLeft(find.text('Tienda DopMi')), titlePosition);
    expect(find.text('Tienda DopMi').hitTestable(), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox && widget.color == const Color(0xfff5f5f5),
      ),
      findsWidgets,
    );
    catalogScroll.jumpTo(0);
    await tester.pump();
    await tester.tap(find.byTooltip('Filtros'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(
      tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
      Colors.transparent,
    );
    expect(find.text('Tamaño de Raza'), findsOneWidget);
    expect(find.text('Chico'), findsOneWidget);
    expect(find.text('Grande'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('Marca A')),
      findsOneWidget,
    );
  });
  testWidgets(
    'clearing filters immediately clears applied values and closes the dialog',
    (tester) async {
      await open(tester, StoreFake());
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(OutlinedButton, 'Marca A'),
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Marca A'));
      await tester.ensureVisible(find.text('Aplicar filtros'));
      await tester.tap(find.text('Aplicar filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Alimento dos'), findsNothing);
      await tester.tap(find.byTooltip('Filtros activos'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Limpiar filtros'));
      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.byTooltip('Filtros'), findsOneWidget);
      await revealStoreProduct(tester, find.text('Alimento dos'));
      expect(find.text('Alimento dos'), findsOneWidget);
    },
  );
  testWidgets(
    'empty search can be cleared in one tap without changing species',
    (tester) async {
      await open(tester, StoreFake());
      await tester.tap(find.text('Gatos'));
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('store-search'));
      await tester.enterText(search, 'producto que no existe');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final clear = find.text('Limpiar búsqueda y filtros');
      await revealStoreProduct(tester, clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(clear, findsNothing);
      await revealStoreProduct(tester, find.text('Alimento felino'));
      expect(find.text('Alimento felino'), findsOneWidget);
      expect(find.text('Alimento dos'), findsNothing);
    },
  );

  test(
    'filters use real brands and numeric kg, independent from display names',
    () {
      expect(
        filterStoreProducts(
          storeFixtureProducts,
          species: 'dog',
        ).map((item) => item.id),
        ['b', 'a'],
      );
      expect(
        filterStoreProducts(
          storeFixtureProducts,
          species: 'dog',
          descending: true,
        ).map((item) => item.id),
        ['a', 'b'],
      );
      expect(
        filterStoreProducts(
          storeFixtureProducts,
          species: 'dog',
          brands: {'Marca A'},
          age: 'adult',
          size: 'small',
        ).single.id,
        'a',
      );
      expect(
        StoreCatalog.fromJson({
          'enabled': false,
          'items': [
            {'bad': 'stale'},
          ],
        }).products,
        isEmpty,
      );
    },
  );
  testWidgets(
    'disabled server gate hides entry and blocks deep route inventory',
    (tester) async {
      final repo = StoreFake()..enabled = false;
      await open(
        tester,
        repo,
        child: const Column(
          children: [
            StoreEntry.visible(child: Text('Entrada tienda')),
            Expanded(child: StoreScreen()),
          ],
        ),
      );
      expect(find.text('Entrada tienda'), findsNothing);
      expect(
        find.text('La Tienda Dopmi todavía no está disponible.'),
        findsOneWidget,
      );
      expect(find.text('Alimento uno'), findsNothing);
      expect(repo.linked, isEmpty);
    },
  );
  testWidgets(
    'products follow each heading on a narrow screen with large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await open(tester, StoreFake(), scale: 2);

      for (final (species, id) in [('perros', 'b'), ('gatos', 'c')]) {
        if (species == 'gatos') {
          final cats = find.byKey(const ValueKey('store-species-cat'));
          await tester.ensureVisible(cats);
          await tester.pumpAndSettle();
          await tester.tap(cats);
          await tester.pumpAndSettle();
        }
        final heading = find.text('Alimento para $species');
        await tester.ensureVisible(heading);
        await tester.pumpAndSettle();
        final firstCard = find.byKey(ValueKey('store-family-$id'));
        expect(
          tester.getTopLeft(firstCard).dy - tester.getBottomLeft(heading).dy,
          closeTo(12, 0.1),
        );
        expect(find.byTooltip('Ordenar por peso'), findsNothing);
        expect(find.textContaining(RegExp(r'^\d+ productos?\b')), findsNothing);
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'brand filters survive external merchant return without claiming a purchase',
    (tester) async {
      final repo = StoreFake();
      final opened = <Uri>[];
      await open(
        tester,
        repo,
        opener: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      final lighter = find.text('Alimento dos');
      final heavier = find.text('Alimento uno');
      await revealStoreProduct(tester, lighter);
      expect(
        tester.getTopLeft(lighter).dx,
        lessThan(tester.getTopLeft(heavier).dx),
      );
      final filters = find.byTooltip('Filtros');
      await tester.ensureVisible(filters);
      await tester.pumpAndSettle();
      await tester.tap(filters);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Marca A'));
      await tester.ensureVisible(find.text('Aplicar filtros'));
      await tester.tap(find.text('Aplicar filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Alimento dos'), findsNothing);
      await revealStoreProduct(tester, find.text('Alimento uno'));
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final beforeOpening = position.pixels;
      await tester.tap(find.text('Alimento uno'));
      await tester.pumpAndSettle();
      expect(repo.linked, isEmpty);
      await openMerchant(tester);
      expect(opened.single, Uri.parse('https://shop.example/exact'));
      expect(repo.linked, ['a']);
      await tester.tap(find.byTooltip('Cerrar opciones'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Filtros activos'), findsOneWidget);
      expect(position.pixels, beforeOpening);
      expect(find.textContaining('Compra confirmada'), findsNothing);
      expect(find.textContaining('5%'), findsNothing);
    },
  );
  testWidgets('revoked link reports failure and keeps catalog usable', (
    tester,
  ) async {
    final repo = StoreFake()..link = null;
    var opens = 0;
    await open(
      tester,
      repo,
      opener: (_) async {
        opens++;
        return true;
      },
    );
    await revealStoreProduct(tester, find.text('Alimento dos'));
    await tester.tap(find.text('Alimento dos'));
    await tester.pumpAndSettle();
    await openMerchant(tester);
    expect(opens, 0);
    expect(find.textContaining('No pudimos abrir el comercio'), findsOneWidget);
    expect(find.text('Alimento dos'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar opciones'));
    await tester.pumpAndSettle();
  });
  testWidgets('variant picker opens only the selected presentation', (
    tester,
  ) async {
    final repo = StoreFake()..products = _foodVariants;
    final opened = <Uri>[];
    await open(
      tester,
      repo,
      opener: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await revealStoreProduct(tester, find.text('Alimento adulto'));
    await tester.tap(find.text('Alimento adulto'));
    await tester.pumpAndSettle();
    final pollo = find.byKey(const ValueKey('store-flavor-Pollo'));
    expectSelectedChoice(
      tester,
      find.byKey(const ValueKey('store-flavor-Salmón')),
    );
    await tester.ensureVisible(pollo);
    await tester.tap(pollo);
    await tester.pumpAndSettle();
    final weight = find.byKey(const ValueKey('store-variant-pollo-15000'));
    expectSelectedChoice(tester, pollo);
    expectSelectedChoice(tester, weight);
    await tester.ensureVisible(weight);
    await tester.tap(weight);
    await tester.pumpAndSettle();
    await openMerchant(tester);
    expect(repo.linked, ['pollo-15000']);
    expect(opened, [repo.link]);
    await tester.tap(find.byTooltip('Cerrar opciones'));
    await tester.pumpAndSettle();
  });
  testWidgets('account change clears filters and replaces the catalog', (
    tester,
  ) async {
    final repo = StoreFake();
    await open(tester, repo);
    await tester.tap(find.text('Gatos'));
    await tester.pumpAndSettle();
    await revealStoreProduct(tester, find.text('Alimento felino'));
    expect(find.text('Alimento felino'), findsOneWidget);
    repo.products = const [];
    repo.switchActor('two');
    await tester.pumpAndSettle();
    expect(find.text('Alimento felino'), findsNothing);
    final speciesSelection = find.ancestor(
      of: find.byKey(const ValueKey('store-species-dog')),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected != null,
      ),
    );
    expect(
      tester.widget<Semantics>(speciesSelection).properties.selected,
      isTrue,
    );
  });
  testWidgets(
    'load failure offers retry and large text reflows without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = StoreFake()..fail = true;
      await open(tester, repo, scale: 2);
      expect(find.text('Reintentar'), findsOneWidget);
      repo.fail = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      await revealStoreProduct(tester, find.text('Alimento dos'));
      expect(tester.takeException(), isNull);
    },
  );
}
