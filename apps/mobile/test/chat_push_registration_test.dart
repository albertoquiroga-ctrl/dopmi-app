import 'dart:async';
import 'dart:convert';

import 'package:dopmi_mobile/features/communication/chat_push.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'payment_repository_test.dart' show actor, session;

class _Settings extends Fake implements NotificationSettings {
  _Settings(this.authorizationStatus);
  @override
  final AuthorizationStatus authorizationStatus;
}

// FlutterFire 16.7 defers APNs registration while auto-init is off.
class _Messaging extends Fake implements FirebaseMessaging {
  final calls = <String>[];
  bool allowed = true;
  bool failToken = false;
  bool alreadyAllowed = false;
  bool delayedToken = false;
  VoidCallback? onPermission;
  VoidCallback? onAPNs;
  @override
  bool isAutoInitEnabled = false;

  @override
  Future<NotificationSettings> getNotificationSettings() async => _Settings(
    alreadyAllowed
        ? AuthorizationStatus.authorized
        : AuthorizationStatus.notDetermined,
  );

  @override
  Future<NotificationSettings> requestPermission({
    bool alert = true,
    bool announcement = false,
    bool badge = true,
    bool carPlay = false,
    bool criticalAlert = false,
    bool provisional = false,
    bool sound = true,
    bool providesAppNotificationSettings = false,
  }) async {
    calls.add('permission');
    onPermission?.call();
    return _Settings(
      allowed ? AuthorizationStatus.authorized : AuthorizationStatus.denied,
    );
  }

  @override
  Future<void> setAutoInitEnabled(bool enabled) async {
    calls.add('init:$enabled');
    isAutoInitEnabled = enabled;
  }

  @override
  Future<String?> getAPNSToken() async {
    calls.add('apns');
    onAPNs?.call();
    if (failToken) throw StateError('APNs unavailable');
    if (delayedToken) {
      delayedToken = false;
      return null;
    }
    return isAutoInitEnabled ? 'test-apns' : null;
  }

  @override
  Future<String?> getToken({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) async {
    calls.add('fcm');
    return 'test-fcm';
  }

  @override
  Future<void> deleteToken() async {
    calls.add('delete');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Messaging messaging;
  late ChatPushController push;
  late bool eligible;
  late List<Map<String, dynamic>> registrations;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    messaging = _Messaging();
    eligible = true;
    registrations = [];
    final client = SupabaseClient(
      'http://127.0.0.1:54321',
      'synthetic-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object result;
        if (path.startsWith('/auth/')) {
          result = session();
        } else if (path.endsWith('/dopmi_chat_push_available')) {
          result = eligible;
        } else if (path.endsWith('/dopmi_set_chat_push_installation')) {
          messaging.calls.add('register');
          registrations.add(jsonDecode(request.body) as Map<String, dynamic>);
          result = true;
        } else {
          throw StateError(path);
        }
        return http.Response(
          jsonEncode(result),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'fixture@example.test',
      password: 'synthetic',
    );
    push = ChatPushController(
      client,
      await SharedPreferences.getInstance(),
      'fixture',
      messaging: messaging,
    );
    addTearDown(push.dispose);
  });

  test('iOS requests APNs only after consent, then registers and retires on logout', () async {
    await push.setEnabled(actor, true);
    expect(messaging.calls, [
      'permission',
      'init:true',
      'apns',
      'fcm',
      'register',
    ]);
    expect(push.enabled(actor), isTrue);
    expect(registrations.single['p_platform'], 'ios');
    expect(registrations.single['p_token'], 'test-fcm');
    await push.beforeLogout();
    expect(registrations.last['p_token'], isNull);
    expect(messaging.isAutoInitEnabled, isFalse);
    expect(messaging.calls.last, 'delete');
  });

  test('denying notification permission leaves iOS messaging off', () async {
    messaging.allowed = false;
    await push.setEnabled(actor, true);
    expect(messaging.calls, ['permission']);
    expect(registrations, isEmpty);
  });

  test(
    'upgrade resumes a saved opt-in and waits for a delayed APNs token',
    () async {
      await push.preferences.setBool('dopmi.fixture.$actor.chatPush', true);
      messaging.alreadyAllowed = true;
      messaging.delayedToken = true;
      final refreshed = Completer<void>();
      push.addListener(() => refreshed.complete());
      push.refresh();
      await refreshed.future.timeout(const Duration(seconds: 5));
      expect(messaging.calls, ['init:true', 'apns', 'apns', 'fcm', 'register']);
      expect(push.enabled(actor), isTrue);
    },
  );

  test(
    'iOS permission alone cannot opt a user in to chat notifications',
    () async {
      messaging.alreadyAllowed = true;
      final refreshed = Completer<void>();
      push.addListener(() => refreshed.complete());
      push.refresh();
      await refreshed.future.timeout(const Duration(seconds: 5));
      expect(messaging.calls, isEmpty);
      expect(registrations, isEmpty);
    },
  );

  test(
    'no server eligibility means no permission request or auto-init',
    () async {
      eligible = false;
      await push.setEnabled(actor, true);
      expect(messaging.calls, isEmpty);
      expect(registrations, isEmpty);
    },
  );

  test(
    'APNs startup failure rolls back auto-init and allows a later retry',
    () async {
      messaging.failToken = true;
      await push.setEnabled(actor, true);
      expect(messaging.calls, [
        'permission',
        'init:true',
        'apns',
        'init:false',
      ]);
      expect(push.enabled(actor), isFalse);
      expect(registrations, isEmpty);
      messaging.failToken = false;
      await push.setEnabled(actor, true);
      expect(push.enabled(actor), isTrue);
      expect(push.message(actor), isNull);
    },
  );

  test('Android still enables auto-init only after registration', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await push.setEnabled(actor, true);
    expect(messaging.calls, ['permission', 'fcm', 'register', 'init:true']);
    expect(registrations.single['p_platform'], 'android');
  });

  test(
    'logout during the system prompt prevents APNs initialization',
    () async {
      late Future<void> logout;
      messaging.onPermission = () {
        logout = push.beforeLogout();
      };
      await push.setEnabled(actor, true);
      await logout;
      expect(messaging.calls, ['permission']);
      expect(registrations, isEmpty);
    },
  );

  test('logout during APNs startup rolls back without registering', () async {
    late Future<void> logout;
    messaging.onAPNs = () {
      logout = push.beforeLogout();
    };
    await push.setEnabled(actor, true);
    await logout;
    expect(messaging.calls, ['permission', 'init:true', 'apns', 'init:false']);
    expect(registrations, isEmpty);
  });

  test(
    'transient failure leaves an existing iOS registration intact',
    () async {
      await push.setEnabled(actor, true);
      messaging.calls.clear();
      messaging.failToken = true;
      await push.setEnabled(actor, true);
      expect(messaging.calls, ['permission', 'apns']);
      expect(messaging.isAutoInitEnabled, isTrue);
      expect(registrations, hasLength(1));
    },
  );
}
