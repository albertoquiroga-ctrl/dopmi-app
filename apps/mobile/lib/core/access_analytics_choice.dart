import 'package:shared_preferences/shared_preferences.dart';

import 'usage_analytics_choice.dart';

/// A submitted access choice is private to the authenticated actor and backend.
/// It is an intention until the authenticated consent store acknowledges it.
class AccessAnalyticsChoice {
  AccessAnalyticsChoice(this.preferences, this.namespace, this.save);
  final SharedPreferences preferences;
  final String namespace;
  final Future<void> Function(String actor, bool enabled)? save;
  final _pending = <String, bool>{};
  final _inFlight = <String, ({bool choice, Future<bool> done})>{};

  String _key(String actor) =>
      'dopmi.$namespace.$actor.accessChoice.$usageAnalyticsNoticeVersion';

  bool? pendingChoice(String actor) {
    try {
      return _pending[actor] ?? preferences.getBool(_key(actor));
    } catch (_) {
      return _pending[actor];
    }
  }

  Future<void> remember(String actor, bool enabled) async {
    if (pendingChoice(actor) == enabled) return;
    _pending[actor] = enabled;
    try {
      await preferences.setBool(_key(actor), enabled);
    } catch (_) {
      // Storage is optional. Retain the choice for this process.
    }
  }

  Future<bool> reconcile(String actor, bool Function() stillCurrent) {
    final enabled = pendingChoice(actor);
    if (enabled == null) return Future.value(stillCurrent());
    final inFlight = _inFlight[actor];
    if (inFlight != null) {
      if (inFlight.choice == enabled) return inFlight.done;
      return inFlight.done.then((_) => reconcile(actor, stillCurrent));
    }
    final operation = _apply(actor, enabled, stillCurrent).whenComplete(() {
      _inFlight.remove(actor);
    });
    _inFlight[actor] = (choice: enabled, done: operation);
    return operation;
  }

  Future<bool> _apply(
    String actor,
    bool enabled,
    bool Function() stillCurrent,
  ) async {
    final commit = save;
    if (commit == null || !stillCurrent()) return false;
    try {
      // save reads the server first, including after an ambiguous disconnect.
      await commit(actor, enabled);
    } catch (_) {
      return false; // A later profile read can reconcile this same actor.
    }
    if (!stillCurrent() || pendingChoice(actor) != enabled) return false;
    _pending.remove(actor);
    try {
      await preferences.remove(_key(actor));
    } catch (_) {
      // A stale local intention can never replace an existing server choice.
    }
    return true;
  }
}
