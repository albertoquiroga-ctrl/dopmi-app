import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/design_tokens.dart';

class DiscoveryControls extends StatelessWidget {
  const DiscoveryControls({
    super.key,
    required this.dragX,
    required this.exiting,
    required this.onPass,
    required this.onDetail,
    required this.onLike,
    this.practice = false,
  });
  final double dragX;
  final int exiting;
  final VoidCallback? onPass, onDetail, onLike;
  final bool practice;

  @override
  Widget build(BuildContext context) {
    final progress = exiting != 0
        ? exiting.toDouble()
        : (dragX / 96).clamp(-1.0, 1.0);
    final save = progress > .12 ? progress : 0.0;
    final pass = progress < -.12 ? -progress : 0.0;
    final paw = practice ? 0.0 : save + pass;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);

    Widget control(
      String label,
      String asset,
      VoidCallback? action,
      double amount, {
      bool center = false,
    }) {
      final active = center ? amount == 0 : amount > 0 && !practice;
      final size = center ? 64 - 6 * amount : 58.0;
      final foreground = active ? Colors.white : DopmiTokens.navigationInactive;
      return AnimatedScale(
        scale: center ? 1 : 1 + .14 * amount,
        duration: duration,
        curve: const Cubic(.22, 1, .36, 1),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.ease,
          height: size,
          width: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? DopmiTokens.orange : Colors.white,
            border: Border.all(
              color: active ? Colors.transparent : DopmiTokens.line,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: DopmiTokens.orange.withValues(
                        alpha: .28 * (center ? 1 : amount),
                      ),
                      offset: const Offset(0, 8),
                      blurRadius: 20,
                    ),
                  ]
                : null,
          ),
          child: IconButton(
            tooltip: label,
            onPressed: action,
            icon: SvgPicture.asset(
              'assets/$asset',
              width: center ? 28 : 26,
              height: center ? 28 : 26,
              colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
            ),
          ),
        ),
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: practice && onPass == null ? .45 : 1,
            child: control(
              practice ? 'Descartar' : 'Pasar',
              'profile/icon-x-muted.svg',
              onPass,
              pass,
            ),
          ),
          const SizedBox(width: 18),
          Opacity(
            opacity: practice && onDetail == null ? .45 : 1,
            child: control(
              practice
                  ? 'Ver perfil de la mascota'
                  : 'Ver detalle de la mascota',
              'profile/notif-pet.svg',
              onDetail,
              paw,
              center: true,
            ),
          ),
          const SizedBox(width: 18),
          Opacity(
            opacity: practice && onLike == null ? .45 : 1,
            child: control(
              practice ? 'Guardar' : 'Me gusta',
              save > 0
                  ? 'navigation/nav-heart-solid.svg'
                  : 'profile/icon-heart.svg',
              onLike,
              save,
            ),
          ),
        ],
      ),
    );
  }
}
