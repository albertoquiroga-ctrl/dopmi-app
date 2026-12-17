import 'package:dopmi_mobile/core/confirmed_value_analytics.dart';
import 'package:dopmi_mobile/core/ios_ad_measurement_notice.dart';
import 'package:dopmi_mobile/core/ios_aggregate_measurement.dart';
import 'package:dopmi_mobile/core/measurement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'measurement_test.dart' show AnalyticsSpy, DiagnosticsSpy;
import 'usage_analytics_choice_test.dart' show ChoiceStore;

class _Conversions implements IosAggregateMeasurement {
  final events = <String>[];
  bool unavailable = false;
  @override
  bool get available => true;

  @override
  void record(String event) {
    if (unavailable) throw StateError('offline');
    events.add(event);
  }

  @override
  void cancel() => events.add('cancel');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MeasurementController controller;
  late _Conversions conversions;
  const first = 'adopter_first_manual_message';

  Future<int> send(List<String> signals, {Future<void> Function()? during}) =>
      confirmedValueAction(
        currentActor: () => 'a',
        readMeasurement: () => controller,
        operation: ConfirmedValueOperation.reply,
        dispatch: () async {
          await during?.call();
          return ConfirmedValueResult(1, signals: signals);
        },
      );

  late ChoiceStore store;
  setUp(() async {
    store = ChoiceStore();
    SharedPreferences.setMockInitialValues({});
    conversions = _Conversions();
    controller = MeasurementController(
      await SharedPreferences.getInstance(),
      'test',
      AnalyticsSpy(),
      DiagnosticsSpy(),
      analyticsChoices: store,
      iosConversions: conversions,
    );
    addTearDown(controller.dispose);
    await controller.prepareStartup();
    await controller.owner('a');
    conversions.events.clear();
  });

  test(
    'restored Analytics cannot override a missing or refused iOS choice',
    () async {
      await store.save('a', true, 0);
      await controller.owner('a', refresh: true);
      expect(controller.analyticsConsentCurrent, isTrue);
      await send([first]);
      expect(conversions.events, everyElement('cancel'));
      await controller.preferences.setBool(iosAggregateChoiceKey, false);
      await controller.owner('a', refresh: true);
      await send([first]);
      expect(conversions.events, everyElement('cancel'));
      expect(controller.prepareIosSubmission(), isNull);
    },
  );

  test(
    'a local choice follows one account through a refresh, never another',
    () async {
      await controller.owner(null);
      await controller.preferences.setBool(iosAggregateChoiceKey, true);
      await store.save('a', true, 0);
      await controller.owner('a');
      await send([first]);
      expect(conversions.events.last, first);
      conversions.events.clear();
      await controller.owner('a', refresh: true);
      expect(conversions.events, isNot(contains('cancel')));
      await controller.owner('b');
      conversions.events.clear();
      await confirmedValueAction(
        currentActor: () => 'b',
        readMeasurement: () => controller,
        operation: ConfirmedValueOperation.reply,
        dispatch: () async => const ConfirmedValueResult(1, signals: [first]),
      );
      expect(conversions.events, isEmpty);
    },
  );

  test(
    'only an eligible server-confirmed first manual message scores',
    () async {
      await send([first]);
      expect(conversions.events, isNot(contains(first)));
      await controller.setAnalytics(true);
      expect(conversions.events.last, 'first_open');
      conversions.events.clear();
      await send([]);
      await send(['adoption_contact_created']);
      await send(['adopter_first_reply']);
      await send(['rescuer_first_reply']);
      await send([first, 'unexpected']);
      await controller.event(first);
      expect(conversions.events, isEmpty);
      await send([first, 'adopter_first_reply']);
      expect(conversions.events, [first]);
      conversions.unavailable = true;
      expect(await send([first]), 1);
    },
  );

  test(
    'withdrawal, account switch and late consent drop pending facts',
    () async {
      expect(controller.prepareIosSubmission(), isNull);
      await send([first], during: () => controller.setAnalytics(true));
      final submit = controller.prepareIosSubmission()!;
      submit();
      expect(conversions.events.last, 'publication_submitted');
      conversions.events.clear();
      await send([first], during: () => controller.setAnalytics(false));
      submit();
      expect(conversions.events, everyElement('cancel'));
      expect(conversions.events, isNotEmpty);
      await controller.setAnalytics(true);
      final another = controller.prepareIosSubmission()!;
      await controller.owner('b');
      conversions.events.clear();
      another();
      expect(conversions.events, isEmpty);
    },
  );
}
