import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  _topCardsTests();
  testWidgets(
    'Rent shows the owned base-rate card with a small eligibility note',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final double = CreditCard.fromApiJson({
        'id': 'double',
        'name': 'Double Cash',
        'issuer': 'Citi',
        'reward_rates': {'other': 2},
        'rewards_type': 'cash_back',
      }, isActive: true);
      final discover = CreditCard.fromApiJson({
        'id': 'discover',
        'name': 'Discover it Cash Back',
        'issuer': 'Discover',
        'reward_rates': {'other': 1},
        'rewards_type': 'cash_back',
      }, isActive: true);
      Map<String, dynamic> option(String id, String name, int rate) => {
        'card_id': id,
        'card_name': name,
        'rate': rate,
        'earn_label': '$rate% cash back',
        'reason': 'Rent must qualify as a purchase. Check payment fees first.',
        'conditions': [
          'Cash advances and ineligible payments do not earn purchase rewards.',
        ],
      };
      final guide = PurchaseGuide.fromJson({
        'categories': [
          {
            'id': 'rent',
            'label': 'Rent',
            'options': [],
            'tied': true,
            'fallback_options': [
              option('removed-a', 'Removed card A', 99),
              option('removed-b', 'Removed card B', 99),
              option('double', 'Double Cash', 2),
              option('discover', 'Discover it Cash Back', 1),
            ],
          },
        ],
      });
      final data = createDemoAppData().copyWith(
        wallet: [double, discover],
        purchaseGuide: guide,
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      appRouter.go('/home');
      await tester.pumpWidget(
        RevoCredBootstrap(
          config: const AppConfig(useMocks: true),
          repository: MockAppRepository(initialData: data),
          preferences: prefs,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('decision-more-categories')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('decision-more-category-rent')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.byKey(const ValueKey('decision-card-double')),
        findsOneWidget,
      );
      expect(find.text('Best everyday rate for Rent'), findsOneWidget);
      expect(find.text('2% cash back before fees · Rent'), findsOneWidget);
      expect(
        find.text('Rent must qualify as a purchase. Check payment fees first.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.text(
                'Rent must qualify as a purchase. Check payment fees first.',
              ),
            )
            .maxLines,
        4,
        reason: 'Do not inherit a single-line ellipsis for the rent warning.',
      );
      expect(find.textContaining('has a known rate'), findsNothing);
      expect(find.textContaining('Cash advances'), findsNothing);
      expect(find.textContaining('Removed card'), findsNothing);
      final why = find.text('Why this card?');
      await tester.ensureVisible(why);
      await tester.tap(why);
      await tester.pumpAndSettle();
      expect(find.textContaining('Cash advances'), findsOneWidget);
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      await _openComparison(tester);
      expect(find.text('EVERYDAY RATES, BEFORE FEES'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('category-recommendations-list')),
          matching: find.text('Double Cash'),
        ),
        findsOneWidget,
      );
      expect(find.text('1. Double Cash'), findsNothing);
      expect(find.textContaining('has a known rate'), findsNothing);
      expect(find.textContaining('Removed card'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('category taps update Use now without opening comparison', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appRouter.go('/home');
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: prefs,
      ),
    );
    await tester.pumpAndSettle();
    // Demo wallet: Amex Gold, Venture X, Freedom Unlimited. Gas, online
    // shopping and general travel only earn a base rate there.
    for (final (id, result) in [
      ('groceries', 'Best in your wallet for Groceries'),
      ('gas', 'Your best everyday rate'),
      ('online-shopping', 'Your best everyday rate'),
      ('dining', 'Best in your wallet for Dining'),
      ('travel', 'Your best everyday rate'),
    ]) {
      await tester.tap(find.byKey(ValueKey('decision-category-$id')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(result), findsOneWidget);
      expect(find.textContaining('known for'), findsNothing);
      expect(
        find.byKey(const ValueKey('decision-recommended-card')),
        findsOneWidget,
      );
    }
    await _openComparison(tester);
    expect(find.text('Your cards for Travel'), findsOneWidget);
    expect(find.text('How are you booking?'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cap eligibility is scoped to the selected purchase category', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appRouter.go('/home');
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: prefs,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('decision-category-groceries')));
    await tester.pumpAndSettle();
    await _openComparison(tester);
    await tester.tap(find.byKey(const ValueKey('purchase-caps-available')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('decision-category-dining')),
    );
    await tester.tap(find.byKey(const ValueKey('decision-category-dining')));
    await tester.pumpAndSettle();
    await _openComparison(tester);
    expect(
      find.text('1. Amex Gold'),
      findsOneWidget,
      reason:
          'Exhausting the grocery cap must not exhaust the separate dining cap.',
    );
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('purchase-caps-available')),
          )
          .value,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home uses server wallet ranking and category earn label, never global best multiplier',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      CreditCard card(String id, String name, Map<String, num> rates) =>
          CreditCard.fromApiJson({
            'id': id,
            'name': name,
            'issuer': 'Test',
            'reward_rates': rates,
          }, isActive: true);
      final gold = card('gold', 'Amex Gold', {'other': 1, 'dining': 4});
      final quick = card('quick', 'Quicksilver', {'other': 1.5});
      final unowned = card('unowned', 'Not owned 99x', {'other': 99});
      final guide = PurchaseGuide.fromJson({
        'categories': [
          {
            'id': 'dining',
            'label': 'Dining',
            'options': [
              {
                'card_id': 'gold',
                'card_name': 'Amex Gold',
                'rate': 4,
                'earn_label': '4x eligible dining',
                'reason': 'Eligible restaurants',
                'conditions': [],
              },
              {
                'card_id': 'quick',
                'card_name': 'Quicksilver',
                'rate': 1.5,
                'earn_label': '1.5% cash back',
                'reason': 'Base rate',
                'conditions': [],
              },
            ],
          },
          {
            'id': 'online-shopping',
            'label': 'Online shopping',
            'options': [
              {
                'card_id': 'quick',
                'card_name': 'Quicksilver',
                'rate': 1.5,
                'earn_label': '1.5% cash back',
                'reason': 'Base rate for this purchase',
                'conditions': [],
              },
              {
                'card_id': 'gold',
                'card_name': 'Amex Gold',
                'rate': 1,
                'earn_label': '1x other purchases',
                'reason': 'Base rate',
                'conditions': [],
              },
            ],
          },
        ],
        'settings': {'travel_mode': 'general', 'caps_available': true},
      });
      final data = createDemoAppData().copyWith(
        wallet: [gold, quick],
        catalog: [gold, quick, unowned],
        purchaseGuide: guide,
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      appRouter.go('/home');
      await tester.pumpWidget(
        RevoCredBootstrap(
          config: const AppConfig(useMocks: true),
          repository: MockAppRepository(initialData: data),
          preferences: prefs,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('decision-category-online-shopping')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byKey(const ValueKey('decision-card-quick')), findsOneWidget);
      await _openComparison(tester);
      final first = find.byKey(const ValueKey('category-card-quick'));
      final second = find.byKey(const ValueKey('category-card-gold'));
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(
        tester.getTopLeft(first).dy,
        lessThan(tester.getTopLeft(second).dy),
      );
      expect(find.byKey(const ValueKey('category-card-unowned')), findsNothing);
      expect(find.text('Apply on Test'), findsNothing);
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('decision-card-quick')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('decision-purchase-summary')),
          matching: find.text('1.5% cash back · Online shopping'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _mountDemo(WidgetTester tester, {AppData? data}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  appRouter.go('/home');
  await tester.pumpWidget(
    RevoCredBootstrap(
      config: const AppConfig(useMocks: true),
      repository: MockAppRepository(initialData: data),
      preferences: prefs,
    ),
  );
  await tester.pumpAndSettle();
}

void _topCardsTests() {
  testWidgets('Travel booking type re-ranks Use now from the server guide', (
    tester,
  ) async {
    _phone(tester);
    await _mountDemo(tester);
    await tester.tap(find.byKey(const ValueKey('decision-category-travel')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('decision-card-venture-x')),
      findsOneWidget,
    );
    expect(find.text('Your best everyday rate'), findsOneWidget);
    expect(find.text('2x demo rate, everyday rate · Travel'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('decision-travel-mode-flights-direct')),
    );
    await tester.pumpAndSettle();
    // Amex Gold earns 3x on flights booked directly with the airline.
    expect(
      find.byKey(const ValueKey('decision-card-amex-gold')),
      findsOneWidget,
    );
    expect(find.text('Best in your wallet for Travel'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('decision-category-dining')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('decision-travel-booking')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Top cards section follows the category table', (tester) async {
    _phone(tester);
    await _mountDemo(tester);
    final section = find.byKey(const ValueKey('home-category-top-cards'));
    expect(find.text('Top cards for Dining'), findsOneWidget);
    for (final name in [
      'Amex Gold',
      'Freedom Flex',
      'Strata Premier',
      'Savor',
    ]) {
      expect(
        find.descendant(of: section, matching: find.text(name)),
        findsOneWidget,
        reason: name,
      );
    }
    expect(
      find.byKey(const ValueKey('home-top-card-owned-amex-gold')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-top-card-owned-freedom-flex')),
      findsNothing,
    );
    // Mock mode has no offers, so no Apply button is invented.
    expect(find.textContaining('home-top-card-apply'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Apply'), findsNothing);

    // Categories without a table row show no empty section.
    await tester.tap(find.byKey(const ValueKey('decision-category-transit')));
    await tester.pumpAndSettle();
    expect(section, findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('decision-category-online-shopping')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: section, matching: find.text('Blue Cash Everyday')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('decision-category-gas')));
    await tester.pumpAndSettle();
    expect(find.text('Top cards for Gas'), findsOneWidget);
    expect(
      find.descendant(of: section, matching: find.text('Sapphire Preferred')),
      findsOneWidget,
    );

    // Rent maps to the Housing row; Streaming to Streaming.
    await tester.tap(find.byKey(const ValueKey('decision-more-categories')));
    await tester.pumpAndSettle();
    expect(find.text('Home improvement'), findsNothing);
    expect(find.text('Office supplies'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('decision-more-category-rent')));
    await tester.pumpAndSettle();
    expect(find.text('Top cards for Rent'), findsOneWidget);
    expect(
      find.descendant(of: section, matching: find.text('Bilt Blue')),
      findsOneWidget,
    );

    // Tapping a row opens that card's details.
    await tester.tap(find.byKey(const ValueKey('decision-category-dining')));
    await tester.pumpAndSettle();
    final flex = find.byKey(const ValueKey('home-top-card-freedom-flex'));
    await tester.ensureVisible(flex);
    await tester.tap(flex);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Card details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openComparison(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('decision-comparison-options'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}
