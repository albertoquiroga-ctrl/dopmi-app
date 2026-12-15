import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../identity/identity_controller.dart';

final swipeTutorialStoreProvider = Provider<SwipeTutorialStore?>((ref) {
  final preferences = ref.watch(installationPreferencesProvider);
  return preferences == null
      ? null
      : SwipeTutorialStore(preferences, config: ref.watch(configProvider));
});

/// Legacy v1 receipts are retained for account deletion and local migration.
String swipeTutorialPreferenceKey(AppConfig config, String actor) =>
    'dopmi.swipe_tutorial_v1.${config.environment}:${Uri.parse(config.url).host}:$actor';

/// Equivalent to the mock's v48 flags, independent of login and network.
class SwipeTutorialStore {
  SwipeTutorialStore(this._preferences, {AppConfig? config}) {
    if (config == null ||
        _preferences.containsKey(_done) ||
        _preferences.containsKey(_seen)) {
      return;
    }
    // Only a completed receipt on this installation counts. Never query Auth.
    final prefix = swipeTutorialPreferenceKey(config, '');
    for (final key in _preferences.getKeys().where(
      (k) => k.startsWith(prefix),
    )) {
      final raw = _preferences.get(key);
      if (raw is! String) continue;
      try {
        final receipt = jsonDecode(raw);
        if (receipt is Map && receipt['completed'] == true) {
          unawaited(setDone(true).catchError((Object _) {}));
          return;
        }
      } on FormatException {
        continue;
      }
    }
  }
  final SharedPreferences _preferences;
  static const _seen = 'dopmi.adoptSwipeTutorialSeen';
  static const _done = 'dopmi.adoptSwipeTutorialDone';

  bool get done => _preferences.get(_done) == true;
  bool get seen => done || _preferences.get(_seen) == true;

  Future<void> markSeen() async {
    await _preferences.setBool(_seen, true);
  }

  Future<void> setDone(bool value) async {
    await _preferences.setBool(_done, value);
    await _preferences.setBool(_seen, value);
  }
}
