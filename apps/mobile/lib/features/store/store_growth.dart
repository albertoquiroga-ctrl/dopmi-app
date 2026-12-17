import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/measurement.dart';
import '../identity/experience_controller.dart';

enum StoreEntrySource {
  adopterTab('adopter_tab'),
  profile('profile'),
  rescuerHome('rescuer_home'),
  approvalNotice('approval'),
  unknown('unknown');

  const StoreEntrySource(this.wire);
  final String wire;
}

String storeGrowthMode(WidgetRef ref) {
  try {
    final experience = ref.read(experienceProvider);
    if (experience.loading || experience.profile == null) return 'unknown';
    return experience.value == AccountExperience.rescuer
        ? 'rescuer'
        : 'adopter';
  } catch (_) {
    return 'unknown';
  }
}

/// A visit is consented at its visible entry and bound to its owner and revision.
class StoreGrowthVisit {
  StoreGrowthVisit._({
    required this.actor,
    required this.context,
    required this.platform,
    required this.measurement,
    required this.grant,
    required this.client,
  }) : consentGeneration = measurement.analyticsRevision;

  static const _uuid = Uuid();
  final String visit = _uuid.v4();
  final String actor;
  final Map<String, Object> context;
  final String platform;
  final MeasurementController measurement;
  final int grant;
  final int consentGeneration;
  final SupabaseClient client;
  Future<void> _pending = Future.value();

  bool get current =>
      measurement.analyticsRevision == consentGeneration &&
      measurement.hasCurrentAnalyticsGrant(actor, grant) &&
      client.auth.currentSession?.user.id == actor;

  static StoreGrowthVisit? start({
    required String actor,
    required MeasurementController measurement,
    required Map<String, Object> context,
  }) {
    final grant = measurement.currentAnalyticsGrant(actor);
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => null,
    };
    if (grant == null || platform == null || kIsWeb) return null;
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession?.user.id != actor) return null;
      return StoreGrowthVisit._(
        actor: actor,
        context: context,
        platform: platform,
        measurement: measurement,
        grant: grant,
        client: client,
      );
    } catch (_) {
      return null;
    }
  }

  static String newAttempt() => _uuid.v4();

  void event(
    String stage, {
    String? product,
    String? category,
    String? asin,
    String? attempt,
  }) {
    if (!current) return;
    final id = _uuid.v4();
    _pending = _pending.then((_) async {
      try {
        final session = client.auth.currentSession;
        if (!current ||
            session == null ||
            session.user.id != actor ||
            session.isExpired) {
          return;
        }
        await client
            .rpc(
              'dopmi_record_store_growth',
              params: {
                'p_event_id': id,
                'p_visit_id': visit,
                'p_revision': grant,
                'p_stage': stage,
                'p_mode': context['store_mode'],
                'p_surface': context['store_surface'],
                'p_platform': platform,
                'p_product': product,
                'p_category': category,
                'p_asin': asin,
                'p_attempt_id': attempt,
              },
            )
            .setHeader('Authorization', 'Bearer ${session.accessToken}')
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Optional telemetry cannot change a store interaction.
      }
    });
    unawaited(_pending);
  }
}
