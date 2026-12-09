import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui.dart';
import '../profile/information_screens.dart';

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

class ExternalSupportScreen extends ConsumerStatefulWidget {
  const ExternalSupportScreen.forCase(String id, {super.key})
    : _parameter = 'caso',
      _value = id;

  const ExternalSupportScreen.forExpense(String id, {super.key})
    : _parameter = 'gasto',
      _value = id;

  const ExternalSupportScreen.guardian({super.key})
    : _parameter = 'guardian',
      _value = '1';

  final String _parameter, _value;

  Uri? get _destination {
    if (_parameter != 'guardian' &&
        (_value.length != 36 || !_uuid.hasMatch(_value))) {
      return null;
    }
    return Uri.https('dopmi-app.vercel.app', '/apoyar/', {
      _parameter: _value.toLowerCase(),
    });
  }

  @override
  ConsumerState<ExternalSupportScreen> createState() => _ExternalSupportState();
}

class _ExternalSupportState extends ConsumerState<ExternalSupportScreen> {
  bool opening = false;
  bool failed = false;

  Future<void> openSupport(Uri destination) async {
    if (opening) return;
    setState(() {
      opening = true;
      failed = false;
    });
    var opened = false;
    try {
      opened = await ref.read(informationLinkOpenerProvider)(destination);
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    setState(() {
      opening = false;
      failed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) {
    final destination = widget._destination;
    final guardian = widget._parameter == 'guardian';
    return InformationFrame(
      title: guardian ? 'Guardián mensual' : 'Apoyo puntual',
      fallback: guardian ? '/guardian' : '/rescue-cases',
      children: [
        if (destination == null)
          const Notice(
            'Este enlace de apoyo no es válido. Regresa al caso para abrirlo de nuevo.',
            isError: true,
          )
        else ...[
          InformationParagraph(
            guardian
                ? 'En el sitio de Dopmi puedes revisar y autorizar tu apoyo mensual.'
                : 'En el sitio de Dopmi puedes elegir cuánto aportar y confirmar tu apoyo.',
          ),
          const SizedBox(height: 16),
          ActionButton(
            'Continuar en el navegador',
            busy: opening,
            onPressed: () => openSupport(destination),
          ),
          if (failed)
            const Notice(
              'No se pudo abrir el navegador. Inténtalo de nuevo.',
              isError: true,
            ),
        ],
      ],
    );
  }
}
