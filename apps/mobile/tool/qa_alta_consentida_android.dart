import 'package:dopmi_mobile/core/adoption_measurement_consent.dart';
import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/core/measurement.dart';
import 'package:dopmi_mobile/core/storage.dart';
import 'package:dopmi_mobile/core/usage_analytics_choice.dart';
import 'package:dopmi_mobile/features/identity/identity_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _LocalAnalytics implements ProductAnalytics {
  bool _enabled = false;
  int signups = 0;

  @override
  Future<void> pause() async => _enabled = false;

  @override
  Future<void> enabled(bool value) async => _enabled = value;

  @override
  Future<void> event(String name, {Map<String, Object>? parameters}) async {
    if (!_enabled || name != 'sign_up_completed' || parameters != null) {
      throw StateError('invalid_measurement');
    }
    signups++;
  }
}

class _LocalDiagnostics implements ErrorDiagnostics {
  @override
  Future<void> enabled(bool value) async {}

  @override
  Future<void> record(Object error, StackTrace stack, {String? reason}) async {}

  @override
  Future<void> sendPending() async {}

  @override
  Future<void> discardPending() async {}
}

void _check(bool condition, String failure) {
  if (!condition) throw StateError(failure);
}

Future<(int, int)> _exercise({
  required SupabaseClient client,
  required AppConfig config,
  required SharedPreferences preferences,
  required String fixture,
  required bool choice,
  bool confirmBeforeChoice = false,
}) async {
  final consent = AdoptionMeasurementConsent(client);
  final identity = SupabaseIdentityRepository(client, config, preferences);
  final events = _LocalAnalytics();
  final measurement = MeasurementController(
    preferences,
    'qa-alta-$fixture',
    events,
    _LocalDiagnostics(),
    analyticsChoices: consent,
  );
  try {
    final response = await client.auth.signInWithPassword(
      email: 'alta-qa-$fixture@example.test',
      password: const String.fromEnvironment('DOPMI_QA_FIXTURE_PASSWORD'),
    );
    final actor = response.user?.id;
    if (actor == null) throw StateError('fixture_session_missing');

    var prelegal = false;
    try {
      await consent.read(actor);
    } on UsageAnalyticsTermsRequired {
      prelegal = true;
    }
    _check(prelegal, 'expected_test_legal_prerequisite');
    await measurement.owner(actor);
    if (confirmBeforeChoice) await measurement.confirmedSignup(actor);

    await identity.acceptTerms();
    await consent.saveInitial(
      actor,
      choice,
      stillEligible: () => client.auth.currentUser?.id == actor,
    );
    final saved = await consent.read(actor);
    _check(
      saved.hasCurrentExplicitChoice && saved.consent == choice,
      'server_choice_missing',
    );
    await measurement.owner(actor, refresh: true);
    await measurement.confirmedSignup(actor);
    final first = events.signups;
    await measurement.confirmedSignup(actor);
    await measurement.owner(actor, refresh: true);
    return (first, events.signups - first);
  } finally {
    measurement.dispose();
    await client.auth.signOut(scope: SignOutScope.local);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  var phase = 'configuration';
  try {
    final config = AppConfig.environment();
    _check(
      kDebugMode &&
          defaultTargetPlatform == TargetPlatform.android &&
          config.isValid &&
          config.environment == 'test' &&
          config.url == 'http://127.0.0.1:54321',
      'disposable_android_required',
    );
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.key,
      debug: false,
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: SecureSessionStorage('qa-alta-instalada'),
      ),
    );
    final client = Supabase.instance.client;
    final preferences = await SharedPreferences.getInstance();
    phase = 'on';
    final (on, repeatOn) = await _exercise(
      client: client,
      config: config,
      preferences: preferences,
      fixture: 'on',
      choice: true,
    );
    _check(on == 1 && repeatOn == 0, 'expected_one_consented_signup');
    phase = 'off';
    final (off, repeatOff) = await _exercise(
      client: client,
      config: config,
      preferences: preferences,
      fixture: 'off',
      choice: false,
    );
    _check(off == 0 && repeatOff == 0, 'unexpected_off_signup');
    phase = 'early';
    final (early, repeatEarly) = await _exercise(
      client: client,
      config: config,
      preferences: preferences,
      fixture: 'early',
      choice: true,
      confirmBeforeChoice: true,
    );
    _check(early == 0 && repeatEarly == 0, 'replayed_early_signup');
    debugPrint('DOPMI_QA_ALTA PASS on=1 off=0 early=0 replay=0');
  } catch (error) {
    final classification =
        error is StateError && RegExp(r'^[a-z_]+$').hasMatch(error.message)
        ? error.message
        : error.runtimeType.toString();
    debugPrint('DOPMI_QA_ALTA FAIL $phase $classification');
  }
}
