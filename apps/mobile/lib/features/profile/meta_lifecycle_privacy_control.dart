import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/meta_lifecycle_notice.dart';
import '../../core/meta_lifecycle_measurement.dart';
import '../../core/meta_lifecycle_provider.dart';
import '../../core/ui.dart';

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
