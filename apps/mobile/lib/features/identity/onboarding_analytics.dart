import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_tokens.dart';
import '../../core/donor_canvas.dart';
import '../../core/meta_lifecycle_provider.dart';
import 'identity_controller.dart';

/// The installation remembers the onboarding answer, never an account grant.
/// Google still goes through the authenticated, versioned choice on access.
const usageAnalyticsOptInKey = 'dopmi.usageAnalyticsOptIn';

/// Retained across Back/Next, never shared with another onboarding flow.
class OnboardingMeasurementDraft {
  bool? google;
  bool meta = true, details = false, busy = false, choseMetaHere = false;
  bool localDiagnostics = false;
}

class OnboardingAnalytics extends ConsumerStatefulWidget {
  const OnboardingAnalytics({
    super.key,
    required this.header,
    required this.draft,
    required this.onContinue,
  });
  final Widget header;
  final OnboardingMeasurementDraft draft;
  final ValueChanged<bool> onContinue;

  @override
  ConsumerState<OnboardingAnalytics> createState() =>
      _OnboardingAnalyticsState();
}

class _OnboardingAnalyticsState extends ConsumerState<OnboardingAnalytics> {
  OnboardingMeasurementDraft get draft => widget.draft;
  @override
  void initState() {
    super.initState();
    final prefs = ref.read(installationPreferencesProvider);
    draft.google ??= prefs?.get('dopmi.onboardingGoogle') != false;
  }

