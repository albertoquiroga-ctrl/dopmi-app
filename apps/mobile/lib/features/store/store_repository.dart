import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/adoption_only_build.dart';
import 'store_kit_item.dart';
import 'store_review_amazon_listings.dart';
import 'store_review_catalog.dart';
import 'store_review_repository.dart';

part 'store_commercial_catalog.dart';

const storeAllLifeStages = 'all';

class StoreProduct {
  const StoreProduct({
    required this.id,
    required this.name,
    required this.brand,
    required this.species,
    required this.age,
    required this.size,
    required this.weightKg,
    required this.imageUrl,
    required this.merchantName,
    this.assetKey,
    this.familyId,
    this.familyName,
    this.flavor,
    this.searchAlias,
    this.sizes = const [],
    this.asin,
    this.presentation,
    this.position = 0,
    this.packKg = const [],
  });
  factory StoreProduct.fromJson(
    Map<String, dynamic> value, {
    bool commercial = false,
  }) => StoreProduct(
    id: value['id'] as String,
    name: value['name'] as String,
    brand: value['brand'] as String,
    species: value['species'] as String,
    age: value['age'] as String,
    size: value['size'] as String,
    weightKg: (value['weight_kg'] as num).toDouble(),
    imageUrl: value['image_url'] as String? ?? '',
    merchantName: value['merchant_name'] as String,
    assetKey: value['asset_key'] as String?,
    familyId: _storeMetadata(value['family_id']),
    familyName: _storeMetadata(value['family_name']),
    flavor: _storeMetadata(value['flavor']),
    searchAlias: _storeMetadata(value['search_alias']),
    asin: commercial ? value['asin'] as String? : null,
    presentation: _storeMetadata(value['presentation']),
    position: value['position'] as int? ?? 0,
    packKg: List.unmodifiable(
      (value['pack_kg'] as List? ?? const []).map((e) => (e as num).toDouble()),
    ),
    sizes: switch (value['sizes']) {
      final List<dynamic> sizes => List.unmodifiable(sizes.whereType<String>()),
      _ => const [],
    },
  );
  final String id, name, brand, species, age, size, imageUrl, merchantName;
  final double weightKg;
  final String? assetKey;
  final String? familyId, familyName, flavor, searchAlias;
  final List<String> sizes;
  final String? asin, presentation;
  final int position;
  final List<double> packKg;
}

