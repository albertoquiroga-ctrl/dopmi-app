import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../../core/access_analytics_choice.dart';
import '../../core/signup_pkce_storage.dart';
import 'native_identity.dart';

const currentTermsVersion = 'terms-2026-11-01';
const currentPrivacyVersion = 'privacy-2026-11-01-ubicacion';
const productionTermsVersion = 'terms-live-2026-11-01';
const productionPrivacyVersion = 'privacy-live-2026-11-01-ubicacion-precisa';

typedef LegalVersions = ({String terms, String privacy, String date});

LegalVersions? legalVersionsForEnvironment(String environment) =>
    switch (environment) {
      'test' => (
        terms: currentTermsVersion,
        privacy: currentPrivacyVersion,
        date: '1 de noviembre de 2026',
      ),
      'production' => (
        terms: productionTermsVersion,
        privacy: productionPrivacyVersion,
        date: '1 de noviembre de 2026',
      ),
      _ => null,
    };

bool hasCurrentLegalConsent(
  Profile? profile,
  String? ownerId, {
  required String environment,
}) {
  final versions = legalVersionsForEnvironment(environment);
  // These version fields are written by the server only after legal acceptance.
  // Adulthood is historical evidence, not part of the new general consent.
  return versions != null &&
      ownerId != null &&
      profile?.id == ownerId &&
      profile?.termsVersion == versions.terms &&
      profile?.privacyVersion == versions.privacy;
}

// Kept for build-253 test fixtures and migration compatibility only.
const developmentTermsVersion = 'development-2026-09-13';

/// A local presentation hint. It never grants an account mode or permissions.
String safeRecoveryIntent(String? value) =>
    const ['adopt', 'donate', 'rescue'].contains(value) ? value! : 'adopt';

class Identity {
  const Identity(this.id, this.email, {required this.verified});
  final String id, email;
  final bool verified;
}

class IdentityEvent {
  const IdentityEvent(
    this.identity, {
    this.recovery = false,
    this.signedOut = false,
  });
  final Identity? identity;
  final bool recovery, signedOut;
}

class AccountNames {
  const AccountNames(this.firstName, this.lastName, {required this.saved});
  final String firstName, lastName;
  final bool saved;
  factory AccountNames.fromJson(Map<String, dynamic> json) => AccountNames(
    json['first_name'] as String,
    json['last_name'] as String,
    saved: json['name_parts_saved'] as bool,
  );
}

enum EmailChangeStatus { confirmed, pendingConfirmation }

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.phone,
    required this.city,
    required this.mode,
    required this.intent,
    required this.status,
    required this.termsVersion,
    this.privacyVersion,
    this.adultConfirmed = false,
  });
  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    name: json['display_name'] as String,
    phone: json['phone'] as String,
    city: json['city'] as String,
    mode: json['active_mode'] as String,
    intent: json['intent'] as String,
    status: json['account_status'] as String,
    termsVersion: json['terms_version'] as String?,
    privacyVersion: json['privacy_version'] as String?,
    adultConfirmed: json['adult_confirmed_at'] != null,
  );
  final String id, name, phone, city, mode, intent, status;
  final String? termsVersion;
  final String? privacyVersion;
  final bool adultConfirmed;

  bool get needsFirstLegalAcceptance =>
      termsVersion == null || termsVersion == developmentTermsVersion;
}

abstract class IdentityRepository {
  Identity? get current;
  Set<String> get linkedProviders => const {};
  Stream<IdentityEvent> get events;
  Future<Identity?> restore();
  Future<bool> recoveryPending();
  Future<void> rememberRecovery(bool pending);
  Future<String?> recoveryIntent();
  Future<void> rememberRecoveryIntent(String? intent);
  Future<void> login(String email, String password, {bool? accessAnalytics});
  Future<void> signup({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String intent,
    bool? accessAnalytics,
  });
  Future<void> resendConfirmation(String email);
  Future<String?> confirmCode(
    String email,
    String code, {
    required bool recovery,
  });
  Future<void> requestRecovery(String email);
  Future<void> updatePassword(String password);
  Future<EmailChangeStatus> changeEmail(String email);
  Future<void> logout();
  Future<void> oauth(
    String provider, {
    bool? accessAnalytics,
    bool acceptedTerms = false,
  });
  Future<void> linkProvider(String provider);
  Future<Profile> loadProfile();
  Future<AccountNames> loadAccountNames();
  Future<Profile> saveAccountNames({
    required String firstName,
    required String lastName,
    required String phone,
    required String city,
  });
  Future<Profile> setExperience(String mode);
  Future<Profile> saveProfile({
    required String name,
    required String phone,
    required String city,
  });
  Future<void> acceptTerms();
  Future<void> reauthenticate(String password) =>
      throw UnsupportedError('reauthentication_not_implemented');
  Future<void> reauthenticateWithProvider(String provider) =>
      throw UnsupportedError('provider_reauthentication_not_implemented');
  Future<Map<String, dynamic>> requestAccountDeletion(String requestKey) =>
      throw UnsupportedError('account_deletion_not_implemented');
}

