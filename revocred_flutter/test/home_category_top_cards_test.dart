import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/logic/playbook.dart';
import 'package:revocred_flutter/core/models/affiliate_offer.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/state/affiliate_providers.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/features/home/logic/category_top_cards.dart';
import 'package:revocred_flutter/features/home/presentation/category_top_cards_section.dart';
import 'package:revocred_flutter/features/home/presentation/home_screen.dart';

CreditCard _card(
  String id,
  String name,
  String issuer, {
  Map<String, num> rates = const {},
  String rewardsType = '',
  String bestUse = '',
}) => CreditCard.fromApiJson({
  'id': id,
  'name': name,
  'issuer': issuer,
  'reward_rates': rates,
  'rewards_type': rewardsType,
  'best_use': bestUse,
});

class _Controller extends AppController {
  _Controller(this.initial);
  final AppState initial;
  @override
  AppState build() => initial;
}

void main() {
  group('category table on Home', () {
    test('maps Home categories to table rows and skips the rest', () {
      expect(homeCategoryTableRows, {
        'Dining': 'dining',
        'Groceries': 'groceries',
        'Gas': 'gas',
        'Travel': 'travel',
        'Streaming': 'streaming',
        'Rent': 'housing',
        'Online shopping': 'online_shopping',
        'Entertainment': 'entertainment',
        'Drugstores': 'drugstores',
        'Wholesale clubs': 'wholesale_clubs',
        'Utilities': 'utilities',
        'Phone & internet': 'phone_internet',
        'General purchases': 'other',
      });
      expect(
        categoryTopCards(
          homeCategory: 'Transit',
          guide: categoryGuide,
          wallet: demoCatalog,
          catalog: demoCatalog,
        ),
        isEmpty,
        reason: 'Transit has no table row',
      );
    });

    test('falls back to the bundled table without a playbook', () {
      expect(homeCategoryGuide(null), same(categoryGuide));
      const empty = PlaybookAssignment(
        code: 'S16',
        title: '',
        ecosystem: '',
        steps: [],
        unused: [],
        alternatives: [],
      );
      expect(homeCategoryGuide(empty), same(categoryGuide));
      const fromApi = PlaybookAssignment(
        code: 'S16',
        title: '',
        ecosystem: '',
        steps: [],
        unused: [],
        alternatives: [],
        categoryGuide: [
          CategoryPick(category: 'dining', label: 'Dining', cards: ['Savor']),
        ],
      );
      final merged = homeCategoryGuide(fromApi);
      expect(merged.first.cards, ['Savor'], reason: 'the API row wins');
      expect(
        merged.map((row) => row.category).toSet(),
        categoryGuide.map((row) => row.category).toSet(),
        reason: 'rows an older API lacks come from the bundled table',
      );
    });

    test('resolves exact names and issuer-prefixed names, never substrings '
        'or another issuer', () {
      final strata = _card('strata', 'Strata', 'Citi');
      final premier = _card('premier', 'Strata Premier', 'Citi');
      final c1Platinum = _card('c1-plat', 'Platinum', 'Capital One');
      final amexPlatinum = _card('amex-plat', 'Platinum', 'American Express');
      final citiStrata = _card('citi-strata', 'Citi Strata', 'Citi');
      final delta = _card('delta', 'Delta SkyMiles Gold', 'American Express');
      expect(resolveTableCard('Strata', [premier, strata])?.id, 'strata');
      expect(resolveTableCard('Strata', [premier]), isNull);
      expect(resolveTableCard('Strata', [citiStrata])?.id, 'citi-strata');
      expect(
        resolveTableCard('Platinum', [c1Platinum, amexPlatinum])?.id,
        'amex-plat',
      );
      expect(resolveTableCard('Platinum', [c1Platinum]), isNull);
      expect(resolveTableCard('Amex Gold', [delta]), isNull);
    });

    test('marks owned cards and uses catalog earn rates and best use', () {
      final gold = _card(
        'gold',
        'Amex Gold',
        'American Express',
        rates: {'dining': 4, 'groceries': 4, 'other': 1},
        bestUse: 'Dining and groceries',
      );
      final flex = _card(
        'flex',
        'Freedom Flex',
        'Chase',
        rates: {'dining': 3, 'other': 1},
        rewardsType: 'cash_back',
      );
      final double = _card(
        'double',
        'Double Cash',
        'Citi',
        rates: {'other': 2},
        rewardsType: 'cash_back',
      );
      final dining = categoryTopCards(
        homeCategory: 'Dining',
        guide: categoryGuide,
        wallet: [gold],
        catalog: [gold, flex, double],
      );
      expect(dining.map((item) => item.tableName), [
        'Amex Gold',
        'Freedom Flex',
        'Strata Premier',
        'Savor',
      ]);
      expect(dining[0].owned, isTrue);
      expect(dining[0].earnLabel, '4x on dining');
      expect(dining[0].note, 'Dining and groceries');
      expect(dining[1].owned, isFalse);
      expect(dining[1].card?.id, 'flex');
      expect(dining[1].earnLabel, '3% on dining');
      expect(dining[2].card, isNull, reason: 'not in this catalog');
      final other = categoryTopCards(
        homeCategory: 'General purchases',
        guide: categoryGuide,
        wallet: const [],
        catalog: [double],
      );
      expect(other.first.earnLabel, '2% on everything');
      final entertainment = categoryTopCards(
        homeCategory: 'Entertainment',
        guide: categoryGuide,
        wallet: const [],
        catalog: [flex, double],
      );
      expect(entertainment.map((item) => item.tableName), [
        'SavorOne',
        'Freedom Flex',
        'Double Cash',
      ]);
      expect(entertainment[1].earnLabel, isEmpty);
      expect(entertainment[1].note, startsWith('Rotating 5% category'));
      expect(entertainment[2].earnLabel, '2% on everything');
      // A bonus no better than the card's base rate is not shown as one.
      final gas = categoryTopCards(
        homeCategory: 'Gas',
        guide: const [
          CategoryPick(category: 'gas', label: 'Gas', cards: ['Double Cash']),
        ],
        wallet: const [],
        catalog: [double],
      );
      expect(gas.single.earnLabel, isEmpty);
    });

    test('the bundled table mirrors strategy.CategoryTable in matrix.go', () {
      final file = File('../revocred-api/internal/strategy/matrix.go');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'run from revocred_flutter/ in the monorepo',
      );
      final source = file.readAsStringSync();
      final constants = {
        for (final match in RegExp(
          r'const (\w+) = "([^"]+)"',
        ).allMatches(source))
          match.group(1)!: match.group(2)!,
      };
      final table = source.substring(
        source.indexOf('var categoryTable'),
        source.indexOf('func CategoryTable'),
      );
      final rows = RegExp(
        r'\{Category: "(\w+)", Label: "([^"]+)", Cards: \[\]string\{([^}]*)\}\}',
      ).allMatches(table).toList();
      expect(rows, isNotEmpty);
      String line(String id, String label, List<String> cards) =>
          '$id | $label | ${cards.join(', ')}';
      final goTable = [
        for (final row in rows)
          line(row.group(1)!, row.group(2)!, [
            for (final item in row.group(3)!.split(','))
              if (item.trim().isNotEmpty)
                item.trim().startsWith('"')
                    ? item.trim().replaceAll('"', '')
                    : constants[item.trim()]!,
          ]),
      ];
      expect([
        for (final row in categoryGuide)
          line(row.category, row.label, row.cards),
      ], goTable);
      for (final row in homeCategoryTableRows.values) {
        expect(
          goTable.any((item) => item.startsWith('$row | ')),
          isTrue,
          reason: 'Home maps to a table row ($row) the API does not have',
        );
      }
    });
  });

  group('Use now label', () {
    test('says the pick is the best in the wallet, or only a base rate', () {
      String label({
        bool fallback = false,
        bool tied = false,
        bool base = false,
      }) => useNowLabel(
        category: 'Travel',
        fallback: fallback,
        tied: tied,
        baseRate: base,
      );
      expect(label(), 'Best in your wallet for Travel');
      expect(label(tied: true), 'Tied best in your wallet for Travel');
      expect(label(base: true), 'Your best option: base rate');
      expect(
        label(base: true, tied: true),
        'Tied base rates: no Travel bonus in your wallet',
      );
      expect(label(fallback: true, base: true), 'Base-rate option for Travel');
      expect(
        label(fallback: true, tied: true),
        'Tied base-rate options for Travel',
      );
      for (final text in [label(), label(base: true), label(tied: true)]) {
        expect(text, isNot(contains('known for')));
      }
    });
  });

  testWidgets('Top cards rows show wallet badge, details and official Apply', (
    tester,
  ) async {
    const offerId = '11111111-1111-4111-8111-111111111111';
    final gold = _card('gold', 'Amex Gold', 'American Express');
    final flex = _card('flex', 'Freedom Flex', 'Chase');
    final savor = _card('savor', 'Savor', 'Capital One');
    final data = AppData.fromApiJson(
      {
        'catalog': [
          {'id': 'gold', 'name': 'Amex Gold', 'issuer': 'American Express'},
          {'id': 'flex', 'name': 'Freedom Flex', 'issuer': 'Chase'},
          {'id': 'savor', 'name': 'Savor', 'issuer': 'Capital One'},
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
    final items = categoryTopCards(
      homeCategory: 'Dining',
      guide: categoryGuide,
      wallet: [gold.copyWith(isActive: true)],
      catalog: [gold, flex, savor],
    );
    Uri? opened;
    CreditCard? details;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(useMocks: false, apiUrl: 'https://api.test'),
          ),
          appControllerProvider.overrideWith(
            () => _Controller(
              AppState(isAuthenticated: true, isLoading: false, data: data),
            ),
          ),
          affiliateOffersProvider.overrideWith(
            (ref) async => [
              AffiliateOffer(
                id: offerId,
                cardId: 'flex',
                endsAt: DateTime.now().add(const Duration(days: 1)),
                isAffiliate: false,
              ),
            ],
          ),
          applicationLauncherProvider.overrideWithValue((uri) async {
            opened = uri;
            return true;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.decisionFlow,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CategoryTopCardsSection(
                category: 'Dining',
                cards: items,
                onDetails: (card) => details = card,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Top cards for Dining'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-top-card-owned-gold')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-top-card-owned-flex')),
      findsNothing,
    );
    // Apply only where an official link exists: never for owned cards or
    // cards without an offer, and never an invented link.
    expect(
      find.byKey(const ValueKey('home-top-card-apply-flex')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-top-card-apply-gold')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('home-top-card-apply-savor')),
      findsNothing,
    );
    expect(find.textContaining('Official issuer links'), findsOneWidget);
    expect(find.text('Not in the RevoCred catalog yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-top-card-apply-flex')));
    await tester.pumpAndSettle();
    expect(
      opened.toString(),
      'https://api.test/v1/offers/$offerId/apply?placement=recommendation',
    );
    await tester.tap(find.byKey(const ValueKey('home-top-card-savor')));
    expect(details?.id, 'savor');
    expect(tester.takeException(), isNull);
  });
}
