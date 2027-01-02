import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/features/education/presentation/cheat_sheet_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final route in ['/strategy', '/profile']) {
    testWidgets('$route opens the cheat sheet and back returns', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      appRouter.go(route);
      await tester.pumpWidget(
        RevoCredBootstrap(
          config: const AppConfig(useMocks: true),
          repository: MockAppRepository(),
          preferences: preferences,
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('cheat-sheet-entry'));
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cheat-sheet')), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cheat-sheet')), findsNothing);
      expect(entry, findsOneWidget);
    });
  }

  testWidgets('has every section and fits small screens with large text', (
    tester,
  ) async {
    for (final (theme, scale) in [
      (AppTheme.decisionFlow, 1.0),
      (AppTheme.decisionFlowDark, 1.6),
    ]) {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(theme: theme, home: const CheatSheetScreen()),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final text in [
        'Credit Card Cheat Sheet',
        'When to use your credit card',
        'How to use your credit card',
        'Maximizing your credit cards',
        'Avoid these common mistakes',
        'Keep your credit utilization below 20%.',
        'Never settle for the minimum payment.',
        'Don’t spend more. Earn more from what you already spend.',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.byIcon(Icons.cancel_outlined), findsNWidgets(5));
    }
  });
}
