import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/design_tokens.dart';
import '../../core/donor_canvas.dart';

import '../../core/ui.dart';

/// Shared access layout from Irlanda's auth-gate, with native scrolling,
/// autofill, keyboard avoidance and accessible controls.
class AuthFrame extends StatelessWidget {
  const AuthFrame({
    super.key,
    required this.child,
    this.footer,
    this.back = true,
    this.onBack,
    this.onAccountLink,
    this.accountLink = false,
    this.sheet = false,
    this.intent = 'adopt',
    this.sheetBottomPadding = 18,
  });
  final Widget child;
  final Widget? footer;
  final bool back, accountLink, sheet;
  final String intent;
  final double sheetBottomPadding;
  final VoidCallback? onBack, onAccountLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: sheet
            ? theme.inputDecorationTheme.copyWith(
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                constraints: const BoxConstraints(minHeight: 48),
                hintStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  height: 1.2,
                  letterSpacing: 0,
                  fontWeight: FontWeight.w400,
                ),
                enabledBorder: const AuthIdleBorder(),
                focusedBorder: const AuthFocusBorder(),
              )
            : theme.inputDecorationTheme,

        colorScheme: theme.colorScheme.copyWith(
          primary: ink,
          onPrimary: Colors.white,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style:
              FilledButton.styleFrom(
                backgroundColor: DopmiTokens.orangeButton,
                foregroundColor: Colors.white,
                disabledBackgroundColor: sheet ? const Color(0xffcfc8bf) : null,
                disabledForegroundColor: sheet ? Colors.white : null,
                splashFactory: NoSplash.splashFactory,
                minimumSize: const Size.fromHeight(52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ).copyWith(
                overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
                  // Source has hover styling, but no pressed overlay or ripple.
                  // Null preserves the default keyboard focus treatment.
                  return states.contains(WidgetState.pressed)
                      ? Colors.transparent
                      : null;
                }),
              ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: ink),
        ),
      ),
      child: sheet
          ? _AuthSheet(
              intent: intent,
              back: back,
              onBack: onBack,
              bottomPadding: sheetBottomPadding,
              child: child,
            )
          : Scaffold(
              body: DonorCanvas(
                child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (back)
                                        IconButton(
                                          tooltip: 'Volver',
                                          icon: const Icon(
                                            Icons.arrow_back_rounded,
                                          ),
                                          onPressed:
                                              onBack ??
                                              () {
                                                if (context.canPop()) {
                                                  context.pop();
                                                } else {
                                                  context.go('/welcome');
                                                }
                                              },
                                        ),
                                      const Brand(),
                                      if (accountLink)
                                        TextButton(
                                          onPressed:
                                              onAccountLink ??
                                              () => context.push('/login'),
                                          child: const Text('Ya tengo cuenta'),
                                        ),
                                    ],
                                  ),
                                  SizedBox(height: accountLink ? 8 : 28),
                                  child,
                                ],
                              ),
                              if (footer != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 24),
                                  child: footer!,
                                ),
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
}

typedef AuthAccessSelection = ({bool terms, bool analytics});

const AuthAccessSelection emptyAuthAccess = (terms: false, analytics: false);

class AuthAccessFields extends StatelessWidget {
  const AuthAccessFields({
    super.key,
    required this.selection,
    required this.onChanged,
    this.showAnalytics = true,
  });

  final AuthAccessSelection selection;
  final ValueChanged<AuthAccessSelection>? onChanged;
  final bool showAnalytics;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AuthConsentRow(
        value: selection.terms,
        onChanged: onChanged == null
            ? null
            : (terms) =>
                  onChanged!((terms: terms, analytics: selection.analytics)),
        onOpenTerms: () => context.push('/terms'),
        onOpenPrivacy: () => context.push('/privacy-notice'),
      ),
      if (showAnalytics)
        AuthMeasurementChoice(
          key: const ValueKey('access-usage-analytics'),
          value: selection.analytics,
          onChanged: onChanged == null
              ? null
              : (analytics) =>
                    onChanged!((terms: selection.terms, analytics: analytics)),
        ),
    ],
  );
}

