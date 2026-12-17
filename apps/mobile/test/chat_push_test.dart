import 'package:dopmi_mobile/features/communication/chat_push.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = '0d28d9e7-3662-4cb9-b962-78e14d9c945a';

  test('uses only the opaque ID of a chat push', () {
    expect(chatPushNotificationId({'kind': 'chat', 'notification_id': id}), id);
    expect(
      chatPushNotificationId({'kind': 'review', 'notification_id': id}),
      isNull,
    );
    expect(
      chatPushNotificationId({
        'kind': 'chat',
        'notification_id': '/messages/$id',
      }),
      isNull,
    );
    expect(
      chatPushNotificationId({'kind': 'chat', 'notification_id': '$id\n'}),
      isNull,
    );
    expect(chatPushNotificationId({'kind': 'chat', 'thread_id': id}), isNull);
  });
}
