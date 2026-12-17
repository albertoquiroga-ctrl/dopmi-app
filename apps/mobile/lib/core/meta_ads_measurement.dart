import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/identity/identity_controller.dart';
import '../features/identity/identity_repository.dart';

const _iosChannel = MethodChannel('io.dopmi.app/ios_meta_ads');
const _channel = MethodChannel('io.dopmi.app/meta_ads_measurement');
const _lookupTimeout = Duration(milliseconds: 1500);
const _zeroId = '00000000-0000-0000-0000-000000000000';
final _advertisingIdPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final _osVersionPattern = RegExp(r'^[0-9][0-9A-Za-z._+-]{0,23}$');
final _appVersionPattern = RegExp(
  r'^[0-9]+(\.[0-9]+){1,3}([+-][0-9A-Za-z.-]+)?$',
);

final metaAdsPreferenceServiceProvider = Provider<MetaAdsMeasurement?>((ref) {
  final repository = ref.watch(identityRepositoryProvider);
  return repository is SupabaseIdentityRepository
      ? MetaAdsMeasurement(repository.client)
      : null;
});

typedef IosMetaStatus = ({bool enabled, bool account, bool local});

final iosMetaStatusProvider = FutureProvider.autoDispose
    .family<IosMetaStatus, String>((ref, owner) async {
      final service = ref.watch(iosMetaAdsProvider)!;
      final account = await service.preference(owner);
      var enabled = false;
      try {
        enabled = await service.iosEnabled(owner);
      } catch (_) {
        if (!account) rethrow;
        // Withdrawal stays available even if the availability check failed.
      }
      return (
        enabled: enabled,
        account: account,
        local: service.allowedHere(owner),
      );
    });

final Provider<MetaAdsMeasurement?> iosMetaAdsProvider =
    Provider<MetaAdsMeasurement?>((ref) {
      final config = ref.watch(configProvider);
      if (kIsWeb ||
          defaultTargetPlatform != TargetPlatform.iOS ||
          !config.iosMetaAdsEnabled) {
        return null;
      }
      final repo = ref.watch(identityRepositoryProvider);
      if (repo is! SupabaseIdentityRepository) return null;
      final service = MetaAdsMeasurement.ios(
        repo.client,
        repo.preferences,
        Uri.parse(config.url).host,
      );
      Future<void> check() async {
        final owner = repo.client.auth.currentUser?.id;
        if (owner == null) return;
        await service.reconcileIosPermission();
        if (ref.mounted) ref.invalidate(iosMetaStatusProvider(owner));
      }

      final changes = repo.client.auth.onAuthStateChange.listen((event) {
        if (event.event == AuthChangeEvent.signedIn) check();
      }, onError: (Object _) {});
      final lifecycle = AppLifecycleListener(onResume: check);
      ref.onDispose(() {
        lifecycle.dispose();
        unawaited(changes.cancel());
      });
      scheduleMicrotask(check);
      return service;
    });

final metaAdsMeasurementProvider = Provider<MetaAdsMeasurement?>((ref) {
  final ios = ref.watch(iosMetaAdsProvider);
  if (ios != null) return ios;
  if (!ref.watch(configProvider).metaAdsMeasurementEnabled ||
      kIsWeb ||
      defaultTargetPlatform != TargetPlatform.android) {
    return null;
  }
  return ref.watch(metaAdsPreferenceServiceProvider);
});

final metaAdsPreferenceProvider = FutureProvider.autoDispose
    .family<bool, String>((ref, owner) async {
      final measurement = ref.watch(metaAdsPreferenceServiceProvider);
      return measurement == null ? false : measurement.preference(owner);
    });

enum MetaAdsAction {
  adoptionMessage('first_adoption_message'),
  adoptionSubmission('first_adoption_submission');

  const MetaAdsAction(this.kind);
  final String kind;
}

class _AdvertisingContext {
  const _AdvertisingContext._(
    this.advertisingId,
    this.osVersion,
    this.appVersion,
    this.appBuild,
    this.ios,
  );

  final String advertisingId;
  final String osVersion;
  final String appVersion;
  final int appBuild;
  final bool ios;

