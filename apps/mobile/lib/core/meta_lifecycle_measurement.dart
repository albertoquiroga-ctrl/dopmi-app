import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const metaLifecycleNoticeVersion = 'meta-lifecycle-2026-11-24';
const _appId = '1156849688851390';
const _packageName = 'com.mycompany.dopmi';
final _endpoint = Uri.https('graph.facebook.com', '/v27.0/$_appId/activities');
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final _version = RegExp(r'^[0-9]+(\.[0-9]+){1,3}([+-][0-9A-Za-z.-]+)?$');
final _osVersion = RegExp(r'^[0-9][0-9A-Za-z._+-]{0,23}$');
const _zeroId = '00000000-0000-0000-0000-000000000000';

/// Only approved wire fields survive the platform boundary. IDs stay in RAM.
class MetaLifecycleContext {
  const MetaLifecycleContext._(
    this.platform,
    this.advertisingId,
    this.version,
    this.build,
    this.osVersion,
    this.installEligible,
  );

  final String platform, advertisingId, version, osVersion;
  final int build;
  final bool installEligible;

  static MetaLifecycleContext? fromMap(Map<Object?, Object?>? fields) {
    if (fields == null) return null;
    final platform = fields['platform'];
    final id = fields['advertising_id'];
    final version = fields['app_version'];
    final build = fields['app_build'];
    final os = fields['os_version'];
    final eligible = fields['install_eligible'];
    if ((platform != 'android' && platform != 'ios') ||
        fields['package_name'] != _packageName ||
        fields['tracking_authorized'] != true ||
        id is! String ||
        !_uuid.hasMatch(id) ||
        id == _zeroId ||
        version is! String ||
        version.length > 24 ||
        !_version.hasMatch(version) ||
        build is! int ||
        build <= 0 ||
        build > 2100000000 ||
        os is! String ||
        !_osVersion.hasMatch(os) ||
        eligible is! bool) {
      return null;
    }
    return MetaLifecycleContext._(
      platform as String,
      id.toLowerCase(),
      version,
      build,
      os,
      eligible,
    );
  }

  List<String> get extinfo => [
    platform == 'android' ? 'a2' : 'i2',
    _packageName,
    '$build',
    version,
    osVersion,
    ...List.filled(11, ''),
  ];
}

abstract interface class MetaLifecycleNative {
  bool get available;
  Future<MetaLifecycleContext?> readContext();
  void cancel();
}

class MethodChannelMetaLifecycleNative implements MetaLifecycleNative {
  static const _channel = MethodChannel(
    'io.dopmi.app/meta_lifecycle_measurement',
  );

  @override
  bool get available =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<MetaLifecycleContext?> readContext() async {
    if (!available) return null;
    final fields = await _channel.invokeMapMethod<Object?, Object?>(
      'readContext',
    );
    return MetaLifecycleContext.fromMap(fields);
  }

  @override
  void cancel() {
    if (!available) return;
    unawaited(_channel.invokeMethod<void>('cancel').catchError((Object _) {}));
  }
}

abstract interface class MetaLifecycleTransport {
  Future<bool> post(Uri uri, Map<String, String> fields);
  void cancel();
  void dispose();
}

enum MetaLifecycleOutcome { accepted, rejected, indeterminate }

enum MetaLifecycleEvent { install, activation }

enum MetaLifecycleStage {
  missingContext,
  ineligibleInstall,
  attempted,
  rejected,
  accepted,
  indeterminate,
}

abstract interface class MetaLifecycleOutcomeTransport
    implements MetaLifecycleTransport {
  Future<MetaLifecycleOutcome> postWithOutcome(
    Uri uri,
    Map<String, String> fields,
  );
}

/// Dedicated clients let withdrawal cancel Meta without touching other traffic.
class MetaLifecycleHttpTransport implements MetaLifecycleOutcomeTransport {
  MetaLifecycleHttpTransport({
    http.Client Function()? createClient,
    this.timeout = const Duration(seconds: 5),
  }) : _createClient = createClient ?? http.Client.new;

  final http.Client Function() _createClient;
  final Duration timeout;
  final _active = <http.Client>{};
  bool _disposed = false;

  @override
  Future<bool> post(Uri uri, Map<String, String> fields) async =>
      await postWithOutcome(uri, fields) == MetaLifecycleOutcome.accepted;

