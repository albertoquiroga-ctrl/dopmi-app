import 'package:dopmi_mobile/features/identity/auth_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> acceptAccessTerms(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final row = find.byType(AuthConsentRow);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  final box = find.descendant(of: row, matching: find.byType(Checkbox));
  await tester.tapAt(tester.getCenter(box));
  await tester.pumpAndSettle();
  expect(tester.widget<AuthConsentRow>(row).value, isTrue);
}