class SupabaseIdentityRepository implements IdentityRepository {
  SupabaseIdentityRepository(
    this.client,
    this.config,
    this.preferences, {
    NativeIdentity? nativeIdentity,
    this.onInitialAnalyticsChoice,
    this.onConfirmedSignup,
    this.onExternalAccess,
    this.beforeLogout,
  }) : nativeIdentity = nativeIdentity ?? PlatformNativeIdentity(config);
  final NativeIdentity nativeIdentity;
  final Future<void> Function(String actor, bool enabled)?
  onInitialAnalyticsChoice;
  final Future<void> Function(String actor)? onConfirmedSignup;
  final Future<void> Function(String provider)? onExternalAccess;
  final Future<void> Function()? beforeLogout;
  late final _accessChoices = AccessAnalyticsChoice(
    preferences,
    Uri.parse(config.url).host,
    onInitialAnalyticsChoice,
  );
  Completer<void>? _accessInProgress;
  bool? pendingAccessAnalytics(String actor) =>
      _accessChoices.pendingChoice(actor);
  String _emailSignupKey(String actor) =>
      'dopmi.${Uri.parse(config.url).host}.$actor.pendingEmailSignup';
  bool _oauthBusy = false;
  final SupabaseClient client;
  final AppConfig config;
  final SharedPreferences preferences;
  LegalVersions get _legalVersions =>
      legalVersionsForEnvironment(config.environment) ??
      (throw const FormatException(
        'El entorno de la cuenta no está disponible.',
      ));
  String get recoveryKey => 'dopmi.${Uri.parse(config.url).host}.recovery';
  String get recoveryIntentKey => '$recoveryKey.intent';
  Identity? _identity(User? user) => user == null
      ? null
      : Identity(
          user.id,
          user.email ?? '',
          verified: user.emailConfirmedAt != null,
        );
  @override
  Identity? get current => _identity(client.auth.currentUser);
  @override
  Set<String> get linkedProviders =>
      client.auth.currentUser?.identities
          ?.map((identity) => identity.provider)
          .toSet() ??
      const {};
  @override
  Stream<IdentityEvent> get events => client.auth.onAuthStateChange.map(
    (event) => IdentityEvent(
      _identity(event.session?.user),
      recovery: event.event == AuthChangeEvent.passwordRecovery,
      signedOut: event.event == AuthChangeEvent.signedOut,
    ),
  );
  @override
  Future<Identity?> restore() async {
    // Loading secure storage starts SDK recovery in the background. Wait for
    // its shared refresh before validating the user with the current token.
    if (await client.auth.getSession() == null) return null;
    return _identity((await client.auth.getUser()).user);
  }

  @override
  Future<bool> recoveryPending() async =>
      preferences.getBool(recoveryKey) ?? false;
  @override
  Future<void> rememberRecovery(bool pending) async {
    await preferences.setBool(recoveryKey, pending);
  }

  @override
  Future<String?> recoveryIntent() async =>
      preferences.getString(recoveryIntentKey);

  @override
  Future<void> rememberRecoveryIntent(String? intent) async {
    if (intent == null) {
      await preferences.remove(recoveryIntentKey);
    } else {
      await preferences.setString(
        recoveryIntentKey,
        safeRecoveryIntent(intent),
      );
    }
  }

  @override
  Future<void> login(String email, String password, {bool? accessAnalytics}) =>
      _authenticateWithAccess(accessAnalytics, () async {
        final response = await client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
        final actor = response.user?.id;
        if (actor != null && _confirmedSession(actor)) {
          await _consumeEmailSignup(actor);
        }
        return response;
      });