  @override
  Future<MetaLifecycleOutcome> postWithOutcome(
    Uri uri,
    Map<String, String> fields,
  ) async {
    if (_disposed || uri != _endpoint) {
      return MetaLifecycleOutcome.indeterminate;
    }
    final client = _createClient();
    _active.add(client);
    try {
      return await (() async {
        final request = http.Request('POST', uri)
          ..followRedirects = false
          ..maxRedirects = 0
          ..bodyFields = fields;
        final response = await client.send(request);
        if (response.statusCode >= 400 &&
            response.statusCode < 500 &&
            response.statusCode != 408) {
          return MetaLifecycleOutcome.rejected;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return MetaLifecycleOutcome.indeterminate;
        }
        final bytes = <int>[];
        await for (final chunk in response.stream) {
          if (bytes.length + chunk.length > 32768) {
            return MetaLifecycleOutcome.indeterminate;
          }
          bytes.addAll(chunk);
        }
        final result = jsonDecode(utf8.decode(bytes));
        if (result is Map) {
          if (result['error'] != null || result['success'] == false) {
            return MetaLifecycleOutcome.rejected;
          }
          if (result.containsKey('drop_reason')) {
            final reason = result['drop_reason'];
            return reason is String && reason.trim().isNotEmpty
                ? MetaLifecycleOutcome.rejected
                : MetaLifecycleOutcome.indeterminate;
          }
          if (result['success'] == true) return MetaLifecycleOutcome.accepted;
        }
        return MetaLifecycleOutcome.indeterminate;
      })().timeout(timeout);
    } catch (_) {
      // A timeout is ambiguous. This transport never retries or logs a payload.
      return MetaLifecycleOutcome.indeterminate;
    } finally {
      _active.remove(client);
      client.close();
    }
  }

  @override
  void cancel() {
    final clients = _active.toList();
    _active.clear();
    for (final client in clients) {
      client.close();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
  }
}

/// Device-scoped lifecycle permission is independent of GA and account CAPI.
class MetaLifecycleController extends ChangeNotifier {
  MetaLifecycleController(
    this.preferences,
    this.namespace, {
    required this.configured,
    required this.appId,
    required this.clientToken,
    required this.readGate,
    MetaLifecycleNative? native,
    MetaLifecycleTransport? transport,
    DateTime Function()? clock,
  }) : _native = native ?? MethodChannelMetaLifecycleNative(),
       _transport = transport ?? MetaLifecycleHttpTransport(),
       _clock = clock ?? DateTime.now;

  final SharedPreferences preferences;
  final String namespace, appId, clientToken;
  final bool configured;
  final Future<bool> Function() readGate;
  final MetaLifecycleNative _native;
  final MetaLifecycleTransport _transport;
  final DateTime Function() _clock;
  bool loading = true;
  bool _consent = false, _hasChoice = false, _storageReady = false;
  bool _seenSaved = false;
  bool _disposed = false, _foreground = false;
  ({int? diagnostics})? _queuedForeground;
  bool _firstSession = false, _installClosed = false, _installAttempted = false;
  int _generation = 0, _choiceGeneration = 0;
  bool _localDiagnostics = false;
  int _diagnosticGeneration = 0;
  final _diagnosticCounts = <(MetaLifecycleEvent, MetaLifecycleStage), int>{};
  ({String event, bool accepted})? _lastDelivery;
  int? _activationAttempt;
  Future<void>? _initialization, _activeRun;
  Future<void> _writes = Future.value();

  bool get consent => _consent;
  ({String event, bool accepted})? get lastDelivery => _lastDelivery;
  bool get available =>
      !_disposed &&
      _storageReady &&
      configured &&
      namespace.trim().isNotEmpty &&
      appId == _appId &&
      RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(clientToken) &&
      _native.available;
  bool get needsChoice => available && !loading && !_hasChoice;

  bool get localDiagnosticsEnabled =>
      _localDiagnostics &&
      _consent &&
      !_disposed &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  int diagnosticCount(MetaLifecycleEvent event, MetaLifecycleStage stage) =>
      localDiagnosticsEnabled ? (_diagnosticCounts[(event, stage)] ?? 0) : 0;

