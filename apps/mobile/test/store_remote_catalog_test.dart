import 'dart:async';
import 'dart:convert';

import 'package:dopmi_mobile/core/config/adoption_only_build.dart';
import 'package:dopmi_mobile/core/measurement.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/store/store_repository.dart';
import 'package:dopmi_mobile/features/store/store_review_repository.dart';
import 'package:dopmi_mobile/features/store/store_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_test.dart' show FakeCommunity;
import 'measurement_test.dart' show AnalyticsSpy, DiagnosticsSpy;
import 'store_screen_test.dart' show revealStoreProduct;

const _actor = '00000000-0000-4000-8000-000000000001';
const _food = <String, dynamic>{
  'id': 'remote-only',
  'asin': 'B000000001',
  'image_url': 'https://m.media-amazon.com/images/I/sample.jpg',
  'merchant_name': 'Amazon México',
  'name': 'Receta nueva',
  'brand': 'Prueba',
  'species': 'dog',
  'age': 'all',
  'size': 'small',
  'sizes': ['small', 'large'],
  'weight_kg': 32,
  'pack_kg': [20, 12],
  'presentation': 'Paquete 20 + 12 kg',
  'position': 2,
  'family_id': 'family',
  'family_name': 'Croquetas de prueba',
  'search_alias': 'inédito',
};
const _kit = <String, dynamic>{
  'id': 'accessory',
  'asin': 'B000000002',
  'name': 'Collar',
  'presentation': 'Talla S',
  'brand': 'Muestra',
  'image_url': 'https://m.media-amazon.com/images/I/collar.jpg',
  'species': ['dog', 'cat'],
  'position': 4,
};
String _link(String asin) =>
    'https://www.amazon.com.mx/dp/$asin?&linkCode=abc&tag=dopmi0b-20&linkId=abc&ref_=test';
