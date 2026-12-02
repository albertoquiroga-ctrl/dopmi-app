import 'dart:convert';

import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'access_consent_repository_test.dart' show alice, bob, session;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final enabled in [true, false]) {
    test(
      'restoring the same account retries its failed choice ($enabled)',
      () async {
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();
        const config = AppConfig(
          url: 'https://fixture.example.test',
          key: 'synthetic',
          redirect: 'io.dopmi.app://auth/callback',
        );
        var actor = alice;
        final client = SupabaseClient(
          config.url,
          config.key,
          authOptions: const AuthClientOptions(
            autoRefreshToken: false,
            authFlowType: AuthFlowType.implicit,
          ),
          httpClient: MockClient((request) async {
            final Object response;
            switch (request.url.path) {
              case '/auth/v1/token':
                response = session(actor);
              case '/rest/v1/profiles':
                expect(request.url.queryParameters['id'], 'eq.$actor');
                response = {
                  'id': actor,
                  'display_name': 'Fixture',
                  'phone': '',
                  'city': '',
                  'active_mode': 'donor',
                  'intent': 'adopt',
                  'account_status': 'active',
                  'terms_version': currentTermsVersion,
                  'privacy_version': currentPrivacyVersion,
                };
              default:
                throw StateError(request.url.path);
            }
            return http.Response(
              jsonEncode(response),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }),
        );
        addTearDown(client.dispose);

        var online = false;
        final attempts = <(String, bool)>[];
        SupabaseIdentityRepository repository() => SupabaseIdentityRepository(
          client,
          config,
          preferences,
          onInitialAnalyticsChoice: (owner, choice) async {
            attempts.add((owner, choice));
            if (!online) throw StateError('consent service unavailable');
          },
        );

        await repository().login(
          'fixture@example.test',
          'fixture',
          accessAnalytics: enabled,
        );
        await Future<void>.delayed(Duration.zero);
        expect(client.auth.currentUser?.id, alice);
        expect(attempts, [(alice, enabled)]);

        final restored = repository();
        online = true;
        actor = bob;
        await restored.login('fixture@example.test', 'fixture');
        expect((await restored.loadProfile()).id, bob);
        await Future<void>.delayed(Duration.zero);
        expect(attempts, [(alice, enabled)]);

        actor = alice;
        await restored.login('fixture@example.test', 'fixture');
        expect((await restored.loadProfile()).id, alice);
        await Future<void>.delayed(Duration.zero);
        expect(attempts, [(alice, enabled), (alice, enabled)]);

        await repository().loadProfile();
        await Future<void>.delayed(Duration.zero);
        expect(attempts, hasLength(2));
      },
    );
  }
}