class AuthMeasurementChoice extends StatelessWidget {
  const AuthMeasurementChoice({
    super.key,
    required this.value,
    required this.onChanged,
    this.includesMeta = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool includesMeta;

  static const analyticsTitle = 'Permitir analítica de uso (opcional)';
  static const analyticsDescription =
      'Google Analytics recibe eventos de uso para mejorar la app. '
      'Cambia tu elección en Cuenta y privacidad.';
  static const combinedTitle = 'Permitir medición de uso y anuncios (opcional)';
  static const combinedDescription =
      'Google Analytics recibe eventos de uso. Compartimos instalaciones y '
      'aperturas con Meta, el ID publicitario permitido y las versiones de la '
      'app y del sistema para medir campañas. Cambia tu elección en Cuenta y privacidad.';
  static const titleStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: ink,
  );
  static const descriptionStyle = TextStyle(
    fontSize: 13,
    height: 1.4,
    color: muted,
  );

  @override
  Widget build(BuildContext context) {
    final title = includesMeta ? combinedTitle : analyticsTitle;
    final description = includesMeta
        ? combinedDescription
        : analyticsDescription;
    return _AuthCheckboxRow(
      label: title,
      hint: description,
      value: value,
      onChanged: onChanged,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: titleStyle),
              const SizedBox(height: 2),
              Text(description, style: descriptionStyle),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthCheckboxRow extends StatelessWidget {
  const _AuthCheckboxRow({
    required this.label,
    this.hint,
    required this.value,
    required this.onChanged,
    required this.child,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final toggle = onChanged == null ? null : () => onChanged!(!value);
    return Semantics(
      label: label,
      hint: hint,
      checked: value,
      enabled: onChanged != null,
      onTap: toggle,
      child: InkWell(
        excludeFromSemantics: true,
        onTap: toggle,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: ExcludeSemantics(
                  child: ExcludeFocus(
                    child: IgnorePointer(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: Checkbox(
                          value: value,
                          onChanged: onChanged == null
                              ? null
                              : (next) => onChanged!(next ?? false),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthConsentRow extends StatelessWidget {
  const AuthConsentRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onOpenTerms,
    required this.onOpenPrivacy,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final VoidCallback onOpenTerms, onOpenPrivacy;
  static const label =
      'Acepto los Términos y Condiciones y el Aviso de Privacidad.';

  @override
  Widget build(BuildContext context) => _AuthCheckboxRow(
    label: label,
    value: value,
    onChanged: onChanged,
    child: Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'Acepto los ', semanticsLabel: ''),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: MediaQuery.withNoTextScaling(
              child: _legalLink('Términos y Condiciones', onOpenTerms),
            ),
          ),
          const TextSpan(text: ' y el ', semanticsLabel: ''),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: MediaQuery.withNoTextScaling(
              child: _legalLink('Aviso de Privacidad', onOpenPrivacy),
            ),
          ),
          const TextSpan(text: '.', semanticsLabel: ''),
        ],
      ),
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        height: 1.4,
        letterSpacing: 0,
        color: muted,
      ),
    ),
  );

  Widget _legalLink(String text, VoidCallback open) => TextButton(
    onPressed: onChanged == null ? null : open,
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      overlayColor: Colors.transparent,
      textStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        height: 1.4,
        letterSpacing: 0,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: Text(
      text,
      style: const TextStyle(decoration: TextDecoration.underline),
    ),
  );
}

class AuthHeading extends StatelessWidget {
  const AuthHeading(
    this.title,
    this.description, {
    super.key,
    this.sheet = false,
    this.largeTitleFontSize,
  });
  final String title, description;
  final bool sheet;
  final double? largeTitleFontSize;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ConstrainedBox(
        constraints: BoxConstraints(
          // Source heading width; honor the user's text scale.
          maxWidth: sheet
              ? 284 * MediaQuery.textScalerOf(context).scale(28) / 28
              : double.infinity,
        ),
        child: Semantics(
          header: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              var style = sheet
                  ? Theme.of(context).textTheme.headlineMedium!.copyWith(
                      fontVariations: DopmiTokens.display28Variations,
                      height: 1.15,
                      letterSpacing: -.56,
                      fontSize:
                          largeTitleFontSize != null &&
                              MediaQuery.textScalerOf(context).scale(28) > 40
                          ? largeTitleFontSize
                          : 28,
                    )
                  : Theme.of(context).textTheme.headlineLarge!;
              final scaler = MediaQuery.textScalerOf(context);
              if (scaler.scale(style.fontSize!) > style.fontSize!) {
                // Keep enlarged headings readable without breaking a word into
                // isolated letters. Body text retains the system text scale.
                var widestWord = 0.0;
                for (final word in title.split(RegExp(r'\s+'))) {
                  final painter = TextPainter(
                    text: TextSpan(text: word, style: style),
                    textScaler: scaler,
                    textDirection: Directionality.of(context),
                  )..layout();
                  if (painter.width > widestWord) widestWord = painter.width;
                  painter.dispose();
                }
                if (widestWord > constraints.maxWidth) {
                  final target =
                      scaler.scale(style.fontSize!) *
                      constraints.maxWidth /
                      widestWord *
                      .99;
                  var low = 0.0;
                  var high = style.fontSize!;
                  for (var i = 0; i < 16; i++) {
                    final middle = (low + high) / 2;
                    if (scaler.scale(middle) <= target) {
                      low = middle;
                    } else {
                      high = middle;
                    }
                  }
                  style = style.copyWith(fontSize: low);
                }
              }
              return Text(title, textAlign: TextAlign.center, style: style);
            },
          ),
        ),
      ),
      SizedBox(height: sheet ? 6 : 8),
      ConstrainedBox(
        constraints: BoxConstraints(
          // Source 32ch at Inter14, measured in the rendered reference.
          maxWidth: sheet
              ? 282.625 * MediaQuery.textScalerOf(context).scale(14) / 14
              : double.infinity,
        ),
        child: Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: sheet ? 14 : 13,
            height: 1.5,
            letterSpacing: 0,
            color: muted,
          ),
        ),
      ),
      SizedBox(height: sheet ? 16 : 22),
    ],
  );
}