  void setLocalDiagnostics(bool enabled) {
    if (_disposed || enabled == _localDiagnostics) return;
    if (enabled &&
        (!available ||
            !_consent ||
            kIsWeb ||
            defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }
    _clearDiagnostics();
    _localDiagnostics = enabled;
    notifyListeners();
  }

  void _clearDiagnostics() {
    _diagnosticGeneration++;
    _localDiagnostics = false;
    _diagnosticCounts.clear();
  }

  bool _count(
    int? diagnosticGeneration,
    MetaLifecycleEvent event,
    MetaLifecycleStage stage,
  ) {
    if (diagnosticGeneration != _diagnosticGeneration ||
        !localDiagnosticsEnabled) {
      return false;
    }
    final key = (event, stage);
    _diagnosticCounts[key] = (_diagnosticCounts[key] ?? 0) + 1;
    return true;
  }

  String get _prefix => 'dopmi.$namespace.metaLifecycle.$_appId';
  String get _consentKey => '$_prefix.$metaLifecycleNoticeVersion.consent';
  String get _seenKey => '$_prefix.sessionSeen';
  String get _installKey => '$_prefix.installAttempted';
  String get _activationKey => '$_prefix.activationAttempt';

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    final choiceGeneration = _choiceGeneration;
    try {
      if (_disposed) return;
      _firstSession = preferences.getBool(_seenKey) != true;
      _installAttempted = preferences.getBool(_installKey) == true;
      _activationAttempt = preferences.getInt(_activationKey);
      bool? saved;
      try {
        final raw = preferences.getString(_consentKey);
        if (raw != null) {
          final choice = jsonDecode(raw);
          if (choice is Map &&
              choice['notice'] == metaLifecycleNoticeVersion &&
              choice['consent'] is bool) {
            saved = choice['consent'] as bool;
          }
        }
      } catch (_) {
        // A malformed or old notice never authorizes collection.
      }
      if (!await preferences.setBool(_seenKey, true)) return;
      if (_disposed) return;
      _seenSaved = true;
      _storageReady = true;
      if (_choiceGeneration == choiceGeneration) {
        _hasChoice = saved != null;
        _consent = saved == true;
        if (saved == false) _installClosed = true;
      }
    } catch (_) {
      _storageReady = false;
      _consent = false;
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Withdrawal takes effect in RAM before any storage operation can wait/fail.
  Future<void> setConsent(bool value) {
    if (_disposed) return Future.value();
    ++_generation;
    final choiceGeneration = ++_choiceGeneration;
    _consent = false;
    _clearDiagnostics();
    _lastDelivery = null;
    if (!value) _installClosed = true;
    _cancelPending();
    notifyListeners();
    final pending = _writes.then<void>((_) async {
      await initialize();
      if (_disposed) return;
      if (value && !available) throw StateError('meta_lifecycle_unavailable');
      try {
        final saved = await preferences.setString(
          _consentKey,
          jsonEncode({'notice': metaLifecycleNoticeVersion, 'consent': value}),
        );
        if (!saved) throw StateError('meta_lifecycle_preference_not_saved');
      } catch (_) {
        if (_choiceGeneration == choiceGeneration) {
          _storageReady = false;
          _consent = false;
        }
        rethrow;
      }
      if (_disposed || _choiceGeneration != choiceGeneration) return;
      _storageReady = _seenSaved;
      _hasChoice = true;
      _consent = value;
      notifyListeners();
    });
    _writes = pending.catchError((Object _) {});
    return pending;
  }

  bool _current(int generation) =>
      !_disposed &&
      !loading &&
      available &&
      _consent &&
      _foreground &&
      generation == _generation;

  bool _debounced() {
    final before = _activationAttempt;
    return before != null && _clock().millisecondsSinceEpoch - before < 60000;
  }

  Future<bool> _gate(int generation) async {
    if (!_current(generation)) return false;
    try {
      final enabled = await readGate().timeout(const Duration(seconds: 3));
      return enabled && _current(generation);
    } catch (_) {
      return false;
    }
  }

  Future<void> foreground() async {
    final generation = _generation;
    final diagnostics = localDiagnosticsEnabled ? _diagnosticGeneration : null;
    _foreground = true;
    await initialize();
    if (!_current(generation) || _debounced()) return;
    final active = _activeRun;
    if (active != null) {
      _queuedForeground = (diagnostics: diagnostics);
      return active;
    }
    _queuedForeground = null;
    final pending = _measureForeground(generation, diagnostics);
    _activeRun = pending;
    return pending.whenComplete(() {
      if (identical(_activeRun, pending)) {
        _activeRun = null;
        _queuedForeground = null;
      }
    });
  }

  Future<void> _measureForeground(int generation, int? diagnostics) async {
    final before = _activationAttempt;
    await _measure(generation, diagnostics);
    final queued = _queuedForeground;
    if (_current(generation) &&
        queued != null &&
        !_debounced() &&
        _activationAttempt == before) {
      // One overlapping resume may have arrived before a native read canceled
      // by an inactive transition completed. Re-evaluate once, never loop or
      // replay a persisted/ambiguous activation attempt.
      _queuedForeground = null;
      await _measure(generation, queued.diagnostics);
    }
  }

  Future<void> _measure(int generation, int? diagnostics) async {
    try {
      if (!await _gate(generation)) return;
      MetaLifecycleContext? context;
      try {
        context = await _native.readContext().timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            _native.cancel();
            return null;
          },
        );
      } catch (_) {
        // Native failures supply no usable context for this run.
      }
      if (!_current(generation)) return;
      final considerInstall =
          _firstSession && !_installClosed && !_installAttempted;
      if (context == null) {
        if (considerInstall) {
          _count(
            diagnostics,
            MetaLifecycleEvent.install,
            MetaLifecycleStage.missingContext,
          );
        }
        if (_count(
          diagnostics,
          MetaLifecycleEvent.activation,
          MetaLifecycleStage.missingContext,
        )) {
          notifyListeners();
        }
        return;
      }
      if (context.platform != 'android') diagnostics = null;
      final common = {
        'access_token': '$_appId|$clientToken',
        'application_tracking_enabled': '1',
        'advertiser_tracking_enabled': '1',
        'advertiser_id': context.advertisingId,
        'extinfo': jsonEncode(context.extinfo),
      };
      if (considerInstall && context.installEligible) {
        _installAttempted = true;
        if (!await preferences.setBool(_installKey, true)) return;
        if (!await _gate(generation)) return;
        await _post(generation, diagnostics, MetaLifecycleEvent.install, {
          ...common,
          'event': 'MOBILE_APP_INSTALL',
        });
      } else if (_count(
        diagnostics,
        MetaLifecycleEvent.install,
        MetaLifecycleStage.ineligibleInstall,
      )) {
        notifyListeners();
      }
      if (!_current(generation) || _debounced()) return;
      final at = _clock().millisecondsSinceEpoch;
      _activationAttempt = at;
      if (!await preferences.setInt(_activationKey, at)) return;
      if (!await _gate(generation)) return;
      await _post(generation, diagnostics, MetaLifecycleEvent.activation, {
        ...common,
        'event': 'CUSTOM_APP_EVENTS',
        'custom_events': jsonEncode([
          {'_eventName': 'fb_mobile_activate_app', '_logTime': at ~/ 1000},
        ]),
      });
    } catch (_) {
      // Optional measurement never changes navigation, auth or product writes.
    }
  }

