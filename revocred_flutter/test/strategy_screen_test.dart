import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/shared/widgets/card_terms_sections.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/logic/playbook.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:revocred_flutter/core/models/app_models.dart';

import 'support/dropdowns.dart';

class _RefusingRepository extends MockAppRepository {
  @override
  Future<void> addCard(String cardId) async =>
      throw StateError('No connection.');
}

void main() {
  testWidgets('"I got this card" says so when it could not be saved', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: _RefusingRepository(),
        preferences: await SharedPreferences.getInstance(),
      ),
    );
    appRouter.go('/strategy');
    await tester.pumpAndSettle();
    final got = find.byKey(const ValueKey('strategy-got-freedom-flex'));
    await tester.ensureVisible(got);
    await tester.tap(got);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(got, findsOneWidget);
  });

  testWidgets('"I got this card" adds the next card and ticks it off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    appRouter.go('/strategy');
    await tester.pumpAndSettle();
    expect(find.text('1 of 3 in place'), findsOneWidget);

    final got = find.byKey(const ValueKey('strategy-got-freedom-flex'));
    await tester.ensureVisible(got);
    await tester.tap(got);
    await tester.pumpAndSettle();

    expect(find.text('2 of 3 in place'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('strategy-got-freedom-flex')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('strategy prioritizes next action and supports exploration', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'app_theme_variant': 'decisionFlow',
    });
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    // The full roadmap lives in the shareable report.
    appRouter.go('/strategy-report');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('strategy-summary')), findsOneWidget);
    expect(find.byKey(const ValueKey('strategy-next-action')), findsOneWidget);
    expect(find.byKey(const ValueKey('strategy-timeline')), findsOneWidget);
    expect(find.text('Freedom Flex'), findsWidgets);
    expect(find.textContaining('Consider next: Freedom Flex'), findsOneWidget);
    expect(find.text('1 OF 3 CARDS IN PLACE'), findsOneWidget);
    expect(find.text('CARD 1: IN YOUR WALLET'), findsOneWidget);
    expect(find.text('CARD 2: RECOMMENDED NEXT'), findsOneWidget);
    expect(
      find.text('Apply 4+ months after opening Freedom Unlimited'),
      findsWidgets,
    );
    expect(find.byKey(const ValueKey('strategy-category-guide')), findsNothing);
    await toggleDropdown(tester, 'report-section-categories');
    expect(
      find.byKey(const ValueKey('strategy-category-guide')),
      findsOneWidget,
    );
    expect(find.text('Freedom Unlimited'), findsWidgets);
    expect(find.textContaining('No new card currently improves'), findsNothing);
    expect(tester.takeException(), isNull);

    // The Strategy tab is a checklist that leads with the next card.
    appRouter.go('/strategy');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('strategy-checklist')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('strategy-next-card')),
        matching: find.text('Freedom Flex'),
      ),
      findsOneWidget,
    );
    expect(find.text('1 of 3 in place'), findsOneWidget);
    expect(find.byKey(const ValueKey('strategy-spacing-rule')), findsOneWidget);
    expect(find.text('Nearby strategies'), findsNothing);

    final details = find.byKey(const ValueKey('strategy-slot-freedom-flex'));
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.text('Card details'), findsOneWidget);
    expect(find.text('TOP REWARDS'), findsOneWidget);
    // The shared sections, so credits match every other card view.
    expect(find.byType(CardTermsSections), findsOneWidget);

    await tester.tap(find.byTooltip('Close card details'));
    await tester.pumpAndSettle();

    final search = find.byKey(const ValueKey('card-search-field'));
    await tester.ensureVisible(search);
    await tester.enterText(search, 'citi');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('search-result-citi-strata')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('strategy-clear-search')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('search-result-citi-strata')),
      findsNothing,
    );

    final freedomComparison = find.byKey(
      const ValueKey('strategy-comparison-freedom-flex'),
    );
    final sapphireComparison = find.byKey(
      const ValueKey('strategy-comparison-sapphire-preferred'),
    );
    await tester.ensureVisible(freedomComparison);
    expect(freedomComparison, findsOneWidget);
    expect(sapphireComparison, findsOneWidget);
    expect(
      tester.getTopLeft(freedomComparison).dy,
      lessThan(tester.getTopLeft(sapphireComparison).dy),
    );

    appRouter.go('/home');
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Next: Freedom Flex',
        findRichText: true,
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('strategy shows an owned substitute without recommending one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final base = createDemoAppData();
    final discover = demoCatalog
        .firstWhere((card) => card.id == 'discover-it')
        .copyWith(isActive: true);
    final data = base.copyWith(
      wallet: [...base.wallet, discover],
      playbook: const PlaybookAssignment(
        code: 'S16',
        title: 'Travel: hotels',
        ecosystem: 'Chase',
        steps: [
          PlaybookStep(
            name: 'Freedom Unlimited',
            use: 'Everyday catch-all',
            status: 'have',
            coveredBy: 'Freedom Unlimited',
            position: 1,
          ),
          PlaybookStep(
            name: 'Freedom Flex',
            use: 'Rotating categories',
            status: 'have',
            coveredBy: 'Discover it Cash Back',
            note:
                'Keep your Discover it Cash Back; it covers the Freedom Flex role in this strategy.',
            position: 2,
          ),
          PlaybookStep(
            name: 'Sapphire Reserve',
            use: 'Premium Chase travel card for flights and hotels.',
            status: 'next',
            position: 3,
          ),
        ],
        unused: [],
        alternatives: [],
      ),
    );

    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(initialData: data),
        preferences: preferences,
      ),
    );
    appRouter.go('/strategy-report');
    await tester.pumpAndSettle();

    expect(find.text('2 OF 3 CARDS IN PLACE'), findsOneWidget);
    expect(find.text('CARD 2: YOUR CARD DOES THIS JOB'), findsOneWidget);
    await toggleDropdown(tester, 'strategy-roadmap-card-2');
    expect(find.text('Discover it Cash Back'), findsWidgets);
    expect(
      find.text(
        'Keep this card for the Freedom Flex role. No replacement application is needed.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Consider next: Sapphire Reserve'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'beginner roadmap shows the Chase pre-step and flags credit steps',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final base = createDemoAppData();
      final reserve = CreditCard.fromApiJson({
        'id': '20000000-0000-4000-8000-000000000012',
        'issuer': 'Chase',
        'network': 'Visa',
        'name': 'Sapphire Reserve',
        'annual_fee_cents': 79500,
        'best_use': 'Premium travel.',
        'reward_rates': {'other': 1},
        'benefits': const <String>[],
        'minimum_credit_tier': 'excellent',
      });
      final data = base.copyWith(
        wallet: const [],
        catalog: [reserve],
        strategyPlan: StrategyPlan.maybeForCode('S12'),
        playbook: buildPlaybook(code: 'S12', walletNames: const []),
      );

      await tester.pumpWidget(
        RevoCredBootstrap(
          config: const AppConfig(useMocks: true),
          repository: MockAppRepository(initialData: data),
          preferences: preferences,
        ),
      );
      appRouter.go('/strategy-report');
      await tester.pumpAndSettle();

      // The credit requirement shows before the card is opened.
      expect(find.text('Needs excellent credit'), findsOneWidget);
      await tester.ensureVisible(find.text('Needs excellent credit'));
      await tester.tap(find.text('Needs excellent credit'));
      await tester.pumpAndSettle();
      await toggleDropdown(tester, 'report-section-method');
      expect(
        find.textContaining(
          'Apply in this order, one card at a time',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('strategy-pre-step')), findsOneWidget);
      expect(find.text('Open a Chase checking account first'), findsOneWidget);
      expect(find.text('BEFORE CARD 1'), findsOneWidget);
      expect(find.text('CARD 1: RECOMMENDED NEXT'), findsOneWidget);
      expect(
        find.textContaining('usually needs excellent credit'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      appRouter.go('/strategy');
      await tester.pumpAndSettle();
      expect(find.textContaining('BEFORE YOUR FIRST CARD'), findsOneWidget);
      expect(find.text('Open a Chase checking account first'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
