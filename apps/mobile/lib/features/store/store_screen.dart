import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_tokens.dart';
import '../../core/donor_canvas.dart';
import '../../core/donor_notification_button.dart';
import '../../core/measurement.dart';
import '../../core/navigation.dart';
import '../../core/warm_filter_dialog.dart';
import 'store_growth.dart';
import 'store_kit_item.dart';

export 'store_growth.dart' show StoreEntrySource;
import 'store_repository.dart';
import 'store_review_amazon_listings.dart';

const _storeBorder = Color(0xffeaded3);
const _amazonAffiliateLinkLabel = 'Enlace de afiliado';
const _amazonCommission =
    'Como afiliado de Amazon, DopMi recibe comisiones por compras elegibles.';
const _amazonCommissionUse =
    'Mismas que ayudan al mantenimiento de la app y promoción de las mascotas en busca de un hogar.';

/// Gate for every navigation entry/banner. This does not authorize the route:
/// StoreScreen and the link RPC independently enforce current availability.
class StoreEntry extends ConsumerWidget {
  const StoreEntry.visible({
    super.key,
    required this.child,
    this.publicOnly = false,
  });
  final Widget child;
  final bool publicOnly;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(storeActorProvider).asData;
    final state = ref.watch(storeCatalogProvider);
    final sameActor =
        account != null &&
        ref.watch(storeRepositoryProvider).userId == account.value;
    return state.when(
      // Keep a mounted promotion through a commercial refresh so its
      // impression cannot be counted again. Account changes still reload.
      skipLoadingOnRefresh:
          sameActor &&
          account.value != null &&
          state.asData?.value.revision != null,
      skipLoadingOnReload: false,
      data: (catalog) =>
          sameActor &&
              catalog.enabled &&
              (!publicOnly || (!catalog.preview && catalog.amazonProductLinks))
          ? child
          : const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      loading: () => const SizedBox.shrink(),
    );
  }
}

MeasurementController? _readStoreMeasurement(WidgetRef ref) {
  try {
    return ref.read(measurementControllerProvider);
  } catch (_) {
    // Measurement is optional; the Store remains usable without its controller.
    return null;
  }
}

/// Observe only the portion of a real promotion visible on the active route.
class StoreExposure extends ConsumerStatefulWidget {
  const StoreExposure({
    super.key,
    required StoreEntrySource this.source,
    required this.child,
  }) : onVisible = null;
  const StoreExposure.viewport({
    super.key,
    required bool Function() this.onVisible,
    required this.child,
  }) : source = null;
  final StoreEntrySource? source;
  final bool Function()? onVisible;
  final Widget child;

  @override
  ConsumerState<StoreExposure> createState() => _StoreExposureState();
}

class _StoreExposureState extends ConsumerState<StoreExposure> {
  ScrollPosition? scrollPosition;
  AppLifecycleListener? lifecycle;
  String? observedActor;
  bool scheduled = false;
  bool observed = false;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: schedule);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != scrollPosition) {
      scrollPosition?.removeListener(schedule);
      scrollPosition = position;
      scrollPosition?.addListener(schedule);
    }
    schedule();
  }

  void schedule() {
    if (scheduled) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduled = false;
      if (!mounted) return;
      final host = DopmiNavigationHost.maybeOf(context);
      if (ModalRoute.isCurrentOf(context) != true ||
          (host != null &&
              (!host.routeIsCurrent ||
                  !host.containsActiveNavigator(context))) ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final box = context.findRenderObject();
      final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final visible = viewport is RenderBox && viewport.hasSize
          ? viewport.localToGlobal(Offset.zero) & viewport.size
          : Offset.zero & MediaQuery.sizeOf(context);
      final bounds = box.localToGlobal(Offset.zero) & box.size;
      if (!visible.overlaps(bounds) || bounds.isEmpty) return;
      final onVisible = widget.onVisible;
      if (onVisible != null) {
        if (!observed) observed = onVisible();
        return;
      }
      final actor = ref.read(storeActorProvider).asData?.value;
      final catalog = ref.read(storeCatalogProvider).asData?.value;
      final measurement = _readStoreMeasurement(ref);
      if (actor == null ||
          observedActor == actor ||
          measurement?.ownerId != actor ||
          catalog == null ||
          !catalog.enabled ||
          catalog.preview ||
          !catalog.amazonProductLinks) {
        return;
      }
      observedActor = actor;
      StoreGrowthVisit.start(
        actor: actor,
        measurement: measurement!,
        context: {
          'store_mode': storeGrowthMode(ref),
          'store_surface': widget.source!.wire,
        },
      )?.event('promotion');
    });
  }

  @override
  void dispose() {
    scrollPosition?.removeListener(schedule);
    lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    try {
      ref.watch(measurementControllerProvider);
    } catch (_) {
      // A missing optional controller must leave the promotion usable.
    }
    schedule();
    return widget.child;
  }
}

const storeApprovalLocation = '/store/from-approval';