  Future<MetaLifecycleOutcome> _send(Map<String, String> fields) async {
    final transport = _transport;
    if (transport is MetaLifecycleOutcomeTransport) {
      return transport.postWithOutcome(_endpoint, fields);
    }
    // A legacy sender reports acceptance only. False includes ambiguous I/O.
    return await transport.post(_endpoint, fields)
        ? MetaLifecycleOutcome.accepted
        : MetaLifecycleOutcome.indeterminate;
  }

  Future<void> _post(
    int generation,
    int? diagnostics,
    MetaLifecycleEvent event,
    Map<String, String> fields,
  ) async {
    if (!_current(generation)) return;
    var outcome = MetaLifecycleOutcome.indeterminate;
    try {
      final delivery = _send(fields);
      if (_count(diagnostics, event, MetaLifecycleStage.attempted)) {
        notifyListeners();
      }
      outcome = await delivery.timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          _transport.cancel();
          return MetaLifecycleOutcome.indeterminate;
        },
      );
    } catch (_) {
      // Attempt markers are retained: an uncertain delivery must not be replayed.
    }
    final current = _current(generation);
    if (current) {
      _lastDelivery = (
        event: fields['event']!,
        accepted: outcome == MetaLifecycleOutcome.accepted,
      );
    }
    final stage = switch (outcome) {
      MetaLifecycleOutcome.accepted => MetaLifecycleStage.accepted,
      MetaLifecycleOutcome.rejected => MetaLifecycleStage.rejected,
      MetaLifecycleOutcome.indeterminate => MetaLifecycleStage.indeterminate,
    };
    final counted = _count(diagnostics, event, stage);
    if (current || counted) notifyListeners();
  }

  void _cancelPending() {
    _activeRun = null;
    _queuedForeground = null;
    _native.cancel();
    _transport.cancel();
  }

  void background() {
    if (_disposed) return;
    _foreground = false;
    _installClosed = true;
    _generation++;
    _cancelPending();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _choiceGeneration++;
    _consent = false;
    _clearDiagnostics();
    _lastDelivery = null;
    _cancelPending();
    _transport.dispose();
    super.dispose();
  }
}
