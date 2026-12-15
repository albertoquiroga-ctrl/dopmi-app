import 'package:dopmi_mobile/features/adoption/swipe_tutorial_gate.dart';
import 'package:dopmi_mobile/features/adoption/swipe_tutorial.dart';
import 'package:dopmi_mobile/features/adoption/swipe_tutorial_store.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SwipeTutorialStore receipts;
  late ProviderContainer container;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [installationPreferencesProvider.overrideWithValue(prefs)],
    );
    receipts = container.read(swipeTutorialStoreProvider)!;
  });
  tearDown(() => container.dispose());

  Future<void> render(
    WidgetTester tester, {
    String? actor = 'one',
    bool eligible = true,
    bool ready = true,
  }) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: SwipeTutorialGate(
          actor: actor,
          eligible: eligible,
          ready: ready,
          child: const Text('Catálogo real'),
        ),
      ),
    ),
  );

  testWidgets(
    'hydrated receipt skips teaching on the first frame; TEST reset works',
    (tester) async {
      await receipts.setDone(true);
      await render(tester);
      expect(find.byType(SwipeTutorial), findsNothing);
      expect(find.text('Catálogo real'), findsOneWidget);
      await render(tester, eligible: false);
      await receipts.setDone(false);
      container.invalidate(swipeTutorialStoreProvider);
      await render(tester);
      expect(find.byType(SwipeTutorial), findsOneWidget);
      expect(find.text('Catálogo real'), findsNothing);
    },
  );

  testWidgets(
    'guest, other routes and pending location never spend the first view',
    (tester) async {
      await render(tester, actor: null);
      await render(tester, eligible: false);
      await render(tester, ready: false);
      expect(receipts.seen, isFalse);
      expect(find.text('Catálogo real'), findsNothing);
      await render(tester);
      expect(receipts.seen, isTrue);
      expect(receipts.done, isFalse);
      await render(tester, ready: false);
      expect(find.byType(SwipeTutorial), findsOneWidget);
      final stale = tester
          .widget<SwipeTutorial>(find.byType(SwipeTutorial))
          .onDone;
      await render(tester, actor: 'two');
      stale();
      expect(receipts.done, isFalse);
      expect(find.byType(SwipeTutorial), findsNothing);
      expect(find.text('Catálogo real'), findsOneWidget);
    },
  );

  testWidgets('manual close remains completed after account switch', (
    tester,
  ) async {
    await render(tester);
    tester.widget<SwipeTutorial>(find.byType(SwipeTutorial)).onDone();
    await tester.pump();
    expect(receipts.done, isTrue);
    await render(tester, actor: null);
    await render(tester, actor: 'two');
    expect(find.byType(SwipeTutorial), findsNothing);
    expect(find.text('Catálogo real'), findsOneWidget);
  });
}
