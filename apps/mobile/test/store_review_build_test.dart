import 'dart:async';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config/adoption_only_build.dart';
import 'package:dopmi_mobile/features/store/store_repository.dart';
import 'package:dopmi_mobile/features/store/store_review_amazon_listings.dart';
import 'package:dopmi_mobile/features/store/store_review_catalog.dart';
import 'package:dopmi_mobile/features/store/store_review_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// This URL is a parser fixture. No test sends a request to Amazon.
const _fixtureAsin = 'B000000001';
const _fixtureImage = 'https://m.media-amazon.com/images/I/photo.jpg';
const _fixtureUrl =
    'https://www.amazon.com.mx/dp/B000000001'
    '?ref_=fixture&linkId=fixture&tag=dopmi0b-20&linkCode=fixture';

void main() {
  test('the adoption-only build exposes only the explicit Store route', () {
    expect(adoptionOnlyRouteRedirect(Uri.parse('/store')), '/home');
    expect(
      adoptionOnlyRouteRedirect(Uri.parse('/store'), allowStore: true),
      isNull,
    );
    for (final path in [
      '/store/?next=/contribute',
      '/store/item',
      '/apoya-causa',
      '/rescuer/apoya-causa',
      '/contribute',
      '/connect',
      '/guardian',
    ]) {
      expect(
        adoptionOnlyRouteRedirect(Uri.parse(path), allowStore: true),
        '/home',
        reason: path,
      );
    }
  });

  test('production Store opt-ins expose only their eligible platforms', () {
    const reviewRequested = bool.fromEnvironment('DOPMI_STORE_REVIEW');
    const publicRequested = bool.fromEnvironment('DOPMI_STORE_AMAZON_PUBLIC');
    const productionAdoption =
        bool.fromEnvironment('DOPMI_ADOPTION_ONLY') &&
        String.fromEnvironment('DOPMI_ENVIRONMENT') == 'production';
    const review = productionAdoption && reviewRequested && !publicRequested;
    const publicEnabled =
        productionAdoption && publicRequested && !reviewRequested;
    expect(storeReviewBuild, review);
    expect(storeAmazonPublicBuild, publicEnabled);
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(storeReviewAvailable, false);
    expect(storeAmazonPublicAvailable, publicEnabled);
    expect(storeAmazonAvailable, publicEnabled);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(storeReviewAvailable, review);
    expect(storeAmazonPublicAvailable, publicEnabled);
    expect(storeAmazonAvailable, review || publicEnabled);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(storeAmazonAvailable, false);
  });

  test(
    'the public Amazon catalog remains available without preview expiry',
    () async {
      String? actor = 'signed-in-user';
      final repository = StoreReviewRepository(
        currentUser: () => actor,
        changes: const Stream.empty(),
        preview: false,
      );
      final catalog = await repository.catalog();
      expect(catalog.enabled, true);
      expect(catalog.preview, false);
      expect(catalog.expiresAt, isNull);
      expect(catalog.amazonProductLinks, true);
      expect(catalog.products, hasLength(storeReviewAmazonListings.length));
      expect(catalog.kitItems, hasLength(8));

      actor = null;
      expect((await repository.catalog()).enabled, false);
      expect(await repository.productLink(catalog.products.first.id), isNull);
      expect(await repository.productLink(catalog.kitItems.first.id), isNull);
    },
  );

  test('every review presentation resolves to local product artwork', () {
    final artworkById = {
      for (final product in storeReviewProducts)
        product.id: storeReviewArtworkFor(product.id),
    };
    expect(artworkById, hasLength(138));
    expect(artworkById.values, everyElement(isNotNull));

    Set<String> idsFor(StorePreviewArtworkKind kind) => artworkById.entries
        .where((entry) => entry.value?.kind == kind)
        .map((entry) => entry.key)
        .toSet();

    final photoIds = idsFor(StorePreviewArtworkKind.photo);
    expect(photoIds, hasLength(19));
    expect(photoIds, storeReviewPhotoSources.keys.toSet());
    expect(idsFor(StorePreviewArtworkKind.illustration), {
      'whiskas-adult-3-1500',
    });
    expect(idsFor(StorePreviewArtworkKind.template), hasLength(118));
    expect(storeReviewArtworkFor('unknown-review-product'), isNull);
  });

  test(
    'bulk adult dog food resolves to its exact Amazon presentation',
    () async {
      final repository = StoreReviewRepository(
        currentUser: () => 'customer',
        changes: const Stream.empty(),
        preview: false,
      );
      final products = (await repository.catalog()).products;
      const presentations = {
        'Campi': (20.0, 'B0GP21TN2X'),
        'Mainstay': (15.0, 'B01N0AFP1R'),
        'Apawpacho': (15.0, 'B0F83WG68D'),
        'Pedigree High Protein': (18.0, 'B09V3K7SKQ'),
        'Ganador': (20.0, 'B0CXYTC8WM'),
        'Nucan': (25.0, 'B07NLKSWRD'),
        'Pedigree paquete': (32.0, 'B0G7LC9T95'),
      };
      for (final entry in presentations.entries) {
        final (weight, asin) = entry.value;
        final product = filterStoreProducts(
          products,
          species: 'dog',
          age: 'adult',
          query: entry.key,
        ).singleWhere((product) => product.weightKg == weight);
        final link = await repository.productLink(product.id);
        expect(StoreReviewAmazonListing.asinForProductUri(link!), asin);
        expect(link.queryParameters['tag'], 'dopmi0b-20');
      }
    },
  );

  test('a two-bag search matches the exact pack, not single bags', () async {
    final repository = StoreReviewRepository(
      currentUser: () => 'customer',
      changes: const Stream.empty(),
      preview: false,
    );
    final products = (await repository.catalog()).products;
    List<StoreProduct> findPack(
      String query, {
      double? weight,
      String species = 'dog',
    }) => filterStoreProducts(
      products,
      species: species,
      query: query,
      weightKg: weight,
    );

    for (final query in [
      'Pedigree Adulto 20 + 12 kg',
      'PEDIGREE 20kg+12KG',
      'Pedigree 20 + 12',
      'Pedigree 32 kg',
      'Pedigree paquete',
    ]) {
      final result = findPack(query);
      expect(result, hasLength(1), reason: query);
      final product = result.single;
      expect(product.weightKg, 32);
      final link = (await repository.productLink(product.id))!;
      expect(StoreReviewAmazonListing.asinForProductUri(link), 'B0G7LC9T95');
      expect(link.queryParameters['tag'], 'dopmi0b-20');
    }
    expect(findPack('Pedigree 20 + 12 kg', weight: 20), isEmpty);
    expect(findPack('Pedigree 20 + 12 kg', species: 'cat'), isEmpty);
    expect(findPack('Pedigree 16 + 16 kg'), isEmpty);
    expect(findPack('Ganador 20 + 12 kg'), isEmpty);
    expect(findPack('Pedigree 12 kg').any((p) => p.weightKg == 32), isFalse);
    final bags = findPack('Pedigree 20 kg');
    expect(bags.map((p) => p.weightKg), everyElement(20));
    final single = bags.singleWhere((p) => p.familyId == 'pedigree-adult');
    expect(
      StoreReviewAmazonListing.asinForProductUri(
        (await repository.productLink(single.id))!,
      ),
      'B0BVP3889G',
    );
  });

  test(
    "Hill's i/d finds the 1.81 kg dry cat food and opens its exact ASIN",
    () async {
      final repository = StoreReviewRepository(
        currentUser: () => 'customer',
        changes: const Stream.empty(),
        preview: false,
      );
      final products = (await repository.catalog()).products;
      final product = filterStoreProducts(
        products,
        species: 'cat',
        query: "Hill's i/d 1.81 kg",
      ).single;
      expect(product.brand, "Hill's Prescription Diet");
      expect(product.flavor, 'Pollo');
      expect(product.weightKg, 1.81);
      final link = await repository.productLink(product.id);
      expect(StoreReviewAmazonListing.asinForProductUri(link!), 'B00AN6LTEC');
    },
  );

  test(
    'Costco and Kirkland find both presentations under the correct brand',
    () async {
      final repository = StoreReviewRepository(
        currentUser: () => 'customer',
        changes: const Stream.empty(),
        preview: false,
      );
      final products = (await repository.catalog()).products;
      for (final query in [
        'Costco',
        'Kirkland',
        'Kirkland Signature',
        'la azul de Costco',
        'croquetas azules de Costco',
      ]) {
        final matches = filterStoreProducts(
          products,
          species: 'dog',
          query: query,
        );
        expect(matches.map((product) => product.weightKg), [15.87, 18.1]);
        expect(matches.map((product) => product.brand).toSet(), {
          'Kirkland Signature',
        });
        expect(matches.map((product) => product.merchantName).toSet(), {
          'Amazon México',
        });
      }
      expect(
        filterStoreProducts(products, species: 'dog', query: 'croquetas'),
        filterStoreProducts(products, species: 'dog'),
      );
      expect(
        filterStoreProducts(
          products,
          species: 'dog',
          query: 'la azul de Costco de salmón',
        ).map((product) => product.weightKg),
        [15.87],
      );
      for (final age in ['puppy', 'adult']) {
        expect(
          filterStoreProducts(
            products,
            species: 'dog',
            query: 'Costco',
            age: age,
          ).map((product) => product.weightKg),
          [15.87],
        );
      }
      expect(
        filterStoreProducts(
          products,
          species: 'dog',
          query: 'Costco',
          age: 'senior',
        ).map((product) => product.weightKg),
        [15.87, 18.1],
      );
    },
  );

  test(
    'each visible Amazon presentation preserves its full SiteStripe URL',
    () async {
      String? actor;
      final repository = StoreReviewRepository(
        currentUser: () => actor,
        changes: const Stream.empty(),
      );
      expect((await repository.catalog()).enabled, false);
      expect(
        await repository.productLink(storeReviewAmazonListings.keys.first),
        isNull,
      );

      actor = 'review-actor';
      final review = await repository.catalog();
      expect(review.preview, true);
      expect(review.externalLinksEnabled, true);
      expect(review.amazonProductLinks, true);
      expect(
        review.products.map((product) => product.id).toSet(),
        storeReviewAmazonListings.keys.toSet(),
      );
      for (final product in review.products) {
        final listing = storeReviewAmazonListings[product.id]!;
        final link = await repository.productLink(product.id);
        expect(link?.host, 'www.amazon.com.mx');
        expect(link?.path, '/dp/${listing.asin}');
        expect(link?.toString(), listing.productUrl);
        expect(link?.queryParameters['tag'], 'dopmi0b-20');
        expect(
          link?.queryParameters.keys,
          containsAll(['ref_', 'linkId', 'tag', 'linkCode']),
        );
        final image = storeReviewAmazonArtworkFor(product.id)?.image;
        expect(image, isA<NetworkImage>());
        expect((image as NetworkImage).url, listing.imageUri.toString());
      }
      expect(
        storeReviewAmazonListings.values.map((listing) => listing.asin).toSet(),
        hasLength(storeReviewAmazonListings.length),
      );
      expect(await repository.productLink('not-in-the-catalog'), isNull);

      actor = null;
      expect((await repository.catalog()).products, isEmpty);
      expect(
        await repository.productLink(storeReviewAmazonListings.keys.first),
        isNull,
      );
    },
  );

  test(
    'each adoption kit exposes four exact affiliate products to testers',
    () async {
      String? actor;
      final repository = StoreReviewRepository(
        currentUser: () => actor,
        changes: const Stream.empty(),
      );
      expect((await repository.catalog()).kitItems, isEmpty);
      expect(await repository.productLink('kit-cat-collar'), isNull);

      actor = 'review-actor';
      final catalog = await repository.catalog();
      for (final species in ['dog', 'cat']) {
        final kit = catalog.kitItems.where(
          (item) => item.species.contains(species),
        );
        expect(kit, hasLength(4));
        expect(kit.map((item) => item.listing.asin).toSet(), hasLength(4));
        for (final item in kit) {
          expect(item.imageUri?.host, 'm.media-amazon.com');
          final link = await repository.productLink(item.id);
          expect(link?.host, 'www.amazon.com.mx');
          expect(link?.path, '/dp/${item.listing.asin}');
          expect(link?.queryParameters['tag'], 'dopmi0b-20');
          expect(link?.toString(), item.listing.productUrl);
        }
      }
      expect(
        catalog.products.any((product) => product.id.startsWith('kit-')),
        false,
      );
    },
  );

  test('accepts complete SiteStripe URLs without rewriting them', () {
    for (final url in [
      _fixtureUrl,
      _fixtureUrl.replaceFirst('?', '?&'),
      _fixtureUrl.replaceFirst('?', '?th=1&'),
    ]) {
      final listing = StoreReviewAmazonListing(
        _fixtureAsin,
        _fixtureImage,
        productUrl: url,
      );
      expect(listing.productUri?.toString(), url);
    }
  });

  test('identifies an outbound ASIN only for the Amazon México affiliate', () {
    expect(
      StoreReviewAmazonListing.asinForProductUri(Uri.parse(_fixtureUrl)),
      _fixtureAsin,
    );
    for (final url in [
      _fixtureUrl.replaceFirst('www.amazon.com.mx', 'other.example'),
      _fixtureUrl.replaceFirst('dopmi0b-20', 'other-20'),
      '$_fixtureUrl&tag=other-20',
    ]) {
      expect(
        StoreReviewAmazonListing.asinForProductUri(Uri.parse(url)),
        isNull,
      );
    }
  });

  test('rejects incomplete and unsafe SiteStripe URLs', () {
    final invalidUrls = [
      '',
      'https://www.amazon.com.mx/dp/$_fixtureAsin?tag=dopmi0b-20',
      _fixtureUrl.replaceFirst('https:', 'http:'),
      _fixtureUrl.replaceFirst(
        'www.amazon.com.mx',
        'www.amazon.com.mx.example',
      ),
      _fixtureUrl.replaceFirst('www.amazon.com.mx', 'shop@www.amazon.com.mx'),
      _fixtureUrl.replaceFirst('www.amazon.com.mx', 'www.amazon.com.mx:443'),
      _fixtureUrl.replaceFirst('www.amazon.com.mx', 'www.amazon.com'),
      _fixtureUrl.replaceFirst(_fixtureAsin, 'B000000002'),
      _fixtureUrl.replaceFirst('/dp/', '/gp/'),
      '$_fixtureUrl#details',
      _fixtureUrl.replaceFirst('dopmi0b-20', 'oldtag-20'),
      '$_fixtureUrl&tag=dopmi0b-20',
      '$_fixtureUrl&%74ag=oldtag-20',
      '$_fixtureUrl&linkId=duplicate',
      _fixtureUrl.replaceFirst('&linkId=fixture', ''),
      _fixtureUrl.replaceFirst('linkId=fixture', 'linkId='),
      _fixtureUrl.replaceFirst('linkId=fixture', 'linkId=%FF'),
      _fixtureUrl.replaceFirst('ref_=fixture', 'ref_=%26tag=oldtag-20'),
      _fixtureUrl.replaceFirst('ref_=fixture', 'next=https://example.test'),
      _fixtureUrl.replaceFirst('&linkId', '&&linkId'),
      _fixtureUrl.replaceFirst('?', '?&&'),
      '$_fixtureUrl&',
      '$_fixtureUrl&th=2',
      '$_fixtureUrl&th=1&th=1',
    ];
    for (final url in invalidUrls) {
      final listing = StoreReviewAmazonListing(
        _fixtureAsin,
        _fixtureImage,
        productUrl: url,
      );
      expect(listing.productUri, isNull, reason: 'Rejected candidate: $url');
    }
  });

  test('missing and unsafe listings cannot appear or open a link', () async {
    final sample = storeReviewProducts.first;
    for (final invalid in [
      const StoreReviewAmazonListing(
        'not-an-asin',
        'https://m.media-amazon.com/images/I/photo.jpg',
        productUrl: _fixtureUrl,
      ),
      const StoreReviewAmazonListing(
        'B000000001',
        'http://m.media-amazon.com/images/I/photo.jpg',
        productUrl: _fixtureUrl,
      ),
      const StoreReviewAmazonListing(
        'B000000001',
        'https://m.media-amazon.com.example.test/images/I/photo.jpg',
        productUrl: _fixtureUrl,
      ),
      const StoreReviewAmazonListing(
        'B000000001',
        'https://user@m.media-amazon.com/images/I/photo.jpg',
        productUrl: _fixtureUrl,
      ),
      const StoreReviewAmazonListing(
        'B000000001',
        'https://m.media-amazon.com/search',
        productUrl: _fixtureUrl,
      ),
    ]) {
      final repository = StoreReviewRepository(
        currentUser: () => 'review-actor',
        changes: const Stream.empty(),
        listings: {sample.id: invalid},
        kitItems: const [],
      );
      final review = await repository.catalog();
      expect(review.enabled, false);
      expect(review.products, isEmpty);
      expect(await repository.productLink(sample.id), isNull);
    }
  });

  test('server catalog JSON cannot set the internal affiliate mode', () {
    final catalog = StoreCatalog.fromJson({
      'enabled': true,
      'preview': true,
      'expires_at': DateTime.now()
          .add(const Duration(hours: 1))
          .toIso8601String(),
      'external_links_enabled': true,
      'amazon_product_links': true,
      'items': <Object>[],
    });
    expect(catalog.externalLinksEnabled, true);
    expect(catalog.amazonProductLinks, false);
  });
}