  static Future<_AdvertisingContext?> read(bool ios) async {
    final channel = ios ? _iosChannel : _channel;
    final fields = await channel.invokeMapMethod<String, Object>(
      'getAdvertisingContext',
    );
    if (fields == null) return null;
    if (ios &&
        (fields['platform'] != 'ios' || fields['att_authorized'] != true)) {
      return null;
    }
    final id = fields['advertising_id'];
    final os = fields['os_version'];
    final version = fields['app_version'];
    final build = fields['app_build'];
    if (id is! String ||
        id == _zeroId ||
        !_advertisingIdPattern.hasMatch(id) ||
        os is! String ||
        !_osVersionPattern.hasMatch(os) ||
        version is! String ||
        version.length > 24 ||
        !_appVersionPattern.hasMatch(version) ||
        build is! int ||
        build <= 0 ||
        build > 2100000000) {
      return null;
    }
    return _AdvertisingContext._(id.toLowerCase(), os, version, build, ios);
  }

  Map<String, Object> toRpc() => {
    if (ios) 'platform': 'ios',
    if (ios) 'att_authorized': true,
    'advertising_id': advertisingId,
    'os_version': osVersion,
    'app_version': appVersion,
    'app_build': appBuild,
  };
}

class MetaAdsMeasurement {
  MetaAdsMeasurement(this.client) : _storage = null, _namespace = '';
  MetaAdsMeasurement.ios(
    this.client,
    SharedPreferences storage,
    this._namespace,
  ) : _storage = storage;

  final SharedPreferences? _storage;
  final String _namespace;
  bool get _ios => _storage != null;
  String _key(String owner) => 'dopmi.$_namespace.$owner.meta-ios-2026-12-17';

  // True requires an explicit choice on this device. False is an unconfirmed
  // withdrawal, retried on resume or sign-in. Neither value contains an IDFA.
  bool? _local(String owner) => _storage?.getBool(_key(owner));

  bool allowedHere(String owner) =>
      _ios && _local(owner) == true && !_deniedOwners.contains(owner);

  bool hasLocalChoice(String owner) => _ios && _local(owner) != null;

  Future<bool> iosEnabled(String owner) async {
    final session = _sessionFor(owner);
    if (!_ios || session == null) return false;
    final enabled = await client
        .rpc('dopmi_meta_ios_enabled')
        .setHeader('Authorization', 'Bearer ${session.accessToken}')
        .timeout(_lookupTimeout);
    return _sessionFor(owner) != null && enabled == true;
  }

  Future<bool> _authorized() async =>
      await _iosChannel
          .invokeMethod<bool>('isAuthorized')
          .timeout(_lookupTimeout) ==
      true;

  Future<void> reconcileIosPermission() async {
    final owner = client.auth.currentUser?.id;
    if (!_ios || owner == null || _changingOwner != null) return;
    final revision = _revision;
    try {
      final choice = _local(owner);
      if (choice == null || (choice && await _authorized())) return;
      if (_revision == revision && _sessionFor(owner) != null) {
        await setPreference(owner, false);
      }
    } catch (_) {
      // A missing channel or failed RPC cannot grant consent. Retry on resume.
    }
  }

  final SupabaseClient client;
  int _revision = 0;
  String? _changingOwner;
  final _deniedOwners = <String>{};

  Session? _sessionFor(String owner) {
    final session = client.auth.currentSession;
    return session?.user.id == owner ? session : null;
  }

  Future<bool> preference(String owner) async {
    final session = _sessionFor(owner);
    if (session == null) return false;
    try {
      final pending = client
          .rpc(_ios ? 'dopmi_meta_ios_preference' : 'dopmi_meta_ads_preference')
          .setHeader('Authorization', 'Bearer ${session.accessToken}');
      final allowed = _ios
          ? await pending.timeout(_lookupTimeout)
          : await pending;
      return _sessionFor(owner) != null && allowed == true;
    } on PostgrestException catch (failure) {
      if (failure.code != 'PGRST202') rethrow;
      return false;
    }
  }

