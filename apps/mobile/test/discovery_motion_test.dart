import 'dart:async';
import 'dart:math' as math;

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/design_tokens.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/adoption/discovery_card_motion.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'community_test.dart' show FakeCommunity;
import 'fake_identity_repository.dart';
import 'rescue_test.dart' show FakeRescue;

import 'package:dopmi_mobile/features/rescue/rescue_repository.dart';

class PendingFavorite extends FakeCommunity {
  final result = Completer<void>();
  int saves = 0;
  @override
  Future<void> favorite(String id, bool saved) async {
    saves++;
    if (saves == 1) await result.future;
    await super.favorite(id, saved);
  }
}

class GuestCommunity extends FakeCommunity {
  @override
  String? get userId => null;
  int saves = 0;
  @override
  Future<void> favorite(String id, bool saved) async {
    saves++;
  }
}

class FailedSupportPhoto extends FakeRescue {
  int attempts = 0;
  @override
  Future<String> fileUrl(String path) async {
    attempts++;
    throw StateError('Synthetic rescue photo unavailable');
  }
}

class FailedPhotoCommunity extends FakeCommunity {
  int attempts = 0;
  @override
  Future<String> photoUrl(String path) async {
    attempts++;
    throw StateError('Synthetic photo unavailable');
  }
}