Map<String, dynamic> _catalog(
  int revision, {
  bool enabled = true,
  bool empty = false,
}) => {
  'contract': 2,
  'revision': revision,
  'amazon_product_links': true,
  'enabled': enabled,
  'items': [if (!empty) _food],
  'kit_items': [if (!empty) _kit],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      'actual provider selects the configured repository on $platform',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final calls = <String>[];
        final client = SupabaseClient(
          'http://127.0.0.1:54321',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            final name = request.url.pathSegments.last;
            calls.add(name);
            if (name == 'dopmi_store_catalog') {
              expect(jsonDecode(request.body), {
                'filters': {'contract': 2},
              });
              return http.Response(
                jsonEncode(_catalog(42)),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
                request: request,
              );
            }
            expect(name, 'dopmi_store_product_link');
            expect(jsonDecode(request.body), {
              'p_key': 'remote-only',
              'p_asin': 'B000000001',
              'p_revision': 42,
            });
            return http.Response(
              jsonEncode(_link('B000000001')),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
              request: request,
            );
          }),
        );
        addTearDown(client.dispose);
        await client.auth.recoverSession(
          jsonEncode({
            'access_token': 'test-token',
            'refresh_token': 'test-refresh',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': _actor,
              'aud': 'authenticated',
              'created_at': '2026-10-08T00:00:00Z',
              'app_metadata': {},
              'user_metadata': {},
            },
          }),
        );
        final container = ProviderContainer(
          overrides: [storeClientProvider.overrideWithValue(client)],
        );
        addTearDown(container.dispose);
        final repo = container.read(storeRepositoryProvider);
        if (storeReviewAvailable) {
          expect(repo, isA<StoreReviewRepository>());
          return;
        }
        expect(repo, isA<SupabaseStoreRepository>());
        expect(
          (repo as SupabaseStoreRepository).commercial,
          storeAmazonPublicBuild,
        );
        if (storeAmazonPublicBuild) {
          expect((await repo.catalog()).revision, 42);
          expect(
            (await repo.productLink('remote-only')).toString(),
            _link('B000000001'),
          );
          expect(calls, ['dopmi_store_catalog', 'dopmi_store_product_link']);
        }
      },
    );
  }

  test('contract 2 preserves family, alias, composition, tie order and kit species', () {
    final json = _catalog(3)
      ..['items'] = [
        _food,
        {
          ..._food,
          'id': 'single',
          'asin': 'B000000003',
          'position': 1,
          'presentation': 'Bolsa 32 kg',
          'pack_kg': [],
        },
      ]
      ..['kit_items'] = [
        _kit,
        {..._kit, 'id': 'leash', 'asin': 'B000000004', 'position': 1},
      ];
    final catalog = StoreCatalog.fromJson(json, commercial: true);
    expect(catalog.kitItems.map((k) => k.id), ['leash', 'accessory']);
    expect(catalog.kitItems.last.species, {'cat', 'dog'});
    expect(catalog.kitItems.last.imageUri.toString(), _kit['image_url']);
    final filtered = filterStoreProducts(
      catalog.products,
      species: 'dog',
      age: 'puppy',
      size: 'large',
      query: 'inedito',
    );
    expect(groupStoreProducts(filtered).single.variants.map((v) => v.id), [
      'single',
      'remote-only',
    ]);
    expect(
      filterStoreProducts(
        filtered,
        species: 'dog',
        query: '20kg+12kg',
      ).single.id,
      'remote-only',
    );
    expect(
      filterStoreProducts(filtered, species: 'dog', query: '20 kg'),
      isEmpty,
    );
    expect(filterStoreProducts(filtered, species: 'cat'), isEmpty);
  });

  test(
    'invalid revisions never fall back to preview or allow the previous URL',
    () async {
      dynamic response = _catalog(1);
      final repo = RpcStoreRepository(
        currentUser: () => _actor,
        changes: const Stream.empty(),
        commercial: true,
        rpc: (name, params) async {
          expect(name, 'dopmi_store_catalog');
          return response;
        },
      );
      expect((await repo.catalog()).enabled, true);
      response = _catalog(2, enabled: false);
      final disabled = await repo.catalog();
      expect(disabled.enabled, false);
      expect(disabled.products, isEmpty);
      expect(disabled.kitItems, isEmpty);
      response = _catalog(3, empty: true);
      expect((await repo.catalog()).enabled, true);
      response = _catalog(4)..['contract'] = 3;
      await expectLater(
        repo.catalog(),
        throwsA(isA<UnsupportedStoreContract>()),
      );
      for (final invalid in [
        null,
        _catalog(5)..['preview'] = true,
        _catalog(5)..remove('kit_items'),
        _catalog(5)..['kit_items'] = [_kit, _kit],
        for (final edit in [
          {
            'pack_kg': [20, 13],
          },
          {'image_url': 'https://m.media-amazon.com.invalid/images/I/x.jpg'},
          {
            'sizes': ['small', 4],
          },
          {'asin': 'BAD'},
        ])
          _catalog(5)
            ..['items'] = [
              {..._food, ...edit},
            ],
      ]) {
        response = invalid;
        await expectLater(repo.catalog(), throwsFormatException);
        expect(await repo.productLink('remote-only'), isNull);
      }
    },
  );

  test(
    'a link is checked for the exact ASIN and revision, even for kit items',
    () async {
      String? actor = _actor;
      dynamic link = _link('B000000002');
      final repo = RpcStoreRepository(
        currentUser: () => actor,
        changes: const Stream.empty(),
        commercial: true,
        rpc: (name, params) async {
          if (name == 'dopmi_store_catalog') return _catalog(7);
          expect(name, 'dopmi_store_product_link');
          expect(params, {
            'p_key': 'accessory',
            'p_asin': 'B000000002',
            'p_revision': 7,
          });
          return link;
        },
      );
      await repo.catalog();
      expect((await repo.productLink('accessory')).toString(), link);
      expect(await repo.productLink('unknown'), isNull);
      for (final invalid in [
        _link('B000000001'),
        _link('B000000002').replaceFirst('dopmi0b', 'other'),
      ]) {
        link = invalid;
        await expectLater(repo.productLink('accessory'), throwsFormatException);
      }
      link = null;
      expect(await repo.productLink('accessory'), isNull);
      final superseded = Completer<String?>();
      link = superseded.future;
      final stale = expectLater(
        repo.productLink('accessory'),
        throwsA(isA<StoreLinkSuperseded>()),
      );
      await repo.catalog();
      superseded.complete(null);
      await stale;
      final delayed = Completer<String>();
      link = delayed.future;
      final request = repo.productLink('accessory');
      actor = 'another';
      delayed.complete(_link('B000000002'));
      expect(await request, isNull);
      actor = null;
      expect((await repo.catalog()).enabled, false);
    },
  );

  test(
    'newer responses and account switches invalidate in-flight reads',
    () async {
      var actor = _actor;
      var pending = Completer<dynamic>();
      final repo = RpcStoreRepository(
        currentUser: () => actor,
        changes: const Stream.empty(),
        commercial: true,
        rpc: (_, _) => pending.future,
      );
      final earlier = pending;
      final first = expectLater(repo.catalog(), throwsStateError);
      pending = Completer()..complete(_catalog(9, empty: true));
      expect((await repo.catalog()).products, isEmpty);
      earlier.complete(_catalog(8));
      await first;
      pending = Completer();
      final second = expectLater(repo.catalog(), throwsStateError);
      actor = 'other';
      pending.complete(_catalog(10));
      await second;
    },
  );

  testWidgets(
    'entry recovers from an initial outage and a disabled revision without restarting',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var online = false;
      var enabled = false;
      final delayed = Completer<Map<String, dynamic>>();
      var refreshing = false;
      final repo = RpcStoreRepository(
        currentUser: () => _actor,
        changes: const Stream.empty(),
        commercial: true,
        rpc: (name, params) async {
          if (!online) throw TimeoutException('offline');
          if (refreshing) return delayed.future;
          return _catalog(enabled ? 2 : 1, enabled: enabled);
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(
            home: StoreEntry.visible(publicOnly: true, child: Text('Entrar')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Entrar'), findsNothing);
      online = true;
      await tester.pump(storeRefreshInterval);
      await tester.pumpAndSettle();
      expect(find.text('Entrar'), findsNothing);
      enabled = true;
      await tester.pump(storeRefreshInterval);
      await tester.pumpAndSettle();
      expect(find.text('Entrar'), findsOneWidget);
      final entry = tester.element(find.text('Entrar'));
      refreshing = true;
      await tester.pump(storeRefreshInterval);
      await tester.pumpAndSettle();
      expect(tester.element(find.text('Entrar')), same(entry));
      delayed.complete(_catalog(3));
      await tester.pumpAndSettle();
      expect(tester.element(find.text('Entrar')), same(entry));
      refreshing = false;
      online = false;
      await tester.pump(storeRefreshInterval);
      await tester.pumpAndSettle();
      expect(find.text('Entrar'), findsNothing);
    },
  );

  testWidgets(
    'changing flavor retains the selected pack, and a new revision cancels an awaiting tap',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final change = Completer<Map<String, dynamic>>();
      var waiting = false;
      var links = 0;
      final first = _catalog(1)
        ..['items'] = [
          {..._food, 'flavor': 'Res', 'position': 0},
          {
            ..._food,
            'id': 'single',
            'asin': 'B000000003',
            'flavor': 'Pollo',
            'position': 1,
            'pack_kg': [],
            'presentation': 'Bolsa 32 kg',
          },
          {
            ..._food,
            'id': 'bundle',
            'asin': 'B000000004',
            'flavor': 'Pollo',
            'position': 2,
          },
        ];
      final repo = RpcStoreRepository(
        currentUser: () => _actor,
        changes: const Stream.empty(),
        commercial: true,
        rpc: (name, _) async {
          if (name != 'dopmi_store_catalog') {
            links++;
            return null;
          }
          if (waiting) return change.future;
          return first;
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeRepositoryProvider.overrideWithValue(repo),
            communityRepositoryProvider.overrideWithValue(FakeCommunity()),
            storeLinkOpenerProvider.overrideWithValue(
              (_) async => fail('unexpected launch'),
            ),
          ],
          child: const MaterialApp(home: StoreScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.text('Croquetas de prueba');
      await revealStoreProduct(tester, card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      final chicken = find.byKey(const ValueKey('store-flavor-Pollo'));
      await tester.ensureVisible(chicken);
      await tester.pumpAndSettle();
      await tester.tap(chicken);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Semantics>(
              find.byKey(const ValueKey('store-selected-variant')),
            )
            .properties
            .value,
        'Pollo · Paquete 20 + 12 kg · 32 kg',
      );
      final action = find.text('Ver producto en Amazon México');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      waiting = true;
      await tester.pump(storeRefreshInterval);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(
                FilledButton,
                'Ver producto en Amazon México',
              ),
            )
            .onPressed,
        isNull,
      );
      change.complete(_catalog(2));
      await tester.pumpAndSettle();
      expect(links, 0);
      expect(find.textContaining('se retiró'), findsNothing);
      expect(
        find.byTooltip('Actualizar catálogo · Revisión 2'),
        findsOneWidget,
      );
    },
  );

  for (final consent in [true, false]) {
    testWidgets(
      'a fresh revision updates the same screen and revokes a selected offer (analytics $consent)',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 850);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final analytics = AnalyticsSpy();
        final measurement = await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          final controller = MeasurementController(
            await SharedPreferences.getInstance(),
            'test',
            analytics,
            DiagnosticsSpy(),
          );
          await controller.owner(_actor);
          if (consent) await controller.setAnalytics(true);
          return controller;
        });
        final opened = <Uri>[];
        var data = _catalog(1);
        var online = true;
        var withdrawn = false;
        final refresh = Completer<Map<String, dynamic>>();
        var refreshing = false;
        var validations = 0;
        final repo = RpcStoreRepository(
          currentUser: () => _actor,
          changes: const Stream.empty(),
          commercial: true,
          rpc: (name, params) async {
            if (!online) throw TimeoutException('offline');
            if (name == 'dopmi_store_catalog') {
              if (refreshing) return refresh.future;
              return data;
            }
            validations++;
            expect(name, 'dopmi_store_product_link');
            expect(params, {
              'p_key': 'remote-only',
              'p_asin': 'B000000001',
              'p_revision': 2,
            });
            return withdrawn ? null : _link('B000000001');
          },
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              storeRepositoryProvider.overrideWithValue(repo),
              storePreviewImageProvider.overrideWithValue(
                (_) => fail('attempted local photo lookup'),
              ),
              storeLinkOpenerProvider.overrideWithValue((uri) async {
                opened.add(uri);
                return true;
              }),
              communityRepositoryProvider.overrideWithValue(FakeCommunity()),
              measurementControllerProvider.overrideWith((_) => measurement),
            ],
            child: const MaterialApp(home: StoreScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byTooltip('Actualizar catálogo · Revisión 1'),
          findsOneWidget,
        );
        data = _catalog(2)
          ..['items'] = [
            {..._food, 'family_name': 'Receta corregida'},
          ];
        await tester.pump(storeRefreshInterval);
        await tester.pumpAndSettle();
        expect(
          find.byTooltip('Actualizar catálogo · Revisión 2'),
          findsOneWidget,
        );
        final card = find.text('Receta corregida');
        await revealStoreProduct(tester, card);
        await tester.tap(card);
        await tester.pumpAndSettle();
        final image = tester.widget<Image>(
          find.byKey(const ValueKey('store-product-image-remote-only')),
        );
        expect((image.image as NetworkImage).url, _food['image_url']);
        final action = find.text('Ver producto en Amazon México');
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        refreshing = true;
        await tester.pump(storeRefreshInterval);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pump();
        expect(validations, 0);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(
                  FilledButton,
                  'Ver producto en Amazon México',
                ),
              )
              .onPressed,
          isNull,
        );
        refreshing = false;
        refresh.complete(data);
        await tester.pumpAndSettle();
        expect(validations, 1);
        expect(opened.single.toString(), _link('B000000001'));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(action, findsOneWidget);
        online = false;
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(opened, hasLength(1));
        expect(find.textContaining('Revisa tu conexión'), findsOneWidget);
        online = true;
        withdrawn = true;
        data = _catalog(3, empty: true);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(opened, hasLength(1));
        expect(
          find.text('Por ahora no hay artículos publicados.'),
          findsOneWidget,
        );
        expect(action, findsNothing);
        for (final event in [
          FirebaseProductAnalytics.storeCatalogViewed,
          FirebaseProductAnalytics.amazonStoreOutbound,
        ]) {
          expect(
            analytics.events.where((e) => e == event),
            hasLength(consent ? 1 : 0),
          );
        }
        data = _catalog(4, enabled: false);
        await tester.tap(find.byTooltip('Actualizar catálogo · Revisión 3'));
        await tester.pumpAndSettle();
        expect(
          find.text('La Tienda Dopmi todavía no está disponible.'),
          findsOneWidget,
        );
        data = _catalog(5)..['contract'] = 3;
        await tester.tap(find.byTooltip('Actualizar catálogo · Revisión 4'));
        await tester.pumpAndSettle();
        expect(find.textContaining('no es compatible'), findsOneWidget);
        online = false;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('No pudimos cargar la Tienda'),
          findsOneWidget,
        );
        online = true;
        data = _catalog(6);
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(
          find.byTooltip('Actualizar catálogo · Revisión 6'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
