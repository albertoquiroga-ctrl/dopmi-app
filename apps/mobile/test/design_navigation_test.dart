import 'package:flutter/rendering.dart';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config/adoption_only_build.dart';
import 'package:dopmi_mobile/core/navigation.dart';
import 'package:dopmi_mobile/core/ui.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/identity/experience_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:dopmi_mobile/features/rescue/rescue_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'community_test.dart' show FakeCommunity;
import 'fake_identity_repository.dart';
import 'rescue_test.dart' show FakeRescue;

void main() {
  testWidgets('adopter destinations stay centered with or without Store', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();

    String? selected;
    for (final storeEnabled in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: DopmiBottomBar(
              rescuer: false,
              selectedPath: storeEnabled ? '/store' : '/adoptions',
              storeEnabled: storeEnabled,
              onSelected: (destination) => selected = destination.path,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(DopmiBottomBar));
      final first = tester.getRect(find.bySemanticsLabel('Adoptar'));
      final last = tester.getRect(find.bySemanticsLabel('Perfil'));
      expect((first.left + last.right) / 2, closeTo(bar.center.dx, .01));
      final store = find.bySemanticsLabel('Tienda');
      final showStore =
          storeEnabled && (!adoptionOnlyBuild || storeAmazonAvailable);
      expect(store, showStore ? findsOneWidget : findsNothing);
      if (showStore) {
        expect(tester.getSize(store), const Size(48, 48));
        await tester.tap(store);
        expect(selected, '/store');
      }
      expect(tester.takeException(), isNull);
    }
    semantics.dispose();
  }, variant: TargetPlatformVariant({TargetPlatform.android}));

  testWidgets(
    'storefront icon keeps the same artwork and highlights selection',
    (tester) async {
      if (adoptionOnlyBuild && !storeAmazonAvailable) return;
      final semantics = tester.ensureSemantics();

      for (final preview in [false, true]) {
        ColorFilter? inactiveColor;
        for (final selected in [false, true]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                bottomNavigationBar: DopmiBottomBar(
                  rescuer: false,
                  selectedPath: selected ? '/store' : '/adoptions',
                  storeEnabled: true,
                  storePreview: preview,
                  onSelected: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final store = find.bySemanticsLabel(
            preview ? 'Vista previa de Tienda' : 'Tienda',
          );
          final icon = tester.widget<SvgPicture>(
            find.descendant(of: store, matching: find.byType(SvgPicture)),
          );
          expect(
            (icon.bytesLoader as SvgAssetLoader).assetName,
            'assets/navigation/icon-shop.svg',
          );
          if (selected) {
            expect(icon.colorFilter, isNot(inactiveColor));
          } else {
            inactiveColor = icon.colorFilter;
          }
        }
      }
      semantics.dispose();
    },
  );

  testWidgets(
    'restoring a rescuer opens their home without changing permissions',
    (tester) async {
      final identity = FakeIdentityRepository()
        ..user = const Identity('one', 'ana@example.test', verified: true)
        ..profile = const Profile(
          id: 'one',
          name: 'Ana',
          phone: '',
          city: '',
          mode: 'rescuer',
          intent: 'rescue',
          status: 'active',
          termsVersion: currentTermsVersion,
          privacyVersion: currentPrivacyVersion,
          adultConfirmed: true,
        );
      final container = ProviderContainer(
        overrides: [
          identityRepositoryProvider.overrideWithValue(identity),
          communityRepositoryProvider.overrideWithValue(FakeCommunity()),
          rescueRepositoryProvider.overrideWithValue(FakeRescue()),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await identity.changes.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const DopmiApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(routerProvider).state.uri.path, '/rescuer');
      expect(find.text('Casos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final intent in ['adopt', 'donate', 'rescue']) {
    testWidgets(
      'onboarding $intent preserves intent and back navigation with large text',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final identity = FakeIdentityRepository();
        final container = ProviderContainer(
          overrides: [
            identityRepositoryProvider.overrideWithValue(identity),
            communityRepositoryProvider.overrideWithValue(FakeCommunity()),
            routerInitialLocationProvider.overrideWithValue(
              '/onboarding?intent=$intent',
            ),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await identity.changes.close();
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const DopmiApp(),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        final next = find.widgetWithText(FilledButton, 'Continuar');
        final finish = find.widgetWithText(
          FilledButton,
          intent == 'adopt'
              ? 'Quiero adoptar'
              : intent == 'donate'
              ? 'Quiero ayudar'
              : 'Empezar',
        );
        await tap(next);
        expect(finish, findsOneWidget);
        await tap(find.byTooltip('Volver'));
        expect(next, findsOneWidget);
        await tap(next);
        await tap(finish);
        if (intent != 'donate') await tap(find.text('Continuar sin medición'));
        await tap(find.widgetWithText(FilledButton, 'Crea una cuenta'));
        final uri = container.read(routerProvider).state.uri;
        expect(uri.path, '/signup');
        expect(uri.queryParameters['intent'], intent);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('favorites can return to Adoptar from the donor navigation', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final identity = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true);
    final container = ProviderContainer(
      overrides: [
        identityRepositoryProvider.overrideWithValue(identity),
        communityRepositoryProvider.overrideWithValue(FakeCommunity()),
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

    await tester.tap(find.bySemanticsLabel('Mis match'));
    await tester.pumpAndSettle();
    expect(container.read(routerProvider).state.uri.path, '/messages');

    await tester.tap(find.bySemanticsLabel('Adoptar'));
    await tester.pumpAndSettle();
    expect(container.read(routerProvider).state.uri.path, '/adoptions');
    expect(find.text('Luna'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
  testWidgets('donor favorites navigation uses the real messages branch', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final identity = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true);
    final container = ProviderContainer(
      overrides: [
        identityRepositoryProvider.overrideWithValue(identity),
        communityRepositoryProvider.overrideWithValue(FakeCommunity()),
        routerInitialLocationProvider.overrideWithValue('/profile'),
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
    await tester.tap(find.bySemanticsLabel('Mis match'));
    await tester.pumpAndSettle();
    expect(container.read(routerProvider).state.uri.path, '/messages');
    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byType(DopmiBottomBar),
          matching: find.bySemanticsLabel('Mis match'),
        ),
      ),
      matchesSemantics(
        label: 'Mis match',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.bySemanticsLabel('Perfil'));
    await tester.pumpAndSettle();
    expect(container.read(routerProvider).state.uri.path, '/profile');
    expect(find.text('Ana'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
  testWidgets('switching accounts removes an unsaved private profile draft', (
    tester,
  ) async {
    final identity = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true);
    final container = ProviderContainer(
      overrides: [
        identityRepositoryProvider.overrideWithValue(identity),
        communityRepositoryProvider.overrideWithValue(FakeCommunity()),
        routerInitialLocationProvider.overrideWithValue('/basic-info'),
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
    for (
      var attempt = 0;
      attempt < 8 && find.byType(TextFormField).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
      await tester.pumpAndSettle();
    }
    await tester.enterText(
      find.byType(TextFormField).first,
      'Borrador privado',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    expect(find.text('Borrador privado'), findsOneWidget);
    identity.profile = const Profile(
      id: 'two',
      name: 'Bea',
      phone: '',
      city: '',
      mode: 'donor',
      intent: 'adopt',
      status: 'active',
      termsVersion: currentTermsVersion,
      privacyVersion: currentPrivacyVersion,
      adultConfirmed: true,
    );
    identity.emit(
      const IdentityEvent(Identity('two', 'bea@example.test', verified: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Borrador privado', skipOffstage: false), findsNothing);
    container.read(routerProvider).go('/profile');
    await tester.pumpAndSettle();
    expect(find.text('Bea'), findsWidgets);
    await container.read(identityControllerProvider).logout();
    await tester.pumpAndSettle();
    expect(find.text('Borrador privado', skipOffstage: false), findsNothing);
    expect(container.read(experienceProvider).value, AccountExperience.donor);
  });

  for (final rescuer in [false, true]) {
    testWidgets(
      'navigation remains usable at 320px and 200% text, rescuer=$rescuer',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        String? selected;
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            theme: dopmiTheme(rescuer: rescuer),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                bottomNavigationBar: DopmiBottomBar(
                  rescuer: rescuer,
                  selectedPath: '/profile',
                  onSelected: (item) => selected = item.path,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final target = find.bySemanticsLabel(rescuer ? 'Casos' : 'Apoyar');
        expect(target, findsOneWidget);
        if (!rescuer) {
          expect(find.text('Apoyar'), findsNothing);
          expect(find.bySemanticsLabel('Mis match'), findsOneWidget);
          expect(tester.getSize(target), const Size(48, 48));
        }
        expect(
          tester
              .getSemantics(find.bySemanticsLabel(rescuer ? 'Casos' : 'Apoyar'))
              .getSemanticsData()
              .hasAction(SemanticsAction.tap),
          isTrue,
        );
        if (rescuer) {
          final bar = tester.getRect(find.byType(DopmiBottomBar));
          for (final destination in rescuerDestinations) {
            final button = find.bySemanticsLabel(destination.label);
            if (destination.path == '/publish') {
              expect(tester.getSize(button), const Size(58, 58));
              await tester.tap(button);
              expect(selected, destination.path);
              continue;
            }
            final label = find.text(destination.label);
            final paragraph = tester.renderObject<RenderParagraph>(label);
            expect(paragraph.didExceedMaxLines, isFalse);
            expect(
              paragraph.getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: destination.label.length,
                ),
              ),
              hasLength(1),
            );
            final bounds = tester.getRect(label);
            expect(bar.contains(bounds.topLeft), isTrue);
            expect(bar.contains(bounds.bottomRight), isTrue);
            expect(
              tester
                  .getRect(button)
                  .overlaps(tester.getRect(find.bySemanticsLabel('Publicar'))),
              isFalse,
            );
            expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
            expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
            await tester.tap(button);
            expect(selected, destination.path);
          }
        }
        await tester.tap(target);
        expect(selected, rescuer ? '/my-cases' : '/rescue-cases');
        expect(tester.takeException(), isNull);
        semantics.dispose();
      },
    );
  }
}
