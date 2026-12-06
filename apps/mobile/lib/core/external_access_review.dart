import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'signup_pkce_storage.dart';

/// External OAuth has no immediate authenticated response at the access form.
/// Remember only the request to offer Settings; it never authorizes collection.
class ExternalAccessReview extends ValueNotifier<String?> {
  ExternalAccessReview(
    this.preferences,
    String namespace, {
    this.onEmailConfirmationLink,
    this.pkce,
  }) : key = 'dopmi.$namespace.externalAccessReview',
       super(null);
  final SharedPreferences preferences;
  final SignupPkceStorage? pkce;
  final Future<void> Function(String actor)? onEmailConfirmationLink;
  final String key;
  StreamSubscription<AuthState>? _subscription;
  Timer? _expiry;

  Future<void> begin(String provider) async {
    try {
      await preferences.setString(
        key,
        '$provider:${DateTime.now().millisecondsSinceEpoch}',
      );
    } catch (_) {
      // Authentication works even if this optional reminder cannot be stored.
    }
  }

  void onAuthCallback(GoTrueClient auth) {
    final provider = _takeOAuthProvider();
    if (provider == null && onEmailConfirmationLink == null) return;
    final previousToken = auth.currentSession?.accessToken;
    pkce?.observeCallback(unambiguous: _subscription == null);
    _stopListening();
    _subscription = auth.onAuthStateChange.listen(
      (event) {
        if (event.event == AuthChangeEvent.initialSession ||
            event.event == AuthChangeEvent.tokenRefreshed ||
            (event.event == AuthChangeEvent.signedIn &&
                event.session?.accessToken == previousToken)) {
          return;
        }
        final signup = pkce?.takeConfirmedSignup() == true;
        _stopListening();
        final user = event.session?.user;
        if (event.event != AuthChangeEvent.signedIn ||
            user == null ||
            user.emailConfirmedAt == null) {
          return;
        }
        final sessionProvider = user.appMetadata['provider'];
        if (provider != null && sessionProvider == provider) {
          value = user.id;
        } else if (signup && sessionProvider == 'email') {
          unawaited(
            onEmailConfirmationLink?.call(user.id).catchError((Object _) {}),
          );
        }
      },
      onError: (Object _) {
        _stopListening();
      },
    );
    _expiry = Timer(const Duration(seconds: 45), _stopListening);
  }

  String? _takeOAuthProvider() {
    try {
      final parts = preferences.getString(key)?.split(':');
      if (parts == null || parts.length != 2) return null;
      final issued = int.tryParse(parts.last);
      if (issued == null) return null;
      final age = DateTime.now().millisecondsSinceEpoch - issued;
      if (age < 0 || age > const Duration(minutes: 15).inMilliseconds) {
        return null;
      }
      unawaited(
        preferences.remove(key).then<void>((_) {}).catchError((Object _) {}),
      );
      return parts.first;
    } catch (_) {
      return null;
    }
  }

  void _stopListening() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _expiry?.cancel();
    _expiry = null;
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }
}
