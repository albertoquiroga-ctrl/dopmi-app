import 'package:supabase_flutter/supabase_flutter.dart';

import 'attribution_action_barrier.dart';
import 'measurement.dart';

typedef ReadValueMeasurement = MeasurementController? Function();

enum ConfirmedValueOperation {
  contact({'adoption_contact_created'}),
  reply({
    'rescuer_first_reply',
    FirebaseProductAnalytics.adopterFirstManualMessage,
    FirebaseProductAnalytics.adopterFirstReply,
  }),
  adoption({'adoption_marked_adopted'});

  const ConfirmedValueOperation(this._singleEvents);
  final Set<String> _singleEvents;

  int _consentRevision(MeasurementController controller) => this == reply
      ? controller.messageConsentRevision
      : controller.analyticsRevision;

  List<String> confirmedEvents(Object? signals) {
    if (signals is! List) return const [];
    if (signals.length == 1) {
      final event = signals.single;
      if (event is String && _singleEvents.contains(event)) return [event];
    }
    // An adopter can send their first manual message in response to a rescuer.
    if (this == reply &&
        signals.length == 2 &&
        signals.contains(FirebaseProductAnalytics.adopterFirstManualMessage) &&
        signals.contains(FirebaseProductAnalytics.adopterFirstReply)) {
      return const [
        FirebaseProductAnalytics.adopterFirstManualMessage,
        FirebaseProductAnalytics.adopterFirstReply,
      ];
    }
    return const [];
  }
}

class ConfirmedValueResult<T> {
  const ConfirmedValueResult(this.value, {this.signals});
  final T value;
  final Object? signals;
}

/// Capture consent before dispatch; a later opt-in never backfills an action.
/// Only the server-confirmed, payload-free events for this operation reach the SDK.
Future<T> confirmedValueAction<T>({
  required String? Function() currentActor,
  required ReadValueMeasurement? readMeasurement,
  required ConfirmedValueOperation operation,
  required Future<ConfirmedValueResult<T>> Function() dispatch,
}) async {
  ({
    MeasurementController controller,
    String actor,
    String namespace,
    int revision,
  })?
  snapshot;
  try {
    final actor = currentActor();
    final controller = readMeasurement?.call();
    if (actor != null &&
        controller != null &&
        controller.ownerId == actor &&
        controller.analyticsConsentCurrent) {
      snapshot = (
        controller: controller,
        actor: actor,
        namespace: controller.namespace,
        revision: operation._consentRevision(controller),
      );
    }
  } catch (_) {
    // Optional measurement lookup must not prevent a product operation.
  }

  final result = await dispatch();
  final before = snapshot;
  if (before == null) return result.value;
  try {
    for (final event in operation.confirmedEvents(result.signals)) {
      final controller = readMeasurement?.call();
      if (controller == null ||
          !identical(controller, before.controller) ||
          currentActor() != before.actor ||
          controller.ownerId != before.actor ||
          controller.namespace != before.namespace ||
          operation._consentRevision(controller) != before.revision ||
          !controller.analyticsConsentCurrent) {
        break;
      }
      if (event == FirebaseProductAnalytics.adopterFirstManualMessage) {
        controller.scoreConfirmedAdopterMessage();
      }
      await controller.event(event);
    }
  } catch (_) {
    // An accepted product write must never become a failed write due to analytics.
  }
  return result.value;
}

/// A missing additive RPC is the only safe reason to call its legacy contract.
/// Both requests retain the actor checked by the attribution/session barrier.
/// An optional primary transport receives that same actor and token, and must
/// preserve the primary envelope before this helper reports confirmed signals.
Future<({Object? value, bool confirmed})> confirmedValueRpc(
  SupabaseClient client, {
  required String primary,
  required String legacy,
  required Map<String, dynamic> params,
  Map<String, dynamic>? legacyParams,
  PrepareAttributableAction? beforeAttributableAction,
  Future<Object?> Function(String owner, String accessToken)? dispatchPrimary,
}) async {
  final actor = client.auth.currentSession?.user.id;
  final token = await attributionActionToken(client, beforeAttributableAction);
  try {
    if (actor == null || client.auth.currentSession?.user.id != actor) {
      throw StateError('La sesión cambió. Vuelve a intentarlo.');
    }
    final value = dispatchPrimary == null
        ? await client
              .rpc(primary, params: params)
              .setHeader('Authorization', 'Bearer $token')
        : await dispatchPrimary(actor, token);
    return (value: value, confirmed: true);
  } on PostgrestException catch (error) {
    if (error.code != 'PGRST202') rethrow;
    if (client.auth.currentSession?.user.id != actor) {
      throw StateError('La sesión cambió. Vuelve a intentarlo.');
    }
    final value = await client
        .rpc(legacy, params: legacyParams ?? params)
        .setHeader('Authorization', 'Bearer $token');
    return (value: value, confirmed: false);
  }
}
