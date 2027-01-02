import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/logic/strategy_report_copy.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/features/strategy/presentation/strategy_roadmap_view.dart';

import 'support/dropdowns.dart';

void main() {
  test(
    'report value disclosure distinguishes modeled and unavailable benefits',
    () {
      final base = createDemoAppData();
      final modeled = AppData(
        profile: base.profile,
        wallet: base.wallet,
        catalog: base.catalog,
        roadmap: base.roadmap,
        messages: base.messages,
        quickPrompts: base.quickPrompts,
        pointsValue: base.pointsValue,
        projectedYearlyValue: base.projectedYearlyValue,
        ongoingValue: const OngoingValue(),
      );
      expect(strategyValueExplanation(modeled), contains('70%'));
      expect(
        strategyValueExplanation(modeled),
        contains('anniversary rewards - annual fees'),
      );
      expect(
        strategyValueExplanation(modeled),
        contains('Excludes welcome bonuses'),
      );
      expect(
        strategyValueExplanation(modeled),
        isNot(contains('excludes bonuses and conditional credits')),
      );
    },
  );
  testWidgets(
    'actual report explains roles, eligibility and ongoing value once',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.decisionFlow,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StrategyRoadmapView(data: createDemoAppData()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The short version leads; the fine print waits in its dropdown.
      expect(
        find.text('Estimated yearly value of your current cards'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Your strategy is a card ladder'),
        findsNothing,
      );
      await toggleDropdown(tester, 'report-section-method');
      expect(
        find.textContaining('Your strategy is a card ladder'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Space applications at least 4 months apart'),
        findsOneWidget,
      );
      expect(find.textContaining('Not guaranteed.'), findsOneWidget);
      expect(find.text('Current annual net rewards'), findsNothing);
      expect(
        find.textContaining('excludes bonuses and conditional credits'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