String? _storeMetadata(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

class StoreCatalog {
  const StoreCatalog({
    required bool enabled,
    required this.products,
    this.preview = false,
    this.expiresAt,
    this.externalLinksEnabled = true,
    this.amazonProductLinks = false,
    this.kitItems = const [],
    this.revision,
    // Preserve the public named argument; the stored flag excludes expiry.
    // ignore: prefer_initializing_formals
  }) : _enabled = enabled;
  factory StoreCatalog.fromJson(
    Map<String, dynamic> value, {
    bool commercial = false,
  }) {
    if (commercial) return _commercialCatalog(value);
    if (value.containsKey('contract')) {
      throw const FormatException('Contrato de catálogo inesperado');
    }
    final preview = value['preview'] == true;
    final expiry = DateTime.tryParse(value['expires_at'] as String? ?? '');
    final enabled =
        value['enabled'] == true &&
        (!preview || (expiry != null && expiry.isAfter(DateTime.now())));
    // A disabled response never exposes inventory, even if a stale proxy supplies it.
    return StoreCatalog(
      enabled: enabled,
      preview: preview,
      expiresAt: expiry,
      externalLinksEnabled: !preview || value['external_links_enabled'] == true,
      products: enabled
          ? (value['items'] as List)
                .map(
                  (item) => StoreProduct.fromJson(
                    Map<String, dynamic>.from(item as Map),
                  ),
                )
                .toList(growable: false)
          : const [],
    );
  }
  final bool _enabled, preview, externalLinksEnabled;
  final bool amazonProductLinks;
  final DateTime? expiresAt;
  bool get enabled =>
      _enabled &&
      (!preview || (expiresAt != null && expiresAt!.isAfter(DateTime.now())));
  final List<StoreProduct> products;
  final List<StoreKitItem> kitItems;
  final int? revision;

  String? asinOf(String id) =>
      products.where((p) => p.id == id).firstOrNull?.asin ??
      kitItems.where((k) => k.id == id).firstOrNull?.listing.asin;
}

abstract class StoreRepository {
  String? get userId;
  Stream<String?> get actorChanges;
  Future<StoreCatalog> catalog();
  Future<Uri?> productLink(String productId);
}

/// A refresh overtook an in-flight request. This is not a withdrawal.
class StoreLinkSuperseded implements Exception {
  const StoreLinkSuperseded();
}

/// Both catalog modes remain server-authorized; this adapter never grants access.
class RpcStoreRepository implements StoreRepository {
  RpcStoreRepository({
    required this.currentUser,
    required this.changes,
    required this.rpc,
    this.commercial = false,
  });
  final bool commercial;
  final String? Function() currentUser;
  final Stream<String?> changes;
  final Future<dynamic> Function(String, Map<String, dynamic>) rpc;
  StoreCatalog? _lastCatalog;
  String? _catalogActor;
  int _revision = 0;
  @override
  String? get userId => currentUser();
  @override
  Stream<String?> get actorChanges => changes;
  @override
  Future<StoreCatalog> catalog() async {
    final actor = userId;
    final revision = ++_revision;
    final previous = actor == _catalogActor ? _lastCatalog : null;
    _lastCatalog = null;
    if (commercial && actor == null) {
      return const StoreCatalog(enabled: false, products: []);
    }
    final response = await rpc('dopmi_store_catalog', {
      if (commercial) 'filters': {'contract': 2},
    }).timeout(const Duration(seconds: 15));
    if (actor != userId || revision != _revision) {
      throw StateError('Store request superseded');
    }
    if (response is! Map<String, dynamic>) {
      throw const FormatException('Respuesta de catálogo inválida');
    }
    var result = StoreCatalog.fromJson(response, commercial: commercial);
    if (commercial &&
        previous != null &&
        previous.revision == result.revision &&
        previous.enabled == result.enabled) {
      // A published revision is immutable. Retain the active detail on return.
      result = previous;
    }
    if (!commercial && !result.enabled && actor != null) {
      final value = Map<String, dynamic>.from(
        await rpc('dopmi_store_preview_catalog', {'p_filters': {}}) as Map,
      );
      if (actor != userId || revision != _revision) {
        throw StateError('Store request superseded');
      }
      // A preview response must identify itself. Never interpret it as commerce.
      if (value['preview'] != true) {
        throw const FormatException('Vista inválida');
      }
      result = StoreCatalog.fromJson(value);
      if (result.enabled &&
          result.products.any(
            (p) =>
                p.assetKey != 'croquetas-banner-pet' ||
                !RegExp(r'\bTEST\b').hasMatch(p.name) ||
                !RegExp(r'\bTEST\b').hasMatch(p.brand),
          )) {
        throw const FormatException('Catálogo TEST inválido');
      }
    }
    _catalogActor = actor;
    _lastCatalog = result;
    return result;
  }

  @override
  Future<Uri?> productLink(String productId) async {
    final actor = userId;
    final catalog = _lastCatalog;
    final request = _revision;
    final asin = catalog?.asinOf(productId);
    if (_catalogActor != actor ||
        catalog == null ||
        !catalog.enabled ||
        (commercial
            ? actor == null || asin == null
            : !catalog.products.any((product) => product.id == productId))) {
      return null;
    }
    if (catalog.preview && (!catalog.externalLinksEnabled || actor == null)) {
      return null;
    }
    final value = await rpc(
      catalog.preview
          ? 'dopmi_store_preview_product_link'
          : 'dopmi_store_product_link',
      commercial
          ? {'p_key': productId, 'p_asin': asin, 'p_revision': catalog.revision}
          : {(catalog.preview ? 'p_id' : 'product_id'): productId},
    ).timeout(const Duration(seconds: 15));
    if (commercial && actor == userId && request != _revision) {
      throw const StoreLinkSuperseded();
    }
    if (actor != userId ||
        request != _revision ||
        !identical(_lastCatalog, catalog) ||
        !catalog.enabled) {
      return null;
    }
    if (value == null) return null;
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        (commercial &&
            (uri.toString() != value ||
                StoreReviewAmazonListing.asinForProductUri(uri) != asin)) ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        (uri.hasPort && uri.port != 443) ||
        (catalog.preview && uri.hasQuery)) {
      throw const FormatException('Enlace comercial inválido');
    }
    return uri;
  }
}

class SupabaseStoreRepository extends RpcStoreRepository {
  SupabaseStoreRepository(SupabaseClient client, {super.commercial})
    : super(
        currentUser: () => client.auth.currentUser?.id,
        changes: client.auth.onAuthStateChange
            .map((event) => event.session?.user.id)
            .distinct(),
        rpc: (name, params) async => client.rpc(name, params: params),
      );
}

final storeClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);
final storeRepositoryProvider = Provider<StoreRepository>((ref) {
  final client = ref.watch(storeClientProvider);
  if (!storeReviewAvailable) {
    return SupabaseStoreRepository(
      client,
      commercial: storeAmazonPublicAvailable,
    );
  }
  return StoreReviewRepository(
    currentUser: () => client.auth.currentUser?.id,
    changes: client.auth.onAuthStateChange
        .map((event) => event.session?.user.id)
        .distinct(),
  );
});
final storeActorProvider = StreamProvider<String?>((ref) async* {
  final repository = ref.watch(storeRepositoryProvider);
  var actor = repository.userId;
  yield actor;
  await for (final next in repository.actorChanges) {
    if (next != actor) {
      actor = next;
      yield next;
    }
  }
});

const storeRefreshInterval = Duration(minutes: 5);

final storeCatalogProvider = FutureProvider.autoDispose<StoreCatalog>((
  ref,
) async {
  final account = ref.watch(storeActorProvider);
  final repository = ref.watch(storeRepositoryProvider);
  final actor = repository.userId;
  if (account.isLoading) {
    await ref.read(storeActorProvider.future);
    if (!ref.mounted) throw StateError('Store request superseded');
  }
  final observer = _StoreLifecycle(() => ref.invalidateSelf());
  WidgetsBinding.instance.addObserver(observer);
  Timer? expiry;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    WidgetsBinding.instance.removeObserver(observer);
    expiry?.cancel();
  });
  if (actor != null &&
      repository is RpcStoreRepository &&
      repository.commercial) {
    // Entries also observe this provider. Recover if a failed or disabled
    // first read hid the Store tab. A backgrounded client waits for resume.
    expiry = Timer(storeRefreshInterval, () {
      if (!disposed &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        ref.invalidateSelf();
      }
    });
  }
  final result = await repository.catalog();
  if (disposed) throw StateError('Store request superseded');
  if (repository.userId != actor) throw StateError('Store identity changed');
  if (result.preview && result.enabled && result.expiresAt != null) {
    expiry = Timer(
      result.expiresAt!.difference(DateTime.now()),
      ref.invalidateSelf,
    );
  }
  return result;
}, retry: (_, _) => null);

class _StoreLifecycle extends WidgetsBindingObserver {
  _StoreLifecycle(this.refresh);
  final VoidCallback refresh;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }
}

final storeLinkOpenerProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

enum StorePreviewArtworkKind { photo, illustration, template }

class StorePreviewArtwork {
  const StorePreviewArtwork(
    this.image, {
    required this.kind,
    required this.credit,
  });

  final ImageProvider<Object> image;
  final StorePreviewArtworkKind kind;
  final String? credit;
}

final _storeReviewProductIds = storeReviewProducts
    .map((product) => product.id)
    .toSet();

StorePreviewArtwork? storeReviewArtworkFor(String id) {
  final source = storeReviewPhotoSources[id];
  if (source != null) {
    final (barcode, author) = source;
    return StorePreviewArtwork(
      AssetImage('assets/store/review-photos/$barcode.jpg'),
      kind: StorePreviewArtworkKind.photo,
      credit: 'Foto de $author · Open Pet Food Facts · CC BY-SA 3.0',
    );
  }
  if (id == 'whiskas-adult-3-1500') {
    return const StorePreviewArtwork(
      AssetImage('assets/store/review-packshot.png'),
      kind: StorePreviewArtworkKind.illustration,
      credit: 'Imagen ilustrativa',
    );
  }
  if (!_storeReviewProductIds.contains(id)) return null;
  return const StorePreviewArtwork(
    AssetImage('assets/store/review-pack-template.png'),
    kind: StorePreviewArtworkKind.template,
    credit: 'Imagen ilustrativa',
  );
}

StorePreviewArtwork? storeReviewAmazonArtworkFor(String id) {
  final image = storeReviewAmazonListings[id]?.imageUri;
  if (image == null) return null;
  return StorePreviewArtwork(
    NetworkImage(image.toString()),
    kind: StorePreviewArtworkKind.photo,
    credit: null,
  );
}

/// Only the internal review build can look up an image by a bundled ID.
/// Server-authorized previews never load remote product images.
final storePreviewImageProvider =
    Provider<StorePreviewArtwork? Function(String)>(
      (ref) => storeReviewAvailable ? storeReviewAmazonArtworkFor : (_) => null,
    );

// Parse the pack before punctuation is stripped and "12 kg" becomes a
// single-bag weight. Match the composition printed on the product, not its sum.
final _packPattern = RegExp(
  r'\b(\d+(?:[.,]\d+)?)\s*(?:kg)?\s*\+\s*(\d+(?:[.,]\d+)?)\s*(?:kg)?\b',
  caseSensitive: false,
);

