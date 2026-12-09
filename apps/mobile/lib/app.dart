import 'dart:async';

import 'features/rescue/publish_choice_screen.dart';
import 'features/store/store_screen.dart';
import 'features/adoption/community_ui.dart';
import 'features/adoption/nearby_location_gate.dart';
import 'features/adoption/nearby_location_controller.dart';
import 'features/adoption/swipe_tutorial_gate.dart';
import 'features/payments/guardian_repository.dart';
import 'features/payments/guardian_promotion_screen.dart';
import 'features/payments/payment_activity_screen.dart';
import 'features/communication/notification_activity_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/ui.dart';
import 'core/config/adoption_only_build.dart';
import 'core/splash.dart';
import 'core/navigation.dart';
import 'core/measurement.dart';
import 'core/external_access_review.dart';
import 'core/ios_cpp_acquisition.dart';
import 'features/identity/experience_controller.dart';
import 'features/identity/experience_landing.dart';
import 'features/identity/auth_screens.dart';
import 'features/identity/auth_ui.dart' show AuthAccessSelection;
import 'features/identity/privacy_notice_screen.dart';
import 'features/identity/identity_controller.dart';
import 'features/identity/identity_repository.dart';
import 'features/identity/onboarding_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/profile/profile_overview.dart';
import 'features/profile/help_center_screen.dart';
import 'features/profile/account_privacy_screen.dart';
import 'features/profile/meta_lifecycle_consent_gate.dart';
import 'features/profile/impact_screen.dart';
import 'features/profile/information_screens.dart';
import 'features/profile/rescuer_profile_edit_screen.dart';
import 'features/adoption/catalog_screens.dart';
import 'features/adoption/discovery_screen.dart';
import 'features/adoption/saved_screen.dart';
import 'features/adoption/publication_screens.dart';
import 'features/communication/message_screens.dart';
import 'features/rescue/rescue_screens.dart';
import 'features/rescue/verification_intro.dart';
import 'features/rescue/case_update_screens.dart';
import 'features/rescue/case_revision_screen.dart';
import 'features/payments/payment_screens.dart';
import 'features/payments/guardian_screen.dart';
import 'features/payments/guardian_history_screen.dart';
import 'features/payments/guardian_legal_access_screen.dart';
import 'features/payments/external_support_screen.dart';
import 'features/adoption/community_repository.dart' show Adoption, Json;

final routerInitialLocationProvider = Provider<String>((ref) => '/welcome');
final externalAccessReviewProvider = Provider<ExternalAccessReview?>(
  (ref) => null,
);

const accountRouteAliases = <String, String>{
  '/apoya-causa': '/store',
  '/rescuer/apoya-causa': '/store',
  '/saved-rescuers': '/profile',
  '/profile/basic-info': '/basic-info',
  '/settings/basic-info': '/basic-info',
  '/profile/payment-methods': '/settings/payment-methods',
  '/profile/payment-method/success': '/settings/payment-methods',
  '/settings/payment-method/success': '/settings/payment-methods',
  '/profile/billing': '/guardian',
  '/settings/billing': '/guardian',
  '/rescuer/account': '/settings/account',
  '/rescuer/settings': '/settings/account',
};