  Future<void> _finish(bool accept) async {
    final draft = widget.draft;
    if (draft.busy) return;
    setState(() => draft.busy = true);
    final meta = ref.read(metaLifecycleControllerProvider);
    final prefs = ref.read(installationPreferencesProvider);
    final google = accept && draft.google == true;
    final allowMeta = accept && draft.meta;
    if (!accept) {
      draft.google = false;
      draft.meta = false;
    }
    if (!allowMeta) draft.localDiagnostics = false;
    // Existing installation decisions are only changed in Account & privacy.
    if (meta != null &&
        meta.available &&
        (meta.needsChoice || draft.choseMetaHere)) {
      try {
        final saveChoice = meta.needsChoice || meta.consent != allowMeta;
        if (saveChoice) {
          await meta.setConsent(allowMeta);
          draft.choseMetaHere = true;
        }
        if (mounted && allowMeta && meta.consent) {
          meta.setLocalDiagnostics(draft.localDiagnostics);
        }
        if (saveChoice &&
            allowMeta &&
            mounted &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          unawaited(meta.foreground());
        }
      } catch (_) {
        draft.localDiagnostics = false;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No se activó la medición de Meta. Puedes cambiarla en Cuenta y privacidad.',
              ),
            ),
          );
        }
      }
    }
    try {
      await prefs?.setBool('dopmi.onboardingGoogle', google);
      await prefs?.setBool(
        usageAnalyticsOptInKey,
        google || (allowMeta && meta?.consent == true && draft.choseMetaHere),
      );
    } catch (_) {
      // This cache cannot authorize measurement or block registration.
    }
    if (!mounted) {
      draft.busy = false;
      draft.localDiagnostics = false;
      return;
    }
    setState(() => draft.busy = false);
    widget.onContinue(google);
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(metaLifecycleControllerProvider);
    if (controller == null) return _page(false, false);
    return ListenableBuilder(
      listenable: controller,
      builder: (_, _) => _page(
        controller.needsChoice || (draft.choseMetaHere && controller.available),
        controller.consent,
      ),
    );
  }

  Widget _page(bool canChooseMeta, bool savedMeta) {
    const copy = TextStyle(color: DopmiTokens.muted, fontSize: 14, height: 1.5);
    return Scaffold(
      body: DonorCanvas(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 12, 28, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IgnorePointer(ignoring: draft.busy, child: widget.header),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 20),
                        const _AnalyticsArt(),
                        const SizedBox(height: 30),
                        const Text(
                          'Ayúdanos a llegar a más personas',
                          style: TextStyle(
                            fontFamily: DopmiTokens.bodyFont,
                            fontSize: 26,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: DopmiTokens.ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Queremos saber qué campañas ayudan a conectar a más mascotas con futuros adoptantes.',
                          style: copy,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Con tu permiso, vinculamos tu actividad en Dopmi y la analítica de uso recibe información para medir nuestros anuncios.\n\nPuedes cambiar tu elección cuando quieras desde tu Perfil.',
                          style: copy,
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              foregroundColor: DopmiTokens.ink,
                              textStyle: const TextStyle(
                                fontFamily: DopmiTokens.bodyFont,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            iconAlignment: IconAlignment.end,
                            onPressed: draft.busy
                                ? null
                                : () => setState(
                                    () => draft.details = !draft.details,
                                  ),
                            label: const Text('Ver detalles y personalizar'),
                            icon: Icon(
                              draft.details
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 18,
                            ),
                          ),
                        ),
                        if (draft.details) ...[
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            key: const ValueKey('onboarding-google'),
                            title: const Text(
                              'Google Analytics (eventos de uso en la app)',
                              style: copy,
                            ),
                            value: draft.google == true,
                            onChanged: draft.busy
                                ? null
                                : (v) =>
                                      setState(() => draft.google = v == true),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            key: const ValueKey('onboarding-meta'),
                            title: const Text(
                              'Meta (instalaciones, aperturas e identificador publicitario)',
                              style: copy,
                            ),
                            value: canChooseMeta ? draft.meta : savedMeta,
                            onChanged: draft.busy || !canChooseMeta
                                ? null
                                : (v) => setState(() {
                                    draft.meta = v == true;
                                    if (!draft.meta) {
                                      draft.localDiagnostics = false;
                                    }
                                  }),
                          ),
                          if (canChooseMeta &&
                              !kIsWeb &&
                              defaultTargetPlatform == TargetPlatform.android)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              key: const ValueKey(
                                'onboarding-local-diagnostics',
                              ),
                              title: const Text(
                                'Diagnóstico local de instalaciones y aperturas',
                                style: copy,
                              ),
                              subtitle: const Text(
                                'Muestra los contadores de esta sesión solo en este dispositivo. '
                                'Puedes consultarlos o apagarlos en Cuenta y privacidad.',
                              ),
                              value: draft.localDiagnostics,
                              onChanged: draft.busy || !draft.meta
                                  ? null
                                  : (v) => setState(
                                      () => draft.localDiagnostics = v == true,
                                    ),
                            ),
                          const Text(
                            'Puedes activar o desactivar cada proveedor en Perfil → Cuenta y privacidad.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: DopmiTokens.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: DopmiTokens.muted,
                    textStyle: const TextStyle(
                      fontFamily: DopmiTokens.bodyFont,
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  onPressed: draft.busy ? null : () => _finish(false),
                  child: const Text(
                    'Continuar sin medición',
                    textAlign: TextAlign.center,
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: DopmiTokens.orangeButton,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    textStyle: const TextStyle(
                      fontFamily: DopmiTokens.bodyFont,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: draft.busy ? null : () => _finish(true),
                  child: const Text(
                    'Aceptar y continuar',
                    textAlign: TextAlign.center,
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

class _AnalyticsArt extends StatelessWidget {
  const _AnalyticsArt();
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: MediaQuery.withNoTextScaling(
          child: SizedBox(
            width: 272,
            height: 204,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 201,
                  height: 204,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white54,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: Colors.white70),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x2346281d),
                        offset: Offset(0, 12),
                        blurRadius: 30,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(17),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/onboarding/luna-card.png',
                          fit: BoxFit.cover,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                              stops: [.45, 1],
                            ),
                          ),
                        ),
                        const Positioned(
                          left: 10,
                          bottom: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Luna',
                                style: TextStyle(
                                  fontSize: 19,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Row(
                                children: [
                                  Icon(
                                    Icons.location_on_outlined,
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                  Text(
                                    'Monterrey, MX',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  bottom: 2,
                  right: 0,
                  child: Container(
                    height: 108,
                    width: 136,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xfffff9df), Colors.white],
                        stops: [0, .58],
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x2046281d),
                          offset: Offset(0, 12),
                          blurRadius: 28,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.favorite,
                          color: DopmiTokens.orange,
                          size: 28,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final fraction in const [.38, .55, .92, .72])
                              Container(
                                width: 14,
                                height: 48 * fraction,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xd9eb6425),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