/// Auth sheet stays bottom-aligned while content is short and scrolls within
/// the remaining height when the keyboard or enlarged text reduces space.
class _AuthSheet extends StatelessWidget {
  const _AuthSheet({
    required this.intent,
    required this.back,
    this.onBack,
    required this.child,
    required this.bottomPadding,
  });
  final String intent;
  final double bottomPadding;
  final bool back;
  final VoidCallback? onBack;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ink,
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 393),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: Image.asset(
                intent == 'rescue'
                    ? 'assets/onboarding/account-rescue.jpg'
                    : 'assets/welcome-pets.png',
                fit: BoxFit.cover,
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: intent == 'rescue'
                      ? const [
                          Color.fromRGBO(70, 40, 29, .78),
                          Color.fromRGBO(40, 18, 72, .42),
                          Color.fromRGBO(21, 17, 13, .55),
                          Color.fromRGBO(21, 17, 13, .9),
                        ]
                      : const [
                          Color.fromRGBO(70, 40, 29, .72),
                          Color.fromRGBO(21, 17, 13, .38),
                          Color.fromRGBO(21, 17, 13, .5),
                          Color.fromRGBO(21, 17, 13, .86),
                        ],
                  stops: intent == 'rescue'
                      ? const [0, .36, .6, 1]
                      : const [0, .34, .58, 1],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (back)
                          IconButton(
                            tooltip: 'Volver',
                            onPressed:
                                onBack ??
                                () {
                                  if (context.canPop()) {
                                    context.pop();
                                  } else {
                                    context.go('/welcome');
                                  }
                                },
                            style: IconButton.styleFrom(
                              fixedSize: const Size(40, 40),
                              minimumSize: const Size(40, 40),
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              splashFactory: NoSplash.splashFactory,
                              highlightColor: Colors.transparent,
                            ),
                            icon: SvgPicture.asset(
                              'assets/profile/back.svg',
                              width: 24,
                              height: 24,
                              colorFilter: const ColorFilter.mode(
                                Colors.white,
                                BlendMode.srcIn,
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color.fromRGBO(255, 255, 255, .94),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const SizedBox(height: 36, child: Brand()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: AuthFrostPanel(
                          key: const ValueKey('auth-form-sheet'),
                          child: Material(
                            color: Colors.transparent,
                            child: SingleChildScrollView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: EdgeInsets.fromLTRB(
                                18,
                                22,
                                18,
                                bottomPadding,
                              ),
                              child: child,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Source focus has an immediate 3px spread and no blur/transition.
/// Paint the ring outside the input border, excluding native validation text.
class AuthFocusBorder extends OutlineInputBorder {
  const AuthFocusBorder()
    : super(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: const BorderSide(color: yellow),
      );
  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    final inner = borderRadius.toRRect(rect);
    canvas.drawDRRect(
      inner.inflate(3),
      inner,
      Paint()..color = const Color.fromRGBO(247, 203, 45, .22),
    );
    super.paint(
      canvas,
      rect,
      gapStart: gapStart,
      gapExtent: gapExtent,
      gapPercentage: gapPercentage,
      textDirection: textDirection,
    );
  }

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => this;
  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b;
}

class AuthIdleBorder extends OutlineInputBorder {
  const AuthIdleBorder()
    : super(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: const BorderSide(color: DopmiTokens.line),
      );
  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => this;
  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b;
}

/// Source's auth-gate-alt; capabilities and actual authentication are supplied
/// by the form, so unsupported providers never become simulated entry points.
class AuthProviderIcons extends StatelessWidget {
  const AuthProviderIcons({
    super.key,
    required this.google,
    required this.apple,
    required this.busy,
    required this.onPick,
  });
  final bool google, apple, busy;
  final Future<void> Function(String) onPick;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Column(
      children: [
        const Divider(height: 1, thickness: 1, color: DopmiTokens.line),
        const SizedBox(height: 12),
        const Text(
          'Continuar con',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            height: 1.3,
            letterSpacing: 0,
            color: muted,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            if (apple) button('apple', 'Apple'),
            if (google) button('google', 'Google'),
          ],
        ),
      ],
    ),
  );
  Widget button(String provider, String name) => IconButton(
    tooltip: 'Continuar con $name',
    onPressed: busy ? null : () => onPick(provider),
    style: IconButton.styleFrom(
      fixedSize: const Size(52, 52),
      minimumSize: const Size(52, 52),
      padding: EdgeInsets.zero,
      backgroundColor: Colors.white,
      foregroundColor: ink,
      side: const BorderSide(color: DopmiTokens.line),
      shape: const CircleBorder(),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    ),
    icon: SvgPicture.asset(
      'assets/onboarding/icon-$provider.svg',
      width: 22,
      height: 22,
    ),
  );
}

/// Fits the 48px link target inside Source's 14px gap, 20.15px paragraph,
/// and 18px sheet padding. Large text falls back to an unconstrained Wrap.
class AuthSwitchFooter extends StatelessWidget {
  const AuthSwitchFooter({
    super.key,
    required this.signup,
    required this.busy,
    required this.intent,
    required this.access,
  });
  final bool signup, busy;
  final String intent;
  final AuthAccessSelection access;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const labelStyle = TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        height: 1.55,
        letterSpacing: 0,
        color: muted,
      );
      const actionStyle = TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        height: 1.55,
        letterSpacing: 0,
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline,
      );
      final question = signup ? '¿Ya tienes cuenta?' : '¿No tienes cuenta?';
      final action = signup ? 'Inicia sesión' : 'Crear cuenta';
      final scaler = MediaQuery.textScalerOf(context);
      double width(String text, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout();
        final result = painter.width;
        painter.dispose();
        return result;
      }

      final actionWidth = width(action, actionStyle);
      final rowWidth =
          width(question, labelStyle) +
          4 +
          (actionWidth < 48 ? 48 : actionWidth);
      final label = Text(question, style: labelStyle);
      final button = TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: actionStyle,
        ),
        onPressed: busy
            ? null
            : () => context.push(
                '${signup ? '/login' : '/signup'}?intent=$intent',
                extra: access,
              ),
        child: Text(action),
      );
      final lineHeight = scaler.scale(13) * 1.55;
      if (rowWidth <= box.maxWidth && lineHeight <= 48) {
        return SizedBox(
          key: const ValueKey('auth-switch-footer'),
          height: 14 + lineHeight + 18,
          child: Stack(
            children: [
              Positioned(
                top: 14 + (lineHeight - 48) / 2,
                left: 0,
                right: 0,
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [label, const SizedBox(width: 4), button],
                ),
              ),
            ],
          ),
        );
      }
      return Padding(
        key: const ValueKey('auth-switch-footer'),
        padding: const EdgeInsets.only(top: 14, bottom: 18),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [label, button],
        ),
      );
    },
  );
}

/// f693 warm-trust access panel, over the retained photo/scrim.
class AuthFrostPanel extends StatelessWidget {
  const AuthFrostPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2446281d),
          offset: Offset(0, 8),
          blurRadius: 28,
        ),
        BoxShadow(
          color: Color(0x1f15110d),
          offset: Offset(0, 12),
          blurRadius: 32,
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: DecoratedBox(
          decoration: BoxDecoration(
            // CSS paints the white gradient over a separate .46 white layer.
            // Precompose their alpha; a color+shader Paint multiplies it.
            gradient: const LinearGradient(
              begin: Alignment(-.259, -.966),
              end: Alignment(.259, .966),
              stops: [0, .52, 1],
              colors: [Color(0xaaffffff), Color(0xd8ffffff), Color(0xe6ffffff)],
            ),
            border: Border.all(color: const Color(0xc7ffffff)),
            borderRadius: BorderRadius.circular(28),
          ),
          child: child,
        ),
      ),
    ),
  );
}