/// Maps legacy or unavailable destinations to routes served by the adoption beta.
String? adoptionOnlyRouteRedirect(
  Uri uri, {
  bool allowSupport = false,
  bool allowStore = false,
  bool allowApprovalStore = false,
}) {
  if (allowStore && uri.toString() == '/store') return null;
  if (allowApprovalStore && uri.toString() == storeApprovalLocation) {
    return null;
  }
  final path = '/${uri.pathSegments.where((part) => part.isNotEmpty).join('/')}'
      .toLowerCase();
  final canonicalPath = accountRouteAliases[path] ?? path;
  // Store entry attribution and transparency have their own release rules.
  if (canonicalPath == '/store' ||
      canonicalPath.startsWith('/store/') ||
      canonicalPath == '/transparency' ||
      canonicalPath.startsWith('/transparency/')) {
    return '/home';
  }
  if (allowSupport) return null;
  if (canonicalPath == '/publish') return '/my-adoptions/new';
  if (canonicalPath == '/my-cases' &&
      uri.queryParametersAll['program']?.any((value) => value != 'adoption') ==
          true) {
    return '/my-cases';
  }
  if (canonicalPath == '/saved' &&
      uri.queryParametersAll['kind']?.contains('donation') == true) {
    return '/saved';
  }
  if (canonicalPath.startsWith('/my-adoptions/') &&
      uri.queryParameters.containsKey('case')) {
    return uri.path;
  }
  // Only verification records may open the shared rescue editor in this build.
  if (canonicalPath.startsWith('/rescue/') &&
      (uri.pathSegments.length != 2 ||
          uri.queryParametersAll['kind']?.length != 1 ||
          uri.queryParameters['kind'] != 'verification' ||
          uri.queryParametersAll.entries.any(
            (entry) =>
                entry.key != 'kind' &&
                !(entry.key == 'record' &&
                    entry.value.length == 1 &&
                    entry.value.single == '1'),
          ))) {
    return '/home';
  }
  const unavailable = {
    '/rescue-cases',
    '/contribute',
    '/contribute-case',
    '/guardian',
    '/impact',
    '/connect',
    '/payments',
    '/rescuer/received-payments',
    '/settings/payment-methods',
  };
  return unavailable.any(
        (route) =>
            canonicalPath == route || canonicalPath.startsWith('$route/'),
      )
      ? '/home'
      : null;
}

bool _legalConsentExempt(String path, {required bool recovering}) =>
    (recovering && path == '/reset-password') ||
    const {
      '/consent',
      '/terms',
      '/privacy-notice',
      '/account-privacy',
      '/guardian',
      '/guardian/history',
      '/payments',
      '/rescuer/received-payments',
    }.contains(path);

