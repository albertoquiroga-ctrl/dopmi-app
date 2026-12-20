import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/storage.dart';

final chatPushProvider = Provider<ChatPushController?>((_) => null);

bool get supportsChatPush =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

final _uuid = RegExp(
  r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$',
  caseSensitive: false,
);

String? chatPushNotificationId(Map<String, dynamic> data) {
  final id = data['notification_id'];
  if (data['kind'] != 'chat' ||
      id is! String ||
      id.length != 36 ||
      !_uuid.hasMatch(id)) {
    return null;
  }
  return id;
}

class ChatPushController extends ChangeNotifier with WidgetsBindingObserver {
  ChatPushController(
    this.client,
    this.preferences,
    this.namespace, {
    FirebaseMessaging? messaging,
  }) : messaging = messaging ?? FirebaseMessaging.instance;

  final SupabaseClient client;
  final SharedPreferences preferences;
  final String namespace;
  final FirebaseMessaging messaging;

  StreamSubscription<AuthState>? _auth;
  StreamSubscription<String>? _tokens;
  StreamSubscription<RemoteMessage>? _taps;
  Future<void> _operations = Future.value();
  bool _disposed = false;
  bool _busy = false;
  String? _availableOwner;
  String? _registeredOwner;
  String? _signingOut;
  String? _message;
  ({String owner, String id, bool canRetry})? _pendingTap;
  Timer? _retryTap;

  String get _installationKey => 'dopmi.$namespace.chatPush.installation';
  String get _lastOwnerKey => 'dopmi.$namespace.chatPush.lastOwner';
  String get _pendingInitKey => 'dopmi.$namespace.chatPush.pendingAutoInit';
  String _choiceKey(String owner) => 'dopmi.$namespace.$owner.chatPush';
  String? get _owner => client.auth.currentSession?.user.id;
  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;
  String get _platform => _ios ? 'ios' : 'android';

  bool available(String owner) => _availableOwner == owner;
  bool enabled(String owner) => _registeredOwner == owner;
  bool get busy => _busy;
  String? message(String owner) => _owner == owner ? _message : null;
  bool get hasPendingTap => _pendingTap != null;

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _auth = client.auth.onAuthStateChange.listen((event) {
      if (_pendingTap?.owner != _owner) _pendingTap = null;
      if (_signingOut != _owner) _signingOut = null;
      if (_registeredOwner != _owner) _registeredOwner = null;
      refresh();
    }, onError: (Object _) {});
    _tokens = messaging.onTokenRefresh.listen(
      (_) => refresh(),
      onError: (Object _) {},
    );
    _taps = FirebaseMessaging.onMessageOpenedApp.listen(
      _capture,
      onError: (Object _) {},
    );
    unawaited(
      messaging
          .getInitialMessage()
          .then((message) {
            if (message != null) _capture(message);
          })
          .catchError((Object _) {}),
    );
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  void _capture(RemoteMessage message) {
    final id = chatPushNotificationId(message.data);
    final owner = _owner;
    if (_disposed || id == null || owner == null || _signingOut == owner) {
      return;
    }
    _retryTap?.cancel();
    _pendingTap = (owner: owner, id: id, canRetry: true);
    notifyListeners();
  }

  Future<String?> takeThread(String owner) async {
    final tap = _pendingTap;
    _pendingTap = null;
    if (tap == null || tap.owner != owner || owner != _owner) return null;
    try {
      final notice = await client
          .from('dopmi_notifications')
          .select('thread_id')
          .eq('id', tap.id)
          .eq('user_id', owner)
          .eq('kind', 'message')
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      final thread = notice?['thread_id'];
      if (_owner != owner || thread is! String || !_uuid.hasMatch(thread)) {
        return null;
      }
      final permitted = await client
          .from('dopmi_threads')
          .select('id')
          .eq('id', thread)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      return _owner == owner && _signingOut != owner && permitted != null
          ? thread
          : null;
    } catch (_) {
      if (!tap.canRetry ||
          _disposed ||
          _owner != owner ||
          _signingOut == owner ||
          _pendingTap != null) {
        return null;
      }
      _retryTap?.cancel();
      _retryTap = Timer(const Duration(seconds: 3), () {
        if (_disposed ||
            _owner != owner ||
            _signingOut == owner ||
            _pendingTap != null) {
          return;
        }
        _pendingTap = (owner: owner, id: tap.id, canRetry: false);
        _notify();
      });
      return null;
    }
  }

  Future<void> _serialized(Future<void> Function() action) {
    final work = _operations.then((_) async {
      if (!_disposed) await action();
    });
    _operations = work.catchError((Object _) {});
    return work;
  }

  void refresh() {
    unawaited(_serialized(() => _sync()).catchError((Object _) {}));
  }

  // Firebase persists auto-init across launches. An interrupted APNs request
  // may have no token to delete and no installation to revoke yet.
  Future<void> _resetInterruptedInit() async {
    if (!_ios) return;
    final pending = preferences.getBool(_pendingInitKey) == true;
    if (pending ||
        (preferences.getString(_lastOwnerKey) == null &&
            messaging.isAutoInitEnabled)) {
      await messaging.setAutoInitEnabled(false);
      if (pending) await preferences.remove(_pendingInitKey);
    }
  }

