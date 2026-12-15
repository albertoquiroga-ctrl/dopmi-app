import 'package:dopmi_mobile/features/adoption/swipe_tutorial.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int closes = 0;
  final card = find.byKey(const ValueKey('swipe-tutorial-card'));
  Future<void> start(
    WidgetTester tester, {
    bool large = false,
    bool reduced = false,
  }) async {
    closes = 0;
    tester.view.physicalSize = large
        ? const Size(320, 640)
        : const Size(377, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            disableAnimations: reduced,
            textScaler: TextScaler.linear(large ? 2 : 1),
          ),
          child: SwipeTutorial(onDone: () => closes++),
        ),
      ),
    );
    expect(find.text('¡Bienvenido a la manada!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Paso 1 de 2'), findsOneWidget);
    expect(find.text('Rocky'), findsOneWidget);
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pump();
    await t.tap(target);
    await t.pump(const Duration(milliseconds: 350));
    await t.pump();
  }

  testWidgets('short swipe stays, two swipes then photo, back to Rocky', (
    tester,
  ) async {
    await start(tester);
    final hand = find.byKey(const ValueKey('swipe-tutorial-hand'));
    final x = tester.getCenter(hand).dx;
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getCenter(hand).dx, isNot(x));
    await tester.drag(card, const Offset(65, 0));
    await tester.pump();
    expect(find.text('Rocky'), findsOneWidget);
    for (final dx in [120.0, -120.0]) {
      final gesture = await tester.startGesture(tester.getCenter(card));
      await gesture.moveBy(Offset(dx.sign * 20, 0));
      await gesture.moveBy(Offset(dx.sign * 100, 0));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Luna'), findsOneWidget);
    }
    expect(find.text('Paso 2 de 2'), findsOneWidget);
    await tap(tester, find.text('Luna'));
    expect(find.text('Detalle de práctica'), findsOneWidget);
    await tap(tester, find.byTooltip('Regresar al paso anterior'));
    expect(find.text('Rocky'), findsOneWidget);
    expect(closes, 0);
  });

  for (final large in [false, true]) {
    testWidgets('buttons and paw open practice detail once. Large $large', (
      tester,
    ) async {
      await start(tester, large: large, reduced: true);
      final hand = find.byKey(const ValueKey('swipe-tutorial-hand'));
      final x = tester.getCenter(hand);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getCenter(hand), x);
      await tap(tester, find.byTooltip('Descartar'));
      expect(find.text('Luna'), findsOneWidget);
      await tap(tester, find.byTooltip('Guardar'));
      expect(
        find.text('Toca la foto o el botón de la huellita'),
        findsOneWidget,
      );
      await tap(tester, find.byTooltip('Ver perfil de la mascota'));
      expect(find.text('¡Estás listo!'), findsOneWidget);
      await tap(tester, find.text('Finalizar'));
      await tester.binding.handlePopRoute();
      expect(closes, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pulling instructions down closes once', (tester) async {
    await start(tester);
    await tester.drag(find.text('Paso 1 de 2'), const Offset(0, 100));
    expect(closes, 1);
  });

  testWidgets('system back during welcome cancels all timers', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SwipeTutorial(onDone: () => closes++)),
    );
    final before = closes;
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 4));
    expect(closes, before + 1);
    expect(find.text('Rocky'), findsNothing);
  });
}
