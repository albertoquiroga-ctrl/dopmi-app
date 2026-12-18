import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/meta_lifecycle_measurement.dart';
import '../../core/meta_lifecycle_notice.dart';
import '../../core/meta_lifecycle_provider.dart';
import '../../core/ui.dart';
import '../identity/identity_controller.dart' show configProvider;

/// Revokes this device permission without changing the account CAPI preference.
class MetaLifecyclePrivacyControl extends ConsumerStatefulWidget {
  const MetaLifecyclePrivacyControl({super.key});

  @override
  ConsumerState<MetaLifecyclePrivacyControl> createState() =>
      _MetaLifecyclePrivacyControlState();
}

class _MetaLifecyclePrivacyControlState
    extends ConsumerState<MetaLifecyclePrivacyControl> {
  bool busy = false, noticeVisible = false;
  String? error;

  Future<void> save(MetaLifecycleController controller, bool enabled) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await controller.setConsent(enabled);
      if (enabled &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(controller.foreground());
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = enabled
              ? 'No pudimos guardar esta elección. La medición sigue apagada.'
              : 'La medición se apagó para esta sesión, pero no pudimos guardar la elección. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(metaLifecycleControllerProvider);
    if (controller == null || (!controller.available && error == null)) {
      return const SizedBox.shrink();
    }
    final versionLabel = ref.watch(configProvider).versionLabel;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Instalaciones y aperturas con Meta'),
            subtitle: const Text(
              '$metaLifecyclePurpose Puedes apagarla aquí; la preferencia '
              'de los eventos de adopción con Meta se controla por separado.',
            ),
            value: controller.consent,
            onChanged:
                busy ||
                    controller.loading ||
                    (!controller.available && !controller.consent)
                ? null
                : (enabled) => save(controller, enabled),
          ),
          TextButton(
            onPressed: () => setState(() => noticeVisible = !noticeVisible),
            child: const Text('Aviso de instalaciones y aperturas'),
          ),
          if (noticeVisible) const Text(metaLifecycleNotice),
          if (!kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android &&
              controller.available &&
              controller.consent) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Diagnóstico local de instalaciones y aperturas',
              ),
              subtitle: const Text(
                'Muestra contadores solo en este dispositivo durante esta sesión. '
                'Se borran al apagar esta opción o retirar el permiso de medición.',
              ),
              value: controller.localDiagnosticsEnabled,
              onChanged: controller.setLocalDiagnostics,
            ),
            if (controller.localDiagnosticsEnabled)
              _LocalCounts(controller: controller, versionLabel: versionLabel),
          ],
          if (error != null) Notice(error!, isError: true),
          if (error != null && !controller.consent)
            TextButton(
              onPressed: busy ? null : () => save(controller, false),
              child: const Text('Volver a guardar desactivado'),
            ),
        ],
      ),
    );
  }
}

class _LocalCounts extends StatelessWidget {
  const _LocalCounts({required this.controller, required this.versionLabel});

  final MetaLifecycleController controller;
  final String versionLabel;

  static const stages = {
    MetaLifecycleStage.missingContext: 'Contexto del dispositivo ausente',
    MetaLifecycleStage.ineligibleInstall: 'Instalación no elegible',
    MetaLifecycleStage.attempted: 'Intentos de envío',
    MetaLifecycleStage.rejected: 'Rechazos explícitos',
    MetaLifecycleStage.accepted: 'Respuestas aceptadas',
    MetaLifecycleStage.indeterminate: 'Resultados indeterminados',
  };

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Versión $versionLabel', style: style),
        const SizedBox(height: 8),
        Table(
          columnWidths: const {
            0: FlexColumnWidth(2),
            1: FlexColumnWidth(),
            2: FlexColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                Text('Etapa', style: style),
                Text('Instalación', style: style, textAlign: TextAlign.center),
                Text('Apertura', style: style, textAlign: TextAlign.center),
              ],
            ),
            for (final stage in stages.entries)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(stage.value),
                  ),
                  for (final event in MetaLifecycleEvent.values)
                    if (event == MetaLifecycleEvent.activation &&
                        stage.key == MetaLifecycleStage.ineligibleInstall)
                      const SizedBox.shrink()
                    else
                      _count(event, stage),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _count(
    MetaLifecycleEvent event,
    MapEntry<MetaLifecycleStage, String> stage,
  ) {
    final total = controller.diagnosticCount(event, stage.key);
    final label = event == MetaLifecycleEvent.install
        ? 'Instalación'
        : 'Apertura';
    return Text(
      '$total',
      textAlign: TextAlign.center,
      semanticsLabel: '$label, ${stage.value}, $total',
    );
  }
}
