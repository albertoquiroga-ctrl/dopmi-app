import 'dart:async';

import 'package:dopmi_mobile/features/identity/identity_repository.dart';

class FakeIdentityRepository implements IdentityRepository {
  final changes = StreamController<IdentityEvent>.broadcast(sync: true);
  Identity? user;
  Future<Identity?>? restoreResult;
  Future<Profile>? profileResult;
  Future<Profile>? experienceResult;
  final experienceRequests = <String>[];
  bool pending = false;
  String? recoveryPresentationIntent;
  bool failSave = false;
  bool failLoad = false;
  bool failEmailChange = false;
  String? requestedEmail;
  int emailChangeRequests = 0;
  @override
  Future<EmailChangeStatus> changeEmail(String email) async {
    emailChangeRequests++;
    if (failEmailChange) throw StateError('email_change_failed');
    requestedEmail = email.trim();
    return EmailChangeStatus.pendingConfirmation;
  }

  AccountNames? accountNames;
  int accountNameLoads = 0;
  int signupCount = 0, passwordUpdates = 0, loads = 0, consentCount = 0;
  final recoveryRequests = <String>[];
  int confirmationRequests = 0, codeRequests = 0;
  String? confirmedEmail, confirmedCode;
  bool? confirmedRecovery;
  String? signupIntent;
  bool? signupAnalytics;
  Profile profile = const Profile(
    id: 'one',
    name: 'Ana',
    phone: '',
    city: '',
    mode: 'donor',
    intent: 'adopt',
    status: 'active',
    termsVersion: currentTermsVersion,
    privacyVersion: currentPrivacyVersion,
    adultConfirmed: true,
  );
  void emit(IdentityEvent event) {
    user = event.identity;
    changes.add(event);
  }

  @override
  Identity? get current => user;
  @override
  Set<String> get linkedProviders => const {'email'};
  @override
  Stream<IdentityEvent> get events => changes.stream;
  @override
  Future<Identity?> restore() async =>
      restoreResult != null ? await restoreResult : user;
  @override
  Future<bool> recoveryPending() async => pending;
  @override
  Future<void> rememberRecovery(bool value) async {
    pending = value;
  }

  @override
  Future<String?> recoveryIntent() async => recoveryPresentationIntent;
  @override
  Future<void> rememberRecoveryIntent(String? intent) async {
    recoveryPresentationIntent = intent == null
        ? null
        : safeRecoveryIntent(intent);
  }

  @override
  Future<void> login(
    String email,
    String password, {
    bool? accessAnalytics,
  }) async {
    emit(IdentityEvent(Identity('one', email, verified: true)));
  }

  @override
  Future<void> signup({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String intent,
    bool? accessAnalytics,
  }) async {
    signupCount++;
    signupIntent = intent;
    signupAnalytics = accessAnalytics;
  }

  @override
  Future<void> resendConfirmation(String email) async {
    confirmationRequests++;
  }

  @override
  Future<String?> confirmCode(
    String email,
    String code, {
    required bool recovery,
  }) async {
    codeRequests++;
    confirmedEmail = email;
    confirmedCode = code;
    confirmedRecovery = recovery;
    emit(
      IdentityEvent(Identity('one', email, verified: true), recovery: recovery),
    );
    return 'one';
  }

  @override
  Future<void> requestRecovery(String email) async {
    recoveryRequests.add(email);
  }

  @override
  Future<void> updatePassword(String password) async {
    passwordUpdates++;
  }

  @override
  Future<void> logout() async {
    emit(const IdentityEvent(null, signedOut: true));
  }

  @override
  Future<void> oauth(
    String provider, {
    bool? accessAnalytics,
    bool acceptedTerms = false,
  }) async {}
  @override
  Future<void> linkProvider(String provider) async {}
  @override
  Future<Profile> loadProfile() async {
    loads++;
    if (failLoad) throw StateError('network_unavailable');
    if (profileResult != null) return profileResult!;
    return profile;
  }

  @override
  Future<Profile> setExperience(String mode) async {
    experienceRequests.add(mode);
    if (failSave) throw StateError('network_unavailable');
    if (experienceResult != null) return experienceResult!;
    return profile = Profile(
      id: profile.id,
      name: profile.name,
      phone: profile.phone,
      city: profile.city,
      mode: mode,
      intent: profile.intent,
      status: profile.status,
      termsVersion: profile.termsVersion,
      privacyVersion: profile.privacyVersion,
      adultConfirmed: profile.adultConfirmed,
    );
  }

  @override
  Future<AccountNames> loadAccountNames() async {
    accountNameLoads++;
    if (failLoad) throw StateError('network_unavailable');
    final value = profileResult != null ? await profileResult! : profile;
    return accountNames ?? AccountNames(value.name, '', saved: false);
  }

  @override
  Future<Profile> saveAccountNames({
    required String firstName,
    required String lastName,
    required String phone,
    required String city,
  }) async {
    final result = await saveProfile(
      name: '${firstName.trim()} ${lastName.trim()}'.trim(),
      phone: phone.trim(),
      city: city.trim(),
    );
    accountNames = AccountNames(firstName.trim(), lastName.trim(), saved: true);
    return result;
  }

  @override
  Future<Profile> saveProfile({
    required String name,
    required String phone,
    required String city,
  }) async {
    if (failSave) throw StateError('network_unavailable');
    return profile = Profile(
      id: profile.id,
      name: name,
      phone: phone,
      city: city,
      mode: profile.mode,
      intent: profile.intent,
      status: profile.status,
      termsVersion: profile.termsVersion,
      privacyVersion: profile.privacyVersion,
      adultConfirmed: profile.adultConfirmed,
    );
  }

  @override
  Future<void> acceptTerms() async {
    consentCount++;
    profile = Profile(
      id: profile.id,
      name: profile.name,
      phone: profile.phone,
      city: profile.city,
      mode: profile.mode,
      intent: profile.intent,
      status: profile.status,
      termsVersion: currentTermsVersion,
      privacyVersion: currentPrivacyVersion,
      adultConfirmed: profile.adultConfirmed,
    );
  }

  @override
  Future<void> reauthenticate(String password) async {}

  @override
  Future<void> reauthenticateWithProvider(String provider) async {}

  @override
  Future<Map<String, dynamic>> requestAccountDeletion(
    String requestKey,
  ) async => {'status': 'completado'};
}
