import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Recognize the specific PKCE exchange used for an email registration.
/// The SDK still owns verification, exchange, and deletion of the verifier.
class SignupPkceStorage implements GotrueAsyncStorage {
  SignupPkceStorage(this.delegate);
  final GotrueAsyncStorage delegate;
  static final _signupScope = Object();
  static const _suffix = '/dopmi-email-signup';
  int _generation = 0;
  bool _observing = false, _readStarted = false, _confirmed = false;
  String? _readDigest;

  static Future<T> duringSignup<T>(Future<T> Function() operation) =>
      runZoned(operation, zoneValues: {_signupScope: true});

  void observeCallback({required bool unambiguous}) {
    _generation++;
    _observing = unambiguous;
    _readStarted = false;
    _readDigest = null;
    _confirmed = false;
  }

  bool takeConfirmedSignup() {
    final result = _confirmed;
    observeCallback(unambiguous: false);
    return result;
  }

  @override
  Future<void> setItem({required String key, required String value}) {
    // GoTrue stores its own optional purpose after a slash. Its verifier has
    // no slash. Keep all other flows and records in their original form.
    final signup =
        Zone.current[_signupScope] == true &&
        key.endsWith('-code-verifier') &&
        !value.contains('/');
    return delegate.setItem(key: key, value: signup ? '$value$_suffix' : value);
  }

  @override
  Future<String?> getItem({required String key}) async {
    final generation = _generation;
    if (_readStarted) _observing = false; // Concurrent exchange is ambiguous.
    _readStarted = true;
    final stored = await delegate.getItem(key: key);
    if (stored == null || !stored.endsWith(_suffix)) return stored;
    if (_observing && generation == _generation) {
      _readDigest = sha256.convert(utf8.encode(stored)).toString();
    }
    return stored.substring(0, stored.length - _suffix.length);
  }

  @override
  Future<void> removeItem({required String key}) async {
    final generation = _generation;
    final expected = _readDigest;
    bool same = false;
    if (_observing && expected != null) {
      try {
        final stored = await delegate.getItem(key: key);
        same =
            stored != null &&
            sha256.convert(utf8.encode(stored)).toString() == expected;
      } catch (_) {
        // The optional receipt must never prevent the SDK from clearing PKCE.
      }
    }
    await delegate.removeItem(key: key);
    // GoTrue removes the verifier after the exchange returns successfully.
    if (_observing && generation == _generation) _confirmed = same;
  }
}
