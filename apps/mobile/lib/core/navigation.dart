import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import 'design_tokens.dart';
import 'config/adoption_only_build.dart';

class DopmiDestination {
  const DopmiDestination(
    this.label,
    this.path,
    this.asset,
    this.branch, {
    this.semanticLabel,
    this.activeAsset,
  });
  final String label, path, asset;
  final String? semanticLabel, activeAsset;
  final int branch;
}

const donorDestinations = [
  DopmiDestination(
    'Adoptar',
    '/adoptions',
    'rtab-home.svg',
    0,
    activeAsset: 'nav-home-solid.svg',
  ),
  DopmiDestination(
    'Mis match',
    '/messages',
    'icon-heart.svg',
    6,
    activeAsset: 'nav-heart-solid.svg',
  ),
  DopmiDestination(
    'Apoyar',
    '/rescue-cases',
    'tab-donate.svg',
    1,
    activeAsset: 'nav-donate-solid.svg',
  ),
  DopmiDestination(
    'Perfil',
    '/profile',
    'tab-profile.svg',
    2,
    activeAsset: 'nav-profile-solid.svg',
  ),
];
const rescuerDestinations = [
  DopmiDestination('Inicio', '/rescuer', 'rtab-home.svg', 3),
  DopmiDestination('Casos', '/my-cases', 'rtab-cases.svg', 4),
  DopmiDestination('Publicar', '/publish', 'rtab-publish.svg', 5),
  DopmiDestination('Mensajes', '/messages', 'rtab-messages.svg', 6),
  DopmiDestination('Perfil', '/profile', 'rtab-profile.svg', 2),
];

const storeDestination = DopmiDestination(
  'Tienda',
  '/store',
  'icon-shop.svg',
  7,
  activeAsset: 'nav-shop-solid.svg',
);
const storePreviewDestination = DopmiDestination(
  'Tienda TEST',
  '/store',
  'icon-shop.svg',
  7,
  activeAsset: 'nav-shop-solid.svg',
  semanticLabel: 'Vista previa de Tienda',
);

class DopmiNavigationHost extends InheritedWidget {
  const DopmiNavigationHost({
    super.key,
    required this.shell,
    required this.routeIsCurrent,
    required super.child,
  });
  final StatefulNavigationShell shell;
  final bool routeIsCurrent;

  // A banner can push Store onto the current branch's navigator. The tab
  // opens the Store branch directly. Identify the navigator that is onstage.
  bool containsActiveNavigator(BuildContext context) =>
      shell.route.branches[shell.currentIndex].navigatorKey.currentState ==
      Navigator.maybeOf(context);

  static DopmiNavigationHost? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DopmiNavigationHost>();
  static StatefulNavigationShell? of(BuildContext context) =>
      maybeOf(context)?.shell;
  @override
  bool updateShouldNotify(DopmiNavigationHost oldWidget) =>
      shell != oldWidget.shell || routeIsCurrent != oldWidget.routeIsCurrent;
}

/// Same component is used in the real shell and in visual acceptance captures.
class DopmiBottomBar extends StatelessWidget {
  const DopmiBottomBar({
    super.key,
    required this.rescuer,
    required this.selectedPath,
    required this.onSelected,
    this.storeEnabled = false,
    this.storePreview = false,
  });
  final bool rescuer;
  final String selectedPath;
  final ValueChanged<DopmiDestination> onSelected;
  final bool storeEnabled;
  final bool storePreview;