  Future<bool> setPreference(String owner, bool enabled) async {
    final session = _sessionFor(owner);
    if (session == null) throw StateError('La sesión cambió.');
    if (_changingOwner != null) {
      throw StateError('Estamos guardando otra preferencia.');
    }
    _changingOwner = owner;
    _revision++;
    if (!enabled) _deniedOwners.add(owner);
    try {
      if (_ios) {
        if (enabled) {
          if (!await iosEnabled(owner) ||
              await _iosChannel.invokeMethod<bool>('requestAuthorization') !=
                  true ||
              _sessionFor(owner) == null ||
              !await _authorized() ||
              _sessionFor(owner) == null) {
            return false;
          }
        } else {
          // Block immediately, even while the server is unreachable.
          try {
            await _storage!.setBool(_key(owner), false);
          } catch (_) {
            // Still attempt the authoritative withdrawal.
          }
        }
      }
      final pending = client
          .rpc(
            _ios
                ? 'dopmi_set_meta_ios_preference'
                : 'dopmi_set_meta_ads_preference',
            params: {'enabled': enabled},
          )
          .setHeader('Authorization', 'Bearer ${session.accessToken}');
      final allowed = _ios
          ? await pending.timeout(const Duration(seconds: 10))
          : await pending;
      if (_sessionFor(owner) == null) throw StateError('La sesión cambió.');
      if (allowed is! bool) {
        throw StateError('No pudimos confirmar tu preferencia.');
      }
      if (_ios && allowed == enabled) {
        if (allowed) {
          if (!await _storage!.setBool(_key(owner), true)) {
            throw StateError('No pudimos guardar el permiso en tu iPhone.');
          }
        } else {
          await _storage!.remove(_key(owner));
        }
      }
      if (allowed == enabled) _deniedOwners.remove(owner);
      return allowed;
    } finally {
      _changingOwner = null;
    }
  }

  Future<_AdvertisingContext?> _contextFor(
    String owner,
    String accessToken,
    int revision,
    MetaAdsAction action,
    String targetId,
  ) async {
    bool current() =>
        _sessionFor(owner) != null &&
        _revision == revision &&
        _changingOwner != owner &&
        !_deniedOwners.contains(owner);
    try {
      if (!current() || (_ios && _local(owner) != true)) return null;
      final eligible = await client
          .rpc(
            _ios
                ? 'dopmi_meta_ios_action_eligible'
                : 'dopmi_meta_ads_action_eligible',
            params: {'p_event_kind': action.kind, 'p_target_id': targetId},
          )
          .setHeader('Authorization', 'Bearer $accessToken')
          .timeout(_lookupTimeout);
      if (eligible != true || !current()) return null;
      if (_ios) {
        if (!await _authorized()) {
          if (current()) unawaited(reconcileIosPermission());
          return null;
        }
        if (!current()) return null;
      }
      final context = await _AdvertisingContext.read(_ios)
          .timeout(_lookupTimeout);
      if (_ios && (context == null || !current() || !await _authorized())) {
        if (current()) unawaited(reconcileIosPermission());
        return null;
      }
      return current() ? context : null;
    } catch (_) {
      // Optional attribution must never prevent sending or submitting.
      return null;
    }
  }

  /// The caller supplies the actor/token already checked by the attribution
  /// barrier. Preflight, measured write and fallback keep that same session.
  Future<dynamic> runProductRpc({
    required String owner,
    required String accessToken,
    required String legacy,
    required String measured,
    required Map<String, Object?> params,
    required MetaAdsAction action,
    required String targetId,
  }) async {
    Future<dynamic> runLegacyForOwner() async {
      if (_sessionFor(owner) == null) throw StateError('La sesión cambió.');
      return client
          .rpc(legacy, params: params)
          .setHeader('Authorization', 'Bearer $accessToken');
    }

    if (_sessionFor(owner) == null) throw StateError('La sesión cambió.');
    final revision = _revision;
    final context = await _contextFor(
      owner,
      accessToken,
      revision,
      action,
      targetId,
    );
    final session = _sessionFor(owner);
    if (session == null) throw StateError('La sesión cambió.');
    if (context == null || _revision != revision || session.isExpired) {
      return runLegacyForOwner();
    }
    try {
      return await client
          .rpc(
            measured,
            params: {...params, 'advertising_context': context.toRpc()},
          )
          .setHeader('Authorization', 'Bearer $accessToken');
    } on PostgrestException catch (failure) {
      // Missing function means the underlying operation never started.
      if (failure.code != 'PGRST202') rethrow;
      return runLegacyForOwner();
    }
  }
}
