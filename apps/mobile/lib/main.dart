import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/android_rescuer_acquisition.dart';
import 'core/android_experiment_enrollment.dart';
import 'core/ios_cpp_acquisition.dart';
import 'core/ios_cpp_enrollment.dart';
import 'core/ios_cpp_link_capture.dart';
import 'core/adoption_measurement_consent.dart';
import 'core/config.dart';
import 'core/storage.dart';
import 'core/signup_pkce_storage.dart';
import 'core/external_access_review.dart';
import 'core/measurement.dart';
import 'core/play_campaign_attribution.dart';
import 'core/meta_lifecycle_measurement.dart';
import 'core/meta_lifecycle_provider.dart';
import 'core/ui.dart';
import 'core/content_links.dart';
import 'core/media/photo_runtime.dart';
import 'core/media/video_repository.dart';
import 'features/rescue/rescue_videos.dart';
import 'core/media/photo_store_factory.dart';
import 'features/communication/chat_push.dart';
import 'features/identity/identity_controller.dart';
import 'features/identity/identity_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Bootstrap());
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> with WidgetsBindingObserver {
  final config = AppConfig.environment();
  final contentLinks = PlatformContentLinkSource();
  late final Future<SharedPreferences> preferencesFuture;
  late final Future<IosCppAcquisition?> iosAcquisition;
  IosCppLinkCapture? cppCapture;
  MeasurementController? activeMeasurement;
  MetaLifecycleController? activeMetaLifecycle;
  ExternalAccessReview? externalAccess;
  ChatPushController? chatPush;
  bool cppReceived = false;
  late Future<
    ({
      IdentityRepository identity,
      MeasurementController measurement,
      IosCppAcquisition? ios,
    })
  >
  connection;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    preferencesFuture = SharedPreferences.getInstance();
    iosAcquisition = preferencesFuture.then((preferences) {
      if (!supportsIosCppAcquisition || !config.isValid) return null;
      return IosCppAcquisition(preferences, Uri.parse(config.url).host);
    });
    if (supportsIosCppAcquisition) {
      cppCapture = IosCppLinkCapture(
        events: contentLinks.events,
        readInitial: contentLinks.links.getInitialLink,
        acquisition: iosAcquisition,
        onCaptured: () {
          cppReceived = true;
          final measurement = activeMeasurement;
          final owner = measurement?.ownerId;
          if (owner != null && measurement!.analyticsConsentCurrent) {
            unawaited(measurement.prepareAttributableAction(owner));
          }
        },
      )..start();
    }
    connection = connect();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    activeMeasurement = null;
    activeMetaLifecycle?.dispose();
    activeMetaLifecycle = null;
    externalAccess?.dispose();
    chatPush?.dispose();
    unawaited(cppCapture?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lifecycle = activeMetaLifecycle;
    if (state == AppLifecycleState.resumed) {
      unawaited(lifecycle?.foreground().catchError((Object _) {}));
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      lifecycle?.background();
    }
    if (state != AppLifecycleState.resumed) return;
    final measurement = activeMeasurement;
    final owner = measurement?.ownerId;
    if (owner == null || measurement!.analyticsChoices == null) return;
    unawaited(
      measurement.owner(owner, refresh: true).catchError((Object _) {}),
    );
  }

  Future<
    ({
      IdentityRepository identity,
      MeasurementController measurement,
      IosCppAcquisition? ios,
    })
  >
  connect() async {
    if (!config.isValid) throw StateError('missing_config');
    final preferences = await preferencesFuture;
    final ios = await iosAcquisition;
    await Firebase.initializeApp();
    final namespace = Uri.parse(config.url).host;
    final pkce = SignupPkceStorage(
      kIsWeb
          ? SharedPreferencesGotrueAsyncStorage()
          : SecurePkceStorage(namespace),
    );
    final externalReview = externalAccess = ExternalAccessReview(
      preferences,
      namespace,
      pkce: pkce,
      onEmailConfirmationLink: (actor) async {
        final identity = (await connection).identity;
        if (mounted && identity is SupabaseIdentityRepository) {
          await identity.confirmEmailSignupLink(actor);
        }
      },
    );
    final acquisitionDiagnostics = config.environment == 'test';
    final acquisition = AndroidRescuerAcquisition(
      preferences,
      namespace,
      readInstall: () =>
          readAndroidPlayInstall(diagnosticsEnabled: acquisitionDiagnostics),
      onDiagnostic: acquisitionDiagnostics
          ? (message) => debugPrint('DopmiAcquisition $message')
          : null,
    );
    final playCampaign = supportsPlayInstallReferrer
        ? PlayCampaignAttribution(
            preferences,
            namespace,
            readFreshInstall: () => readAndroidPlayInstall(freshOnly: true),
            send: FirebaseAnalytics.instance.logCampaignDetails,
          )
        : null;
    late final MeasurementController measurement;
    final consentTransport = AdoptionMeasurementConsent.deferred(
      () => Supabase.instance.client,
    );
    IosCppEnrollment? iosEnrollment;
    AndroidExperimentEnrollment? androidEnrollment;

    measurement = MeasurementController(
      preferences,
      namespace,
      FirebaseProductAnalytics(FirebaseAnalytics.instance),
      FirebaseErrorDiagnostics(FirebaseCrashlytics.instance),
      analyticsChoices: consentTransport,
      prepareAcquisition: (owner) async {
        if (ios != null) {
          await iosEnrollment?.record(owner);
        } else if (supportsPlayInstallReferrer) {
          await androidEnrollment?.record(owner);
        }
      },
      prepareAdoptionConsent: (owner, consent) {
        if (!consent) {
          iosEnrollment?.revoke(owner);
          androidEnrollment?.revoke(owner);
        }
        final analyticsRevision = measurement.analyticsRevision;
        final request = consentTransport.prepare(
          owner,
          consent,
          stillEligible: () =>
              measurement.ownerId == owner &&
              measurement.analyticsConsentCurrent &&
              measurement.analyticsRevision == analyticsRevision,
          onAcceptedRevision: (revision) {
            if (consent) {
              iosEnrollment?.consentAccepted(
                owner,
                localRevision: analyticsRevision,
                serverRevision: revision,
              );
              androidEnrollment?.consentAccepted(
                owner,
                localRevision: analyticsRevision,
                serverRevision: revision,
              );
              // The SDK is enabled and the authenticated consent has been
              // reconciled. Source resolution must not delay login or opt-out.
              if (playCampaign != null) {
                unawaited(
                  playCampaign.record(
                    owner: owner,
                    stillEligible: () =>
                        identical(activeMeasurement, measurement) &&
                        measurement.hasCurrentAnalyticsGrant(owner, revision) &&
                        measurement.analyticsRevision == analyticsRevision &&
                        Supabase.instance.client.auth.currentSession?.user.id ==
                            owner,
                  ),
                );
              }
            }
          },
          restoreOnly: consent,
          onRevoked: () => measurement.observeAnalyticsRevoked(
            owner,
            expectedRevision: analyticsRevision,
          ),
        );
        if (request == null) return null;

        return () async {
          final accepted = await request();
          if (!accepted || !consent) return;
          if (ios != null) {
            await iosEnrollment?.record(owner);
            return;
          }
          if (!supportsPlayInstallReferrer) return;

          // A stalled acquisition request must not hold a later explicit
          // opt-out behind it. Its server-side consent lock also handles an
          // already-dispatched request that arrives after this wait expires.
          await androidEnrollment
              ?.record(owner)
              .timeout(const Duration(seconds: 10), onTimeout: () {});
        };
      },
    );
    activeMeasurement = measurement;
    await measurement.prepareStartup();
    {
      final callback = Uri.parse(config.redirect);
      await Supabase.initialize(
        url: config.url,
        publishableKey: config.key,
        debug: false,
        authOptions: FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          localStorage: kIsWeb ? null : SecureSessionStorage(namespace),
          pkceAsyncStorage: pkce,
          detectSessionInUriPredicate: (uri) {
            final valid =
                uri.scheme == callback.scheme &&
                uri.host == callback.host &&
                uri.path == callback.path;
            if (valid && uri.queryParameters['code']?.isNotEmpty == true) {
              externalReview.onAuthCallback(Supabase.instance.client.auth);
            }
            return valid;
          },
        ),
      );
    }
    if (supportsChatPush) {
      chatPush?.dispose();
      chatPush = ChatPushController(
        Supabase.instance.client,
        preferences,
        namespace,
      )..start();
    }
    if (ios != null) {
      iosEnrollment = IosCppEnrollment(
        client: Supabase.instance.client,
        acquisition: ios,
        measurement: () => measurement,
        captureReady: () async {
          await cppCapture?.ready;
        },
      );
    }
    activeMetaLifecycle?.dispose();
    final lifecycle = MetaLifecycleController(
      preferences,
      namespace,
      configured: config.metaLifecycleEnabled,
      appId: config.metaAppId,
      clientToken: config.metaAppClientToken,
      readGate: () async {
        try {
          final enabled = await Supabase.instance.client
              .rpc('dopmi_meta_lifecycle_enabled')
              .timeout(const Duration(seconds: 3));
          return enabled == true;
        } catch (_) {
          return false;
        }
      },
    );
    activeMetaLifecycle = lifecycle;
    // Optional measurement never delays login or the product connection.
    unawaited(
      lifecycle
          .initialize()
          .then((_) async {
            if (!identical(activeMetaLifecycle, lifecycle)) return;
            if (WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
              await lifecycle.foreground();
            } else {
              lifecycle.background();
            }
          })
          .catchError((Object _) {}),
    );
    if (supportsPlayInstallReferrer) {
      androidEnrollment = AndroidExperimentEnrollment(
        client: Supabase.instance.client,
        acquisition: acquisition,
        measurement: () => measurement,
      );
    }
    await cppCapture?.ready;
    late final SupabaseIdentityRepository identity;
    identity = SupabaseIdentityRepository(
      Supabase.instance.client,
      config,
      preferences,
      onExternalAccess: externalReview.begin,
      beforeLogout: chatPush?.beforeLogout,
      onInitialAnalyticsChoice: (actor, enabled) async {
        bool eligible() =>
            Supabase.instance.client.auth.currentSession?.user.id == actor &&
            !measurement.hasLocalAnalyticsVeto(actor);
        if (!eligible()) return;
        await consentTransport.saveInitial(
          actor,
          enabled,
          stillEligible: eligible,
          latestChoice: () => identity.pendingAccessAnalytics(actor) ?? enabled,
        );
        if (eligible()) await measurement.owner(actor, refresh: true);
      },
      onConfirmedSignup: (actor) async {
        final auth = Supabase.instance.client.auth;
        if (auth.currentSession?.user.id != actor) return;
        await measurement.owner(actor);
        if (auth.currentSession?.user.id == actor) {
          await measurement.confirmedSignup(actor);
        }
      },
    );
    return (identity: identity, measurement: measurement, ios: ios);
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<
        ({
          IdentityRepository identity,
          MeasurementController measurement,
          IosCppAcquisition? ios,
        })
      >(
        future: connection,
        builder: (_, snapshot) {
          if (snapshot.hasData) {
            return ProviderScope(
              overrides: [
                configProvider.overrideWithValue(config),
                chatPushProvider.overrideWithValue(chatPush),
                contentLinkSourceProvider.overrideWithValue(contentLinks),
                iosCppAcquisitionProvider.overrideWithValue(snapshot.data!.ios),
                if (cppReceived)
                  routerInitialLocationProvider.overrideWithValue(
                    '/my-adoptions',
                  ),
                identityRepositoryProvider.overrideWithValue(
                  snapshot.data!.identity,
                ),
                externalAccessReviewProvider.overrideWithValue(externalAccess),
                measurementControllerProvider.overrideWith(
                  (ref) => snapshot.data!.measurement,
                ),
                metaLifecycleControllerProvider.overrideWithValue(
                  activeMetaLifecycle,
                ),
                rescueVideosRepositoryProvider.overrideWith((ref) {
                  final repository = VideoRepository.supabase(
                    Supabase.instance.client,
                  );
                  ref.onDispose(repository.dispose);
                  return repository;
                }),
                photoRuntimeProvider.overrideWith((ref) {
                  final identity = ref.watch(identityControllerProvider);
                  final runtime = PhotoRuntime(
                    store: createPhotoStore(),
                    environment: Uri.parse(config.url).host,
                    actor: identity.identity?.id ?? 'anonymous',
                    ready: false,
                  );
                  void synchronize() => runtime.scope(
                    identity.identity?.id ?? 'anonymous',
                    ready: !identity.loading && identity.error == null,
                  );
                  identity.addListener(synchronize);
                  synchronize();
                  ref.onDispose(() {
                    identity.removeListener(synchronize);
                    runtime.dispose();
                  });
                  return runtime;
                }),
              ],
              child: const ContentLinkListener(child: DopmiApp()),
            );
          }
          return MaterialApp(
            title: 'Dopmi',
            debugShowCheckedModeBanner: false,
            theme: dopmiTheme(),
            locale: const Locale('es', 'MX'),
            supportedLocales: const [Locale('es', 'MX')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: PageFrame(
              back: false,
              children: [
                if (!snapshot.hasError)
                  const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Conectando con Dopmi',
                    ),
                  ),
                if (snapshot.hasError) ...[
                  Heading(
                    config.isValid
                        ? 'No pudimos iniciar Dopmi.'
                        : 'Conecta tu app.',
                    config.isValid
                        ? 'Comprueba tu conexión y vuelve a intentarlo.'
                        : 'Falta la configuración de desarrollo de Supabase. Sigue la guía del proyecto para iniciar la app.',
                  ),
                  if (config.isValid)
                    ActionButton(
                      'Volver a intentar',
                      onPressed: () => setState(() => connection = connect()),
                    ),
                ],
              ],
            ),
          );
        },
      );
}
