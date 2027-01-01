import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/features/home/presentation/home_strategy_panel.dart';
import 'package:revocred_flutter/features/onboarding/presentation/questionnaire_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(WidgetTester tester, {AppData? data}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    RevoCredBootstrap(
      config: const AppConfig(useMocks: true),
      repository: MockAppRepository(initialData: data),
      preferences: preferences,
    ),
  );
  appRouter.go('/home');
  await tester.pumpAndSettle();
}

/// A signed-in member who skipped the questionnaire: no strategy plan.
AppData _noStrategyData() => AppData.fromApiJson(
  {
    'catalog': [
      {'id': 'gold', 'name': 'Amex Gold', 'issuer': 'American Express'},
    ],
    'wallet': [
      {
        'id': 'wallet-gold',
        'status': 'active',
        'card': {
          'id': 'gold',
          'name': 'Amex Gold',
          'issuer': 'American Express',
        },
      },
    ],
  },
  messages: const [],
  email: 'member@example.test',
);

void main() {
  testWidgets('Home strategy panel shows the plan and opens Strategy', (
    tester,
  ) async {
    await _pumpApp(tester);
    final data = createDemoAppData();
    final plan = data.strategyPlan!;

    final panel = find.byKey(const ValueKey('home-strategy'));
    await tester.ensureVisible(panel);
    expect(panel, findsOneWidget);
    expect(find.text('YOUR STRATEGY'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('home-strategy-title')))
          .data,
      plan.title,
    );
    expect(
      find.descendant(of: panel, matching: find.text('1 of 3 in place')),
      findsOneWidget,
    );
    final next = tester.widget<Text>(
      find.byKey(const ValueKey('home-strategy-next')),
    );
    expect(
      next.textSpan!.toPlainText(),
      'Next: Freedom Flex · Apply 4+ months after opening Freedom Unlimited',
    );
    // Quiet: no Apply button and no internal ladder code.
    expect(
      find.descendant(of: panel, matching: find.byType(FilledButton)),
      findsNothing,
    );
    expect(
      find.descendant(of: panel, matching: find.textContaining('Apply for')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: panel,
        matching: find.textContaining(plan.code, findRichText: true),
      ),
      findsNothing,
    );
    // The dark "Next best move" banner it replaces is gone.
    expect(find.text('NEXT BEST MOVE', skipOffstage: false), findsNothing);

    // Placement: after the category decision area, before the wallet metrics.
    final compare = find.byKey(const ValueKey('decision-comparison-options'));
    expect(
      tester.getTopLeft(panel).dy,
      greaterThan(tester.getTopLeft(compare).dy),
    );
    final score = find.text('Wallet score');
    await tester.ensureVisible(score);
    expect(tester.getTopLeft(panel).dy, lessThan(tester.getTopLeft(score).dy));

    await tester.ensureVisible(
      find.byKey(const ValueKey('home-strategy-view')),
    );
    await tester.tap(find.byKey(const ValueKey('home-strategy-view')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('strategy-checklist')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tapping the panel body also opens Strategy.
    appRouter.go('/home');
    await tester.pumpAndSettle();
    final body = find.byKey(const ValueKey('home-strategy-panel'));
    await tester.ensureVisible(body);
    await tester.tap(body);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('strategy-checklist')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home invites members without a strategy to build one', (
    tester,
  ) async {
    await _pumpApp(tester, data: _noStrategyData());

    final panel = find.byKey(const ValueKey('home-strategy'));
    await tester.ensureVisible(panel);
    expect(find.byKey(const ValueKey('home-strategy-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-strategy-view')), findsNothing);
    expect(find.byKey(const ValueKey('home-strategy-progress')), findsNothing);

    final build = find.byKey(const ValueKey('home-strategy-build'));
    await tester.ensureVisible(build);
    await tester.tap(build);
    await tester.pumpAndSettle();
    expect(find.byType(QuestionnaireScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('summary counts match the Strategy checklist and handle no plan', () {
    final data = createDemoAppData();
    final summary = HomeStrategySummary.fromData(data)!;
    expect(summary.done, 1);
    expect(summary.needed, 3);
    expect(summary.nextCard, 'Freedom Flex');
    expect(summary.complete, isFalse);
    expect(HomeStrategySummary.fromData(_noStrategyData()), isNull);
  });

  for (final (name, theme) in [
    ('light', AppTheme.decisionFlow),
    ('dark', AppTheme.decisionFlowDark),
  ]) {
    testWidgets('strategy panel fits 320px in $name theme', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const long = HomeStrategySummary(
        title: 'Beginner travel: flights and hotels',
        done: 2,
        needed: 4,
        nextCard: 'Capital One Venture X Rewards Credit Card',
        nextWhen: 'Month 12: 6+ months after Sapphire Preferred',
      );
      for (final summary in const [
        long,
        HomeStrategySummary(title: 'Cash back', done: 3, needed: 3),
        null,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: HomeStrategyPanel(
                    summary: summary,
                    onViewStrategy: () {},
                    onBuildStrategy: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(
        find.text('Every card in your plan is in place.'),
        findsNothing, // last pumped state is the no-strategy prompt
      );
      expect(find.text('Build my strategy'), findsOneWidget);
    });
  }
}
