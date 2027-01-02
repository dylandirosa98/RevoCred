import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens (or closes) the dropdown with [key], scrolling to it first.
Future<void> toggleDropdown(WidgetTester tester, String key) async {
  final header = find
      .descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(ListTile),
      )
      .first;
  await tester.ensureVisible(header);
  await tester.pumpAndSettle();
  await tester.tap(header);
  await tester.pumpAndSettle();
}