  @override
  Widget build(BuildContext context) {
    final showStore =
        !rescuer &&
        storeEnabled &&
        (!adoptionOnlyBuild || storeAmazonAvailable);
    final destinations = rescuer
        ? rescuerDestinations
        : [
            for (final destination in donorDestinations) ...[
              if (destination.path == '/profile' && showStore)
                storePreview ? storePreviewDestination : storeDestination,
              if (supportFeaturesAvailable ||
                  destination.path != '/rescue-cases')
                destination,
            ],
          ];
    if (!rescuer) {
      return SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: showStore ? 12 : 14),
          child: Center(
            heightFactor: 1,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1446281d),
                    offset: Offset(0, 8),
                    blurRadius: 28,
                  ),
                  BoxShadow(
                    color: Color(0x1fffffff),
                    offset: Offset(0, 4),
                    blurRadius: 16,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 34, sigmaY: 34),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: MediaQuery.highContrastOf(context)
                          ? DopmiTokens.surface
                          : const Color(0x24ffffff),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0x1affffff),
                          Color(0x38ffffff),
                          Color(0x4dffffff),
                        ],
                      ),
                      border: Border.all(color: const Color(0x8cffffff)),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      // CSS padding 12/8 plus the 1px painted border.
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (
                            var index = 0;
                            index < destinations.length;
                            index++
                          ) ...[
                            if (index > 0) const SizedBox(width: 4),
                            _NavigationItem(
                              destination: destinations[index],
                              selected:
                                  selectedPath == destinations[index].path,
                              rescuer: false,
                              onPressed: () => onSelected(destinations[index]),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final safe = MediaQuery.paddingOf(context).bottom;
        final textScaler = MediaQuery.textScalerOf(context);
        final items = destinations.where((d) => d.path != '/publish').toList();
        var minimum = 48.0;
        for (final d in items) {
          final painter = TextPainter(
            text: TextSpan(
              text: d.label,
              style: DefaultTextStyle.of(context).style.copyWith(
                fontSize: 9,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            textScaler: textScaler,
            textDirection: Directionality.of(context),
          )..layout();
          if (painter.width + 8 > minimum) minimum = painter.width + 8;
          painter.dispose();
        }
        final regular = constraints.maxWidth / 5 >= minimum;
        final columns = (constraints.maxWidth / minimum).floor().clamp(1, 4);
        final rows = regular ? 1 : (items.length / columns).ceil();
        final surfaceHeight =
            78.0 + (rows - 1) * 52 + safe + (regular ? 0 : 29);
        final publish = destinations.firstWhere((d) => d.path == '/publish');
        return SizedBox(
          height: surfaceHeight + 19,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: 19,
                child: ClipPath(
                  clipper: const _RescuerNavigationClipper(),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 36, sigmaY: 36),
                    child: CustomPaint(
                      painter: _RescuerNavigationSurface(
                        highContrast: MediaQuery.highContrastOf(context),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 4,
                right: 4,
                bottom: safe + 8,
                child: regular
                    ? Row(
                        children: [
                          for (final d in destinations)
                            Expanded(
                              child: d.path == '/publish'
                                  ? const SizedBox(width: 58, height: 52)
                                  : _NavigationItem(
                                      destination: d,
                                      selected: selectedPath == d.path,
                                      rescuer: true,
                                      onPressed: () => onSelected(d),
                                    ),
                            ),
                        ],
                      )
                    : Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          for (final d in items)
                            SizedBox(
                              width: (constraints.maxWidth - 8) / columns,
                              child: _NavigationItem(
                                destination: d,
                                selected: selectedPath == d.path,
                                rescuer: true,
                                onPressed: () => onSelected(d),
                              ),
                            ),
                        ],
                      ),
              ),
              Positioned(
                top: 0,
                left: (constraints.maxWidth - 58) / 2,
                child: Semantics(
                  button: true,
                  selected: selectedPath == '/publish',
                  label: 'Publicar',
                  child: Material(
                    color: DopmiTokens.orange,
                    shape: const CircleBorder(),
                    elevation: 2,
                    shadowColor: const Color(0x0f000000),
                    child: InkWell(
                      onTap: () => onSelected(publish),
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 58,
                        height: 58,
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/navigation/${publish.asset}',
                            width: 26,
                            height: 26,
                            colorFilter: const ColorFilter.mode(
                              Colors.white,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.destination,
    required this.selected,
    required this.rescuer,
    required this.onPressed,
  });
  final DopmiDestination destination;
  final bool selected, rescuer;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    // Orange meets non-text 3:1 on white; 9px labels use the accessible
    // ink/muted tokens instead of the reference's low-contrast orange/beige.
    final iconColor = selected
        ? DopmiTokens.orange
        : DopmiTokens.navigationInactive;
    final labelColor = selected ? DopmiTokens.ink : DopmiTokens.muted;
    final asset = selected && !rescuer
        ? destination.activeAsset ?? destination.asset
        : destination.asset;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.semanticLabel ?? destination.label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(32),
          splashFactory: NoSplash.splashFactory,
          highlightColor: rescuer ? Colors.transparent : null,
          hoverColor: rescuer ? Colors.transparent : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: rescuer ? 52 : 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: rescuer ? 28 : 48,
                  height: rescuer ? 28 : 48,
                  padding: EdgeInsets.all(selected && !rescuer ? 2 : 0),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: selected && !rescuer
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              DopmiTokens.orange,
                              DopmiTokens.sky,
                              DopmiTokens.saffronSoft,
                            ],
                          )
                        : null,
                    boxShadow: selected && !rescuer
                        ? const [
                            BoxShadow(color: Color(0x57eb6425), blurRadius: 10),
                            BoxShadow(color: Color(0x47cbe8fa), blurRadius: 16),
                            BoxShadow(color: Color(0x38fef3d4), blurRadius: 22),
                          ]
                        : null,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected && !rescuer
                          ? DopmiTokens.surface
                          : Colors.transparent,
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/navigation/$asset',
                        width:
                            rescuer ||
                                destination.path == '/profile' ||
                                destination.path == '/messages' ||
                                destination.path == '/store'
                            ? 20
                            : 22,
                        height:
                            rescuer ||
                                destination.path == '/profile' ||
                                destination.path == '/messages' ||
                                destination.path == '/store'
                            ? 20
                            : 22,
                        colorFilter: ColorFilter.mode(
                          iconColor,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ),
                if (rescuer) ...[
                  const SizedBox(height: 3),
                  Text(
                    destination.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 9,
                      height: 1.2,
                      color: labelColor,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Path _rescuerNavigationPath(Size size) {
  final surface = Path()
    ..addRRect(
      RRect.fromRectAndCorners(
        Offset.zero & size,
        topLeft: const Radius.circular(28),
        topRight: const Radius.circular(28),
      ),
    );
  final notch = Path()
    ..addOval(Rect.fromCircle(center: Offset(size.width / 2, 0), radius: 36));
  return Path.combine(PathOperation.difference, surface, notch);
}

class _RescuerNavigationClipper extends CustomClipper<Path> {
  const _RescuerNavigationClipper();
  @override
  Path getClip(Size size) => _rescuerNavigationPath(size);
  @override
  bool shouldReclip(_RescuerNavigationClipper oldClipper) => false;
}

class _RescuerNavigationSurface extends CustomPainter {
  const _RescuerNavigationSurface({required this.highContrast});
  final bool highContrast;
  @override
  void paint(Canvas canvas, Size size) {
    final path = _rescuerNavigationPath(size);
    canvas.drawPath(
      path,
      highContrast
          ? (Paint()..color = DopmiTokens.surface)
          : (Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0x0fffffff),
                  Color(0x24ffffff),
                  Color(0x33ffffff),
                ],
                stops: [0, .52, 1],
              ).createShader(Offset.zero & size)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = highContrast ? DopmiTokens.line : const Color(0x47ffffff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RescuerNavigationSurface oldDelegate) =>
      highContrast != oldDelegate.highContrast;
}
