import 'dart:async';

import 'package:dopmi_mobile/features/payments/external_support_screen.dart';
import 'package:dopmi_mobile/features/profile/information_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const id = '7c327eb7-e850-43a4-8764-d06a9d3aa1a4';
const openButton = 'Continuar en el navegador';

Future<void> showSupport(
  WidgetTester tester,
  ExternalSupportScreen screen,
  Future<bool> Function(Uri) open,
) => tester.pumpWidget(
  ProviderScope(
    overrides: [informationLinkOpenerProvider.overrideWithValue(open)],
    child: MaterialApp(home: screen),
  ),
);

void main() {
  final routes = {
    'caso=$id': const ExternalSupportScreen.forCase(id),
    'gasto=$id': ExternalSupportScreen.forExpense(id.toUpperCase()),
    'guardian=1': const ExternalSupportScreen.guardian(),
  };

  for (final route in routes.entries) {
    testWidgets('opens only the requested public support link: ${route.key}', (
      tester,
    ) async {
      final opened = <Uri>[];
      await showSupport(tester, route.value, (uri) async {
        opened.add(uri);
        return true;
      });
      expect(opened, isEmpty);
      await tester.tap(find.text(openButton));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(opened.map((uri) => uri.toString()), [
        'https://dopmi-app.vercel.app/apoyar/?${route.key}',
      ]);
    });
  }

  testWidgets('rejects an identifier carrying extra query data', (
    tester,
  ) async {
    await showSupport(
      tester,
      const ExternalSupportScreen.forExpense('$id?amount=100'),
      (_) async => fail('An invalid identifier reached the launcher'),
    );
    expect(find.text(openButton), findsNothing);
    expect(
      find.textContaining('Este enlace de apoyo no es válido'),
      findsOneWidget,
    );
  });

  testWidgets('prevents double opens and lets the user retry a failure', (
    tester,
  ) async {
    final first = Completer<bool>();
    var calls = 0;
    await showSupport(tester, const ExternalSupportScreen.guardian(), (_) {
      calls++;
      return calls == 1 ? first.future : Future.value(true);
    });
    await tester.tap(find.text(openButton));
    await tester.tap(find.text(openButton));
    await tester.pump();
    expect(calls, 1);
    first.completeError(StateError('No browser'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No se pudo abrir el navegador'),
      findsOneWidget,
    );
    await tester.tap(find.text(openButton));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.textContaining('No se pudo abrir el navegador'), findsNothing);
  });
}