Widget teachingDeck({
  Object resetKey = 'first',
  bool enabled = true,
  bool reducedMotion = false,
  VoidCallback? onTap,
  ValueChanged<DiscoveryHintFrame>? onFrame,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reducedMotion),
    child: Center(
      child: DiscoverySwipeHint(
        resetKey: resetKey,
        enabled: enabled,
        builder: (context, frame) {
          onFrame?.call(frame);
          return KeyedSubtree(
            key: const ValueKey('teaching-stage'),
            child: frame.wrapStage(
              SizedBox(
                width: 240,
                height: 320,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: KeyedSubtree(
                        key: const ValueKey('teaching-next'),
                        child: frame.wrapNext(
                          const ColoredBox(color: Colors.blue),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: KeyedSubtree(
                        key: const ValueKey('teaching-current'),
                        child: frame.wrapCurrent(
                          StatefulBuilder(
                            key: const ValueKey('teaching-probe'),
                            builder: (_, _) => GestureDetector(
                              onTap: onTap,
                              child: const ColoredBox(color: Colors.orange),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  ),
);

Transform teachingTransform(WidgetTester tester, String layer) =>
    tester.widget<Transform>(
      find
          .descendant(
            of: find.byKey(ValueKey('teaching-$layer')),
            matching: find.byType(Transform),
          )
          .first,
    );

void main() {
  Future<FakeCommunity> open(
    WidgetTester tester, {
    bool large = false,
    bool guest = false,
    FakeCommunity? repository,
    RescueRepository? rescue,
  }) async {
    tester.view.physicalSize = large
        ? const Size(320, 640)
        : const Size(377, 852);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await tester.runAsync(font.load);
    final identity = FakeIdentityRepository()
      ..user = guest
          ? null
          : const Identity('one', 'fixture@example.test', verified: true);
    final repo = repository ?? FakeCommunity();
    repo.discoveryItems = [
      repo.post,
      Adoption({...repo.post.data, 'id': 'next', 'pet_name': 'Milo'}),
    ];
    final container = ProviderContainer(
      overrides: [
        identityRepositoryProvider.overrideWithValue(identity),
        communityRepositoryProvider.overrideWithValue(repo),
        if (rescue != null) rescueRepositoryProvider.overrideWithValue(rescue),
        routerInitialLocationProvider.overrideWithValue('/adoptions'),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await identity.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const DopmiApp()),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets(
    'swipe swaps orange between paw and either side and resets on cancel',
    (tester) async {
      await open(tester);
      AnimatedContainer button(String tooltip) =>
          tester.widget<AnimatedContainer>(
            find
                .ancestor(
                  of: find.byTooltip(tooltip).hitTestable(),
                  matching: find.byType(AnimatedContainer),
                )
                .first,
          );
      Color? fill(String tooltip) =>
          (button(tooltip).decoration as BoxDecoration).color;
      const paw = 'Ver detalle de la mascota';
      expect(fill(paw), DopmiTokens.orange);
      for (final direction in [-1.0, 1.0]) {
        final drag = await tester.startGesture(
          tester.getCenter(find.text('Luna')),
        );
        await drag.moveBy(Offset(48 * direction, 0));
        await tester.pump();
        expect(fill(paw), Colors.white);
        expect(button(paw).constraints!.maxWidth, closeTo(61, .1));
        expect(fill(direction > 0 ? 'Me gusta' : 'Pasar'), DopmiTokens.orange);
        expect(fill(direction < 0 ? 'Me gusta' : 'Pasar'), Colors.white);
        await drag.moveBy(Offset(48 * direction, 0));
        await tester.pump();
        expect(button(paw).constraints!.maxWidth, 58);
        await drag.cancel();
        await tester.pumpAndSettle();
        expect(fill(paw), DopmiTokens.orange);
        expect(fill('Pasar'), Colors.white);
        expect(fill('Me gusta'), Colors.white);
      }
    },
  );

  testWidgets(
    'guest save requests login without advancing or writing favorite',
    (tester) async {
      final repo = GuestCommunity();
      await open(tester, repository: repo, guest: true);
      await tester.drag(find.text('Luna'), const Offset(180, 0));
      await tester.pumpAndSettle();
      expect(repo.saves, 0);
      expect(
        find.text('No pudimos guardar a Luna. Intenta de nuevo.'),
        findsNothing,
      );
      expect(find.text('Inicia sesión'), findsWidgets);
      final context = tester.element(find.text('Inicia sesión').first);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Milo').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('photo retry receives tap through decorative gradient', (
    tester,
  ) async {
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);
    final repo = FailedPhotoCommunity();
    repo.post = Adoption({
      ...repo.post.data,
      'photos': ['fixture/missing'],
    });
    await open(tester, repository: repo);
    final before = repo.attempts;
    expect(before, greaterThan(0));
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('discovery-motion-post')),
        matching: find.text('Cargar foto'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.attempts, greaterThan(before));
    expect(find.text('Luna'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('support photo retry receives tap without opening case', (
    tester,
  ) async {
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);
    final repo = FailedPhotoCommunity()
      ..supportItems = [
        SupportOpportunity({
          'case_id': 'case-one',
          'expense_id': 'expense-one',
          'pet_name': 'Choco',
          'expense_title': 'Tratamiento',
          'reimbursable_cents': 10000,
          'funded_cents': 2500,
          'photo': 'fixture/missing-support',
        }),
      ];
    final rescue = FailedSupportPhoto();
    await open(tester, repository: repo, rescue: rescue);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Pasar').hitTestable());
      await tester.pumpAndSettle();
    }
    final before = rescue.attempts;
    expect(before, greaterThan(0));
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('discovery-motion-support-expense-one')),
        matching: find.text('Cargar foto'),
      ),
    );
    await tester.pumpAndSettle();
    expect(rescue.attempts, greaterThan(before));
    expect(find.text('Choco'), findsOneWidget);
    expect(find.text('Apoya con sus necesidades'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'guest contact opens login before confirmation and preserves card',
    (tester) async {
      await open(tester, repository: GuestCommunity(), guest: true);
      await tester.tap(
        find.byTooltip('Ver detalle de la mascota').hitTestable(),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Quiero saber más'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quiero saber más').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Inicia sesión'), findsWidgets);
      expect(find.text('Sí, contactar rescatista'), findsNothing);
      Navigator.of(tester.element(find.text('Inicia sesión').first)).pop();
      await tester.pumpAndSettle();
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Milo').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final large in [false, true]) {
    for (final right in [false, true]) {
      testWidgets(
        'burst pointer movement accumulates before redraw: $large/$right',
        (tester) async {
          final repo = await open(tester, large: large);
          final gesture = await tester.startGesture(
            tester.getCenter(find.text('Luna')),
          );
          for (var step = 0; step < 4; step++) {
            await gesture.moveBy(Offset(right ? 40 : -40, 0));
          }
          await tester.pump();
          final motion = tester.widget<DiscoveryCardMotion>(
            find.byKey(const ValueKey('discovery-motion-post')),
          );
          expect(motion.translation, closeTo(right ? 160 : -160, .001));
          await gesture.up();
          await tester.pumpAndSettle();
          expect(find.text('Milo').hitTestable(), findsOneWidget);
          expect(repo.post.saved, right);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final distance in [-9.0, -8.0, -7.0, 7.0, 8.0, 9.0]) {
    testWidgets('reference tap versus short drag boundary: $distance pixels', (
      tester,
    ) async {
      final repo = await open(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Luna')),
      );
      await gesture.moveBy(Offset(distance, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        find.text('Quiero saber más'),
        distance.abs() < 8 ? findsOneWidget : findsNothing,
      );
      expect(repo.post.saved, false);
      expect(find.text('Milo').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'card follows finger immediately, threshold returns, cancel never saves, exit lasts 280ms',
    (tester) async {
      final repo = await open(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Luna')),
      );
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      final motion = tester.widget<DiscoveryCardMotion>(
        find.byKey(const ValueKey('discovery-motion-post')),
      );
      expect(motion.duration, Duration.zero);
      expect(motion.translation, closeTo(60, .1));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(repo.post.saved, false);
      expect(find.text('Luna'), findsOneWidget);
      await tester.drag(find.text('Luna'), const Offset(-105, 0));
      await tester.pumpAndSettle();
      expect(find.text('Luna'), findsOneWidget);
      await tester.tap(find.byTooltip('Pasar').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Milo').hitTestable(), findsNothing);
      await tester.pump(const Duration(milliseconds: 140));
      final incoming = find.byKey(const ValueKey('discovery-motion-next'));
      await tester.pump();
      final incomingTransform = find
          .descendant(of: incoming, matching: find.byType(Transform))
          .first;
      // The complete next card is already centered underneath the outgoing
      // card; promoting it must never replay a lateral entrance.
      expect(
        tester.widget<Transform>(incomingTransform).transform.storage[12],
        0,
      );
      await tester.pump(const Duration(milliseconds: 125));
      expect(
        tester.widget<Transform>(incomingTransform).transform.storage[12],
        0,
      );
      await tester.pumpAndSettle();
      expect(find.text('Milo').hitTestable(), findsOneWidget);
      final next = tester.widget<DiscoveryCardMotion>(
        find.byKey(const ValueKey('discovery-motion-next')),
      );
      expect(next.translation, 0);
    },
  );

  for (final right in [false, true]) {
    testWidgets(
      'incoming card follows a new gesture immediately; right=$right',
      (tester) async {
        final repo = await open(tester);
        await tester.tap(
          find.byTooltip(right ? 'Me gusta' : 'Pasar').hitTestable(),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 280));
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump();
        final incoming = find.byKey(const ValueKey('discovery-motion-next'));
        Transform rendered() => tester.widget<Transform>(
          find.descendant(of: incoming, matching: find.byType(Transform)).first,
        );
        expect(rendered().transform.storage[12], 0);
        await tester.pump(const Duration(milliseconds: 125));
        // Source clientX uses screen coordinates even while the card rotates.
        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Milo').hitTestable()),
        );
        await gesture.moveBy(const Offset(30, 0));
        await tester.pump();
        expect(rendered().transform.storage[12], closeTo(30, .001));
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(rendered().transform.storage[12], 0);
        expect(repo.post.saved, right);
        expect(find.text('Milo').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'returning from favorites preserves the card without replaying entry',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      await tester.tap(find.byTooltip('Pasar').hitTestable());
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('discovery-motion-next'));
      final originalState = tester.state(card);
      await tester.tap(find.bySemanticsLabel('Mis match'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Adoptar'));
      await tester.pump();
      expect(tester.state(card), same(originalState));
      expect(find.text('Milo').hitTestable(), findsOneWidget);
      final transform = tester.widget<Transform>(
        find.descendant(of: card, matching: find.byType(Transform)).first,
      );
      expect(transform.transform.storage[12], 0);
      await tester.pump(const Duration(milliseconds: 125));
      expect(
        tester
            .widget<Transform>(
              find.descendant(of: card, matching: find.byType(Transform)).first,
            )
            .transform
            .storage[12],
        0,
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
  for (final reduced in [false, true]) {
    testWidgets('support entry and interrupted gesture; reduced=$reduced', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final repo = FakeCommunity()
        ..supportItems = [
          SupportOpportunity({
            'case_id': 'case-one',
            'expense_id': 'expense-one',
            'pet_name': 'Choco',
            'expense_title': 'Tratamiento',
            'reimbursable_cents': 10000,
            'funded_cents': 2500,
          }),
        ];
      await open(tester, repository: repo);
      await tester.tap(find.byTooltip('Pasar').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pasar').hitTestable());
      await tester.pump();
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 280));
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pump();
      final incoming = find.byKey(
        const ValueKey('discovery-motion-support-expense-one'),
      );
      Transform rendered() => tester.widget<Transform>(
        find.descendant(of: incoming, matching: find.byType(Transform)).first,
      );
      expect(rendered().transform.storage[12], 0);
      if (!reduced) await tester.pump(const Duration(milliseconds: 125));
      // Support uses the same Source screen-coordinate gesture.
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Choco')),
      );
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(rendered().transform.storage[12], closeTo(30, .001));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(rendered().transform.storage[12], 0);
      expect(repo.post.saved, false);
      expect(find.text(r'$25 de $100'), findsOneWidget);
      expect(find.text('Apoya con sus necesidades'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('small screen large text keeps species and actions reachable', (
    tester,
  ) async {
    await open(tester, large: true);
    await tester.scrollUntilVisible(find.byTooltip('Pasar').hitTestable(), 200);
    await Scrollable.ensureVisible(
      tester.element(find.byTooltip('Pasar').hitTestable()),
      alignment: .25,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pasar').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Milo').hitTestable(), findsOneWidget);
  });
  testWidgets(
    'slow favorite does not delay next card and failure offers persistence retry',
    (tester) async {
      final repo = PendingFavorite();
      await open(tester, repository: repo);
      final likePosition = tester.getCenter(
        find.byTooltip('Me gusta').hitTestable(),
      );
      final passPosition = tester.getCenter(
        find.byTooltip('Pasar').hitTestable(),
      );
      await tester.tap(find.byTooltip('Me gusta').hitTestable());
      await tester.pump();
      final pendingMotion = tester.widget<DiscoveryCardMotion>(
        find.byKey(const ValueKey('discovery-motion-post')),
      );
      expect(pendingMotion.translation, greaterThan(0));
      expect(pendingMotion.duration, const Duration(milliseconds: 280));
      await tester.tapAt(likePosition);
      await tester.tapAt(passPosition);
      await tester.pump(const Duration(milliseconds: 400));
      expect(repo.saves, 1);
      expect(find.text('Milo').hitTestable(), findsOneWidget);
      expect(repo.post.saved, false);
      repo.result.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      expect(find.text('Milo').hitTestable(), findsOneWidget);
      expect(
        find.text('No pudimos guardar a Luna. Intenta de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Volver a intentar'), findsOneWidget);
      final motion = tester.widget<DiscoveryCardMotion>(
        find.byKey(const ValueKey('discovery-motion-next')),
      );
      expect(motion.translation, 0);
      await tester.ensureVisible(find.text('Volver a intentar'));
      await tester.tap(find.text('Volver a intentar'));
      await tester.pumpAndSettle();
      expect(repo.saves, 2);
      expect(repo.post.saved, true);
      expect(
        find.text('No pudimos guardar a Luna. Intenta de nuevo.'),
        findsNothing,
      );
      expect(find.text('Milo').hitTestable(), findsOneWidget);
    },
  );
  testWidgets(
    'favorite confirmation shares the exit time instead of delaying it',
    (tester) async {
      final repo = PendingFavorite();
      await open(tester, repository: repo);
      await tester.tap(find.byTooltip('Me gusta').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(find.text('Milo').hitTestable(), findsNothing);
      repo.result.complete();
      await tester.pump();
      expect(repo.post.saved, true);
      expect(find.text('Milo').hitTestable(), findsNothing);
      await tester.pump(const Duration(milliseconds: 140));
      // Flutter marks a simulation done strictly after its nominal duration.
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(find.text('Milo').hitTestable(), findsOneWidget);
      expect(repo.saves, 1);
    },
  );
  testWidgets('reduced motion advances without a timed exit', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    await tester.tap(find.byTooltip('Pasar').hitTestable());
    await tester.pump();
    expect(find.text('Milo').hitTestable(), findsOneWidget);
    expect(find.text('Luna'), findsNothing);
  });

  testWidgets(
    'a short drag returns on the CSS curve and a new drag interrupts it',
    (tester) async {
      final repo = await open(tester);
      final first = await tester.startGesture(
        tester.getCenter(find.text('Luna')),
      );
      await first.moveBy(const Offset(60, 0));
      await tester.pump();
      await first.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 125));
      Transform rendered() => tester.widget<Transform>(
        find
            .descendant(
              of: find.byKey(const ValueKey('discovery-motion-post')),
              matching: find.byType(Transform),
            )
            .first,
      );
      final remaining = 1 - const Cubic(.22, 1, .36, 1).transform(.5);
      expect(rendered().transform.storage[12], closeTo(60 * remaining, .001));
      expect(
        math.atan2(
              rendered().transform.storage[1],
              rendered().transform.storage[0],
            ) *
            180 /
            math.pi,
        closeTo(60 / 28 * remaining, .00001),
      );
      final second = await tester.startGesture(
        tester.getCenter(find.text('Luna')),
      );
      await second.moveBy(const Offset(-30, 0));
      await tester.pump();
      expect(rendered().transform.storage[12], closeTo(-30, .001));
      await second.cancel();
      await tester.pumpAndSettle();
      expect(rendered().transform.storage[12], 0);
      expect(find.text('Luna'), findsOneWidget);
      expect(repo.post.saved, false);
    },
  );

  testWidgets(
    'exit frames interpolate CSS angle and translation independently',
    (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Pasar').hitTestable());
      await tester.pump();
      final destination = tester
          .widget<DiscoveryCardMotion>(
            find.byKey(const ValueKey('discovery-motion-post')),
          )
          .translation;

      for (final elapsed in [70, 140, 210]) {
        await tester.pump(const Duration(milliseconds: 70));
        final progress = const Cubic(.22, 1, .36, 1).transform(elapsed / 280);
        final rendered = tester.widget<Transform>(
          find
              .descendant(
                of: find.byKey(const ValueKey('discovery-motion-post')),
                matching: find.byType(Transform),
              )
              .first,
        );
        final matrix = rendered.transform;
        expect(matrix.storage[12], closeTo(destination * progress, .001));
        expect(
          math.atan2(matrix.storage[1], matrix.storage[0]) * 180 / math.pi,
          closeTo(-18 * progress, .00001),
        );
        expect(matrix.determinant(), closeTo(1, .00001));
      }
      await tester.pumpAndSettle();
      expect(find.text('Milo').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'deck teaching follows f693 entry and swipe keyframes then expires',
    (tester) async {
      late DiscoveryHintFrame frame;
      await tester.pumpWidget(teachingDeck(onFrame: (value) => frame = value));
      final opacity = find
          .descendant(
            of: find.byKey(const ValueKey('teaching-stage')),
            matching: find.byType(Opacity),
          )
          .first;
      expect(tester.widget<Opacity>(opacity).opacity, 0);
      await tester.pump(const Duration(milliseconds: 275));
      final entry = const Cubic(.22, 1, .36, 1).transform(.5);
      expect(tester.widget<Opacity>(opacity).opacity, closeTo(entry, .00001));
      await tester.pump(const Duration(milliseconds: 582)); // 450 + 1850 * .22.
      final current = teachingTransform(tester, 'current').transform;
      expect(current.storage[12], closeTo(-26, .0001));
      expect(
        math.atan2(current.storage[1], current.storage[0]) * 180 / math.pi,
        closeTo(-5, .0001),
      );
      await tester.pump(const Duration(milliseconds: 481)); // 450 + 1850 * .48.
      final next = teachingTransform(tester, 'next').transform;
      expect(
        math.atan2(next.storage[1], next.storage[0]) * 180 / math.pi,
        closeTo(2, .0001),
      );
      expect(next.determinant(), closeTo(.99 * .99, .0001));
      await tester.pump(const Duration(milliseconds: 1862));
      expect(frame.active, isFalse);
      expect(
        teachingTransform(tester, 'current').transform.isIdentity(),
        isTrue,
      );
      expect(teachingTransform(tester, 'next').transform.isIdentity(), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'first pointer cancels teaching without remounting the card or consuming its tap',
    (tester) async {
      var taps = 0;
      late DiscoveryHintFrame frame;
      await tester.pumpWidget(
        teachingDeck(onTap: () => taps++, onFrame: (value) => frame = value),
      );
      final probe = find.byKey(const ValueKey('teaching-probe'));
      final state = tester.state(probe);
      await tester.pump(const Duration(milliseconds: 857));
      final gesture = await tester.startGesture(tester.getCenter(probe));
      await tester.pump();
      expect(frame.active, isFalse);
      expect(
        teachingTransform(tester, 'current').transform.isIdentity(),
        isTrue,
      );
      expect(tester.state(probe), same(state));
      expect(taps, 0);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.state(probe), same(state));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'teaching resets only for a new deck key and respects reduced motion',
    (tester) async {
      late DiscoveryHintFrame frame;
      Future<void> show({
        Object reset = 'first',
        bool enabled = true,
        bool reduce = false,
      }) => tester.pumpWidget(
        teachingDeck(
          resetKey: reset,
          enabled: enabled,
          reducedMotion: reduce,
          onFrame: (value) => frame = value,
        ),
      );
      await show();
      await tester.pump(const Duration(milliseconds: 500));
      expect(frame.active, isTrue);
      await show(enabled: false);
      await show();
      expect(frame.active, isFalse);
      await show(reset: 'filtered');
      expect(frame.active, isTrue);
      await show(reset: 'reduced', reduce: true);
      expect(frame.active, isFalse);
      expect(
        teachingTransform(tester, 'current').transform.isIdentity(),
        isTrue,
      );
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