  Future<void> _sync({bool requestPermission = false}) async {
    final owner = _owner;
    await _resetInterruptedInit();
    if (_disposed || owner != _owner) return;
    final previous = preferences.getString(_lastOwnerKey);
    if (previous != null && previous != owner) {
      await _retireDevice();
    }
    if (owner == null || owner == _signingOut) {
      _availableOwner = null;
      _registeredOwner = null;
      _notify();
      return;
    }
    bool cancelled() => _disposed || _owner != owner || _signingOut == owner;
    var rollbackAutoInit = false;
    try {
      final allowed =
          await client
              .rpc('dopmi_chat_push_available')
              .timeout(const Duration(seconds: 5)) ==
          true;
      if (cancelled()) return;
      _availableOwner = allowed ? owner : null;
      if (!allowed || preferences.getBool(_choiceKey(owner)) != true) {
        if (previous == owner) await _disable(owner);
        return;
      }

      var settings = await messaging.getNotificationSettings();
      if (cancelled()) return;
      if (requestPermission &&
          settings.authorizationStatus != AuthorizationStatus.authorized) {
        settings = await messaging.requestPermission();
      }
      if (cancelled()) return;
      if (settings.authorizationStatus != AuthorizationStatus.authorized) {
        if (requestPermission) {
          _message = 'Permite las notificaciones de Dopmi en los ajustes del teléfono.';
          await preferences.setBool(_choiceKey(owner), false);
        }
        if (previous == owner) await _disable(owner);
        return;
      }
      if (_ios) {
        // With auto-init off, FlutterFire defers APNs registration. Reading
        // the token alone never starts it. Only start after both opt-ins.
        if (!messaging.isAutoInitEnabled) {
          if (!await preferences.setBool(_pendingInitKey, true)) {
            throw StateError('push_start_not_saved');
          }
          rollbackAutoInit = true;
          if (cancelled()) return;
          await messaging.setAutoInitEnabled(true);
        }
        // A saved opt-in can start APNs on the first launch after an upgrade.
        final attempts = requestPermission || rollbackAutoInit ? 8 : 1;
        String? apns;
        for (var attempt = 0; attempt < attempts; attempt++) {
          if (cancelled()) return;
          apns = await messaging.getAPNSToken();
          if (apns != null) break;
          if (attempt + 1 < attempts) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
        if (apns == null) throw StateError('missing_apns_token');
      }

      if (cancelled()) return;
      final storage = SecureSessionStorage.storage;
      final id = await storage.read(key: _installationKey) ?? const Uuid().v4();
      await storage.write(key: _installationKey, value: id);
      if (!await preferences.setString(_lastOwnerKey, owner)) {
        throw StateError('push_owner_not_saved');
      }
      if (cancelled()) return;
      final token = await messaging.getToken().timeout(
        const Duration(seconds: 8),
      );
      if (cancelled()) return;
      if (token == null) throw StateError('missing_fcm_token');
      final registered = await _register(id, token);
      if (cancelled()) return;
      if (!registered) throw StateError('push_registration_unavailable');
      if (!_ios) await messaging.setAutoInitEnabled(true);
      if (rollbackAutoInit) await preferences.remove(_pendingInitKey);
      rollbackAutoInit = false;
      if (cancelled()) return;
      _registeredOwner = owner;
      _message = null;
    } catch (_) {
      if (requestPermission && owner == _owner) {
        _message = 'No pudimos activar los avisos. Intenta de nuevo.';
      }
    } finally {
      if (rollbackAutoInit) {
        // Leave the marker for the next sync if the native call fails.
        await _resetInterruptedInit().catchError((Object _) {});
      }
      _notify();
    }
  }

  Future<bool> _register(String id, String? token) async =>
      await client
          .rpc(
            'dopmi_set_chat_push_installation',
            params: {
              'p_installation': id,
              'p_token': token,
              'p_platform': _platform,
            },
          )
          .timeout(const Duration(seconds: 5)) ==
      true;

  Future<void> _retireDevice() async {
    await messaging.setAutoInitEnabled(false);
    // When APNs is unavailable, server revocation still takes effect.
    await messaging.deleteToken().timeout(const Duration(seconds: 5));
    await SecureSessionStorage.storage.delete(key: _installationKey);
    await preferences.remove(_lastOwnerKey);
  }

  Future<void> _disable(String owner) async {
    _registeredOwner = null;
    final id = await SecureSessionStorage.storage.read(key: _installationKey);
    try {
      if (id != null && _owner == owner) await _register(id, null);
    } finally {
      await _retireDevice();
    }
  }

  Future<void> setEnabled(String owner, bool value) async {
    if (_busy || _owner != owner || owner == _signingOut) return;
    _busy = true;
    _message = null;
    _notify();
    try {
      await _serialized(() async {
        if (_owner != owner || _signingOut == owner) return;
        await preferences.setBool(_choiceKey(owner), value);
        if (value) {
          await _sync(requestPermission: true);
        } else {
          await _disable(owner);
        }
      });
    } catch (_) {
      if (_owner == owner) {
        _message = 'No pudimos guardar el cambio. Intenta de nuevo.';
      }
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> beforeLogout() async {
    final owner = _owner;
    if (owner == null) return;
    _signingOut = owner;
    _retryTap?.cancel();
    _pendingTap = null;
    try {
      await _serialized(() async {
        await _resetInterruptedInit();
        if (preferences.getString(_lastOwnerKey) == owner) {
          await _disable(owner);
        }
      });
    } catch (_) {
      // An offline logout can leave a valid server session. Retry token
      // retirement at startup or on resume, before enrolling another owner.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTap?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_auth?.cancel());
    unawaited(_tokens?.cancel());
    unawaited(_taps?.cancel());
    super.dispose();
  }
}
