part of 'store_repository.dart';

/// Decode one complete revision. Never combine commercial, legacy or TEST data.
StoreCatalog _commercialCatalog(Map<String, dynamic> data) {
  try {
    if (data['contract'] != 2 || data['contract'] is! int) {
      throw const UnsupportedStoreContract();
    }
    final enabled = data['enabled'] as bool;
    final revision = data['revision'] as int;
    if (revision < 0 ||
        data['amazon_product_links'] != true ||
        data['preview'] == true) {
      throw const FormatException('Catálogo comercial inválido');
    }

    final keys = <String>{};
    final asins = <String>{};
    void checkRow(Map<String, dynamic> row) {
      final key = row['id'] as String;
      final asin = row['asin'] as String;
      if (!_catalogKey.hasMatch(key) ||
          !_catalogAsin.hasMatch(asin) ||
          !keys.add(key) ||
          !asins.add(asin) ||
          row['position'] is! int ||
          (row['position'] as int) < 0 ||
          (row['position'] as int) > 999999 ||
          (row['name'] as String).trim().isEmpty ||
          (row['brand'] as String).trim().isEmpty ||
          (row['presentation'] as String).trim().isEmpty ||
          (row['image_url'] as String).contains('%') ||
          StoreReviewAmazonListing.imageUriFor(row['image_url'] as String) ==
              null) {
        throw const FormatException('Artículo de Tienda inválido');
      }
    }

    final items = data['items'] as List;
    final kits = data['kit_items'] as List;
    final products = <StoreProduct>[];
    final kitItems = <StoreKitItem>[];
    if (enabled) {
      for (final row in items.cast<Map<String, dynamic>>()) {
        checkRow(row);
        final product = StoreProduct.fromJson(row, commercial: true);
        final sizes = (row['sizes'] as List).cast<String>();
        if (!_storeSpecies.contains(product.species) ||
            !_storeAges.contains(product.age) ||
            !_storeSizes.contains(product.size) ||
            !sizes.every(_storeSizes.contains) ||
            sizes.length != sizes.toSet().length ||
            (sizes.isNotEmpty && !sizes.contains(product.size)) ||
            product.merchantName.trim().isEmpty ||
            !product.weightKg.isFinite ||
            product.weightKg <= 0 ||
            product.weightKg > 1000 ||
            row['pack_kg'] is! List ||
            !_matchesTotal(product) ||
            [
              'family_id',
              'family_name',
              'flavor',
              'search_alias',
            ].any((field) => row[field] != null && row[field] is! String) ||
            (product.familyId == null) != (product.familyName == null) ||
            (product.familyId != null &&
                !_catalogKey.hasMatch(product.familyId!))) {
          throw const FormatException('Presentación de alimento inválida');
        }
        products.add(product);
      }
      for (final row in kits.cast<Map<String, dynamic>>()) {
        checkRow(row);
        final species = (row['species'] as List).cast<String>();
        if (species.isEmpty ||
            !species.every(_storeSpecies.contains) ||
            species.length != species.toSet().length) {
          throw const FormatException('Especie de kit inválida');
        }
        kitItems.add(
          StoreKitItem(
            id: row['id'] as String,
            name: row['name'] as String,
            brand: row['brand'] as String,
            presentation: row['presentation'] as String,
            species: Set.unmodifiable(species),
            position: row['position'] as int,
            listing: StoreReviewAmazonListing.remote(
              row['asin'] as String,
              row['image_url'] as String,
            ),
          ),
        );
      }
      kitItems.sort((a, b) {
        final order = a.position.compareTo(b.position);
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
    }
    return StoreCatalog(
      revision: revision,
      enabled: enabled,
      products: List.unmodifiable(products),
      kitItems: List.unmodifiable(kitItems),
      amazonProductLinks: enabled,
      externalLinksEnabled: enabled,
    );
  } on TypeError {
    throw const FormatException('La respuesta de Tienda está incompleta');
  }
}

class UnsupportedStoreContract implements Exception {
  const UnsupportedStoreContract();
}

final _catalogKey = RegExp(r'^[A-Za-z0-9_-]{1,100}$');
final _catalogAsin = RegExp(r'^[A-Z0-9]{10}$');
const _storeSpecies = {'dog', 'cat'};
const _storeSizes = {'small', 'medium', 'large'};
const _storeAges = {'puppy', 'adult', 'senior', storeAllLifeStages};

bool _matchesTotal(StoreProduct product) {
  final packs = product.packKg;
  if (packs.isEmpty) return true;
  if (packs.length != 2 || packs.any((kg) => !kg.isFinite || kg <= 0)) {
    return false;
  }
  final sum = packs.fold<double>(0, (a, b) => a + b);
  return (sum - product.weightKg).abs() < 0.000001;
}
