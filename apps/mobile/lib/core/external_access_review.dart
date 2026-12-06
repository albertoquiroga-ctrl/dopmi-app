import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// External OAuth has no immediate authenticated response at the access form.
/// Remember only the request to offer Settings; it never authorizes collection.
class ExternalAccessReview extends ValueNotifier<String?> {
  ExternalAccessReview(this.preferences, String namespace)
    : key = 'dopmi.$namespace.externalAccessReview',
      super(null);
  final SharedPreferences preferences;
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
    String? marker;
    try {
      marker = preferences.getString(key);
    } catch (_) {
      return;
    }
    if (marker == null) return;
    final parts = marker.split(':');
    if (parts.length != 2) return;
    final issued = int.tryParse(parts.last);
    final age = DateTime.now().millisecondsSinceEpoch - (issued ?? 0);
    if (age < 0 || age > const Duration(minutes: 15).inMilliseconds) return;
    unawaited(
      Future.sync(() => preferences.remove(key))
          .then<void>((_) {})
          .catchError((Object _) {}),
    );
    _stopListening();
    _subscription = auth.onAuthStateChange.listen(
      (event) {
        if (event.event == AuthChangeEvent.initialSession ||
            event.event == AuthChangeEvent.tokenRefreshed) {
          return;
        }
        _stopListening();
        final user = event.session?.user;
        if (event.event == AuthChangeEvent.signedIn &&
            user?.emailConfirmedAt != null &&
            user?.appMetadata['provider'] == parts.first) {
          value = user!.id;
        }
      },
      onError: (Object _) {
        _stopListening();
      },
    );
    _expiry = Timer(const Duration(seconds: 45), _stopListening);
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