(String, String)? _packWeights(String value) {
  final match = _packPattern.firstMatch(value);
  if (match == null) return null;
  return (match[1]!.replaceAll(',', '.'), match[2]!.replaceAll(',', '.'));
}

List<StoreProduct> filterStoreProducts(
  List<StoreProduct> source, {
  required String species,
  String? age,
  String? size,
  Set<String> brands = const {},
  bool descending = false,
  String query = '',
  String? flavor,
  double? weightKg,
}) {
  final pack = _packWeights(query);
  final search = _storeSearchText(query.replaceFirst(_packPattern, ' '));
  final weightPattern = RegExp(r'\b(\d+(?:\.\d+)?) *(kg|g)\b');
  final searchWeights = weightPattern
      .allMatches(search)
      .map((match) => double.parse(match[1]!) / (match[2] == 'g' ? 1000 : 1))
      .toList();
  final terms = search
      .replaceAll(weightPattern, ' ')
      .split(' ')
      .where((word) => word.isNotEmpty)
      .toList();
  final result = source
      .where(
        (item) =>
            item.species == species &&
            (age == null ||
                item.age == age ||
                item.age == storeAllLifeStages) &&
            (size == null || item.size == size || item.sizes.contains(size)) &&
            (brands.isEmpty || brands.contains(item.brand)) &&
            (flavor == null || item.flavor == flavor) &&
            (weightKg == null || item.weightKg == weightKg) &&
            (pack == null || _matchesPack(item, pack)) &&
            searchWeights.every((weight) => weight == item.weightKg) &&
            (terms.isEmpty || _matchesStoreQuery(item, terms)),
      )
      .toList();
  result.sort((a, b) {
    final order = a.weightKg.compareTo(b.weightKg) * (descending ? -1 : 1);
    if (order != 0) return order;
    final editorial = a.position.compareTo(b.position);
    return editorial == 0 ? a.id.compareTo(b.id) : editorial;
  });
  return result;
}

bool _matchesPack(StoreProduct item, (String, String) pack) {
  if (item.asin == null) return _packWeights(item.name) == pack;
  return item.packKg.length == 2 &&
      item.packKg[0] == double.tryParse(pack.$1) &&
      item.packKg[1] == double.tryParse(pack.$2);
}

class StoreProductGroup {
  const StoreProductGroup._(this.id, this.name, this.variants);

  final String id, name;
  final List<StoreProduct> variants;
  StoreProduct get primary => variants.first;
}

/// Accepts variants already filtered and ordered by presentation. Older catalog
/// rows without complete grouping metadata retain their individual cards.
List<StoreProductGroup> groupStoreProducts(List<StoreProduct> products) {
  final groups =
      <
        (String, String, String, String, String, String, String),
        List<StoreProduct>
      >{};
  for (final product in products) {
    final hasFamily = product.familyId != null && product.familyName != null;
    final key = (
      hasFamily ? 'family' : 'product',
      hasFamily ? product.familyId! : product.id,
      hasFamily ? product.familyName! : product.name,
      product.species,
      product.brand,
      product.age,
      product.merchantName,
    );
    (groups[key] ??= []).add(product);
  }
  return [
    for (final entry in groups.entries)
      StoreProductGroup._(
        entry.value.first.id,
        entry.key.$3,
        List.unmodifiable(entry.value),
      ),
  ];
}

String storeWeightLabel(double kg) => kg < 1
    ? '${(kg * 1000).round()} g'
    : '${kg.toString().replaceFirst(RegExp(r'\.0$'), '')} kg';

bool _matchesStoreQuery(StoreProduct product, Iterable<String> terms) {
  final weight = storeWeightLabel(product.weightKg);
  final grams = '${(product.weightKg * 1000).round()} g';
  final text = _storeSearchText(
    '${product.brand} ${product.name} ${product.familyName ?? ''} '
    '${product.searchAlias ?? ''} ${product.presentation ?? ''} '
    '${product.flavor ?? ''} $weight ${weight.replaceAll(' ', '')} '
    '$grams ${grams.replaceAll(' ', '')}',
  );
  return terms.every(text.contains);
}

String _storeSearchText(String value) {
  const accents = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };
  return value
      .toLowerCase()
      .replaceAllMapped(RegExp('[áéíóúüñ]'), (match) => accents[match[0]]!)
      .replaceAllMapped(RegExp(r'(\d),(?=\d)'), (match) => '${match[1]}.')
      .replaceAll(RegExp(r'[^a-z0-9.]+'), ' ')
      .trim();
}
