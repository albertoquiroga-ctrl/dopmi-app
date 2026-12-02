import 'dart:convert';

import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'native_identity_test.dart' show ControlledNativeIdentity;

const alice = '79000000-0000-4000-8000-000000000001';
const bob = '79000000-0000-4000-8000-000000000002';

Map<String, Object?> user(String actor, {bool confirmed = true}) => {
  'id': actor,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'fixture@example.test',
  'app_metadata': {},
  'user_metadata': {},
  'created_at': '2026-11-01T00:00:00Z',
  if (confirmed) 'email_confirmed_at': '2026-11-01T00:01:00Z',
  'identities': [
    {
      'id': actor,
      'user_id': actor,
      'identity_id': actor,
      'provider': 'email',
      'identity_data': {'sub': actor},
    },
  ],
};

Map<String, Object?> session(String actor) {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return {
    'access_token':
        '${encode({'alg': 'HS256'})}.${encode({'sub': actor, 'exp': 1893456000})}.synthetic',
    'token_type': 'bearer',
    'refresh_token': 'synthetic-refresh',
    'expires_in': 3600,
    'user': user(actor),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  late SupabaseIdentityRepository repo;
  late SharedPreferences preferences;
  late ControlledNativeIdentity native;
  late AppConfig config;
  late String actor;
  late bool legalCurrent;
  final legal = <Map<String, dynamic>>[];
  final choices = <(String, bool)>[];

  SupabaseIdentityRepository repository() => SupabaseIdentityRepository(
    client,
    config,
    preferences,
    nativeIdentity: native,
    onInitialAnalyticsChoice: (actor, enabled) async =>
        choices.add((actor, enabled)),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    actor = alice;
    legalCurrent = false;
    legal.clear();
    choices.clear();
    native = ControlledNativeIdentity();
    config = const AppConfig(
      url: 'http://127.0.0.1:54321',
      key: 'synthetic',
      redirect: 'io.dopmi.app://auth/callback',
      googleEnabled: true,
    );
    client = SupabaseClient(
      config.url,
      config.key,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      httpClient: MockClient((request) async {
        Object? response;
        switch (request.url.path) {
          case '/auth/v1/token':
          case '/auth/v1/verify':
            response = session(actor);
          case '/auth/v1/signup':
            response = user(actor, confirmed: false);
          case '/rest/v1/profiles':
            final profileActor = request.url.queryParameters['id']!.substring(
              3,
            );
            response = {
              'id': profileActor,
              'display_name': 'Fixture',
              'phone': '',
              'city': '',
              'active_mode': 'donor',
              'intent': 'adopt',
              'account_status': 'active',
              'terms_version': legalCurrent ? currentTermsVersion : null,
              'privacy_version': legalCurrent ? currentPrivacyVersion : null,
            };
          case '/rest/v1/rpc/accept_current_legal':
            legal.add(jsonDecode(request.body) as Map<String, dynamic>);
            legalCurrent = true;
            response = {'terms_accepted': true, 'privacy_accepted': true};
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
    repo = repository();
  });
  tearDown(() => client.dispose());

  test('confirmed login records current documents once and keeps optional choice separate', () async {
    await repo.login('fixture@example.test', 'fixture', accessAnalytics: false);
    expect(legal, [
      {
        'accepted_terms': currentTermsVersion,
        'accepted_privacy': currentPrivacyVersion,
      },
    ]);
    expect(choices, [(alice, false)]);
    await repo.login('fixture@example.test', 'fixture', accessAnalytics: true);
    expect(legal, hasLength(1));
    expect(choices.last, (alice, true)); // Store preserves any existing choice.
  });

  test(
    'a cancelled native provider cannot leave consent for a later account',
    () async {
      final attempt = repo.oauth('google', accessAnalytics: true);
      native.pending.complete(null);
      await attempt;
      actor = bob;
      await repo.login('fixture@example.test', 'fixture');
      await repo.loadProfile();
      expect(legal, isEmpty);
      expect(choices, isEmpty);
    },
  );

  test('email signup choice survives restart and is consumed once by its confirmed actor', () async {
    await repo.signup(
      name: 'Fixture',
      email: 'fixture@example.test',
      phone: '',
      password: 'fixture',
      intent: 'adopt',
      accessAnalytics: true,
    );
    expect(choices, isEmpty);
    repo = repository();
    legalCurrent = true; // These versions were accepted during email signup.
    actor = bob;
    await repo.login('fixture@example.test', 'fixture');
    await repo.loadProfile();
    expect(choices, isEmpty);
    actor = alice;
    await repo.confirmCode('fixture@example.test', '123456', recovery: false);
    await repo.loadProfile();
    await repo.loadProfile();
    expect(choices, [(alice, true)]);
    expect(legal, isEmpty);
  });
}
