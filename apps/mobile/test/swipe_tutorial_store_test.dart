import 'package:dopmi_mobile/core/config.dart';
import 'package:dopmi_mobile/features/adoption/swipe_tutorial_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const config = AppConfig(
    url: 'https://example.test',
    key: 'test',
    redirect: 'test',
  );
  test(
    'seen survives restart without completion; TEST reset clears both',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final first = SwipeTutorialStore(prefs);
      expect(first.seen, isFalse);
      await first.markSeen();
      await prefs.reload();
      final next = SwipeTutorialStore(prefs);
      expect(next.seen, isTrue);
      expect(next.done, isFalse);
      await next.setDone(true);
      expect(next.done, isTrue);
      await next.setDone(false);
      await prefs.reload();
      expect(first.seen, isFalse);
      expect(first.done, isFalse);
    },
  );

  test(
    'upgrades a local completion once, never restores after TEST reset',
    () async {
      SharedPreferences.setMockInitialValues({
        swipeTutorialPreferenceKey(config, 'a'): 'bad',
        swipeTutorialPreferenceKey(config, 'b'):
            '{"completed":true,"pending":true}',
      });
      final prefs = await SharedPreferences.getInstance();
      final first = SwipeTutorialStore(prefs, config: config);
      expect(first.done, isTrue);
      expect(first.seen, isTrue);
      await Future<void>.delayed(Duration.zero);
      await first.setDone(false);
      expect(SwipeTutorialStore(prefs, config: config).seen, isFalse);
    },
  );

  test('malformed and unrelated receipts do not skip a first view', () async {
    SharedPreferences.setMockInitialValues({
      swipeTutorialPreferenceKey(config, 'a'): '{"completed":false}',
      swipeTutorialPreferenceKey(config, 'b'): true,
      'dopmi.swipe_tutorial_v1.production:elsewhere:user': '{"completed":true}',
    });
    final prefs = await SharedPreferences.getInstance();
    expect(SwipeTutorialStore(prefs, config: config).seen, isFalse);
  });
}
