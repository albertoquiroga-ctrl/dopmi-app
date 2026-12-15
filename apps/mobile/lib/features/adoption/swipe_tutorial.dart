import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/design_tokens.dart';
import 'discovery_controls.dart';

/// Practice never receives a repository or a real pet.
class SwipeTutorial extends StatefulWidget {
  const SwipeTutorial({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SwipeTutorial> createState() => _SwipeTutorialState();
}

enum _Phase { welcome, rocky, luna, tap, detail }

class _SwipeTutorialState extends State<SwipeTutorial>
    with SingleTickerProviderStateMixin {
  static const _ink = DopmiTokens.ink;
  static const _accent = DopmiTokens.orangeButton;
  static const _title = TextStyle(
    color: _ink,
    fontSize: 20,
    height: 1.25,
    fontWeight: FontWeight.w700,
  );
  late final _cue = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  final _scroll = ScrollController();
  _Phase _phase = _Phase.welcome;
  bool _closed = false, _reduced = false;
  double _drag = 0, _pull = 0;
  int _exit = 0;
  String? _toast;
  Timer? _timer, _toastTimer;
  bool get _swipe => _phase == _Phase.rocky || _phase == _Phase.luna;
  bool get _detail => _phase == _Phase.detail;
  bool get _rocky => _phase == _Phase.rocky;
  bool get _enabled => !_closed && _swipe && _exit == 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 3), () => _go(_Phase.rocky));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    _updateMotion();
  }

  void _updateMotion() {
    if (_closed ||
        _reduced ||
        _detail ||
        _phase == _Phase.welcome ||
        _exit != 0) {
      _cue.stop();
    } else if (!_cue.isAnimating) {
      _cue.repeat(reverse: true);
    }
  }

  void _go(_Phase phase) {
    if (_closed) return;
    _timer?.cancel();
    setState(() {
      _phase = phase;
      _drag = 0;
      _exit = 0;
      _toast = null;
    });
    _updateMotion();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _finish() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    _toastTimer?.cancel();
    _cue.stop();
    widget.onDone();
  }

  void _advance(int direction) {
    if (!_enabled) return;
    setState(() {
      _exit = direction;
      _toast = direction > 0
          ? '¡Me gusta! Va a Mis Match'
          : 'Pasaste — sigue descubriendo';
    });
    _updateMotion();
    _timer = Timer(
      _reduced ? Duration.zero : const Duration(milliseconds: 320),
      () {
        final message = _toast;
        _go(_rocky ? _Phase.luna : _Phase.tap);
        _toast = message;
        _toastTimer?.cancel();
        _toastTimer = Timer(const Duration(milliseconds: 780), () {
          if (mounted) setState(() => _toast = null);
        });
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _toastTimer?.cancel();
    _cue.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _finish();
    },
    child: Scaffold(
      backgroundColor: const Color(0xff938f8b),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 46, 10, 12),
          child: Transform.translate(
            offset: Offset(0, _pull),
            child: Material(
              color: Colors.white,
              elevation: 6,
              shadowColor: Colors.black38,
              borderRadius: BorderRadius.circular(26),
              clipBehavior: Clip.antiAlias,
              child: _phase == _Phase.welcome
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            'assets/dopmi-wordmark.png',
                            width: 140,
                            semanticLabel: 'DopMi',
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            '¡Bienvenido a la manada!',
                            textAlign: TextAlign.center,
                            style: _title,
                          ),
                        ],
                      ),
                    )
                  : _practice(),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _handle() => _dismissible(
    SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: DopmiTokens.line,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          if (!_swipe)
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Regresar al paso anterior',
                onPressed: () => _go(_Phase.rocky),
                icon: const Icon(Icons.chevron_left),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'Cerrar práctica',
              onPressed: _finish,
              icon: const Icon(Icons.close, size: 20),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _dismissible(Widget child) => GestureDetector(
    dragStartBehavior: DragStartBehavior.down,
    behavior: HitTestBehavior.opaque,
    onVerticalDragUpdate: (d) =>
        setState(() => _pull = math.max(0, _pull + d.delta.dy)),
    onVerticalDragCancel: () => setState(() => _pull = 0),
    onVerticalDragEnd: (_) {
      if (_pull >= 96) {
        _finish();
      } else {
        setState(() => _pull = 0);
      }
    },
    child: child,
  );

  Widget _body() => LayoutBuilder(
    builder: (context, box) {
      final photoHeight = math.max(280.0, box.maxHeight - 280);
      return SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _dismissible(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _swipe ? 'Paso 1 de 2' : 'Paso 2 de 2',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      letterSpacing: .65,
                      color: DopmiTokens.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _swipe
                        ? 'Desliza para descubrir mascotas'
                        : _detail
                        ? '¡Estás listo!'
                        : 'Toca la tarjeta\npara ver el detalle',
                    textAlign: TextAlign.center,
                    style: _title,
                  ),
                  const SizedBox(height: 12),
                  if (_swipe)
                    Row(
                      children: [
                        _badge(false),
                        const SizedBox(width: 18),
                        _badge(true),
                      ],
                    )
                  else if (!_detail)
                    const Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Conoce su historia',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          TextSpan(text: ' antes de decidir.'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_detail)
              ..._profile()
            else ...[
              _deck(photoHeight),
              const SizedBox(height: 20),
              Text(
                _swipe
                    ? "Consulta tus 'me gusta' en Mis Match"
                    : 'Toca la foto o el botón de la huellita',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget _practice() => Stack(
    children: [
      Column(
        children: [
          _handle(),
          Expanded(child: _body()),
        ],
      ),
      if (_toast != null)
        Positioned(
          top: 48,
          left: 10,
          right: 10,
          child: IgnorePointer(
            child: Center(
              child: Material(
                color: _ink,
                borderRadius: BorderRadius.circular(22),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Text(
                    _toast!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _photo(double height, VoidCallback? tap, double x) => GestureDetector(
    onTap: tap,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/onboarding/${_rocky ? 'rocky' : 'luna-card'}.png',
              fit: BoxFit.cover,
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                  stops: [.36, 1],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 130),
                  Text(
                    _rocky ? 'Rocky' : 'Luna',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        color: Colors.white,
                        size: 15,
                      ),
                      Flexible(
                        child: Text(
                          'Monterrey, MX',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      for (final tag
                          in (_rocky
                              ? const ['Macho', 'Grande', 'Alegre']
                              : const ['Hembra', 'Mediana', 'Cariñosa']))
                        _chip(tag),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(top: 12, left: 12, child: _chip('Práctica')),
          if (_drag == 0 && _exit == 0)
            Positioned(
              top: height * .31,
              child: AnimatedBuilder(
                animation: _cue,
                builder: (context, child) {
                  final t = _reduced
                      ? 0.0
                      : math.sin((_cue.value - .5) * math.pi);
                  return Transform.translate(
                    offset: Offset(_swipe ? t * 44 : 0, 0),
                    child: Transform.scale(
                      scale: _swipe ? 1 : 1 + .12 * t,
                      child: child,
                    ),
                  );
                },
                child: const CircleAvatar(
                  key: ValueKey('swipe-tutorial-hand'),
                  backgroundColor: Colors.white,
                  foregroundColor: _ink,
                  radius: 24,
                  child: Icon(Icons.touch_app_outlined, size: 28),
                ),
              ),
            ),
          if (x.abs() > 24) Positioned(top: height * .28, child: _stamp(x)),
        ],
      ),
    ),
  );

  Widget _badge(bool save) => Expanded(
    child: ClipPath(
      clipper: _Arrow(save),
      child: ColoredBox(
        color: save ? _accent : _ink,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!save) const Icon(Icons.close, size: 17, color: Colors.white),
              if (!save) const SizedBox(width: 6),
              Flexible(
                child: Text(
                  save ? 'Guardar' : 'Descartar',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              if (save) const SizedBox(width: 6),
              if (save)
                const Icon(Icons.favorite, size: 17, color: Colors.white),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _deck(double height) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final inset in [20.0, 10.0])
        Positioned(
          top: inset,
          left: inset,
          right: inset,
          bottom: -inset * .4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x2015110d),
                  offset: Offset(0, 8),
                  blurRadius: 20,
                ),
              ],
            ),
          ),
        ),
      AnimatedBuilder(
        animation: _cue,
        builder: (context, child) {
          if (_reduced || _drag != 0 || _exit != 0) return child!;
          final t = math.sin((_cue.value - .5) * math.pi);
          if (!_swipe) {
            return Transform.scale(scale: 1 + .012 * t, child: child);
          }
          return Transform.translate(
            offset: Offset(18 * t, 0),
            child: Transform.rotate(angle: t * .07, child: child),
          );
        },
        child: _card(height),
      ),
    ],
  );

  Widget _stamp(double x) {
    final color = x > 0 ? const Color(0xffc45a1a) : const Color(0xff6e675f);
    return Opacity(
      opacity: (x.abs() / 96).clamp(0.0, 1.0),
      child: Transform.rotate(
        angle: -.21,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(width: 3, color: color),
            borderRadius: BorderRadius.circular(12),
            color: Colors.white70,
          ),
          child: Text(
            x > 0 ? 'ME GUSTA' : 'NO ME GUSTA',
            style: TextStyle(
              color: color,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(double height) {
    final tap = _phase == _Phase.tap ? () => _go(_Phase.detail) : null;
    final x = _exit == 0
        ? _drag
        : _exit * MediaQuery.sizeOf(context).width * 1.25;
    return GestureDetector(
      dragStartBehavior: DragStartBehavior.down,
      key: const ValueKey('swipe-tutorial-card'),
      onHorizontalDragUpdate: _enabled
          ? (d) => setState(() => _drag += d.delta.dx)
          : null,
      onHorizontalDragCancel: _enabled ? () => setState(() => _drag = 0) : null,
      onHorizontalDragEnd: _enabled
          ? (_) {
              if (_drag.abs() > 110) {
                _advance(_drag.sign.toInt());
              } else {
                setState(() => _drag = 0);
              }
            }
          : null,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(_phase),
        tween: Tween(end: x),
        duration: _reduced || _exit == 0
            ? Duration.zero
            : const Duration(milliseconds: 300),
        builder: (context, value, child) => Transform.translate(
          offset: Offset(value, 0),
          child: Transform.rotate(angle: value / 1550, child: child),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: DopmiTokens.line),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1446281d),
                blurRadius: 14,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 9, 9, 12),
            child: Column(
              children: [
                Semantics(
                  button: tap != null,
                  label: tap != null ? 'Ver detalle de Luna' : 'Desliza a la izquierda para descartar o a la derecha para guardar',
                  child: _photo(height, tap, x),
                ),
                const SizedBox(height: 12),
                DiscoveryControls(
                  practice: true,
                  dragX: _drag,
                  exiting: _exit,
                  onPass: _enabled ? () => _advance(-1) : null,
                  onDetail: tap,
                  onLike: _enabled ? () => _advance(1) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.black54,
      border: Border.all(color: Colors.white30),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  List<Widget> _profile() => [
    ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Image.asset(
        'assets/onboarding/luna-card.png',
        height: MediaQuery.sizeOf(context).height * .32,
        fit: BoxFit.cover,
      ),
    ),
    const SizedBox(height: 16),
    const Text(
      'Detalle de práctica',
      style: TextStyle(color: _accent, fontWeight: FontWeight.w600),
    ),
    const Text('Luna', style: _title),
    const Text('Hembra · Mediana · Monterrey, MX'),
    const SizedBox(height: 20),
    const Text(
      'Cachorra dulce y curiosa. Ideal para familia que quiera darle mucho cariño.',
    ),
    const SizedBox(height: 16),
    Center(
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: _ink,
          minimumSize: const Size(168, 50),
        ),
        onPressed: _finish,
        child: const Text('Finalizar'),
      ),
    ),
  ];
}

class _Arrow extends CustomClipper<Path> {
  const _Arrow(this.right);
  final bool right;
  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    return Path()
      ..moveTo(right ? 0 : 13, 0)
      ..lineTo(right ? w - 13 : w, 0)
      ..lineTo(w, h / 2)
      ..lineTo(right ? w - 13 : w, h)
      ..lineTo(right ? 0 : 13, h)
      ..lineTo(0, h / 2)
      ..close();
  }

  @override
  bool shouldReclip(_Arrow oldClipper) => oldClipper.right != right;
}
