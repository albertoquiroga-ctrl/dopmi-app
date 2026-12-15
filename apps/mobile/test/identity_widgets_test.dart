import 'dart:async';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/core/ui.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/adoption/location_selection.dart';
import 'package:dopmi_mobile/features/adoption/location_service.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/auth_screens.dart';
import 'package:dopmi_mobile/features/identity/auth_ui.dart';
import 'package:dopmi_mobile/features/identity/privacy_notice_screen.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'auth_test_actions.dart';
import 'community_test.dart' show FakeCommunity;
import 'fake_identity_repository.dart';
import 'fake_account_photo_repository.dart';
import 'nearby_location_test.dart'
    show FakeNearbyService, PendingPlaceLookup, mapConfig, locationProfile;

import 'package:dopmi_mobile/features/profile/account_photo_repository.dart';

class DeletionCleanupIdentity extends FakeIdentityRepository {
  DeletionCleanupIdentity({required this.cleanupPending});
  final bool cleanupPending;
  int deletionRequests = 0;

  @override
  Future<Map<String, dynamic>> requestAccountDeletion(String requestKey) async {
    deletionRequests++;
    return {
      'status': 'completado',
      if (cleanupPending) 'auth_cleanup': 'pending',
    };
  }
}

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester,
    FakeIdentityRepository repo, {
    String? initialLocation,
    AppConfig? config,
    LocationService? locationService,
    PlaceLookup? lookup,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        identityRepositoryProvider.overrideWithValue(repo),
        accountPhotoRepositoryProvider.overrideWithValue(
          emptyAccountPhotoRepository(repo),
        ),
        if (config != null) configProvider.overrideWithValue(config),
        if (locationService != null)
          locationServiceProvider.overrideWithValue(locationService),
        if (lookup != null) placeLookupProvider.overrideWithValue(lookup),
        communityRepositoryProvider.overrideWithValue(FakeCommunity()),
        routerInitialLocationProvider.overrideWithValue(
          initialLocation ??
              (repo.user?.verified == true ? '/basic-info' : '/welcome'),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await repo.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const DopmiApp()),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    return container;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    Finder target() {
      final filled = find.widgetWithText(FilledButton, label);
      final outlined = find.widgetWithText(OutlinedButton, label);
      final textButton = find.widgetWithText(TextButton, label);
      if (filled.evaluate().isNotEmpty) return filled;
      if (outlined.evaluate().isNotEmpty) return outlined;
      if (textButton.evaluate().isNotEmpty) return textButton;
      return find.text(label);
    }

    for (
      var attempt = 0;
      attempt < 12 && target().evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
      await tester.pumpAndSettle();
    }

    expect(target(), findsWidgets, reason: 'Could not find "$label"');
    await tester.ensureVisible(target().last);
    await tester.pumpAndSettle();
    await tester.tap(target().last);
    await tester.pumpAndSettle();
  }

  Future<ProviderContainer> recovery(
    WidgetTester tester,
    FakeIdentityRepository repo, {
    String intent = 'rescue',
  }) async {
    final container = await start(
      tester,
      repo,
      initialLocation: '/login?intent=$intent',
    );
    await tester.enterText(
      find.byType(TextFormField).first,
      'ana@example.test',
    );
    await tap(tester, 'Olvidé mi contraseña');
    await tap(tester, 'Enviar enlace');
    return container;
  }

  for (final route in ['/login', '/signup']) {
    testWidgets('reference auth $route retains private password fields', (
      tester,
    ) async {
      final repo = FakeIdentityRepository();
      await start(tester, repo, initialLocation: route);
      final fields = find.byType(TextFormField);
      final passwordIndex = route == '/login' ? 1 : 3;
      await tester.enterText(fields.at(passwordIndex), 'Password1234');
      final password = tester.widget<TextField>(
        find.descendant(
          of: fields.at(passwordIndex),
          matching: find.byType(TextField),
        ),
      );
      expect(password.obscureText, isTrue);
      expect(password.controller!.text, 'Password1234');
      expect(password.autocorrect, isFalse);
      expect(password.enableSuggestions, isFalse);
      expect(
        password.autofillHints,
        contains(
          route == '/login'
              ? AutofillHints.password
              : AutofillHints.newPassword,
        ),
      );
      expect(find.byTooltip('Mostrar contraseña'), findsNothing);
      if (route == '/signup') {
        await tester.enterText(fields.at(4), 'Password1234');
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: fields.at(4),
                  matching: find.byType(TextField),
                ),
              )
              .obscureText,
          isTrue,
        );
        expect(find.byTooltip('Mostrar confirmar contraseña'), findsNothing);
      }
      expect(repo.signupCount, 0);
    });
  }

  testWidgets('signup consent target and legal reading preserve draft', (
    tester,
  ) async {
    final repo = FakeIdentityRepository();
    final semantics = tester.ensureSemantics();
    try {
      await start(tester, repo, initialLocation: '/signup?intent=rescue');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'ana@example.test',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final row = find.byType(AuthConsentRow);
      final analytics = find.byKey(const ValueKey('access-usage-analytics'));
      final analyticsBox = find.descendant(
        of: analytics,
        matching: find.byType(Checkbox),
      );
      final termsBox = find.descendant(
        of: row,
        matching: find.byType(Checkbox),
      );
      final analyticsTitle = find.text(AuthMeasurementChoice.analyticsTitle);
      final termsLabel = find
          .descendant(of: row, matching: find.byType(Text))
          .first;
      expect(
        tester.getTopLeft(termsBox).dx,
        tester.getTopLeft(analyticsBox).dx,
      );
      expect(
        tester.getTopLeft(termsLabel).dx,
        tester.getTopLeft(analyticsTitle).dx,
      );
      expect(
        (tester.getTopLeft(analyticsBox).dy -
                tester.getTopLeft(analyticsTitle).dy)
            .abs(),
        lessThanOrEqualTo(3),
      );
      expect(tester.getSize(analytics).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(analytics);
      await tester.tap(analytics);
      await tester.pumpAndSettle();
      await tester.ensureVisible(row);
      expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
      await tester.tapAt(tester.getRect(row).topLeft + const Offset(2, 3));
      await tester.pumpAndSettle();
      expect(tester.widget<AuthConsentRow>(row).value, isTrue);
      expect(find.bySemanticsLabel('Términos y Condiciones'), findsOneWidget);
      expect(find.bySemanticsLabel('Aviso de Privacidad'), findsOneWidget);
      await tap(tester, 'Términos y Condiciones');
      expect(find.byType(TermsScreen), findsOneWidget);
      expect(repo.signupCount, 0);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(tester.widget<AuthConsentRow>(row).value, isTrue);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        'ana@example.test',
      );
      expect(tester.widget<Checkbox>(analyticsBox).value, isTrue);
      await tester.ensureVisible(row);
      await tester.tapAt(tester.getRect(row).topLeft + const Offset(2, 3));
      await tester.pumpAndSettle();
      expect(tester.widget<AuthConsentRow>(row).value, isFalse);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Crea una cuenta'),
            )
            .onPressed,
        isNull,
      );
      expect(repo.signupCount, 0);
      await tap(tester, 'Aviso de Privacidad');
      expect(find.byType(PrivacyNoticeScreen), findsOneWidget);
      expect(find.byType(TermsScreen), findsNothing);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(tester.widget<AuthConsentRow>(row).value, isFalse);
      expect(repo.signupCount, 0);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('enlarged legal reading returns to the unchanged signup draft', (
    tester,
  ) async {
    final repo = FakeIdentityRepository();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, repo, initialLocation: '/signup?intent=rescue');
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'ana@example.test',
    );
    await tap(tester, 'Aviso de Privacidad');
    expect(find.byType(PrivacyNoticeScreen), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('Entendido').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AuthConsentRow>(find.byType(AuthConsentRow)).value,
      isFalse,
    );
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).at(1))
          .controller!
          .text,
      'ana@example.test',
    );
    expect(repo.signupCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'onboarding passes the rescuer intent and registration requires consent',
    (tester) async {
      final repo = FakeIdentityRepository();
      await start(tester, repo);
      await tap(tester, 'Dar en adopción');
      await tap(tester, 'Continuar');
      await tap(tester, 'Continuar');
      await tap(tester, 'Empezar');
      await tap(tester, 'Crea una cuenta');
      await tester.enterText(find.byType(TextFormField).at(0), 'Ana');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'ana@example.test',
      );
      await tester.enterText(find.byType(TextFormField).at(3), 'Password1234');
      await tester.enterText(find.byType(TextFormField).at(4), 'Password1234');
      final signupButton = find.widgetWithText(FilledButton, 'Crea una cuenta');
      expect(tester.widget<FilledButton>(signupButton).onPressed, isNull);
      await tap(tester, 'Crea una cuenta');
      expect(repo.signupCount, 0);
      final consent = find.byType(AuthConsentRow);
      await tester.ensureVisible(consent);
      await tester.tapAt(tester.getRect(consent).topLeft + const Offset(2, 3));
      await tester.pumpAndSettle();
      await tap(tester, 'Crea una cuenta');
      expect(repo.signupCount, 1);
      expect(repo.signupIntent, 'rescue');
      expect(repo.signupAnalytics, isFalse);
      expect(find.text('Revisa tu correo.'), findsOneWidget);
    },
  );
  for (final intent in ['adopt', 'rescue']) {
    testWidgets('onboarding login header preserves $intent intent', (
      tester,
    ) async {
      final repo = FakeIdentityRepository();
      await start(tester, repo, initialLocation: '/onboarding?intent=$intent');
      await tap(tester, 'Ya tengo cuenta');
      final form = tester.widget<AuthFormScreen>(find.byType(AuthFormScreen));
      expect(form.mode, AuthFormMode.login);
      expect(form.intent, intent);
      expect(repo.signupCount, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a failed profile update keeps edits so the user can retry', (
    tester,
  ) async {
    final repo = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true)
      ..accountNames = const AccountNames('Ana', 'López', saved: true)
      ..failSave = true;
    await start(tester, repo);
    await tester.enterText(find.byType(TextFormField).first, 'Ana editada');
    await tap(tester, 'Guardar cambios');
    expect(find.text('Ana editada'), findsOneWidget);
    expect(
      find.text(
        'No pudimos completar la solicitud. Comprueba tu conexión e inténtalo de nuevo.',
      ),
      findsOneWidget,
    );
    repo.failSave = false;
    await tap(tester, 'Guardar cambios');
    expect(repo.profile.name, 'Ana editada López');
    expect(find.text('Cambios guardados'), findsOneWidget);
    expect(find.byType(Notice), findsNothing);
    await tester.pump(const Duration(milliseconds: 2600));
    expect(find.text('Cambios guardados'), findsNothing);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    await tap(tester, 'Cerrar sesión');
    expect(find.text('Bienvenido a DopMi'), findsOneWidget);
    expect(find.text('Ana editada'), findsNothing);
  });
  testWidgets(
    'suspended basic info stays read-only without querying guarded private name parts',
    (tester) async {
      final repo = FakeIdentityRepository()
        ..user = const Identity('one', 'ana@example.test', verified: true)
        ..profile = const Profile(
          id: 'one',
          name: 'Ana María López',
          phone: '',
          city: '',
          mode: 'donor',
          intent: 'adopt',
          status: 'suspended',
          termsVersion: currentTermsVersion,
          privacyVersion: currentPrivacyVersion,
          adultConfirmed: true,
        );
      await start(tester, repo);
      expect(find.textContaining('Tu cuenta está suspendida'), findsOneWidget);
      expect(repo.accountNameLoads, 0);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Ana María López',
      );
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
        isFalse,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Guardar cambios'),
            )
            .onPressed,
        isNull,
      );
    },
  );
  testWidgets(
    'basic info preserves all edits through the large keyboard and retry',
    (tester) async {
      final repo = FakeIdentityRepository()
        ..user = const Identity('one', 'ana@example.test', verified: true)
        ..failSave = true;
      await start(tester, repo);
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      final values = [
        'Ana María',
        'López García',
        'ana@example.test',
        '5512345678',
        'Ciudad de México, CDMX',
      ];
      for (var i = 0; i < values.length; i++) {
        if (i == 2) continue; // Registered email is read-only.
        await tester.ensureVisible(fields.at(i));
        await tester.enterText(fields.at(i), values[i]);
        await tester.pumpAndSettle();
      }
      final save = find.widgetWithText(FilledButton, 'Guardar cambios');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(340));
      await tester.tap(save);
      await tester.pumpAndSettle();
      for (var i = 0; i < values.length; i++) {
        expect(
          tester.widget<TextFormField>(fields.at(i)).controller!.text,
          values[i],
        );
      }
      repo.failSave = false;
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(340));
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.profile.name, '${values[0]} ${values[1]}');
      expect(repo.accountNames!.firstName, values[0]);
      expect(repo.accountNames!.lastName, values[1]);
      expect(repo.profile.phone, values[3]);
      expect(repo.profile.city, values[4]);
      expect(repo.user!.email, 'ana@example.test');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'basic info shows only the registered email and keeps photo editing',
    (tester) async {
      final repo = FakeIdentityRepository()
        ..user = const Identity('one', 'ana@example.test', verified: true)
        ..accountNames = const AccountNames('Ana', 'López', saved: true);
      await start(tester, repo);
      expect(find.byTooltip('Editar foto de perfil'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is SvgPicture &&
              widget.bytesLoader is SvgAssetLoader &&
              (widget.bytesLoader as SvgAssetLoader).assetName ==
                  'assets/profile/onb-camera.svg',
        ),
        findsNothing,
      );
      final field = tester.widget<TextField>(find.byType(TextField).at(2));
      expect(field.readOnly, isTrue);
      expect(field.enabled, isFalse);
      expect(field.controller!.text, repo.user!.email);
      expect(
        find.text('Correo vinculado a tu cuenta registrada'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextFormField).first, 'Anabel');
      await tap(tester, 'Guardar cambios');
      expect(repo.accountNames!.firstName, 'Anabel');
      expect(repo.emailChangeRequests, 0);
      expect(find.text('Cambios guardados'), findsOneWidget);
    },
  );

  group('basic info city', () {
    late FakeIdentityRepository repo;
    late FakeNearbyService gps;
    late PendingPlaceLookup lookup;
    final city = find.byType(TextFormField).last;
    String value(WidgetTester tester) =>
        tester.widget<TextFormField>(city).controller!.text;
    final place = SelectedLocation(
      latitude: 25.69,
      longitude: -100.32,
      city: 'Monterrey',
      region: 'Nuevo León',
    );

    setUp(() {
      repo = FakeIdentityRepository()
        ..user = const Identity('one', 'ana@example.test', verified: true)
        ..accountNames = const AccountNames('Ana', 'López', saved: true);
      gps = FakeNearbyService();
      lookup = PendingPlaceLookup();
    });
    tearDown(() => SharedPreferences.setMockInitialValues({}));

    Future<void> open(
      WidgetTester tester, {
      bool accepted = true,
      bool revoked = false,
    }) async {
      if (!revoked) gps.pending = Future.value(place.coordinates);
      final rescuer = repo.profile.mode == 'rescuer';
      final prefix = rescuer ? 'dopmi.rescuer-location' : 'dopmi.nearby';
      final scope = rescuer
          ? 'v1:test:example.test:one'
          : 'v2:test:example.test:one';
      SharedPreferences.setMockInitialValues({
        if (accepted) '$prefix.prompt.$scope': true,
        if (accepted) '$prefix.follow-device.$scope': true,
      });
      await start(
        tester,
        repo,
        config: mapConfig,
        locationService: gps,
        lookup: lookup,
      );
    }

    for (final mode in ['donor', 'rescuer']) {
      testWidgets(
        'suggests an authorized $mode city and saves only on request',
        (tester) async {
          repo.profile = locationProfile(mode);
          await open(tester);
          expect(gps.permissionRequests, [false]);
          lookup.requests.single.complete(place);
          await tester.pumpAndSettle();
          expect(value(tester), 'Monterrey, Nuevo León');
          expect(repo.profile.city, isEmpty);
          await tap(tester, 'Guardar cambios');
          expect(repo.profile.city, 'Monterrey, Nuevo León');
        },
      );
    }
    testWidgets(
      'revoked device permission leaves city available without a new prompt',
      (tester) async {
        await open(tester, revoked: true);
        expect(gps.permissionRequests, [false]);
        expect(lookup.requests, isEmpty);
        expect(value(tester), isEmpty);
        await tester.enterText(city, 'Puebla');
        expect(value(tester), 'Puebla');
      },
    );
    testWidgets('a lookup ending after save leaves city unchanged', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, 'Guardar cambios');
      lookup.requests.single.complete(place);
      await tester.pumpAndSettle();
      expect(value(tester), isEmpty);
      expect(repo.profile.city, isEmpty);
    });
    testWidgets('leaves a saved city in place', (tester) async {
      await repo.saveProfile(name: 'Ana López', phone: '', city: 'Puebla');
      await open(tester);
      expect(lookup.requests, isEmpty);
      expect(value(tester), 'Puebla');
    });
    testWidgets('never prompts or looks up a city without consent', (
      tester,
    ) async {
      await open(tester, accepted: false);
      expect(gps.permissionRequests, isEmpty);
      expect(lookup.requests, isEmpty);
      await tester.enterText(city, 'Puebla');
      await tap(tester, 'Guardar cambios');
      expect(repo.profile.city, 'Puebla');
    });
    testWidgets('a late result respects manual edits even after clearing', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(city, 'Puebla');
      await tester.enterText(city, '');
      lookup.requests.single.complete(place);
      await tester.pumpAndSettle();
      expect(value(tester), isEmpty);
    });
    testWidgets('a failed lookup allows manual entry', (tester) async {
      await open(tester);
      lookup.requests.single.completeError(
        const LocationException('Sin datos.'),
      );
      await tester.pumpAndSettle();
      expect(value(tester), isEmpty);
      await tester.enterText(city, 'Puebla');
      await tap(tester, 'Guardar cambios');
      expect(repo.profile.city, 'Puebla');
    });
  });
  testWidgets('settings opens basic info without a rendering exception', (
    tester,
  ) async {
    final repo = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true);
    await start(tester, repo, initialLocation: '/settings');

    expect(find.text('Términos y privacidad'), findsOneWidget);
    expect(find.text('Aviso de desarrollo'), findsNothing);
    final basicInfo = find.text('Información básica');
    await Scrollable.ensureVisible(tester.element(basicInfo), alignment: .35);
    await tester.pumpAndSettle();
    expect(basicInfo.hitTestable(), findsOneWidget);
    await tester.tap(basicInfo);
    await tester.pumpAndSettle();
    expect(find.text('Ciudad / estado'), findsOneWidget);
    expect(find.text('Correo electrónico *'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('basic info requires first and last names', (tester) async {
    final repo = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true);
    await start(tester, repo);
    final save = find.widgetWithText(FilledButton, 'Guardar cambios');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField).at(1), 'López');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.enterText(find.byType(TextFormField).first, '');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(repo.accountNames, isNull);
  });

  testWidgets('privacy route exposes account deletion', (tester) async {
    final repo = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true);
    await start(tester, repo, initialLocation: '/account-privacy');

    expect(find.text('Privacidad y cuenta'), findsOneWidget);
    for (
      var attempt = 0;
      attempt < 8 && find.text('Eliminar mi cuenta').evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
      await tester.pumpAndSettle();
    }
    expect(find.text('Eliminar mi cuenta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final cleanupPending in [true, false]) {
    testWidgets(
      'account deletion ${cleanupPending ? 'pending' : 'completed'} Auth cleanup reports its actual result',
      (tester) async {
        final repo = DeletionCleanupIdentity(cleanupPending: cleanupPending)
          ..user = const Identity('one', 'ana@example.test', verified: true);
        final container = await start(
          tester,
          repo,
          initialLocation: '/account-privacy',
        );
        await tap(tester, 'Eliminar mi cuenta');
        await tester.enterText(find.byType(TextField).at(0), 'Example1234');
        await tester.enterText(find.byType(TextField).at(1), 'ELIMINAR');
        await tap(tester, 'Eliminar cuenta');

        expect(repo.deletionRequests, 1);
        if (cleanupPending) {
          expect(repo.current?.id, 'one');
          expect(
            container.read(routerProvider).state.uri.path,
            '/account-privacy',
          );
          expect(
            find
                .text(
                  'Tu cuenta quedó bloqueada y la eliminación requiere atención de soporte.',
                )
                .hitTestable(),
            findsOneWidget,
          );
          expect(find.text('Tu cuenta fue eliminada.'), findsNothing);
        } else {
          expect(repo.current, isNull);
          expect(container.read(routerProvider).state.uri.path, '/login');
          expect(find.text('Tu cuenta fue eliminada.'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'an outdated social profile must accept current legal documents',
    (tester) async {
      final repo = FakeIdentityRepository()
        ..user = const Identity('one', 'ana@example.test', verified: true)
        ..profile = const Profile(
          id: 'one',
          name: 'Ana',
          phone: '',
          city: '',
          mode: 'donor',
          intent: 'adopt',
          status: 'active',
          termsVersion: developmentTermsVersion,
        );
      final container = await start(
        tester,
        repo,
        initialLocation: '/adoptions',
      );
      expect(find.text('Antes de continuar'), findsOneWidget);
      expect(find.bySemanticsLabel('Adoptar'), findsNothing);
      final row = find.byType(AuthConsentRow);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      final bounds = tester.getRect(row);
      await tester.tapAt(Offset(bounds.left + 9, bounds.top + 11));
      await tester.pumpAndSettle();
      expect(tester.widget<AuthConsentRow>(row).value, true);
      await tap(tester, 'Términos y Condiciones');
      expect(container.read(routerProvider).state.uri.path, '/terms');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(tester.widget<AuthConsentRow>(row).value, true);
      await tap(tester, 'Aviso de Privacidad');
      expect(container.read(routerProvider).state.uri.path, '/privacy-notice');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(tester.widget<AuthConsentRow>(row).value, true);
      expect(repo.consentCount, 0);
      await tap(tester, 'Aceptar actualización y continuar');
      expect(repo.consentCount, 1);
      expect(find.text('Antes de continuar'), findsNothing);
    },
  );

  testWidgets('restoring accepted consent never flashes the consent screen', (
    tester,
  ) async {
    final profile = Completer<Profile>();
    final repo = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true)
      ..profileResult = profile.future;

    await start(tester, repo, initialLocation: '/adoptions', settle: false);
    await tester.pump();

    expect(find.text('Antes de continuar'), findsNothing);
    expect(find.bySemanticsLabel('Restaurando sesión'), findsOneWidget);

    profile.complete(repo.profile);
    await tester.pumpAndSettle();

    expect(find.text('Antes de continuar'), findsNothing);
    expect(find.bySemanticsLabel('Adoptar'), findsOneWidget);
  });

  testWidgets('profile load failure cannot bypass legal consent', (
    tester,
  ) async {
    final repo = FakeIdentityRepository()
      ..user = const Identity('one', 'ana@example.test', verified: true)
      ..failLoad = true;
    final container = await start(tester, repo, initialLocation: '/basic-info');

    expect(find.text('Antes de continuar'), findsOneWidget);
    expect(find.text('Ciudad / estado'), findsNothing);
    await tap(tester, 'Privacidad y eliminación de cuenta');
    expect(container.read(routerProvider).state.uri.path, '/account-privacy');
  });

  testWidgets('signup exposes Google as an account creation method', (
    tester,
  ) async {
    final repo = FakeIdentityRepository();
    await start(
      tester,
      repo,
      initialLocation: '/signup',
      config: const AppConfig(
        url: 'https://example.supabase.co',
        key: 'test',
        redirect: 'io.dopmi.app://auth/callback',
        googleEnabled: true,
      ),
    );

    expect(find.byTooltip('Continuar con Google'), findsOneWidget);
  });
  testWidgets(
    'form social icons dispatch one request and recover after provider failure',
    (tester) async {
      final repo = BlockingFormSocial();
      await start(
        tester,
        repo,
        initialLocation: '/login',
        config: const AppConfig(
          url: 'https://example.supabase.co',
          key: 'test',
          redirect: 'io.dopmi.app://auth/callback',
          googleEnabled: true,
        ),
      );
      final google = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'Continuar con Google',
      );
      expect(tester.widget<IconButton>(google).onPressed, isNull);
      await acceptAccessTerms(tester);
      await tester.ensureVisible(google);
      await tester.pumpAndSettle();
      await tester.tap(google);
      await tester.tap(google);
      expect(repo.requests, ['google']);
      expect(repo.analyticsChoices, [false]);
      await tester.pump();
      expect(tester.widget<IconButton>(google).onPressed, isNull);
      repo.response.completeError(StateError('provider_not_configured'));
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(google).onPressed, isNotNull);
      expect(repo.current, isNull);
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'auth switch preserves rescuer intent and login input when returning',
    (tester) async {
      final repo = FakeIdentityRepository();
      await start(tester, repo, initialLocation: '/signup?intent=rescue');
      final loginLink = find.widgetWithText(TextButton, 'Inicia sesión');
      await tester.ensureVisible(loginLink);
      await tester.tap(loginLink);
      await tester.pumpAndSettle();
      expect(
        tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).intent,
        'rescue',
      );
      final email = find.byType(TextFormField).first;
      await tester.enterText(email, 'ana@example.test');
      final signupLink = find.widgetWithText(TextButton, 'Crear cuenta');
      await tester.ensureVisible(signupLink);
      expect(tester.getSize(signupLink).height, greaterThanOrEqualTo(48));
      await tester.tapAt(
        tester.getRect(signupLink).bottomCenter - const Offset(0, 1),
      );
      await tester.pumpAndSettle();
      final screen = tester.widget<AuthFormScreen>(find.byType(AuthFormScreen));
      expect(screen.mode, AuthFormMode.signup);
      expect(screen.intent, 'rescue');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'ana@example.test',
      );
      expect(repo.current, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'recovery request uses the login sheet and preserves rescuer context',
    (tester) async {
      final repo = FakeIdentityRepository();
      await start(tester, repo, initialLocation: '/login?intent=rescue');
      await tester.enterText(
        find.byType(TextFormField).first,
        'ana@example.test',
      );
      await tap(tester, 'Olvidé mi contraseña');
      expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);
      final frame = tester.widget<AuthFrame>(find.byType(AuthFrame));
      expect(frame.sheet, isTrue);
      expect(frame.intent, 'rescue');
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'ana@example.test',
      );
      await tap(tester, 'Enviar enlace');
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(tester.widget<AuthFrame>(find.byType(AuthFrame)).intent, 'rescue');
      await tap(tester, 'Volver a iniciar sesión');
      expect(repo.recoveryPresentationIntent, isNull);
      expect(
        tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).intent,
        'rescue',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'ana@example.test',
      );
      expect(repo.loads, 0);
    },
  );
  testWidgets(
    'recovery confirmation starts simple and expands the real code form',
    (tester) async {
      final repo = FakeIdentityRepository();
      await start(
        tester,
        repo,
        initialLocation: '/confirm-recovery?intent=rescue',
      );
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Reenviar correo'), findsOneWidget);
      expect(find.text('Necesito confirmar mi correo'), findsOneWidget);
      expect(repo.recoveryRequests, isEmpty);
      await tap(tester, 'Usar código');
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('Verificar código'), findsOneWidget);
      await tap(tester, 'Ocultar código');
      expect(find.byType(TextFormField), findsNothing);
      expect(repo.current, isNull);
      expect(repo.loads, 0);
    },
  );
  for (final intent in ['adopt', 'donate']) {
    testWidgets(
      'recovery return preserves $intent without exposing email in URL',
      (tester) async {
        final repo = FakeIdentityRepository();
        final container = await recovery(tester, repo, intent: intent);
        expect(repo.recoveryRequests, ['ana@example.test']);
        expect(repo.current, isNull);
        expect(find.text('Revisa tu correo'), findsOneWidget);
        expect(
          find.textContaining('Si hay una cuenta con ese correo'),
          findsOneWidget,
        );
        expect(find.textContaining('ana@example.test'), findsNothing);
        final uri = container
            .read(routerProvider)
            .routeInformationProvider
            .value
            .uri;
        expect(uri.queryParameters, {'intent': intent});
        expect(uri.toString(), isNot(contains('ana')));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(repo.recoveryPresentationIntent, isNull);
        expect(
          tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).intent,
          intent,
        );
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).first)
              .controller!
              .text,
          'ana@example.test',
        );
        expect(repo.loads, 0);
      },
    );
  }
  testWidgets(
    'recovery code draft and secondary confirmation keep their context',
    (tester) async {
      final repo = FakeIdentityRepository();
      await recovery(tester, repo);
      await tap(tester, 'Usar código');
      await tester.enterText(
        find.byType(TextFormField).first,
        'correction@example.test',
      );
      await tester.enterText(find.byType(TextFormField).last, '123456');
      await tap(tester, 'Ocultar código');
      await tap(tester, 'Usar código');
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'correction@example.test',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).last)
            .controller!
            .text,
        '123456',
      );
      await tap(tester, 'Necesito confirmar mi correo');
      final confirmation = tester.widget<ConfirmationScreen>(
        find.byType(ConfirmationScreen).last,
      );
      expect(confirmation.recovery, isFalse);
      expect(confirmation.intent, 'rescue');
      expect(confirmation.email, 'correction@example.test');
      await tester.tap(find.byTooltip('Volver').last);
      await tester.pumpAndSettle();
      expect(find.text('Ocultar código'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).last)
            .controller!
            .text,
        '123456',
      );
      expect(repo.recoveryRequests, ['ana@example.test']);
      expect(repo.confirmationRequests, 0);
      expect(repo.codeRequests, 0);
    },
  );
  testWidgets(
    'recovery resend starts cooldown only after a successful response',
    (tester) async {
      final repo = ControlledRecoveryRepository();
      await recovery(tester, repo);
      repo.failRecovery = true;
      await tap(tester, 'Reenviar correo');
      expect(find.text('Reenviar en 60s'), findsNothing);
      expect(find.text('Reenviar correo'), findsOneWidget);
      repo.failRecovery = false;
      await tap(tester, 'Reenviar correo');
      expect(find.text('Reenviar en 60s'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Reenviar en 60s'),
            )
            .onPressed,
        isNull,
      );
      expect(repo.recoveryRequests, hasLength(3));
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(find.text('Reenviar correo'), findsOneWidget);
      await tap(tester, 'Volver a iniciar sesión');
    },
  );
  for (final length in [6, 10]) {
    testWidgets(
      'recovery accepts $length digit code and returns to its login',
      (tester) async {
        final repo = ControlledRecoveryRepository();
        await recovery(tester, repo);
        await tap(tester, 'Usar código');
        for (final invalid in ['12345', '12345678901', 'abcdef']) {
          await tester.enterText(find.byType(TextFormField).last, invalid);
          await tap(tester, 'Verificar código');
          expect(repo.codeRequests, 0);
          expect(find.text('Escribe el código que recibiste.'), findsOneWidget);
        }
        final valid = length == 6 ? '123456' : '1234567890';
        await tester.enterText(find.byType(TextFormField).last, valid);
        repo.failCode = true;
        await tap(tester, 'Verificar código');
        expect(find.text('Ocultar código'), findsOneWidget);
        expect(find.text('Una nueva\ncontraseña.'), findsNothing);
        repo.failCode = false;
        await tap(tester, 'Verificar código');
        expect(repo.confirmedRecovery, isTrue);
        expect(repo.confirmedEmail, 'ana@example.test');
        expect(repo.confirmedCode, valid);
        expect(
          tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).intent,
          'rescue',
        );
        await tester.enterText(
          find.byType(TextFormField).first,
          'NewPassword1234',
        );
        await tester.enterText(
          find.byType(TextFormField).last,
          'NewPassword1234',
        );
        await tap(tester, 'Actualizar contraseña');
        expect(repo.passwordUpdates, 1);
        expect(repo.current, isNull);
        expect(repo.recoveryPresentationIntent, isNull);
        expect(
          tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).intent,
          'rescue',
        );
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).first)
              .controller!
              .text,
          'ana@example.test',
        );
        expect(
          find.text('Tu contraseña se actualizó. Inicia sesión con la nueva.'),
          findsOneWidget,
        );
        expect(repo.loads, 0);
      },
    );
  }
  for (final failure in [false, true]) {
    testWidgets(
      'pending recovery code blocks exits and duplicate verification; failure=$failure',
      (tester) async {
        final repo = ControlledRecoveryRepository()
          ..codeResponse = Completer<void>()
          ..failCode = failure;
        await recovery(tester, repo);
        await tap(tester, 'Usar código');
        await tester.enterText(find.byType(TextFormField).last, '123456');
        final verify = find.widgetWithText(FilledButton, 'Verificar código');
        await tester.ensureVisible(verify);
        await tester.tap(verify);
        await tester.tap(verify);
        await tester.pump();
        expect(repo.startedCodeRequests, 1);
        final pendingVerify = find.ancestor(
          of: find.byType(CircularProgressIndicator),
          matching: find.byType(FilledButton),
        );
        expect(pendingVerify, findsOneWidget);
        expect(tester.widget<FilledButton>(pendingVerify).onPressed, isNull);
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Ocultar código'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Reenviar correo'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Necesito confirmar mi correo'),
              )
              .onPressed,
          isNull,
        );
        await tester.ensureVisible(find.byTooltip('Volver'));
        await tester.tap(find.byTooltip('Volver'));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(ConfirmationScreen), findsOneWidget);
        expect(repo.recoveryPresentationIntent, 'rescue');
        expect(repo.startedCodeRequests, 1);
        repo.codeResponse!.complete();
        await tester.pumpAndSettle();
        if (failure) {
          expect(find.byType(ConfirmationScreen), findsOneWidget);
          expect(
            tester
                .widget<TextFormField>(find.byType(TextFormField).last)
                .controller!
                .text,
            '123456',
          );
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(TextButton, 'Ocultar código'),
                )
                .onPressed,
            isNotNull,
          );
          await tap(tester, 'Volver a iniciar sesión');
          expect(repo.recoveryPresentationIntent, isNull);
        } else {
          expect(find.text('Una nueva\ncontraseña.'), findsOneWidget);
          expect(repo.current, isNotNull);
          expect(repo.loads, 0);
        }
      },
    );
  }
  testWidgets('recovery pending request cannot navigate after Back', (
    tester,
  ) async {
    final repo = ControlledRecoveryRepository()
      ..recoveryResponse = Completer<void>();
    await start(tester, repo, initialLocation: '/forgot?intent=rescue');
    await tester.enterText(
      find.byType(TextFormField).first,
      'ana@example.test',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Enviar enlace'));
    await tester.pump();
    await tester.pump();
    expect(repo.recoveryRequests, ['ana@example.test']);
    expect(find.text('Revisa tu correo'), findsNothing);
    final pendingSend = find.ancestor(
      of: find.byType(CircularProgressIndicator),
      matching: find.byType(FilledButton),
    );
    expect(pendingSend, findsOneWidget);
    expect(tester.widget<FilledButton>(pendingSend).onPressed, isNull);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    repo.recoveryResponse!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmationScreen), findsNothing);
    expect(
      tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).mode,
      AuthFormMode.login,
    );
    expect(
      tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).intent,
      'rescue',
    );
    expect(repo.recoveryRequests, hasLength(1));
    expect(repo.recoveryPresentationIntent, isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'forgot link opens real recovery and back retains entered email',
    (tester) async {
      final repo = FakeIdentityRepository();
      await start(tester, repo, initialLocation: '/login');
      final email = find.byType(TextFormField).first;
      await tester.enterText(email, 'ana@example.test');
      final forgot = find.widgetWithText(TextButton, 'Olvidé mi contraseña');
      await tester.ensureVisible(forgot);
      // Source runtime567: recovery spans 12+16+12 pixels.
      expect(tester.getSize(forgot).height, closeTo(40, .5));
      final passwordRect = tester.getRect(find.byType(TextFormField).last);
      final forgotRect = tester.getRect(forgot);
      final submitRect = tester.getRect(
        find.widgetWithText(FilledButton, 'Inicia sesión'),
      );
      expect(forgotRect.top, closeTo(passwordRect.bottom, 0.5));
      final accessRect = tester.getRect(find.byType(AuthAccessFields));
      expect(accessRect.top, closeTo(forgotRect.bottom, 0.5));
      expect(submitRect.top, closeTo(accessRect.bottom, 0.5));
      await tester.tapAt(
        tester.getRect(forgot).bottomCenter - const Offset(0, 1),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AuthFormScreen>(find.byType(AuthFormScreen)).mode,
        AuthFormMode.forgot,
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'ana@example.test',
      );
      expect(
        find.widgetWithText(TextButton, 'Necesito confirmar mi correo'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(FilledButton, 'Enviar enlace'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'ana@example.test',
      );
      expect(repo.current, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  for (final code in ['email_not_confirmed', 'invalid_credentials']) {
    testWidgets(
      'confirmation access follows Auth code without creating a session, $code',
      (tester) async {
        final repo = FailedFormLogin(code);
        await start(tester, repo, initialLocation: '/login');
        expect(find.text('Necesito confirmar mi correo'), findsNothing);
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'ana@example.test',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'Password1234',
        );
        final submit = find.widgetWithText(FilledButton, 'Inicia sesión');
        final analytics = find.byKey(const ValueKey('access-usage-analytics'));
        await tester.ensureVisible(analytics);
        await tester.tap(analytics);
        await tester.pumpAndSettle();
        await acceptAccessTerms(tester);
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(repo.loginAnalytics, isTrue);
        if (code == 'email_not_confirmed') {
          final confirm = find.widgetWithText(
            TextButton,
            'Necesito confirmar mi correo',
          );
          await tester.ensureVisible(confirm);
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<ConfirmationScreen>(find.byType(ConfirmationScreen))
                .email,
            'ana@example.test',
          );
        } else {
          expect(find.text('Necesito confirmar mi correo'), findsNothing);
          expect(find.text('Revisa tu correo y contraseña.'), findsOneWidget);
        }
        expect(repo.current, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('a recovery link routes to reset without loading personal data', (
    tester,
  ) async {
    final repo = FakeIdentityRepository();
    await start(tester, repo);
    repo.emit(
      const IdentityEvent(
        Identity('one', 'ana@example.test', verified: true),
        recovery: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Una nueva\ncontraseña.'), findsOneWidget);
    expect(repo.loads, 0);
    await tap(tester, 'Cancelar y cerrar sesión');
    expect(find.text('Bienvenido a DopMi'), findsOneWidget);
  });
  testWidgets('password recovery ends at login with a success message', (
    tester,
  ) async {
    final repo = FakeIdentityRepository();
    await start(tester, repo);
    repo.emit(
      const IdentityEvent(
        Identity('one', 'ana@example.test', verified: true),
        recovery: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'NewPassword1234');
    await tester.enterText(find.byType(TextFormField).at(1), 'NewPassword1234');
    await tap(tester, 'Actualizar contraseña');
    expect(repo.passwordUpdates, 1);
    expect(
      find.text('Tu contraseña se actualizó. Inicia sesión con la nueva.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Inicia sesión'), findsOneWidget);
  });
}

class BlockingFormSocial extends FakeIdentityRepository {
  final response = Completer<void>();
  final requests = <String>[];
  final analyticsChoices = <bool?>[];
  @override
  Future<void> oauth(String provider, {bool? accessAnalytics}) {
    requests.add(provider);
    analyticsChoices.add(accessAnalytics);
    return response.future;
  }
}

class FailedFormLogin extends FakeIdentityRepository {
  FailedFormLogin(this.code);
  final String code;
  bool? loginAnalytics;
  @override
  Future<void> login(
    String email,
    String password, {
    bool? accessAnalytics,
  }) async {
    loginAnalytics = accessAnalytics;
    throw AuthException('Login rejected', code: code);
  }
}

class ControlledRecoveryRepository extends FakeIdentityRepository {
  Completer<void>? recoveryResponse, codeResponse;
  int startedCodeRequests = 0;
  bool failRecovery = false, failCode = false;

  @override
  Future<void> requestRecovery(String email) async {
    await super.requestRecovery(email);
    if (recoveryResponse != null) await recoveryResponse!.future;
    if (failRecovery) throw StateError('network_unavailable');
  }

  @override
  Future<String?> confirmCode(
    String email,
    String code, {
    required bool recovery,
  }) async {
    startedCodeRequests++;
    if (codeResponse != null) await codeResponse!.future;
    if (failCode) {
      throw const AuthException('Invalid code', code: 'otp_expired');
    }
    return super.confirmCode(email, code, recovery: recovery);
  }
}