class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({super.key, this.navigation, this.entrySource});
  final Widget? navigation;
  final StoreEntrySource? entrySource;
  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  String? selectionScope;
  String? viewedBy;
  bool wasOnstage = false;
  StoreGrowthVisit? growthVisit;
  Map<String, Object> storeContext = const {};
  _StoreSelection selection = _StoreSelection();

  late final AppLifecycleListener lifecycle;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  bool get catalogVisible {
    final host = DopmiNavigationHost.maybeOf(context);
    return (host == null ||
            (host.containsActiveNavigator(context) && host.routeIsCurrent)) &&
        ModalRoute.isCurrentOf(context) == true &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  void observeCatalog(String? actor, StoreCatalog catalog) {
    if (actor == null ||
        actor == viewedBy ||
        catalog.preview ||
        !catalog.amazonProductLinks ||
        (catalog.products.isEmpty && catalog.kitItems.isEmpty) ||
        !catalogVisible) {
      return;
    }

    // Listen for restoration of the current account's existing preference.
    // A visible visit with a resolved OFF preference is consumed without sending.
    final MeasurementController? restored;
    try {
      restored = ref.watch(measurementControllerProvider);
    } catch (_) {
      return;
    }
    final measurement = restored;
    if (measurement == null || measurement.ownerId != actor) return;
    final consent = measurement.analyticsConsentCurrent;
    final revision = measurement.analyticsRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          viewedBy == actor ||
          !catalogVisible ||
          ref.read(storeRepositoryProvider).userId != actor ||
          !identical(ref.read(storeCatalogProvider).asData?.value, catalog)) {
        return;
      }
      if (measurement.ownerId != actor) return;
      viewedBy = actor;
      growthVisit = null;
      if (consent &&
          measurement.analyticsConsentCurrent &&
          measurement.analyticsRevision == revision) {
        final mode = storeGrowthMode(ref);
        final entry =
            widget.entrySource ??
            (mode == 'adopter'
                ? StoreEntrySource.adopterTab
                : StoreEntrySource.unknown);
        storeContext =
            mode == 'unknown' &&
                measurement.currentAnalyticsGrant(actor) == null
            ? const {}
            : {'store_mode': mode, 'store_surface': entry.wire};
        growthVisit = StoreGrowthVisit.start(
          actor: actor,
          measurement: measurement,
          context: storeContext,
        )?..event('catalog');
        unawaited(
          measurement.event(
            FirebaseProductAnalytics.storeCatalogViewed,
            parameters: storeContext.isEmpty ? null : storeContext,
          ),
        );
        if (widget.entrySource == StoreEntrySource.approvalNotice) {
          unawaited(
            measurement.event(
              FirebaseProductAnalytics.approvalCatalogViewed,
              parameters: storeContext.isEmpty ? null : storeContext,
            ),
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final approvalRouter = widget.entrySource == StoreEntrySource.approvalNotice
        ? GoRouter.maybeOf(context)
        : null;
    final actorState = ref.watch(storeActorProvider);
    final actor = actorState.asData?.value;
    final currentShell = DopmiNavigationHost.maybeOf(context);
    if (currentShell != null &&
        !currentShell.containsActiveNavigator(context)) {
      viewedBy = null;
    }
    if (viewedBy != actor) {
      growthVisit = null;
      storeContext = const {};
    }
    final catalog = ref.watch(storeCatalogProvider);
    final resolved = catalog.asData?.value;
    final actorCurrent =
        resolved != null &&
        actorState.hasValue &&
        ref.watch(storeRepositoryProvider).userId == actor;
    final host = DopmiNavigationHost.maybeOf(context);
    // The tab or a banner may have fetched the catalog before entry.
    final onstage = host == null || host.containsActiveNavigator(context);
    if (onstage &&
        !wasOnstage &&
        resolved?.revision != null &&
        !catalog.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            ref.read(storeRepositoryProvider).userId == actor &&
            !ref.read(storeCatalogProvider).isLoading) {
          ref.invalidate(storeCatalogProvider);
        }
      });
    }
    wasOnstage = onstage;
    if ((host != null && !host.containsActiveNavigator(context)) ||
        (actorState.hasValue && actor != viewedBy)) {
      viewedBy = null;
    }
    if (resolved != null) {
      final scope = '$actor:${resolved.preview}';
      if (selectionScope != scope) {
        selectionScope = scope;
        selection = _StoreSelection();
      }
    }
    return Scaffold(
      backgroundColor: Colors.white,
      bottomNavigationBar: widget.navigation,
      body: DonorCanvas(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                child: Row(
                  children: [
                    if (approvalRouter != null && approvalRouter.canPop())
                      BackButton(onPressed: () => approvalRouter.pop()),
                    SvgPicture.asset(
                      'assets/profile/logo-paw-naranja.svg',
                      width: 40,
                      height: 40,
                      semanticsLabel: 'Dopmi',
                    ),
                    const Spacer(),
                    if (resolved?.revision != null && actorCurrent)
                      IconButton(
                        tooltip:
                            'Actualizar catálogo · Revisión ${resolved.revision}',
                        onPressed: catalog.isLoading
                            ? null
                            : () => ref.invalidate(storeCatalogProvider),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    const DonorNotificationButton(),
                  ],
                ),
              ),
              if (resolved != null && resolved.enabled && actorCurrent)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 18, 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      header: true,
                      child: Text(
                        resolved.preview
                            ? 'Vista previa de Tienda'
                            : 'Tienda DopMi',
                        style: const TextStyle(
                          fontFamily: DopmiTokens.bodyFont,
                          fontSize: 28,
                          height: 1.1,
                          fontWeight: FontWeight.w600,
                          color: DopmiTokens.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: catalog.when(
                  skipLoadingOnRefresh:
                      actorCurrent && resolved.revision != null,
                  skipLoadingOnReload: false,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(switch (error) {
                            UnsupportedStoreContract() => 'Esta versión de Dopmi no es compatible con el catálogo. Busca una actualización.',
                            FormatException() => 'No pudimos validar los datos de la Tienda. Intenta de nuevo.',
                            _ => 'No pudimos cargar la Tienda. Revisa tu conexión e intenta de nuevo.',
                          }, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () =>
                                ref.invalidate(storeCatalogProvider),
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  data: (value) {
                    if (value.enabled && actorCurrent) {
                      if (value.revision != null &&
                          value.products.isEmpty &&
                          value.kitItems.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Por ahora no hay artículos publicados.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      observeCatalog(actor, value);
                      return _StoreContent(
                        key: ValueKey(
                          '$actor:${value.preview}:${value.revision}',
                        ),
                        catalog: value,
                        actor: actor,
                        selection: selection,
                        navigation: widget.navigation,
                        growth: () => growthVisit,
                        growthContext: () => storeContext,
                        fromApproval:
                            widget.entrySource ==
                            StoreEntrySource.approvalNotice,
                      );
                    }
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'La Tienda Dopmi todavía no está disponible.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const storeAgeLabels = {
  'puppy': 'Cachorro',
  'adult': 'Adulto',
  'senior': 'Senior',
};
const _storeCatAgeLabels = {
  'puppy': 'Gatito',
  'adult': 'Adulto',
  'senior': 'Senior',
};
const storeSizeLabels = {
  'small': 'Chico',
  'medium': 'Mediano',
  'large': 'Grande',
};

bool _hasStoreFamily(StoreProductGroup group) =>
    group.primary.familyId != null && group.primary.familyName != null;

class _StoreSelection {
  String species = 'dog';
  String query = '';
  String? age, size, flavor;
  double? weightKg;
  Set<String> brands = {};
  double offset = 0;
}

class _StoreContent extends ConsumerStatefulWidget {
  const _StoreContent({
    super.key,
    required this.catalog,
    required this.actor,
    required this.selection,
    required this.navigation,
    required this.fromApproval,
    required this.growth,
    required this.growthContext,
  });
  final StoreGrowthVisit? Function() growth;
  final Map<String, Object> Function() growthContext;
  final StoreCatalog catalog;
  final String? actor;
  final _StoreSelection selection;
  final Widget? navigation;
  final bool fromApproval;
  @override
  ConsumerState<_StoreContent> createState() => _StoreContentState();
}

class _StoreContentState extends ConsumerState<_StoreContent> {
  late final ScrollController scroll;
  late final TextEditingController search;
  ModalRoute<Object?>? catalogOverlay;
  String get species => widget.selection.species;
  set species(String value) => widget.selection.species = value;
  String? get age => widget.selection.age;
  set age(String? value) => widget.selection.age = value;
  String? get size => widget.selection.size;
  set size(String? value) => widget.selection.size = value;
  String? get flavor => widget.selection.flavor;
  set flavor(String? value) => widget.selection.flavor = value;
  double? get weightKg => widget.selection.weightKg;
  set weightKg(double? value) => widget.selection.weightKg = value;
  Set<String> get brands => widget.selection.brands;
  set brands(Set<String> value) => widget.selection.brands = value;
  String? opening;
  String? emptyVisit;
  String? recoveredVisit;

  bool observeEmptyState() {
    final visit = widget.growth();
    if (visit == null || !visit.current) return false;
    if (visit.visit != emptyVisit) {
      emptyVisit = visit.visit;
      visit.event('empty_results');
    }
    return true;
  }

  bool observeKitProduct(String id) {
    final visit = widget.growth();
    if (visit == null || !visit.current) return false;
    recordProduct('product', id, visit: visit);
    recordProduct('presentation', id, visit: visit);
    return true;
  }

  void clearStoreFilters() {
    search.clear();
    setState(() {
      widget.selection.query = '';
      age = null;
      size = null;
      flavor = null;
      weightKg = null;
      brands = {};
    });
  }

  void recordProduct(
    String stage,
    String id, {
    String? asin,
    StoreGrowthVisit? visit,
    String? attempt,
  }) {
    final item = widget.catalog.products
        .where((item) => item.id == id)
        .firstOrNull;
    final kit = widget.catalog.kitItems
        .where((item) => item.id == id)
        .firstOrNull;
    (visit ?? widget.growth())?.event(
      stage,
      product: item?.familyId ?? id,
      category: item?.species ?? (kit == null ? null : 'kit'),
      asin: asin ?? widget.catalog.asinOf(id) ?? kit?.listing.asin,
      attempt: attempt,
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.catalog.revision != null) {
      final available = widget.catalog.products.where(
        (p) => p.species == species,
      );
      brands = brands.intersection(available.map((p) => p.brand).toSet());
      if (!available.any((p) => p.flavor == flavor)) flavor = null;
      if (!available.any((p) => p.weightKg == weightKg)) weightKg = null;
    }
    search = TextEditingController(text: widget.selection.query);
    scroll = ScrollController(
      initialScrollOffset: widget.selection.offset,
      keepScrollOffset: false,
    );
    scroll.addListener(() => widget.selection.offset = scroll.offset);
  }

  @override
  void dispose() {
    removeCatalogRoute(catalogOverlay);
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void removeCatalogRoute(ModalRoute<Object?>? route) {
    // Remove only the route owned by this catalog after the navigator frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route != null && route.isActive) {
        route.navigator?.removeRoute(route);
      }
    });
  }

  bool canOpenProduct(
    String productId,
    StoreCatalog catalog,
    BuildContext feedbackContext,
  ) {
    if (!mounted ||
        !feedbackContext.mounted ||
        ModalRoute.of(feedbackContext)?.isCurrent != true ||
        !catalog.enabled ||
        (catalog.preview && !catalog.externalLinksEnabled)) {
      return false;
    }
    final actor = ref.read(storeActorProvider).asData;
    return actor != null &&
        actor.value == widget.actor &&
        ref.read(storeRepositoryProvider).userId == widget.actor &&
        identical(ref.read(storeCatalogProvider).asData?.value, catalog) &&
        (catalog.products.any((product) => product.id == productId) ||
            catalog.kitItems.any((item) => item.id == productId));
  }

  Future<void> openProduct(
    String productId,
    BuildContext feedbackContext,
  ) async {
    final catalog = widget.catalog;
    final actor = widget.actor;
    if (opening != null ||
        !canOpenProduct(productId, catalog, feedbackContext)) {
      return;
    }
    setState(() => opening = productId);
    final visit = widget.growth();
    final attempt = visit == null ? null : StoreGrowthVisit.newAttempt();
    if (visit != null) {
      recordProduct('intent', productId, visit: visit, attempt: attempt);
    }
    try {
      final measurement = catalog.amazonProductLinks && !catalog.preview
          ? _readStoreMeasurement(ref)
          : null;
      final recordOutbound = measurement?.prepareAmazonStoreOutbound(
        actor,
        fromApproval: widget.fromApproval,
        storeContext: widget.growthContext(),
      );
      final repository = ref.read(storeRepositoryProvider);
      if (catalog.revision != null &&
          ref.read(storeCatalogProvider).isLoading) {
        // A tap during refresh is bound to the still-visible selection.
        // Never transfer it to a different actor, revision or presentation.
        final current = await ref.read(storeCatalogProvider.future);
        if (!mounted ||
            !feedbackContext.mounted ||
            !identical(current, catalog) ||
            ref.read(storeCatalogProvider).isLoading ||
            !canOpenProduct(productId, catalog, feedbackContext)) {
          return;
        }
      }
      final link = await repository.productLink(productId);
      if (!mounted ||
          !feedbackContext.mounted ||
          !canOpenProduct(productId, catalog, feedbackContext) ||
          repository.userId != widget.actor) {
        return;
      }
      if (link == null && catalog.revision != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'El catálogo cambió o esta presentación se retiró. Actualizamos la Tienda.',
            ),
          ),
        );
        ref.invalidate(storeCatalogProvider);
        return;
      }
      if (link == null) throw StateError('not available');
      final opened = await ref.read(storeLinkOpenerProvider)(link);
      if (!opened) throw StateError('not opened');
      final acceptedAsin = StoreReviewAmazonListing.asinForProductUri(link);
      if (visit != null && acceptedAsin != null) {
        recordProduct(
          'accepted',
          productId,
          asin: acceptedAsin,
          visit: visit,
          attempt: attempt,
        );
      }
      if (recordOutbound != null &&
          mounted &&
          repository.userId == actor &&
          identical(_readStoreMeasurement(ref), measurement)) {
        if (acceptedAsin != null) recordOutbound(acceptedAsin);
      }
      // Returning from the merchant is not a purchase confirmation.
    } catch (error) {
      if (visit != null && mounted) {
        recordProduct('failed', productId, visit: visit, attempt: attempt);
      }
      if (feedbackContext.mounted &&
          canOpenProduct(productId, catalog, feedbackContext)) {
        ScaffoldMessenger.of(feedbackContext).showSnackBar(
          SnackBar(
            content: Text(
              catalog.revision == null
                  ? 'No pudimos abrir el comercio. El producto puede haber dejado de estar disponible. Intenta de nuevo.'
                  : error is StoreLinkSuperseded
                  ? 'Se actualizó la Tienda. Toca de nuevo para abrir Amazon.'
                  : error is FormatException
                  ? 'El enlace no corresponde a la presentación elegida. No se abrió Amazon.'
                  : 'No pudimos verificar o abrir Amazon. Revisa tu conexión e intenta de nuevo.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => opening = null);
    }
  }

  Future<T?> showCatalogOverlay<T>(
    ModalRoute<T> route, {
    bool rootNavigator = true,
  }) async {
    if (catalogOverlay != null || !widget.catalog.enabled) return null;
    FocusScope.of(context).unfocus();
    catalogOverlay = route;
    try {
      return await Navigator.of(
        context,
        rootNavigator: rootNavigator,
      ).push(route);
    } finally {
      if (identical(catalogOverlay, route)) catalogOverlay = null;
    }
  }

  MaterialPageRoute<void> catalogPage(Widget page) {
    final catalog = widget.catalog;
    final actor = widget.actor;
    return MaterialPageRoute<void>(
      builder: (context) => Consumer(
        builder: (context, ref, child) {
          // Observe access in the visible route, even if the catalog is offstage.
          final currentActor = ref.watch(storeActorProvider).asData;
          final currentCatalog = ref.watch(storeCatalogProvider).asData?.value;
          final host = DopmiNavigationHost.maybeOf(context);
          if ((host != null && !host.containsActiveNavigator(context)) ||
              currentActor == null ||
              currentActor.value != actor ||
              ref.watch(storeRepositoryProvider).userId != actor ||
              !identical(currentCatalog, catalog) ||
              !catalog.enabled) {
            removeCatalogRoute(catalogOverlay);
            return Scaffold(
              appBar: AppBar(),
              body: const Center(
                child: Text('La ficha dejó de estar disponible.'),
              ),
            );
          }
          return child!;
        },
        child: page,
      ),
    );
  }

  Future<void> showCatalogPage(Widget page) async {
    await showCatalogOverlay(catalogPage(page), rootNavigator: false);
  }

  Future<void> showProductOptions(StoreProductGroup group) {
    final catalog = widget.catalog;
    if (catalogOverlay != null || !catalog.enabled) return Future.value();
    return showCatalogPage(
      _StoreProductDetail(
        navigation: widget.navigation,
        group: group,
        initialProduct: catalog.preview || catalog.amazonProductLinks
            ? _selectStorePreviewArtwork(
                group.primary,
                group.variants.skip(1),
                ref.read(storePreviewImageProvider),
              ).product
            : group.primary,
        preview: catalog.preview,
        canOpen: !catalog.preview || catalog.externalLinksEnabled,
        amazonProductLinks: catalog.amazonProductLinks,
        onOpen: openProduct,
        onPresented: (id) => recordProduct('product', id),
        onPresentation: (id) => recordProduct('presentation', id),
      ),
    );
  }

  Future<void> showFilters() async {
    if (catalogOverlay != null) return;
    final filterSpecies = species;
    String? draftAge = age, draftSize = size, draftFlavor = flavor;
    double? draftWeight = weightKg;
    final draftBrands = {...brands};
    final speciesProducts = widget.catalog.products.where(
      (item) => item.species == filterSpecies,
    );
    final availableBrands =
        speciesProducts.map((item) => item.brand).toSet().toList()..sort();
    final availableFlavors =
        speciesProducts
            .map((item) => item.flavor)
            .whereType<String>()
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final availableWeights =
        speciesProducts.map((item) => item.weightKg).toSet().toList()..sort();
    if (!availableFlavors.contains(draftFlavor)) draftFlavor = null;
    if (!availableWeights.contains(draftWeight)) draftWeight = null;
    final weightsByFlavor = <String, Set<double>>{};
    for (final item in speciesProducts) {
      final itemFlavor = item.flavor;
      if (itemFlavor != null) {
        weightsByFlavor.putIfAbsent(itemFlavor, () => {}).add(item.weightKg);
      }
    }
    final route = DialogRoute<bool>(
      context: context,
      barrierColor: const Color(0x29000000),
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          Widget choices(
            Map<String, String> labels,
            String? selected,
            ValueChanged<String?> select, {
            bool sizes = false,
          }) => LayoutBuilder(
            builder: (context, bounds) {
              final width = MediaQuery.textScalerOf(context).scale(14) > 21
                  ? bounds.maxWidth
                  : (bounds.maxWidth - 24) / 3;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: labels.entries
                    .map(
                      (entry) => SizedBox(
                        width: width,
                        child: _StoreFilterChoice(
                          label: entry.value,
                          selected: selected == entry.key,
                          sizeIcon: sizes
                              ? const {
                                  'small': 18.0,
                                  'medium': 24.0,
                                  'large': 30.0,
                                }[entry.key]
                              : null,
                          onPressed: () =>
                              select(selected == entry.key ? null : entry.key),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          );
          return WarmFilterDialog(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 361,
                maxHeight: MediaQuery.sizeOf(context).height * .88,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Filtros',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar filtros',
                          onPressed: () => Navigator.pop(context, false),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Edad',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    choices(
                      filterSpecies == 'cat'
                          ? _storeCatAgeLabels
                          : storeAgeLabels,
                      draftAge,
                      (value) => update(() => draftAge = value),
                    ),
                    if (filterSpecies == 'dog') ...[
                      const SizedBox(height: 20),
                      const Text(
                        'Tamaño de Raza',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      choices(
                        storeSizeLabels,
                        draftSize,
                        (value) => update(() => draftSize = value),
                        sizes: true,
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Text(
                      'Marca',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: availableBrands
                          .map(
                            (brand) => _StoreFilterChoice(
                              label: brand,
                              selected: draftBrands.contains(brand),
                              onPressed: () => update(
                                () => draftBrands.contains(brand)
                                    ? draftBrands.remove(brand)
                                    : draftBrands.add(brand),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    if (availableFlavors.isNotEmpty)
                      _StoreOptionSection(
                        title: 'Sabor',
                        options: [
                          for (final option in availableFlavors)
                            _StoreFilterChoice(
                              label: option,
                              selected: draftFlavor == option,
                              onPressed: () => update(() {
                                draftFlavor = draftFlavor == option
                                    ? null
                                    : option;
                                if (draftFlavor != null &&
                                    weightsByFlavor[draftFlavor]?.contains(
                                          draftWeight,
                                        ) !=
                                        true) {
                                  draftWeight = null;
                                }
                              }),
                            ),
                        ],
                      ),
                    if (availableWeights.length > 1)
                      _StoreOptionSection(
                        title: 'Presentación',
                        options: [
                          for (final option in availableWeights)
                            if (draftFlavor == null ||
                                weightsByFlavor[draftFlavor]?.contains(
                                      option,
                                    ) ==
                                    true)
                              _StoreFilterChoice(
                                label: storeWeightLabel(option),
                                selected: draftWeight == option,
                                onPressed: () => update(() {
                                  draftWeight = draftWeight == option
                                      ? null
                                      : option;
                                }),
                              ),
                        ],
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: DopmiTokens.orangeButton,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Aplicar filtros'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: DopmiTokens.ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        draftAge = null;
                        draftSize = null;
                        draftFlavor = null;
                        draftWeight = null;
                        draftBrands.clear();
                        Navigator.pop(context, true);
                      },
                      child: const Text('Limpiar filtros'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    final applied = await showCatalogOverlay(route);
    if (applied == true && mounted && widget.catalog.enabled) {
      setState(() {
        age = draftAge;
        if (filterSpecies == 'dog') size = draftSize;
        flavor = draftFlavor;
        weightKg = draftWeight;
        brands = draftBrands;
      });
    }
  }

  void selectSpecies(String value) {
    if (species == value) return;
    setState(() {
      species = value;
      brands = brands.intersection(
        widget.catalog.products
            .where((item) => item.species == value)
            .map((item) => item.brand)
            .toSet(),
      );
      flavor = null;
      weightKg = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final products = filterStoreProducts(
      widget.catalog.products,
      species: species,
      age: age,
      size: species == 'dog' ? size : null,
      brands: brands,
      query: widget.selection.query,
      flavor: flavor,
      weightKg: weightKg,
    );
    final groups = groupStoreProducts(products);
    final activeFilters =
        age != null ||
        (species == 'dog' && size != null) ||
        brands.isNotEmpty ||
        flavor != null ||
        weightKg != null;
    final visit = widget.growth();
    if (groups.isNotEmpty &&
        visit != null &&
        visit.visit == emptyVisit &&
        visit.visit != recoveredVisit) {
      recoveredVisit = visit.visit;
      visit.event('results_restored');
    }
    final kitItems = widget.catalog.kitItems
        .where((item) => item.species.contains(species))
        .toList(growable: false);
    final kitTitle = species == 'dog'
        ? 'Kit de adopción para perros'
        : 'Kit de adopción para gatos';
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StoreHero(
          key: const ValueKey('store-hero'),
          amazonProductLinks: widget.catalog.amazonProductLinks,
        ),
        const SizedBox(height: 10),
        if (!widget.catalog.amazonProductLinks) ...[
          _StoreCatalogNotice(
            preview: widget.catalog.preview,
            externalLinksEnabled: widget.catalog.externalLinksEnabled,
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final choice in const [('dog', 'Perros'), ('cat', 'Gatos')])
              Semantics(
                selected: species == choice.$1,
                button: true,
                child: TextButton(
                  key: ValueKey('store-species-${choice.$1}'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    backgroundColor: species == choice.$1
                        ? DopmiTokens.orangeButton
                        : Colors.white,
                    foregroundColor: species == choice.$1
                        ? Colors.white
                        : DopmiTokens.ink,
                    side: const BorderSide(color: Colors.transparent),
                    textStyle: const TextStyle(
                      fontFamily: DopmiTokens.bodyFont,
                      fontSize: 15,
                      height: 1.1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () => selectSpecies(choice.$1),
                  child: Text(choice.$2),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('store-search'),
                controller: search,
                textInputAction: TextInputAction.search,
                onChanged: (value) =>
                    setState(() => widget.selection.query = value),
                style: const TextStyle(fontSize: 15, color: DopmiTokens.ink),
                decoration: InputDecoration(
                  labelText: species == 'dog'
                      ? 'Buscar para perros'
                      : 'Buscar para gatos',
                  floatingLabelBehavior: FloatingLabelBehavior.never,
                  hintText: 'Nombre, marca, sabor o peso',
                  prefixIcon: const Icon(Icons.search_rounded, size: 21),
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpiar búsqueda',
                          onPressed: () {
                            search.clear();
                            setState(() => widget.selection.query = '');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: _storeBorder),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              tooltip: activeFilters ? 'Filtros activos' : 'Filtros',
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              style: IconButton.styleFrom(
                backgroundColor: activeFilters
                    ? const Color(0xffe2e6eb)
                    : const Color(0xffeceff3),
                side: const BorderSide(color: Color(0xffd8dde3)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: showFilters,
              icon: SvgPicture.asset(
                'assets/navigation/icon-filters.svg',
                width: 22,
                height: 22,
                colorFilter: ColorFilter.mode(
                  activeFilters
                      ? DopmiTokens.orangeButton
                      : const Color(0xff5c6570),
                  BlendMode.srcIn,
                ),
              ),
            ),
          ],
        ),
        if (kitItems.isNotEmpty) ...[
          const SizedBox(height: 14),
          _StoreKitEntry(
            title: kitTitle,
            onTap: () => showCatalogPage(
              _StoreKitScreen(
                navigation: widget.navigation,
                title: kitTitle,
                items: kitItems,
                canOpen:
                    !widget.catalog.preview ||
                    widget.catalog.externalLinksEnabled,
                onOpen: openProduct,
                onVisible: observeKitProduct,
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(
            species == 'dog' ? 'Alimento para perros' : 'Alimento para gatos',
            style: const TextStyle(
              fontFamily: DopmiTokens.bodyFont,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: DopmiTokens.ink,
            ),
          ),
        ),
      ],
    );
    return CustomScrollView(
      key: PageStorageKey(
        'store-scroll-${widget.actor}-${widget.catalog.preview}',
      ),
      controller: scroll,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
          sliver: SliverToBoxAdapter(child: header),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          sliver: groups.isEmpty
              ? SliverToBoxAdapter(
                  child: StoreExposure.viewport(
                    key: ValueKey(visit?.visit),
                    onVisible: observeEmptyState,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        children: [
                          const Text(
                            'No hay productos con estos filtros.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              color: DopmiTokens.muted,
                            ),
                          ),
                          if (activeFilters ||
                              widget.selection.query.isNotEmpty)
                            TextButton(
                              onPressed: clearStoreFilters,
                              child: const Text('Limpiar búsqueda y filtros'),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              : SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final columns =
                        MediaQuery.textScalerOf(context).scale(14) > 21 ||
                            constraints.crossAxisExtent < 280
                        ? 1
                        : 2;
                    final width =
                        (constraints.crossAxisExtent - (columns - 1) * 14) /
                        columns;
                    return SliverList.builder(
                      itemCount: (groups.length + columns - 1) ~/ columns,
                      itemBuilder: (context, row) {
                        final start = row * columns;
                        final cards = groups.skip(start).take(columns);
                        return Padding(
                          padding: EdgeInsets.only(top: row == 0 ? 0 : 14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final (index, group) in cards.indexed) ...[
                                if (index > 0) const SizedBox(width: 14),
                                SizedBox(
                                  key: ValueKey(group.id),
                                  width: width,
                                  child: _StoreCard(
                                    key: ValueKey('store-family-${group.id}'),
                                    group: group,
                                    useCatalogArtwork:
                                        widget.catalog.preview ||
                                        widget.catalog.amazonProductLinks,
                                    busy: group.variants.any(
                                      (variant) => opening == variant.id,
                                    ),
                                    onTap: opening == null
                                        ? () => showProductOptions(group)
                                        : null,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _StoreKitEntry extends StatelessWidget {
  const _StoreKitEntry({required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1f3a6d8c),
          blurRadius: 22,
          offset: Offset(0, 8),
        ),
      ],
    ),
    child: Material(
      color: DopmiTokens.sky,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0x243a6d8c)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('store-kit-entry'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xb8ffffff),
                child: SvgPicture.asset(
                  'assets/navigation/icon-shop.svg',
                  width: 20,
                  height: 20,
                  colorFilter: const ColorFilter.mode(
                    DopmiTokens.skyInk,
                    BlendMode.srcIn,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: DopmiTokens.skyInk,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: DopmiTokens.skyInk,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StoreKitScreen extends StatefulWidget {
  const _StoreKitScreen({
    required this.navigation,
    required this.title,
    required this.items,
    required this.canOpen,
    required this.onOpen,
    required this.onVisible,
  });

  final String title;
  final Widget? navigation;
  final List<StoreKitItem> items;
  final bool Function(String) onVisible;
  final bool canOpen;
  final Future<void> Function(String, BuildContext) onOpen;

  @override
  State<_StoreKitScreen> createState() => _StoreKitScreenState();
}

class _StoreKitScreenState extends State<_StoreKitScreen> {
  String? openingId;

  Future<void> openItem(String id) async {
    if (openingId != null || !widget.canOpen) return;
    setState(() => openingId = id);
    try {
      await widget.onOpen(id, context);
    } finally {
      if (mounted) setState(() => openingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('store-kit-screen'),
      backgroundColor: Colors.white,
      extendBody: true,
      bottomNavigationBar: widget.navigation,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 18, 10),
              child: Row(
                children: [
                  const BackButton(color: DopmiTokens.ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontFamily: DopmiTokens.bodyFont,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          color: DopmiTokens.ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: DopmiTokens.line),
            Expanded(
              child: DonorCanvas(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Builder(
                      builder: (context) {
                        final compact =
                            MediaQuery.sizeOf(context).width < 355 ||
                            MediaQuery.textScalerOf(context).scale(14) > 18;
                        final inset = compact ? 16.0 : 32.0;
                        return ListView(
                          padding: EdgeInsets.fromLTRB(
                            inset,
                            12,
                            inset,
                            MediaQuery.paddingOf(context).bottom + 24,
                          ),
                          children: [
                            const Text(
                              'Cada artículo se compra por separado.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                fontWeight: FontWeight.w700,
                                color: DopmiTokens.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              '$_amazonCommission\n$_amazonCommissionUse',
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.42,
                                color: DopmiTokens.muted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (final item in widget.items)
                              Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: StoreExposure.viewport(
                                  key: ValueKey(item.id),
                                  onVisible: () => widget.onVisible(item.id),
                                  child: _StoreKitCard(
                                    item: item,
                                    opening: openingId == item.id,
                                    onTap: widget.canOpen && openingId == null
                                        ? () => openItem(item.id)
                                        : null,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoreKitCard extends StatelessWidget {
  const _StoreKitCard({
    required this.item,
    required this.opening,
    required this.onTap,
  });

  final StoreKitItem item;
  final bool opening;
  final VoidCallback? onTap;

  // Shorten only the reviewed presentations. Keep future catalog edits intact.
  String get presentation => switch ((item.id, item.presentation)) {
    ('kit-dog-collar', 'Talla XCH · Cuello de 17 a 30 cm') => 'Talla XCH',
    ('kit-dog-leash', '1.60 m · Negra · 1 pieza') => '1.60 m',
    ('kit-dog-bowls', '2 platos antideslizantes de 18 cm') => '2 platos',
    _ => item.presentation,
  };

  @override
  Widget build(BuildContext context) {
    final image = item.imageUri;
    const missingImage = Center(
      child: Icon(Icons.image_not_supported_outlined, color: DopmiTokens.muted),
    );
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: DopmiTokens.line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final photoWidth = bounds.maxWidth * (largeText ? .24 : .33);
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: photoWidth,
                  child: image == null
                      ? missingImage
                      : Image.network(
                          storeAmazonImageAtSize(image, 240).toString(),
                          fit: BoxFit.contain,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => missingImage,
                        ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(photoWidth + 12, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        item.brand,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.2,
                          color: DopmiTokens.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: DopmiTokens.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        presentation,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.25,
                          color: DopmiTokens.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        hint: '${item.name}. $_amazonAffiliateLinkLabel',
                        child: OutlinedButton(
                          key: ValueKey('store-kit-amazon-${item.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            foregroundColor: DopmiTokens.orangeButton,
                            side: const BorderSide(color: DopmiTokens.line),
                            shape: const StadiumBorder(),
                            textStyle: const TextStyle(
                              fontFamily: DopmiTokens.bodyFont,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          onPressed: onTap,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  opening
                                      ? 'Abriendo Amazon México…'
                                      : 'Comprar ahora',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              if (!opening) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Compra en Amazon México',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.25,
                          color: DopmiTokens.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StoreHero extends StatelessWidget {
  const _StoreHero({super.key, required this.amazonProductLinks});
  final bool amazonProductLinks;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
      final photoWidth = largeText ? 0.0 : bounds.maxWidth * .42;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: DopmiTokens.saffronSoft,
          border: Border.all(color: const Color(0x0f46281d)),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1446281d),
              blurRadius: 22,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: Stack(
            children: [
              SizedBox(
                width: bounds.maxWidth - photoWidth,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 12, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          amazonProductLinks
                              ? 'El amor continúa en casa.'
                              : 'Lo esencial para su nueva casa',
                          style: const TextStyle(
                            fontFamily: DopmiTokens.bodyFont,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -.36,
                            height: 1.25,
                            color: DopmiTokens.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        amazonProductLinks
                            ? 'Desde su llegada hasta su cuidado diario, encuentra aquí lo que necesitas a través de Amazon MX.'
                            : 'Alimento para cada etapa.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: amazonProductLinks
                              ? FontWeight.normal
                              : FontWeight.w600,
                          height: 1.4,
                          color: DopmiTokens.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!largeText)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  width: photoWidth,
                  child: Image.asset(
                    'assets/welcome-pets.png',
                    fit: BoxFit.cover,
                    alignment: const Alignment(.24, 0),
                    excludeFromSemantics: true,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _StoreCatalogNotice extends StatelessWidget {
  const _StoreCatalogNotice({
    required this.preview,
    required this.externalLinksEnabled,
  });

  final bool preview;
  final bool externalLinksEnabled;

  static const _noticeStyle = TextStyle(
    fontFamily: DopmiTokens.bodyFont,
    fontSize: 12,
    height: 1.4,
    color: DopmiTokens.muted,
  );

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(top: 1, left: 2),
        child: Icon(
          Icons.info_outline_rounded,
          size: 17,
          color: DopmiTokens.muted,
        ),
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          preview
              ? 'Catálogo TEST. No permite compras reales. Imágenes de referencia.'
                    '${externalLinksEnabled ? ' Sólo abre destinos de prueba autorizados.' : ''}'
              : 'Compra y paga en el comercio. Dopmi puede recibir una comisión por compras que cumplan los requisitos.',
          style: _noticeStyle,
        ),
      ),
    ],
  );
}

class _StoreOptionSection extends StatelessWidget {
  const _StoreOptionSection({required this.title, required this.options});

  final String title;
  final List<Widget> options;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: DopmiTokens.bodyFont,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: DopmiTokens.ink,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: options),
      ],
    ),
  );
}

String _presentationLabel(StoreProduct item, {bool distinguish = false}) {
  final weight = storeWeightLabel(item.weightKg);
  final label = item.presentation;
  if (label != null && label != weight) {
    return label.contains(weight) ? label : '$label · $weight';
  }
  return distinguish ? '$weight · ${item.name}' : weight;
}

class _StoreProductDetail extends StatefulWidget {
  const _StoreProductDetail({
    required this.navigation,
    required this.group,
    required this.initialProduct,
    required this.preview,
    required this.canOpen,
    required this.amazonProductLinks,
    required this.onOpen,
    required this.onPresented,
    required this.onPresentation,
  });

  final void Function(String id) onPresented;
  final void Function(String id) onPresentation;
  final StoreProductGroup group;
  final Widget? navigation;
  final StoreProduct initialProduct;
  final bool preview;
  final bool canOpen;
  final bool amazonProductLinks;
  final Future<void> Function(String, BuildContext) onOpen;

  @override
  State<_StoreProductDetail> createState() => _StoreProductDetailState();
}

class _StoreProductDetailState extends State<_StoreProductDetail> {
  final variantsByFlavor = <String?, List<StoreProduct>>{};
  late StoreProduct selected;
  bool opening = false;

  @override
  void initState() {
    super.initState();
    for (final product in widget.group.variants) {
      variantsByFlavor.putIfAbsent(product.flavor, () => []).add(product);
    }
    selected = widget.initialProduct;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      widget.onPresented(selected.id);
      widget.onPresentation(selected.id);
    });
  }

  void selectPresentation(StoreProduct next) {
    if (next.id == selected.id) return;
    setState(() => selected = next);
    widget.onPresentation(next.id);
  }

  Future<void> openSelected() async {
    if (opening || !widget.canOpen) return;
    setState(() => opening = true);
    try {
      await widget.onOpen(selected.id, context);
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  void selectFlavor(String? option) {
    if (selected.flavor == option) return;
    final available = variantsByFlavor[option]!;
    final sameSize = available.where(
      (item) => item.weightKg == selected.weightKg,
    );
    final samePack = sameSize.where(
      (item) => listEquals(item.packKg, selected.packKg),
    );
    selectPresentation(
      samePack.firstOrNull ?? sameSize.firstOrNull ?? available.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final flavor = selected.flavor;
    final options = variantsByFlavor[flavor]!;
    final weights = <double>{};
    final sameWeight = options.any((option) => !weights.add(option.weightKg));
    final weight = _presentationLabel(selected, distinguish: sameWeight);
    final selection = flavor == null ? weight : '$flavor · $weight';
    final action = !widget.canOpen
        ? 'Salida de prueba no habilitada'
        : widget.amazonProductLinks
        ? 'Ver producto en Amazon México'
        : opening
        ? 'Abriendo comercio…'
        : widget.preview
        ? 'Abrir destino TEST'
        : 'Ver en ${selected.merchantName}';
    final compact =
        MediaQuery.sizeOf(context).width < 355 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    final inset = compact ? 18.0 : 32.0;
    return Scaffold(
      key: const ValueKey('store-product-detail'),
      backgroundColor: Colors.white,
      bottomNavigationBar: widget.navigation,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: DopmiTokens.ink,
        toolbarHeight: compact ? 76 : 68,
        leadingWidth: 68,
        centerTitle: true,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: DopmiTokens.line),
        ),
        leading: IconButton(
          tooltip: 'Cerrar opciones',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(
          widget.preview ? 'Vista previa TEST' : 'Tienda Dopmi',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: DopmiTokens.bodyFont,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: DonorCanvas(
        child: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(inset, 36, inset, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      selected.brand,
                      style: const TextStyle(
                        fontFamily: DopmiTokens.bodyFont,
                        fontSize: 13,
                        height: 1.3,
                        color: DopmiTokens.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      header: true,
                      child: Text(
                        widget.group.name,
                        style: const TextStyle(
                          fontFamily: DopmiTokens.bodyFont,
                          fontSize: 27,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.54,
                          height: 1.15,
                          color: DopmiTokens.ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: DopmiTokens.line),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(1),
                        child: _StoreProductArtwork(
                          product: selected,
                          useCatalogArtwork:
                              widget.preview || widget.amazonProductLinks,
                          detail: true,
                        ),
                      ),
                    ),
                    if (variantsByFlavor.keys.any((value) => value != null))
                      _StoreOptionSection(
                        title: 'Sabor',
                        options: [
                          for (final option in variantsByFlavor.keys)
                            _StoreProductChoice(
                              key: ValueKey('store-flavor-$option'),
                              label: option ?? 'Sin sabor especificado',
                              selected: flavor == option,
                              onPressed: opening
                                  ? null
                                  : () => selectFlavor(option),
                            ),
                        ],
                      ),
                    _StoreOptionSection(
                      title: 'Presentación',
                      options: [
                        for (final option in options)
                          _StoreProductChoice(
                            key: ValueKey('store-variant-${option.id}'),
                            label: _presentationLabel(
                              option,
                              distinguish: sameWeight,
                            ),
                            selected: selected.id == option.id,
                            onPressed: opening
                                ? null
                                : () => selectPresentation(option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Semantics(
                      key: const ValueKey('store-selected-variant'),
                      liveRegion: true,
                      value: selection,
                      hint: widget.amazonProductLinks
                          ? _amazonAffiliateLinkLabel
                          : null,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: DopmiTokens.ink,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontFamily: DopmiTokens.bodyFont,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: widget.canOpen && !opening
                            ? openSelected
                            : null,
                        child: Text(action, textAlign: TextAlign.center),
                      ),
                    ),
                    if (widget.amazonProductLinks) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Gracias por tu compra.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: DopmiTokens.bodyFont,
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: DopmiTokens.ink,
                        ),
                      ),
                      const Text(
                        '$_amazonCommission $_amazonCommissionUse',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: DopmiTokens.bodyFont,
                          fontSize: 10,
                          height: 1.5,
                          color: DopmiTokens.muted,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 5),
                      Text(
                        widget.preview
                            ? 'Catálogo TEST. No permite compras reales.'
                            : 'Consulta el precio y compra en ${selected.merchantName}.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: DopmiTokens.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreProductChoice extends StatelessWidget {
  const _StoreProductChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? DopmiTokens.orangeButton : DopmiTokens.ink,
        backgroundColor: selected ? const Color(0xfffffaee) : Colors.white,
        side: BorderSide(
          color: selected ? DopmiTokens.orange : DopmiTokens.line,
        ),
        shape: const StadiumBorder(),
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        textStyle: const TextStyle(
          fontFamily: DopmiTokens.bodyFont,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: onPressed,
      child: Text(label, textAlign: TextAlign.center),
    ),
  );
}

class _StoreFilterChoice extends StatelessWidget {
  const _StoreFilterChoice({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.sizeIcon,
  });
  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final double? sizeIcon;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? DopmiTokens.saffronSoft : Colors.white,
        foregroundColor: DopmiTokens.ink,
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        side: BorderSide(color: selected ? DopmiTokens.ink : DopmiTokens.line),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(sizeIcon == null ? 14 : 20),
        ),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (sizeIcon != null) ...[
            SizedBox(
              height: 30,
              child: Center(
                child: SvgPicture.asset(
                  'assets/profile/notif-pet.svg',
                  width: sizeIcon,
                  height: sizeIcon,
                  excludeFromSemantics: true,
                  colorFilter: ColorFilter.mode(
                    selected ? DopmiTokens.purple : DopmiTokens.ink,
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(label, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({
    super.key,
    required this.group,
    required this.busy,
    required this.onTap,
    required this.useCatalogArtwork,
  });
  final StoreProductGroup group;
  final bool busy;
  final VoidCallback? onTap;
  final bool useCatalogArtwork;
  @override
  Widget build(BuildContext context) {
    final product = group.primary;
    final ages = product.species == 'cat' ? _storeCatAgeLabels : storeAgeLabels;
    final ageLabel = product.age == storeAllLifeStages
        ? 'Todas las etapas'
        : ages[product.age] ?? product.age;
    final grouped = _hasStoreFamily(group);
    final flavors = group.variants
        .map((option) => option.flavor)
        .whereType<String>()
        .toSet();
    final flavorSummary = flavors.length > 3
        ? '${flavors.take(2).join(', ')} y ${flavors.length - 2} más'
        : flavors.join(', ');
    final presentationCount = group.variants.length == 1
        ? '1 variante'
        : '${group.variants.length} variantes';
    final action = busy
        ? 'Abriendo comercio…'
        : grouped
        ? 'Ver opciones'
        : 'Ver detalle';
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xffebebeb)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 9, 9, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StoreProductArtwork(
                product: product,
                useCatalogArtwork: useCatalogArtwork,
                artworkAlternatives: group.variants.skip(1),
              ),
              const SizedBox(height: 12),
              Text(
                product.brand,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: DopmiTokens.muted,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                group.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  height: 1.25,
                  color: DopmiTokens.ink,
                ),
              ),
              const SizedBox(height: 8),
              if (grouped && flavors.isNotEmpty) ...[
                Text(
                  flavorSummary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: DopmiTokens.muted,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    ageLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      color: DopmiTokens.muted,
                    ),
                  ),
                  Text(
                    grouped ? presentationCount : _presentationLabel(product),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: DopmiTokens.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              const Divider(height: 1, color: _storeBorder),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      action,
                      style: TextStyle(
                        color: onTap == null
                            ? DopmiTokens.muted
                            : DopmiTokens.orangeButton,
                        fontSize: 12,
                        fontWeight: onTap == null
                            ? FontWeight.w500
                            : FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: DopmiTokens.orangeButton,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

({StoreProduct product, StorePreviewArtwork? artwork})
_selectStorePreviewArtwork(
  StoreProduct primary,
  Iterable<StoreProduct> alternatives,
  StorePreviewArtwork? Function(String) getArtwork,
) {
  if (primary.asin != null) {
    // The exact image and presentation are an inseparable pair in contract 2.
    return (
      product: primary,
      artwork: StorePreviewArtwork(
        NetworkImage(primary.imageUrl),
        kind: StorePreviewArtworkKind.photo,
        credit: null,
      ),
    );
  }
  final primaryArtwork = getArtwork(primary.id);
  if (primaryArtwork?.kind == StorePreviewArtworkKind.photo) {
    return (product: primary, artwork: primaryArtwork);
  }
  for (final alternative in alternatives) {
    final artwork = getArtwork(alternative.id);
    if (artwork?.kind == StorePreviewArtworkKind.photo) {
      return (product: alternative, artwork: artwork);
    }
  }
  return (product: primary, artwork: primaryArtwork);
}

class _StoreProductArtwork extends ConsumerWidget {
  const _StoreProductArtwork({
    required this.product,
    required this.useCatalogArtwork,
    this.detail = false,
    this.artworkAlternatives = const [],
  });

  final StoreProduct product;
  final bool useCatalogArtwork;
  final bool detail;
  final Iterable<StoreProduct> artworkAlternatives;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (product: artworkProduct, artwork: previewArtwork) = useCatalogArtwork
        ? _selectStorePreviewArtwork(
            product,
            artworkAlternatives,
            ref.watch(storePreviewImageProvider),
          )
        : (product: product, artwork: null);
    final uri = Uri.tryParse(product.imageUrl);
    final catalogImage = previewArtwork?.image;
    final ImageProvider<Object>? image = useCatalogArtwork
        ? catalogImage is NetworkImage
              ? NetworkImage(
                  storeAmazonImageAtSize(
                    Uri.parse(catalogImage.url),
                    detail ? 768 : 480,
                  ).toString(),
                )
              : catalogImage
        : uri != null &&
              uri.scheme == 'https' &&
              uri.host.isNotEmpty &&
              uri.userInfo.isEmpty
        ? NetworkImage(uri.toString())
        : null;
    final credit = previewArtwork?.credit;
    final usesTemplate =
        previewArtwork?.kind == StorePreviewArtworkKind.template;
    return LayoutBuilder(
      builder: (context, bounds) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: detail
                ? (bounds.maxWidth * .69).clamp(170.0, 260.0).toDouble()
                : (bounds.maxWidth * .8).clamp(106.0, 164.0).toDouble(),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(detail ? 20 : 13),
              child: ColoredBox(
                color: detail ? Colors.white : const Color(0xfff5f5f5),
                child: image == null
                    ? const _StoreCategoryArtwork()
                    : usesTemplate
                    ? _StoreIllustratedPack(
                        key: ValueKey(
                          'store-product-illustration-${artworkProduct.id}',
                        ),
                        image: image,
                        product: artworkProduct,
                        detail: detail,
                      )
                    : Padding(
                        padding: EdgeInsets.all(detail ? 18 : 10),
                        child: Image(
                          key: ValueKey(
                            'store-product-image-${artworkProduct.id}',
                          ),
                          image: image,
                          fit: BoxFit.contain,
                          semanticLabel: detail
                              ? 'Empaque de ${artworkProduct.name}'
                              : null,
                          excludeFromSemantics: !detail,
                          frameBuilder:
                              useCatalogArtwork && image is NetworkImage
                              ? (_, child, frame, synchronous) =>
                                    synchronous || frame != null
                                    ? child
                                    : const Center(
                                        child: Icon(
                                          Icons.image_outlined,
                                          color: DopmiTokens.muted,
                                        ),
                                      )
                              : null,
                          errorBuilder: (_, _, _) =>
                              useCatalogArtwork && image is NetworkImage
                              ? const Center(
                                  child: Text('Imagen no disponible'),
                                )
                              : const _StoreCategoryArtwork(),
                        ),
                      ),
              ),
            ),
          ),
          if (credit != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                credit,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: detail ? 12 : 10,
                  height: 1.15,
                  color: DopmiTokens.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StoreIllustratedPack extends StatelessWidget {
  const _StoreIllustratedPack({
    super.key,
    required this.image,
    required this.product,
    required this.detail,
  });

  final ImageProvider<Object> image;
  final StoreProduct product;
  final bool detail;

  @override
  Widget build(BuildContext context) {
    final weight = storeWeightLabel(product.weightKg);
    final flavor = product.flavor;
    final color = switch (product.brand) {
      'Cat Chow' || 'Dog Chow' => const Color(0xff3f5c4d),
      'Nupec' || 'Purina ONE' => const Color(0xff325867),
      'Whiskas' || 'Royal Canin' => const Color(0xff673e56),
      'Pedigree' || 'Gatina' => const Color(0xff795015),
      _ => const Color(0xff634535),
    };
    final labelColor = switch (product.age) {
      'puppy' => Color.lerp(color, const Color(0xff793d28), .55)!,
      'senior' => Color.lerp(color, const Color(0xff323047), .65)!,
      _ => color,
    };
    // Text on the illustration is also available in the surrounding UI.
    return Semantics(
      image: detail,
      label: detail ? '${product.brand} ${product.name}, $weight' : null,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.all(detail ? 10 : 2),
        child: FittedBox(
          child: SizedBox(
            width: 144,
            height: 172,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: Image(image: image, fit: BoxFit.fill),
                ),
                Positioned(
                  top: 56,
                  width: 87,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: labelColor,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 6, 5),
                      child: DefaultTextStyle(
                        style: const TextStyle(
                          fontFamily: DopmiTokens.bodyFont,
                          color: Colors.white,
                          height: 1.12,
                        ),
                        textAlign: TextAlign.center,
                        child: MediaQuery.withNoTextScaling(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  product.brand,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                product.name,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (flavor != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  flavor,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 8),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                weight,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreCategoryArtwork extends StatelessWidget {
  const _StoreCategoryArtwork();

  @override
  Widget build(BuildContext context) => const Center(
    child: SizedBox.square(
      dimension: 58,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white70,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.pets_rounded, size: 30, color: DopmiTokens.muted),
      ),
    ),
  );
}
