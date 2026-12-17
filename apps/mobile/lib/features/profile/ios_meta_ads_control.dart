import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ios_ad_measurement_notice.dart';
import '../../core/meta_ads_measurement.dart';
import '../identity/identity_controller.dart';

class IosMetaAdsControl extends ConsumerWidget {
  const IosMetaAdsControl({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(iosMetaAdsProvider);
    if (service == null) return const SizedBox.shrink();
    final identity = ref.watch(identityControllerProvider);
    return ListenableBuilder(
      listenable: identity,
      builder: (context, _) {
        final owner = identity.identity?.id;
        if (identity.loading || identity.error != null || owner == null) {
          return const SizedBox.shrink();
        }
        return _Preference(
          key: ValueKey(owner),
          owner: owner,
          service: service,
          compact: compact,
        );
      },
    );
  }
}

class _Preference extends ConsumerStatefulWidget {
  const _Preference({
    super.key,
    required this.owner,
    required this.service,
    required this.compact,
  });
  final String owner;
  final MetaAdsMeasurement service;
  final bool compact;

  @override
  ConsumerState<_Preference> createState() => _PreferenceState();
}

class _PreferenceState extends ConsumerState<_Preference> {
  bool busy = false;
  String? error;

  Future<void> save(bool enabled) async {
    if (busy) return;
    final owner = widget.owner;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.service.setPreference(owner, enabled);
      if (result != enabled) {
        error = enabled
            ? 'No se activó. Revisa el permiso de rastreo en Ajustes de iOS.'
            : 'No se confirmó el retiro. Intenta de nuevo.';
      }
    } catch (_) {
      error = enabled
          ? 'No se pudo confirmar la activación. Intenta de nuevo.'
          : 'No se confirmó el retiro en tu cuenta. Intenta de nuevo.';
    } finally {
      if (mounted) {
        ref.invalidate(iosMetaStatusProvider(owner));
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(iosMetaStatusProvider(widget.owner));
    final status = state.value;
    if (status == null) {
      if (widget.compact || !state.hasError) return const SizedBox.shrink();
      return Column(
        children: [
          TextButton(
            onPressed: () =>
                ref.invalidate(iosMetaStatusProvider(widget.owner)),
            child: const Text('Reintentar consulta del permiso de Meta en iOS'),
          ),
          if (widget.service.hasLocalChoice(widget.owner))
            TextButton(
              onPressed: busy ? null : () => save(false),
              child: const Text('Retirar el permiso de iOS de mi cuenta'),
            ),
          if (error != null) Semantics(liveRegion: true, child: Text(error!)),
        ],
      );
    }
    if (!status.enabled && !status.account) return const SizedBox.shrink();
    final active = status.local && status.account;
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Medición de adopciones con Meta en iOS'),
          subtitle: const Text(iosAdNotice),
          value: active,
          onChanged: busy || state.isLoading || (!active && !status.enabled)
              ? null
              : save,
        ),
        if (status.account && !active)
          TextButton(
            onPressed: busy ? null : () => save(false),
            child: const Text('Retirar el permiso de iOS de mi cuenta'),
          ),
        if (error != null) Semantics(liveRegion: true, child: Text(error!)),
      ],
    );
    if (!widget.compact) return controls;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text(
        'Medición opcional con Meta',
        style: TextStyle(fontSize: 14),
      ),
      children: [controls],
    );
  }
}
