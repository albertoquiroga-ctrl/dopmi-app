import 'dart:async';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/core/config/adoption_only_build.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/adoption/discovery_screen.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:dopmi_mobile/features/payments/payment_screens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'community_test.dart' show FakeCommunity;
import 'fake_identity_repository.dart';

class _AdoptionOnlyCommunity extends FakeCommunity {
  int supportReads = 0;

  @override
  Future<List<SupportOpportunity>> discoverySupport() async {
    supportReads++;
    throw StateError('Support catalog is unavailable');
  }
}

void main() {
  test(
    'old payment and storefront links resolve to the adoption experience',
    () {
      for (final path in [
        '/profile/payment-method/success',
        '/settings/billing',
        '/guardian/history',
        '/rescuer/received-payments',
        '/contribute-case/example?amount_cents=10',
        '/rescue-cases/example/updates/new',
        '/rescue/new?kind=expense',
        '/rescue/existing?kind=verification&kind=case',
        '/connect',
        '/impact?history=1',
        '/rescuer/apoya-causa',
      ]) {
        expect(
          adoptionOnlyRouteRedirect(Uri.parse(path)),
          '/home',
          reason: path,
        );
      }
    },
  );

  test(
    'public support restores financial routes and preserves Store entry rules',
    () {
      for (final path in [
        '/contribute/expense',
        '/contribute-case/case',
        '/guardian?enroll=1',
        '/settings/billing',
        '/guardian/history',
        '/connect',
        '/rescuer/received-payments',
        '/settings/payment-methods',
        '/impact',
        '/publish',
        '/my-cases?program=support',
        '/rescue/new?kind=expense',
        '/rescue-cases/case',
        '/saved?kind=donation',
      ]) {
        expect(
          adoptionOnlyRouteRedirect(Uri.parse(path), allowSupport: true),
          isNull,
          reason: path,
        );
      }
      for (final path in [
        '/transparency',
        '/store?from=other',
        '/rescuer/apoya-causa',
      ]) {
        expect(
          adoptionOnlyRouteRedirect(
            Uri.parse(path),
            allowSupport: true,
            allowStore: true,
          ),
          '/home',
          reason: path,
        );
      }
      expect(
        adoptionOnlyRouteRedirect(
          Uri.parse('/store'),
          allowSupport: true,
          allowStore: true,
        ),
        isNull,
      );
    },
  );

  test(
    'adoption, verification, communication and privacy keep their own routes',
    () {
      for (final path in [
        '/adoptions/pet',
        '/rescue/new?kind=verification',
        '/rescue/existing?kind=verification',
        '/rescue/existing?kind=verification&record=1',
        '/rescuer/verification',
        '/my-cases?program=adoption&status=published',
        '/messages/thread',
        '/notifications',
        '/account-privacy',
        '/privacy-notice',
      ]) {
        expect(
          adoptionOnlyRouteRedirect(Uri.parse(path)),
          isNull,
          reason: path,
        );
      }
      expect(
        adoptionOnlyRouteRedirect(Uri.parse('/publish')),
        '/my-adoptions/new',
      );
      expect(
        adoptionOnlyRouteRedirect(
          Uri.parse('/my-adoptions/new?case=fundraiser'),
        ),
        '/my-adoptions/new',
      );
      expect(
        adoptionOnlyRouteRedirect(Uri.parse('/saved?kind=donation')),
        '/saved',
      );
    },
  );

  testWidgets(
    'adoption discovery stays usable when support is disabled or cannot load',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final restoring = Completer<Identity?>();
      final versions = legalVersionsForEnvironment(
        AppConfig.environment().environment,
      )!;
      final identity = FakeIdentityRepository()
        ..user = const Identity('one', 'adopter@example.test', verified: true)
        ..profile = Profile(
          id: 'one',
          name: 'Ana',
          phone: '',
          city: '',
          mode: 'donor',
          intent: 'adopt',
          status: 'active',
          termsVersion: versions.terms,
          privacyVersion: versions.privacy,
          adultConfirmed: true,
        )
        ..restoreResult = restoring.future;
      final community = _AdoptionOnlyCommunity();
      final container = ProviderContainer(
        overrides: [
          identityRepositoryProvider.overrideWithValue(identity),
          communityRepositoryProvider.overrideWithValue(community),
          routerInitialLocationProvider.overrideWithValue(
            supportFeaturesAvailable ? '/adoptions' : '/contribute-case/old',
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
      expect(find.byType(ContributeScreen, skipOffstage: false), findsNothing);
      restoring.complete(identity.user);
      await tester.pumpAndSettle();
      expect(find.byType(DiscoveryScreen), findsOneWidget);
      expect(find.text('Luna'), findsWidgets);
      expect(community.supportReads, supportFeaturesAvailable ? 1 : 0);

      final semantics = tester.ensureSemantics();
      try {
        expect(
          find.bySemanticsLabel('Apoyar'),
          supportFeaturesAvailable ? findsOneWidget : findsNothing,
        );
        if (!storeAmazonAvailable) {
          expect(find.bySemanticsLabel('Tienda'), findsNothing);
        }
      } finally {
        semantics.dispose();
      }
    },
    skip: !adoptionOnlyBuild,
  );
}
