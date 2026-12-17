import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'store_screen.dart';
import 'store_repository.dart';
import '../../core/design_tokens.dart';

class StorePromotion extends ConsumerWidget {
  const StorePromotion({super.key}) : rescuer = false;
  const StorePromotion.rescuer({super.key}) : rescuer = true;
  final bool rescuer;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = _PromotionText(ref.watch(storeCatalogProvider).asData?.value);
    final source = rescuer
        ? StoreEntrySource.rescuerHome
        : StoreEntrySource.profile;
    return StoreEntry.visible(
      child: StoreExposure(
        source: source,
        child: Padding(
          padding: EdgeInsets.only(top: rescuer ? 12 : 0, bottom: 12),
          child: Material(
            color: DopmiTokens.saffronSoft,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push('/store', extra: source),
              child: rescuer
                  ? _RescuerStoreCard(text)
                  : _ProfileStoreCard(text),
            ),
          ),
        ),
      ),
    );
  }
}

class _PromotionText {
  const _PromotionText(this.catalog);
  final StoreCatalog? catalog;

  static const action = 'Ver más';
  String get title => catalog?.preview == true
      ? 'Vista previa de Tienda'
      : 'Croquetas con amor';

  String get description {
    final amazon = catalog?.amazonProductLinks == true;
    if (catalog?.preview == true) {
      return amazon && catalog?.externalLinksEnabled == true
          ? 'Catálogo TEST privado. Los enlaces abren Amazon México.'
          : 'Catálogo TEST privado. No permite compras reales.';
    }
    return amazon
        ? 'Encuentra el alimento ideal para tu perro o gato en Amazon MX.'
        : 'Encuentra alimento para perros y gatos.';
  }
}

class _ProfileStoreCard extends StatelessWidget {
  const _ProfileStoreCard(this.text);
  final _PromotionText text;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final stacked =
          MediaQuery.textScalerOf(context).scale(16) > 22 ||
          bounds.maxWidth < 270;
      final photoWidth = stacked ? 0.0 : bounds.maxWidth * .36;
      final photo = Image.asset(
        'assets/welcome-pets.png',
        fit: BoxFit.cover,
        alignment: const Alignment(.24, 0),
        excludeFromSemantics: true,
      );
      final copy = Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text.title,
              style: const TextStyle(
                fontFamily: DopmiTokens.bodyFont,
                fontSize: 16,
                height: 1.25,
                letterSpacing: -.32,
                fontWeight: FontWeight.w700,
                color: DopmiTokens.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              text.description,
              style: const TextStyle(
                color: DopmiTokens.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: DopmiTokens.orangeButton,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      _PromotionText.action,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            copy,
            SizedBox(height: 150, child: photo),
          ],
        );
      }
      return SizedBox(
        width: bounds.maxWidth,
        child: Stack(
          children: [
            SizedBox(width: bounds.maxWidth - photoWidth, child: copy),
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: photoWidth,
              child: photo,
            ),
          ],
        ),
      );
    },
  );
}

class _RescuerStoreCard extends StatelessWidget {
  const _RescuerStoreCard(this.text);
  final _PromotionText text;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final copy = Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text.title,
              style: const TextStyle(
                color: DopmiTokens.ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              text.description,
              style: const TextStyle(
                color: DopmiTokens.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: DopmiTokens.orangeButton,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      _PromotionText.action,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
      Widget photo(double width, double height) => Image.asset(
        'assets/welcome-pets.png',
        width: width,
        height: height,
        fit: BoxFit.cover,
        alignment: const Alignment(0, -.3),
        excludeFromSemantics: true,
      );
      if (constraints.maxWidth < 300 ||
          MediaQuery.textScalerOf(context).scale(16) > 24) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [copy, photo(constraints.maxWidth, 150)],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: copy),
            photo(constraints.maxWidth * .36, 132),
          ],
        ),
      );
    },
  );
}