  @override
  Future<void> signup({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String intent,
    bool? accessAnalytics,
  }) async {
    final versions = _legalVersions;
    await _authenticateWithAccess(
      accessAnalytics,
      () => SignupPkceStorage.duringSignup(
        () => client.auth.signUp(
          email: email.trim(),
          password: password,
          emailRedirectTo: config.redirect,
          data: {
            'display_name': name.trim(),
            'phone': phone.trim(),
            'intent': intent,
            'terms_version': versions.terms,
            'terms_accepted': true,
            'privacy_version': versions.privacy,
            'privacy_accepted': true,
          },
        ),
      ),
      emailSignup: true,
    );
  }

  Future<void> _authenticateWithAccess(
    bool? analytics,
    Future<AuthResponse?> Function() authenticate, {
    bool emailSignup = false,
    bool acceptedTerms = false,
  }) async {
    if (analytics == null) {
      await authenticate();
      return;
    }
    if (_accessInProgress != null) {
      throw StateError('authentication_in_progress');
    }
    final progress = _accessInProgress = Completer<void>();
    try {
      final response = await authenticate();
      final actor = response?.user?.id;
      if (actor == null) return; // Cancelled or external flow without an ACK.
      final session = response!.session;
      if (session == null) {
        if (emailSignup && response.user?.identities?.isNotEmpty == true) {
          // No account preference is written before verification. Only that
          // signup's returned UUID can consume this choice on this device.
          await _accessChoices.remember(actor, analytics);
          try {
            await preferences.setBool(_emailSignupKey(actor), true);
          } catch (_) {
            // A missing measurement marker never interrupts registration.
          }
        }
        return;
      }
      if (session.user.id != actor || !_confirmedSession(actor)) return;
      await _accessChoices.remember(actor, analytics);
      final versions = _legalVersions;
      final profile = await _readProfile(actor);
      if (profile.id != actor || !_confirmedSession(actor)) return;
      final needsLegal = !hasCurrentLegalConsent(
        profile,
        actor,
        environment: config.environment,
      );
      if (needsLegal) {
        // Login alone is not acceptance. The legal gate handles pending
        // documents and loadProfile reconciles analytics after acceptance.
        if (!emailSignup && !acceptedTerms) return;
        await client
            .rpc(
              'accept_current_legal',
              params: {
                'accepted_terms': versions.terms,
                'accepted_privacy': versions.privacy,
              },
            )
            .setHeader('Authorization', 'Bearer ${session.accessToken}');
      }
      if (!_confirmedSession(actor)) return;
      unawaited(
        _reconcileAccess(
          actor,
          signup:
              emailSignup || (needsLegal && profile.needsFirstLegalAcceptance),
        ),
      );
    } finally {
      _accessInProgress = null;
      progress.complete();
    }
  }

  bool _confirmedSession(String actor) {
    final session = client.auth.currentSession;
    return session != null &&
        !session.isExpired &&
        session.user.id == actor &&
        session.user.emailConfirmedAt != null;
  }

  Future<void> _reconcileAccess(String actor, {bool signup = false}) async {
    final confirmed = await _accessChoices.reconcile(
      actor,
      () => _confirmedSession(actor),
    );
    if (signup && confirmed && _confirmedSession(actor)) {
      try {
        await onConfirmedSignup?.call(actor);
      } catch (_) {
        // An optional conversion never holds up authentication.
      }
    }
  }

  /// Called only for a fresh, verified email sign-in from a callback URL.
  /// A restored session or an ordinary login is not a registration receipt.
  Future<void> confirmEmailSignupLink(String actor) async {
    if (!_confirmedSession(actor) || !await _consumeEmailSignup(actor)) return;
    if (_confirmedSession(actor)) await _reconcileAccess(actor, signup: true);
  }