final routerProvider = Provider<GoRouter>((ref) {
  final environment = ref.watch(configProvider).environment;
  final identity = ref.watch(identityControllerProvider);
  final experience = ref.read(experienceProvider);
  final session = ref.watch(navigationSessionProvider);
  String? restoringPath;
  final router = GoRouter(
    initialLocation: session == 0
        ? ref.watch(routerInitialLocationProvider)
        : ref.read(navigationSessionProvider.notifier).location,
    overridePlatformDefaultLocation: session != 0,
    refreshListenable: Listenable.merge([identity, experience]),
    redirect: (_, state) {
      if (adoptionOnlyBuild) {
        final destination = adoptionOnlyRouteRedirect(
          state.uri,
          allowSupport: supportFeaturesAvailable,
          allowStore: storeAmazonAvailable,
          allowApprovalStore:
              storeAmazonPublicAvailable &&
              state.extra == StoreEntrySource.approvalNotice,
        );
        if (destination != null) {
          restoringPath = null;
          return destination;
        }
      }
      // Supabase restores an existing local session synchronously. Keep the
      // requested route mounted while the server validates it so a concurrent
      // profile refresh cannot replace it with the loading route.
      if (identity.loading && identity.repository.current != null) return null;
      if (identity.loading && state.uri.path != '/loading') {
        restoringPath ??= state.uri.toString();
      }
      final requested = identity.loading
          ? state.uri.path
          : Uri.parse(restoringPath ?? state.uri.toString()).path;
      // Cancellation/receipt access has the same guards on old and current URLs.
      final desired = accountRouteAliases[requested] ?? requested;
      var target = identity.redirect(desired);
      if (target == null &&
          identity.error == null &&
          !identity.recovering &&
          identity.identity?.verified == true &&
          experience.profile != null) {
        final profile = experience.profile;
        final accepted = hasCurrentLegalConsent(
          profile,
          identity.identity?.id,
          environment: environment,
        );
        final consentExempt = _legalConsentExempt(
          desired,
          recovering: identity.recovering,
        );
        if (!accepted && !consentExempt) target = '/consent';
        if (accepted && desired == '/consent') target = '/home';
      }
      if (target == '/adoptions' && identity.identity?.verified == true) {
        target = '/home';
      }
      if (target == '/reset-password') {
        target = '/reset-password?intent=${identity.recoveryIntent}';
      }
      if (!identity.loading && restoringPath != null) {
        final restored = restoringPath;
        restoringPath = null;
        return target ?? (restored != state.uri.toString() ? restored : null);
      }
      return target;
    },
    routes: [
      ShellRoute(
        builder: (_, state, child) =>
            _LegalAccessGate(uri: state.uri, child: child),
        routes: [
          // Published links from earlier profile layouts keep reaching the real
          // account screens. Financial result aliases only reload server state.
          for (final alias in accountRouteAliases.entries)
            GoRoute(path: alias.key, redirect: (_, _) => alias.value),
          GoRoute(
            path: '/home',
            builder: (_, _) => const ExperienceLandingScreen(),
          ),
          GoRoute(
            path: '/basic-info',
            builder: (_, _) =>
                BasicInfoScreen(key: ValueKey(identity.identity?.id)),
          ),
          StatefulShellRoute.indexedStack(
            builder: (context, _, shell) => DopmiNavigationHost(
              shell: shell,
              routeIsCurrent: ModalRoute.isCurrentOf(context) == true,
              child: shell,
            ),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/adoptions',
                    builder: (_, state) {
                      final owner = state.uri.queryParameters['owner'];
                      return owner == null
                          ? DiscoveryScreen(
                              key: ValueKey(
                                '${identity.identity?.id}:${state.uri}',
                              ),
                            )
                          : CatalogScreen(
                              key: ValueKey(
                                '${identity.identity?.id}:${state.uri}',
                              ),
                              owner: owner,
                            );
                    },
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/rescue-cases',
                    builder: (_, state) => RescueCatalogScreen(
                      key: ValueKey('${identity.identity?.id}:${state.uri}'),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/profile',
                    builder: (_, _) =>
                        ProfileScreen(key: ValueKey(identity.identity?.id)),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/rescuer',
                    builder: (_, state) => RescueHomeScreen(
                      key: ValueKey('${identity.identity?.id}:${state.uri}'),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/my-cases',
                    builder: (_, state) {
                      final submission = state.extra;
                      final submitted =
                          submission is Adoption &&
                              submission.status == 'submitted'
                          ? submission
                          : null;
                      return MyRescueCasesScreen(
                        key: ValueKey((
                          identity.identity?.id,
                          submitted?.id,
                          submitted?.version,
                        )),
                        initialProgram:
                            state.uri.queryParameters['program'] ?? 'adoption',
                        initialStatus: state.uri.queryParameters['status'],
                      );
                    },
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/publish',
                    builder: (_, _) => PublishChoiceScreen(
                      key: ValueKey(identity.identity?.id),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/messages',
                    builder: (_, _) =>
                        ThreadsScreen(key: ValueKey(identity.identity?.id)),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/store',
                    builder: (_, _) => StoreScreen(
                      key: ValueKey(identity.identity?.id),
                      navigation: const CommunityNav(3, selectedPath: '/store'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/settings',
            builder: (_, _) =>
                SettingsScreen(key: ValueKey(identity.identity?.id)),
          ),
          GoRoute(
            path: '/settings/account',
            builder: (_, _) => RescuerAccountOptionsScreen(
              key: ValueKey(identity.identity?.id),
            ),
          ),
          GoRoute(
            path: '/consent',
            builder: (_, _) =>
                ConsentScreen(key: ValueKey(identity.identity?.id)),
          ),
          GoRoute(
            path: '/account-privacy',
            builder: (_, _) =>
                AccountPrivacyScreen(key: ValueKey(identity.identity?.id)),
          ),
          GoRoute(
            path: '/rescuer/profile/edit',
            builder: (_, state) => RescuerPublicProfileEditScreen(
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
              forSeal: state.uri.queryParameters['seal'] == '1',
            ),
          ),
          GoRoute(
            path: RescuerSealScreen.path,
            pageBuilder: (_, state) => CustomTransitionPage<void>(
              key: state.pageKey,
              opaque: false,
              barrierColor: Colors.black54,
              barrierLabel: 'Verificación Dopmi',
              child: RescuerSealScreen(key: ValueKey(identity.identity?.id)),
              transitionsBuilder: (_, animation, _, child) =>
                  FadeTransition(opacity: animation, child: child),
            ),
          ),
          GoRoute(
            path: '/rescuer/received-payments',
            builder: (_, _) => ListenableBuilder(
              listenable: Listenable.merge([identity, experience]),
              builder: (_, _) => PaymentActivityScreen(
                received: true,
                readOnly: !hasCurrentLegalConsent(
                  experience.profile,
                  identity.identity?.id,
                  environment: environment,
                ),
                key: ValueKey(identity.identity?.id),
              ),
            ),
          ),
          GoRoute(
            path: '/rescuer/photo-tips',
            builder: (_, _) => const RescuerPhotoTipsScreen(),
          ),
          GoRoute(path: '/help', builder: (_, _) => const HelpCenterScreen()),
          GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
          GoRoute(
            path: '/transparency',
            builder: (_, _) => TransparencyScreen(environment: environment),
          ),
          GoRoute(
            path: '/my-adoptions',
            builder: (_, _) =>
                MyAdoptionsScreen(key: ValueKey(identity.identity?.id)),
          ),
          GoRoute(
            path: '/settings/payment-methods',
            builder: (_, _) => externalSupportAvailable
                ? ExternalSupportScreen.guardian(
                    key: ValueKey(identity.identity?.id),
                  )
                : GuardianScreen(
                    key: ValueKey(identity.identity?.id),
                    paymentMethodsOnly: true,
                  ),
          ),
          GoRoute(
            path: '/guardian/history',
            builder: (_, _) =>
                GuardianHistoryScreen(key: ValueKey(identity.identity?.id)),
          ),
          GoRoute(
            path: '/guardian',
            builder: (_, state) => ListenableBuilder(
              listenable: Listenable.merge([identity, experience]),
              builder: (_, _) {
                final currentConsent = hasCurrentLegalConsent(
                  experience.profile,
                  identity.identity?.id,
                  environment: environment,
                );
                final enroll = state.uri.queryParameters['enroll'] == '1';
                if (externalSupportAvailable) {
                  final canManage =
                      currentConsent && identity.identity?.verified == true;
                  return canManage && enroll
                      ? ExternalSupportScreen.guardian(
                          key: ValueKey(identity.identity?.id),
                        )
                      : GuardianLegalAccessScreen(
                          key: ValueKey(identity.identity?.id),
                          externalManagement: canManage,
                        );
                }
                return identity.identity != null &&
                        (identity.identity?.verified != true || currentConsent)
                    ? GuardianScreen(
                        key: ValueKey(identity.identity?.id),
                        initialEnrollment: enroll,
                      )
                    : GuardianLegalAccessScreen(
                        key: ValueKey(identity.identity?.id),
                      );
              },
            ),
          ),
          GoRoute(
            path: '/payments',
            builder: (_, _) => ListenableBuilder(
              listenable: Listenable.merge([identity, experience]),
              builder: (_, _) => PaymentActivityScreen(
                readOnly: !hasCurrentLegalConsent(
                  experience.profile,
                  identity.identity?.id,
                  environment: environment,
                ),
                key: ValueKey(identity.identity?.id),
              ),
            ),
          ),
          GoRoute(
            path: '/connect',
            builder: (_, _) =>
                ConnectScreen(key: ValueKey(identity.identity?.id)),
          ),
          GoRoute(
            path: '/contribute-case/:id',
            builder: (_, state) => externalSupportAvailable
                ? ExternalSupportScreen.forCase(
                    state.pathParameters['id']!,
                    key: ValueKey(identity.identity?.id),
                  )
                : ContributeScreen(
                    state.pathParameters['id']!,
                    caseContribution: true,
                    caseId: state.pathParameters['id']!,
                    initialCents: int.tryParse(
                      state.uri.queryParameters['amount_cents'] ?? '',
                    ),
                    attempt: state.extra is Json ? state.extra! as Json : null,
                    key: ValueKey('${identity.identity?.id}:${state.uri}'),
                  ),
          ),
          GoRoute(
            path: '/contribute/:id',
            builder: (_, state) => externalSupportAvailable
                ? ExternalSupportScreen.forExpense(
                    state.pathParameters['id']!,
                    key: ValueKey(identity.identity?.id),
                  )
                : ContributeScreen(
                    state.pathParameters['id']!,
                    caseId: state.uri.queryParameters['case'],
                    initialCents: int.tryParse(
                      state.uri.queryParameters['amount_cents'] ?? '',
                    ),
                    attempt: state.extra is Json ? state.extra! as Json : null,
                    key: ValueKey('${identity.identity?.id}:${state.uri}'),
                  ),
          ),
          GoRoute(
            path: '/rescue/:id',
            redirect: (_, state) =>
                state.pathParameters['id'] == 'new' &&
                    state.uri.queryParameters['kind'] == 'verification'
                ? RescuerSealScreen.path
                : null,
            builder: (_, state) => RescueEditorScreen(
              state.pathParameters['id']!,
              kind:
                  [
                    'verification',
                    'case',
                    'expense',
                  ].contains(state.uri.queryParameters['kind'])
                  ? state.uri.queryParameters['kind']!
                  : 'case',
              parent: state.uri.queryParameters['case'],
              showRecord: state.uri.queryParameters['record'] == '1',
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
          ),
          GoRoute(
            path: '/rescue-file',
            builder: (_, state) => state.extra is String
                ? RescueFileScreen(
                    state.extra! as String,
                    key: ValueKey('${identity.identity?.id}:${state.extra}'),
                  )
                : const PageFrame(
                    children: [Notice('Abre el archivo desde su solicitud.')],
                  ),
          ),
          GoRoute(
            path: '/rescue-cases/:id',
            builder: (_, state) => RescueCatalogScreen(
              caseId: state.pathParameters['id'],
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
          ),
          GoRoute(
            path: '/rescue-cases/:id/edit',
            builder: (_, state) => CaseRevisionScreen(
              state.pathParameters['id']!,
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
          ),
          GoRoute(
            path: '/rescue-cases/:id/updates',
            builder: (_, state) => CaseUpdatesManageScreen(
              state.pathParameters['id']!,
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
            routes: [
              GoRoute(
                path: ':updateId',
                builder: (_, state) => CaseUpdateEditorScreen(
                  state.pathParameters['id']!,
                  updateId: state.pathParameters['updateId'] == 'new'
                      ? null
                      : state.pathParameters['updateId'],
                  key: ValueKey('${identity.identity?.id}:${state.uri}'),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/saved',
            redirect: (_, state) =>
                state.uri.queryParameters['kind'] == 'rescuer'
                ? '/saved'
                : null,
            builder: (_, state) => SavedScreen(
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
              initialKind: switch (state.uri.queryParameters['kind']) {
                'donation' => SavedKind.donation,
                _ => SavedKind.adoption,
              },
            ),
          ),
          GoRoute(
            path: '/impact/guardian',
            builder: (_, _) => GuardianPromotionScreen(
              key: ValueKey(identity.identity?.id),
              available: ref.read(guardianEnabledProvider),
              navigation: const CommunityNav(3),
            ),
          ),
          GoRoute(
            path: '/impact',
            builder: (_, state) => state.uri.queryParameters['history'] == '1'
                ? ImpactScreen(
                    key: ValueKey(identity.identity?.id),
                    historyOnly: true,
                  )
                : ImpactEntryScreen(key: ValueKey(identity.identity?.id)),
          ),
          GoRoute(
            path: '/adoptions/:id',
            builder: (_, state) => AdoptionDetailScreen(
              state.pathParameters['id']!,
              distanceKm: state.extra is num ? state.extra as num : null,
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
          ),
          GoRoute(
            path: '/people/:id',
            builder: (_, state) => PublicProfileScreen(
              state.pathParameters['id']!,
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
          ),
          GoRoute(
            path: '/my-adoptions/:id',
            builder: (_, state) => PublicationScreen(
              state.pathParameters['id']!,
              rescueCaseId: state.uri.queryParameters['case'],
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
          ),
          GoRoute(
            path: '/messages/:id',
            builder: (_, state) => ThreadScreen(
              state.pathParameters['id']!,
              key: ValueKey('${identity.identity?.id}:${state.uri}'),
            ),
          ),
          GoRoute(
            path: '/my-conversations',
            builder: (_, _) => ThreadsScreen(
              personal: true,
              key: ValueKey(identity.identity?.id),
            ),
          ),
          GoRoute(
            path: storeApprovalLocation,
            redirect: (_, state) =>
                state.extra == StoreEntrySource.approvalNotice
                ? null
                : '/store',
            builder: (_, _) => StoreScreen(
              key: ValueKey(identity.identity?.id),
              entrySource: StoreEntrySource.approvalNotice,
            ),
          ),
          GoRoute(
            path: '/notifications',
            builder: (_, _) => NotificationActivityScreen(
              key: ValueKey(identity.identity?.id),
            ),
          ),
          GoRoute(path: '/loading', builder: (_, _) => const DopmiSplash()),
          GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
          GoRoute(
            path: '/onboarding',
            builder: (_, state) => OnboardingScreen(
              intent: safeIntent(state.uri.queryParameters['intent']),
              experienceIntent: authenticationExperienceIntent(
                state.uri.queryParameters['intent'],
              ),
            ),
          ),
          GoRoute(
            path: '/start',
            builder: (_, state) => AccountStartScreen(
              intent: safeIntent(state.uri.queryParameters['intent']),
              experienceIntent: authenticationExperienceIntent(
                state.uri.queryParameters['intent'],
              ),
            ),
          ),
          GoRoute(
            path: '/signup',
            builder: (_, state) => AuthFormScreen(
              mode: AuthFormMode.signup,
              initialAccess: state.extra is AuthAccessSelection
                  ? state.extra! as AuthAccessSelection
                  : null,
              intent: safeIntent(state.uri.queryParameters['intent']),
              experienceIntent: authenticationExperienceIntent(
                state.uri.queryParameters['intent'],
              ),
            ),
          ),
          GoRoute(
            path: '/login',
            builder: (_, state) => AuthFormScreen(
              mode: AuthFormMode.login,
              initialAccess: state.extra is AuthAccessSelection
                  ? state.extra! as AuthAccessSelection
                  : null,
              intent: safeIntent(state.uri.queryParameters['intent']),
              experienceIntent:
                  state.extra is AuthNavigationData &&
                      (state.extra! as AuthNavigationData)
                              .applyExperienceIntent ==
                          false
                  ? null
                  : authenticationExperienceIntent(
                      state.uri.queryParameters['intent'],
                    ),
              initialEmail: state.extra is AuthNavigationData
                  ? (state.extra! as AuthNavigationData).email
                  : null,
              initialMessage: state.extra is AuthNavigationData
                  ? (state.extra! as AuthNavigationData).message
                  : state.extra is String
                  ? state.extra! as String
                  : null,
            ),
          ),
          GoRoute(
            path: '/forgot',
            builder: (_, state) => AuthFormScreen(
              mode: AuthFormMode.forgot,
              intent: safeIntent(state.uri.queryParameters['intent']),
              initialEmail: state.extra is String
                  ? state.extra! as String
                  : state.extra is AuthNavigationData
                  ? (state.extra! as AuthNavigationData).email
                  : null,
            ),
          ),
          GoRoute(
            path: '/reset-password',
            builder: (_, state) => AuthFormScreen(
              mode: AuthFormMode.reset,
              intent: safeRecoveryIntent(
                state.uri.queryParameters['intent'] ?? identity.recoveryIntent,
              ),
              initialEmail: identity.recoveryEmail ?? identity.identity?.email,
            ),
          ),
          GoRoute(
            path: '/confirm',
            builder: (_, state) => ConfirmationScreen(
              email: state.extra is String
                  ? state.extra! as String
                  : state.extra is AuthNavigationData
                  ? (state.extra! as AuthNavigationData).email ?? ''
                  : '',
              intent: safeIntent(state.uri.queryParameters['intent']),
            ),
          ),
          GoRoute(
            path: '/confirm-recovery',
            builder: (_, state) => ConfirmationScreen(
              email: state.extra is String
                  ? state.extra! as String
                  : state.extra is AuthNavigationData
                  ? (state.extra! as AuthNavigationData).email ?? ''
                  : '',
              recovery: true,
              intent: safeRecoveryIntent(
                state.uri.queryParameters['intent'] ?? identity.recoveryIntent,
              ),
            ),
          ),
          GoRoute(
            path: '/auth/callback',
            builder: (_, _) => const PageFrame(
              back: false,
              children: [Notice('Procesando el enlace…')],
            ),
          ),
          GoRoute(
            path: '/auth-error',
            builder: (_, _) => AuthErrorScreen(identity: identity),
          ),
          GoRoute(
            path: '/terms',
            builder: (_, _) => TermsScreen(environment: environment),
          ),
          GoRoute(
            path: '/privacy-notice',
            builder: (_, _) => PrivacyNoticeScreen(environment: environment),
          ),
        ],
      ),
    ],
    errorBuilder: (context, _) => PageFrame(
      children: [
        const Heading(
          'No encontramos esa página.',
          'Puedes regresar al inicio y continuar.',
        ),
        ActionButton('Ir al inicio', onPressed: () => context.go('/welcome')),
      ],
    ),
  );
  void rememberLocation() {
    if (router.routerDelegate.currentConfiguration.isNotEmpty) {
      ref
          .read(navigationSessionProvider.notifier)
          .rememberLocation(router.state.uri.toString());
    }
  }

  router.routerDelegate.addListener(rememberLocation);
  ref.onDispose(() {
    router.routerDelegate.removeListener(rememberLocation);
    router.dispose();
  });
  return router;
});

final _measurementOwnerProvider = Provider<void>((ref) {
  final measurement = ref.watch(measurementControllerProvider.notifier);
  final iosAcquisition = ref.watch(iosCppAcquisitionProvider);
  if (measurement == null) return;
  final identity = ref.watch(identityControllerProvider);
  final externalReview = ref.watch(externalAccessReviewProvider);
  String? previousActor = identity.identity?.id;
  var disposed = false;

  void synchronize() {
    if (disposed || identity.loading) return;
    // A failed initial restore does not establish sign-out.
    if (identity.error != null && measurement.loading) return;
    final actor = identity.identity?.id;
    if (previousActor != null &&
        previousActor != actor &&
        externalReview?.value == previousActor) {
      externalReview!.value = null;
    }
    previousActor = actor;
    unawaited(iosAcquisition?.observeOwner(identity.identity?.id));
    unawaited(
      measurement.owner(identity.identity?.id).catchError((Object _) {}),
    );
  }

  identity.addListener(synchronize);
  scheduleMicrotask(synchronize);
  ref.onDispose(() {
    disposed = true;
    identity.removeListener(synchronize);
  });
});

class DopmiApp extends ConsumerWidget {
  const DopmiApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final experience = ref.watch(experienceProvider);
    final identityController = ref.watch(identityControllerProvider);
    ref.watch(_measurementOwnerProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([experience, identityController]),
      builder: (context, _) => MaterialApp.router(
        title: 'Dopmi',
        debugShowCheckedModeBanner: false,
        theme: dopmiTheme(
          rescuer: experience.value == AccountExperience.rescuer,
        ),
        locale: const Locale('es', 'MX'),
        supportedLocales: const [Locale('es', 'MX')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: router,
        // Screens without an AppBar also need a status-bar style to restore.
        builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
          ),
          child: MetaLifecycleConsentGate(
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

// The Router stays mounted while its matched screen is withheld. This lets
// permitted legal/account navigation resolve without initializing payment UIs.
class _LegalAccessGate extends ConsumerWidget {
  const _LegalAccessGate({required this.uri, required this.child});
  final Uri uri;
  String get path => uri.path;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final environment = ref.watch(configProvider).environment;
    final router = ref.read(routerProvider);
    final experience = ref.watch(experienceProvider);
    final identityController = ref.watch(identityControllerProvider);
    final externalReview = ref.watch(externalAccessReviewProvider);
    final measurement = ref.watch(measurementControllerProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([
        experience,
        identityController,
        externalReview,
      ]),
      builder: (context, _) {
        final currentIdentity = identityController.identity;
        if (path == '/auth-error' && identityController.error != null) {
          return child;
        }
        final profile = experience.profile;
        final accepted = hasCurrentLegalConsent(
          profile,
          currentIdentity?.id,
          environment: environment,
        );
        final exempt = _legalConsentExempt(
          path,
          recovering: identityController.recovering,
        );
        final checkingConsent =
            currentIdentity?.verified == true &&
            (identityController.loading ||
                (experience.loading && profile == null));
        if (checkingConsent && !exempt) {
          return const DopmiSplash();
        }
        // Fail closed in the widget tree as well as in GoRouter. This keeps
        // an authenticated profile from entering the product if its profile
        // request is delayed or fails before redirect reevaluation.
        if (currentIdentity?.verified == true && !accepted && !exempt) {
          return ConsentScreen(
            key: ValueKey(currentIdentity!.id),
            onTerms: () => router.go('/terms'),
            onPrivacyNotice: () => router.go('/privacy-notice'),
            onPrivacy: () => router.go('/account-privacy'),
            onPayments: () => router.go('/payments'),
            onReceivedPayments: () => router.go('/rescuer/received-payments'),
            onGuardian: () => router.go('/guardian'),
          );
        }
        if (currentIdentity?.verified == true && !exempt) {
          if (experience.authenticationError != null) {
            return PageFrame(
              children: [
                Notice(
                  identityError(experience.authenticationError!),
                  isError: true,
                ),
                ActionButton(
                  'Reintentar',
                  onPressed: experience.retryAuthenticationExperience,
                ),
              ],
            );
          }
          if (experience.loading) return const DopmiSplash();
        }
        Widget entryChild = child;
        if (!exempt && currentIdentity?.verified == true && accepted) {
          entryChild = _SwipeTutorialEntry(
            actor: currentIdentity!.id,
            eligible:
                !identityController.recovering &&
                experience.value == AccountExperience.donor &&
                const {'/home', '/adoptions'}.contains(path) &&
                !(path == '/adoptions' &&
                    uri.queryParameters.containsKey('owner')),
            child: child,
          );
        }
        if (!exempt &&
            accepted &&
            currentIdentity?.verified == true &&
            externalReview?.value == currentIdentity!.id &&
            measurement?.preferencesReadyFor(currentIdentity.id) == true &&
            measurement!.analyticsChoiceInitialValue) {
          entryChild = Column(
            children: [
              SafeArea(
                bottom: false,
                child: MaterialBanner(
                  content: const Text(
                    'Puedes elegir si compartes analítica de uso.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => externalReview!.value = null,
                      child: const Text('Cerrar'),
                    ),
                    TextButton(
                      onPressed: () {
                        externalReview!.value = null;
                        router.push('/account-privacy');
                      },
                      child: const Text('Revisar en Cuenta y privacidad'),
                    ),
                  ],
                ),
              ),
              Expanded(child: entryChild),
            ],
          );
        }
        if (ref.read(configProvider).mapsEnabled &&
            currentIdentity?.verified == true &&
            accepted) {
          final entry = experience.value == AccountExperience.rescuer
              ? const {'/home', '/rescuer'}.contains(path)
              : const {'/home', '/adoptions'}.contains(path);
          return NearbyLocationGate(
            key: ValueKey(
              'nearby:${currentIdentity!.id}:${experience.value.name}',
            ),
            promptAllowed: entry,
            child: entryChild,
          );
        }
        return entryChild;
      },
    );
  }
}

/// Legal/analytics gates above this widget resolve before either location or
/// the tutorial. Location retains ownership of its native permission dialog.
class _SwipeTutorialEntry extends ConsumerWidget {
  const _SwipeTutorialEntry({
    required this.actor,
    required this.eligible,
    required this.child,
  });
  final String actor;
  final bool eligible;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget gate(bool ready) => SwipeTutorialGate(
      actor: actor,
      eligible: eligible,
      ready: ready,
      child: child,
    );
    if (!ref.watch(configProvider).mapsEnabled) return gate(true);
    final nearby = ref.watch(nearbyLocationControllerProvider);
    return ListenableBuilder(
      listenable: nearby,
      builder: (context, _) => gate(
        nearby.ownerId == actor &&
            nearby.isAdopter &&
            nearby.ready &&
            nearby.promptSeen &&
            !nearby.explaining &&
            !nearby.busy,
      ),
    );
  }
}

class AuthErrorScreen extends StatefulWidget {
  const AuthErrorScreen({super.key, required this.identity});
  final IdentityController identity;
  @override
  State<AuthErrorScreen> createState() => _AuthErrorScreenState();
}

class _AuthErrorScreenState extends State<AuthErrorScreen> {
  String? logoutError;
  @override
  Widget build(BuildContext context) => PageFrame(
    back: false,
    children: [
      const Heading(
        'Revisemos tu acceso.',
        'No pudimos restaurar la sesión o abrir el enlace.',
      ),
      Notice(
        identityError(widget.identity.error ?? StateError('auth_failed')),
        isError: true,
      ),
      ActionButton('Volver a intentar', onPressed: widget.identity.initialize),
      if (logoutError != null) Notice(logoutError!, isError: true),
      TextButton(
        onPressed: () async {
          try {
            await widget.identity.logout();
          } catch (cause) {
            if (mounted) setState(() => logoutError = identityError(cause));
          }
        },
        child: const Text('Volver a iniciar sesión'),
      ),
    ],
  );
}
