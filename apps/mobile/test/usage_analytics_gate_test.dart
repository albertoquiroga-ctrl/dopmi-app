import 'dart:async';

import 'package:dopmi_mobile/app.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/core/external_access_review.dart';
import 'package:dopmi_mobile/core/measurement.dart';
import 'package:dopmi_mobile/core/splash.dart';
import 'package:dopmi_mobile/core/usage_analytics_choice.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:dopmi_mobile/features/identity/identity_controller.dart';
import 'package:dopmi_mobile/features/profile/account_photo_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'community_test.dart' show FakeCommunity;
import 'fake_account_photo_repository.dart';
import 'fake_identity_repository.dart';
import 'measurement_test.dart' show AnalyticsSpy, DiagnosticsSpy;
import 'usage_analytics_choice_test.dart' show ChoiceStore;

void main() {
  testWidgets(
    'restored access continues while optional analytics is unresolved',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repository = FakeIdentityRepository()
        ..user = const Identity('one', 'fixture@example.test', verified: true);
      final pending = Completer<UsageAnalyticsChoice>();
      final store = ChoiceStore()..pendingRead = pending;
      final measurement = MeasurementController(
        await SharedPreferences.getInstance(),
        'test',
        AnalyticsSpy(),
        DiagnosticsSpy(),
        analyticsChoices: store,
      );
      final container = ProviderContainer(
        overrides: [
          configProvider.overrideWithValue(
            const AppConfig(url: '', key: '', redirect: ''),
          ),
          identityRepositoryProvider.overrideWithValue(repository),
          communityRepositoryProvider.overrideWithValue(FakeCommunity()),
          accountPhotoRepositoryProvider.overrideWithValue(
            emptyAccountPhotoRepository(repository),
          ),
          measurementControllerProvider.overrideWith((ref) => measurement),
          routerInitialLocationProvider.overrideWithValue('/adoptions'),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await repository.changes.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const DopmiApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DopmiSplash), findsNothing);
      expect(find.text('Tú decides qué compartes'), findsNothing);
      pending.complete(
        const UsageAnalyticsChoice(
          hasChoice: false,
          consent: false,
          revision: 0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tú decides qué compartes'), findsNothing);
      expect(store.writes, isEmpty);
    },
  );
  testWidgets(
    'current legal acceptance alone does not select or require analytics',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repository = FakeIdentityRepository()
        ..user = const Identity('one', 'fixture@example.test', verified: true);
      final store = ChoiceStore();
      final external = ExternalAccessReview(
        await SharedPreferences.getInstance(),
        'test',
      );
      final measurement = MeasurementController(
        await SharedPreferences.getInstance(),
        'test',
        AnalyticsSpy(),
        DiagnosticsSpy(),
        analyticsChoices: store,
      );
      final container = ProviderContainer(
        overrides: [
          configProvider.overrideWithValue(
            const AppConfig(url: '', key: '', redirect: ''),
          ),
          identityRepositoryProvider.overrideWithValue(repository),
          communityRepositoryProvider.overrideWithValue(FakeCommunity()),
          accountPhotoRepositoryProvider.overrideWithValue(
            emptyAccountPhotoRepository(repository),
          ),
          measurementControllerProvider.overrideWith((ref) => measurement),
          externalAccessReviewProvider.overrideWithValue(external),
          routerInitialLocationProvider.overrideWithValue('/adoptions'),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await repository.changes.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const DopmiApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tú decides qué compartes'), findsNothing);
      expect(measurement.analyticsEnabled, isFalse);
      expect(repository.consentCount, 0);
      final destination = container.read(routerProvider).state.uri;
      external.value = 'other-account';
      await tester.pumpAndSettle();
      expect(find.text('Revisar en Cuenta y privacidad'), findsNothing);
      external.value = 'one';
      await tester.pumpAndSettle();
      expect(find.text('Revisar en Cuenta y privacidad'), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('Revisar en Cuenta y privacidad'), findsNothing);
      expect(container.read(routerProvider).state.uri, destination);
      store.state = const UsageAnalyticsChoice(
        hasChoice: true,
        consent: false,
        revision: 1,
      );
      await measurement.owner('one', refresh: true);
      external.value = 'one';
      await tester.pumpAndSettle();
      expect(find.text('Revisar en Cuenta y privacidad'), findsNothing);
      expect(store.writes, isEmpty);
      expect(repository.consentCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