  Future<bool> _consumeEmailSignup(String actor) async {
    try {
      final key = _emailSignupKey(actor);
      if (preferences.getBool(key) != true) return false;
      return await preferences.remove(key);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> resendConfirmation(String email) async {
    await SignupPkceStorage.duringSignup(
      () => client.auth.resend(
        type: OtpType.signup,
        email: email.trim(),
        emailRedirectTo: config.redirect,
      ),
    );
  }

  @override
  Future<String?> confirmCode(
    String email,
    String code, {
    required bool recovery,
  }) async {
    final response = await client.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: recovery ? OtpType.recovery : OtpType.signup,
    );
    final actor = response.user?.id;
    if (!recovery &&
        actor != null &&
        response.session?.user.id == actor &&
        _confirmedSession(actor)) {
      await _consumeEmailSignup(actor);
      if (_confirmedSession(actor)) {
        unawaited(_reconcileAccess(actor, signup: true));
      }
    }
    return actor;
  }

  @override
  Future<void> requestRecovery(String email) => client.auth
      .resetPasswordForEmail(email.trim(), redirectTo: config.redirect);
  @override
  Future<void> updatePassword(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
  }

  @override
  Future<EmailChangeStatus> changeEmail(String email) async {
    final actor = current?.id;
    if (actor == null) throw StateError('profile_owner_changed');
    final target = email.trim();
    if (target.isEmpty ||
        target.length > 254 ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(target)) {
      throw const AuthException('Escribe un correo electrónico válido.');
    }
    if (current?.email.toLowerCase() == target.toLowerCase()) {
      return EmailChangeStatus.confirmed;
    }
    if (client.auth.currentUser?.newEmail?.toLowerCase() ==
        target.toLowerCase()) {
      return EmailChangeStatus.pendingConfirmation;
    }
    UserResponse response;
    try {
      response = await client.auth.updateUser(
        UserAttributes(email: target),
        emailRedirectTo: config.redirect,
      );
    } on AuthRetryableFetchException catch (cause, stack) {
      if (current?.id != actor) throw StateError('profile_owner_changed');
      try {
        response = await client.auth.getUser();
      } catch (_) {
        Error.throwWithStackTrace(cause, stack);
      }
      if (response.user?.id != actor || current?.id != actor) {
        throw StateError('profile_owner_changed');
      }
      if (response.user?.email?.toLowerCase() != target.toLowerCase() &&
          response.user?.newEmail?.toLowerCase() != target.toLowerCase()) {
        Error.throwWithStackTrace(cause, stack);
      }
    }
    if (current?.id != actor || response.user?.id != actor) {
      throw StateError('profile_owner_changed');
    }
    if (response.user?.email?.toLowerCase() == target.toLowerCase()) {
      return EmailChangeStatus.confirmed;
    }
    if (response.user?.newEmail?.toLowerCase() == target.toLowerCase()) {
      return EmailChangeStatus.pendingConfirmation;
    }
    throw StateError('email_change_not_acknowledged');
  }

  @override
  Future<void> logout() async {
    await beforeLogout?.call();
    await client.auth.signOut(scope: SignOutScope.local);
  }

  @override
  Future<void> oauth(
    String provider, {
    bool? accessAnalytics,
    bool acceptedTerms = false,
  }) async {
    if (!['google', 'apple'].contains(provider) ||
        (provider == 'google' && !config.googleEnabled) ||
        (provider == 'apple' && !config.appleEnabled)) {
      throw StateError('provider_not_configured');
    }
    if (_oauthBusy) return;
    _oauthBusy = true;
    try {
      if (nativeIdentity.supports(provider)) {
        Object? appleError;
        StackTrace? appleStack;
        await _authenticateWithAccess(accessAnalytics, () async {
          final credential = await nativeIdentity.authenticate(provider);
          if (credential == null) return null;
          final response = await client.auth.signInWithIdToken(
            provider: provider == 'apple'
                ? OAuthProvider.apple
                : OAuthProvider.google,
            idToken: credential.idToken,
            accessToken: credential.accessToken,
            nonce: credential.nonce,
          );
          if (provider == 'apple' &&
              response.user?.id != null &&
              client.auth.currentSession?.user.id == response.user!.id) {
            try {
              await _registerAppleCredential(credential);
            } catch (error, stack) {
              // Supabase already authenticated this actor. Preserve the
              // access choice and still report Apple's registration error.
              appleError = error;
              appleStack = stack;
            }
          }
          return response;
        }, acceptedTerms: acceptedTerms);
        if (appleError != null) {
          Error.throwWithStackTrace(appleError!, appleStack!);
        }
        return;
      }
      if (accessAnalytics != null) await onExternalAccess?.call(provider);
      final launched = await client.auth.signInWithOAuth(
        provider == 'apple' ? OAuthProvider.apple : OAuthProvider.google,
        redirectTo: config.redirect,
      );
      if (!launched) throw StateError('browser_not_opened');
    } finally {
      _oauthBusy = false;
    }
  }

  Future<void> _registerAppleCredential(
    NativeIdentityCredential credential,
  ) async {
    final result = await client.functions.invoke(
      'apple-credentials',
      body: {'code': credential.authorizationCode, 'nonce': credential.nonce},
    );
    if (result.status >= 400) {
      throw const AuthException('apple_registration_incomplete');
    }
  }

  @override
  Future<void> linkProvider(String provider) async {
    if (!['google', 'apple'].contains(provider) ||
        (provider == 'google' && !config.googleEnabled) ||
        (provider == 'apple' && !config.appleEnabled)) {
      throw StateError('provider_not_configured');
    }
    if (nativeIdentity.supports(provider)) {
      final credential = await nativeIdentity.authenticate(provider);
      if (credential == null) return;
      await client.auth.linkIdentityWithIdToken(
        provider: provider == 'apple'
            ? OAuthProvider.apple
            : OAuthProvider.google,
        idToken: credential.idToken,
        accessToken: credential.accessToken,
        nonce: credential.nonce,
      );
      if (provider == 'apple') await _registerAppleCredential(credential);
      return;
    }
    final launched = await client.auth.linkIdentity(
      provider == 'apple' ? OAuthProvider.apple : OAuthProvider.google,
      redirectTo: config.redirect,
    );
    if (!launched) throw StateError('browser_not_opened');
  }

  Future<Profile> _readProfile(String actor) async => Profile.fromJson(
    await client.from('profiles').select().eq('id', actor).single(),
  );
  @override
  Future<Profile> loadProfile() async {
    final actor = client.auth.currentUser!.id;
    // signIn emits its auth event before returning the authenticated actor.
    // Delay the first profile read until a legal choice made at access has
    // been recorded; this avoids asking again during that short interval.
    final progress = _accessInProgress;
    if (progress != null) await progress.future;
    if (client.auth.currentUser?.id != actor) {
      throw StateError('profile_owner_changed');
    }
    final profile = await _readProfile(actor);
    if (hasCurrentLegalConsent(
          profile,
          actor,
          environment: config.environment,
        ) &&
        _confirmedSession(actor)) {
      unawaited(_reconcileAccess(actor));
    }
    return profile;
  }

  @override
  Future<Profile> setExperience(String mode) async {
    if (!['donor', 'rescuer'].contains(mode)) {
      throw ArgumentError.value(mode, 'mode');
    }
    final owner = client.auth.currentUser!.id;
    final result = await client
        .from('profiles')
        .update({'active_mode': mode})
        .eq('id', owner)
        .select()
        .single();
    if (client.auth.currentUser?.id != owner) {
      throw StateError('profile_owner_changed');
    }
    return Profile.fromJson(result);
  }

  @override
  Future<Profile> saveProfile({
    required String name,
    required String phone,
    required String city,
  }) async {
    final result = await client
        .from('profiles')
        .update({
          'display_name': name.trim(),
          'phone': phone.trim(),
          'city': city.trim(),
        })
        .eq('id', client.auth.currentUser!.id)
        .select()
        .single();
    return Profile.fromJson(result);
  }

  @override
  Future<AccountNames> loadAccountNames() async {
    final owner = client.auth.currentUser?.id;
    if (owner == null) throw StateError('profile_owner_changed');
    final result = await client.rpc('dopmi_my_account_names');
    if (client.auth.currentUser?.id != owner) {
      throw StateError('profile_owner_changed');
    }
    return AccountNames.fromJson(Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<Profile> saveAccountNames({
    required String firstName,
    required String lastName,
    required String phone,
    required String city,
  }) async {
    final owner = client.auth.currentUser?.id;
    if (owner == null) throw StateError('profile_owner_changed');
    final result = await client.rpc(
      'dopmi_save_account_names',
      params: {
        'payload': {
          'first_name': firstName.trim(),
          'last_name': lastName.trim(),
          'phone': phone.trim(),
          'city': city.trim(),
        },
      },
    );
    if (client.auth.currentUser?.id != owner) {
      throw StateError('profile_owner_changed');
    }
    final profile = Profile.fromJson(Map<String, dynamic>.from(result as Map));
    if (profile.id != owner) throw StateError('profile_owner_changed');
    return profile;
  }

  @override
  Future<void> acceptTerms() async {
    final versions = _legalVersions;
    await client.rpc(
      'accept_current_legal',
      params: {
        'accepted_terms': versions.terms,
        'accepted_privacy': versions.privacy,
      },
    );
  }

  @override
  Future<void> reauthenticate(String password) async {
    final email = current?.email;
    if (email == null || email.isEmpty || password.isEmpty) {
      throw const AuthException('recent_sign_in_required');
    }
    await client.auth.signInWithPassword(email: email, password: password);
  }

  @override
  Future<void> reauthenticateWithProvider(String provider) async {
    final owner = current?.id;
    if (owner == null || !linkedProviders.contains(provider)) {
      throw const AuthException('recent_sign_in_required');
    }
    final credential = await nativeIdentity.authenticate(provider);
    if (credential == null) {
      throw const AuthException('reauthentication_canceled');
    }
    await client.auth.signInWithIdToken(
      provider: provider == 'apple'
          ? OAuthProvider.apple
          : OAuthProvider.google,
      idToken: credential.idToken,
      accessToken: credential.accessToken,
      nonce: credential.nonce,
    );
    if (current?.id != owner) {
      await client.auth.signOut(scope: SignOutScope.local);
      throw const AuthException('identity_mismatch');
    }
    if (provider == 'apple') await _registerAppleCredential(credential);
  }

  @override
  Future<Map<String, dynamic>> requestAccountDeletion(String requestKey) async {
    final result = await client.functions.invoke(
      'account-deletion',
      body: {'request_key': requestKey, 'confirmation': 'ELIMINAR'},
    );
    if (result.status >= 400) {
      final code = result.data is Map ? result.data['error']?.toString() : null;
      throw AuthException(code ?? 'deletion_unavailable');
    }
    return Map<String, dynamic>.from(result.data as Map);
  }
}

String identityError(Object error) {
  final code = error is AuthException
      ? error.code ?? error.message
      : error is FunctionException &&
            error.details is Map &&
            (error.details as Map)['error'] is String
      ? (error.details as Map)['error'] as String
      : error is PostgrestException
      ? error.code
      : null;
  return switch (code) {
    'invalid_credentials' => 'Revisa tu correo y contraseña.',
    'identity_already_exists' => 'Este acceso ya está vinculado a una cuenta de Dopmi. Conserva tu sesión actual y contacta a soporte para revisar la vinculación.',
    'email_not_confirmed' => 'Primero confirma tu correo. Puedes solicitar otro enlace desde la pantalla de confirmación.',
    'otp_expired' || 'flow_state_expired' || 'flow_state_not_found' => 'El enlace o código venció. Solicita uno nuevo y ábrelo en este dispositivo.',
    'over_email_send_rate_limit' || 'over_request_rate_limit' =>
      'Espera unos minutos antes de solicitar otro correo.',
    'email_address_invalid' ||
    'validation_failed' => 'Revisa que tu correo sea válido.',
    'email_address_not_authorized' => 'El envío de correo de este entorno todavía necesita configuración. Contacta al responsable de Dopmi.',
    'weak_password' =>
      'Usa al menos 10 caracteres, una mayúscula, una minúscula y un número.',
    'same_password' => 'Elige una contraseña diferente a la anterior.',
    '42501' => 'Tu cuenta no tiene permiso para realizar esta acción.',
    'recent_sign_in_required' =>
      'Por seguridad, vuelve a iniciar sesión antes de eliminar tu cuenta.',
    'confirmation_required' => 'Escribe ELIMINAR para confirmar.',
    'deletion_unavailable' => 'No pudimos completar la eliminación. Tu acceso quedó bloqueado de forma segura; soporte puede revisar el proceso.',
    'apple_registration_incomplete' => 'Apple autorizó el acceso, pero no pudimos preparar su revocación segura. Inténtalo otra vez.',
    'apple_reauthentication_required' =>
      'Vuelve a iniciar sesión con Apple antes de eliminar tu cuenta.',
    'apple_registration_pending' => 'La confirmación con Apple aún está pendiente. Espera a que termine; si continúa, contacta a soporte.',
    'reauthentication_canceled' => 'Cancelaste la confirmación de identidad.',
    'identity_mismatch' => 'El proveedor devolvió otra cuenta. Inicia sesión nuevamente con la cuenta vinculada.',
    _ => 'No pudimos completar la solicitud. Comprueba tu conexión e inténtalo de nuevo.',
  };
}
