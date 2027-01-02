import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/card_credits.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/shared/widgets/card_terms_sections.dart';

/// The 19 catalog cards exactly as migration 41 publishes them.
List<CreditCard> _published() {
  final sql = File(
    '../revocred-api/migrations/000041_plain_card_details_2027_01_02.sql',
  ).readAsStringSync();
  final row = RegExp(
    r"\(\n    '([a-z0-9-]+)', '[0-9a-f-]+', '([^']+)',\n    '(?:[^']|'')*',\n"
    r"    (?:NULL|'(?:[^']|'')*'),\n    '(\{[^']*\})'::jsonb,\n    '((?:[^']|'')*)'::jsonb",
  );
  return [
    for (final match in row.allMatches(sql))
      CreditCard.fromApiJson({
        'id': match[1],
        'name': match[1],
        'issuer': match[2],
        'annual_fee_cents':
            int.parse(
              RegExp(r'\$(\d+) annual fee').firstMatch(match[4]!)![1]!,
            ) *
            100,
        'reward_rates': jsonDecode(match[3]!),
        'rewards_type': match[4]!.contains('% cash back')
            ? 'cash_back'
            : 'travel',
        'benefits': jsonDecode(match[4]!.replaceAll("''", "'")),
        'source_url': 'https://issuer.example/${match[1]}',
      }),
  ];
}

CardDetailGroups _groups(CreditCard card) => organizeCardDetails(
  rewards: card.pointMultipliers,
  benefits: card.benefits,
  annualFee: card.annualFee,
);

void main() {
  final cards = {for (final card in _published()) card.id: card};

  test(
    'every catalog card shows each issuer rate once, and its foreign fee',
    () {
      expect(cards, hasLength(19));
      for (final card in cards.values) {
        final groups = _groups(card);
        // Issuer lines replace every short rate ("4x dining").
        expect(groups.rewards, isNotEmpty);
        expect(groups.rewards.length, groups.addedRewards.length);
        for (final rate in card.pointMultipliers) {
          expect(groups.rewards, isNot(contains(rate)), reason: card.id);
        }
        expect(
          groups.notes.join(' ').toLowerCase(),
          contains('foreign transaction fee'),
          reason: card.id,
        );
        final shown = [
          ...groups.rewards,
          ...groups.benefits,
          ...groups.notes,
        ].join('\n');
        for (final internal in ['Verify', 'ranking', 'modeled', 'multiplier']) {
          expect(shown, isNot(contains(internal)), reason: card.id);
        }
      }
    },
  );

  test('yearly credit totals', () {
    expect(
      {
        for (final card in cards.values)
          if (_groups(card).knownAnnualCreditCents > 0)
            card.id: _groups(card).knownAnnualCreditCents ~/ 100,
      },
      {
        'amex-gold': 424,
        'amex-platinum': 2694,
        'blue-cash-everyday': 84,
        'sapphire-preferred': 100,
        'sapphire-reserve': 1640,
        'strata-elite': 700,
        'strata-premier': 100,
        'venture-x': 300,
      },
    );
  });

  test('the short summary keeps a flat-rate card\'s everyday rate', () {
    expect(_groups(cards['venture-x']!).topRewards(3), [
      startsWith('10x miles on hotels'),
      startsWith('5x miles on flights'),
      '2x miles on all other purchases',
    ]);
    expect(
      _groups(cards['blue-cash-everyday']!).topRewards(3),
      everyElement(contains(r'up to $6,000 per year, then 1%')),
    );
  });

  testWidgets('every card fits a small phone, closed and open', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final card in cards.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.decisionFlow,
          home: Scaffold(
            body: SingleChildScrollView(
              key: ValueKey(card.id),
              child: CardTermsSections(card: card),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('See the issuer’s terms'), findsNothing);
      await tester.tap(find.text('All rewards, credits and benefits'));
      await tester.pumpAndSettle();
      expect(find.text('See the issuer’s terms'), findsOneWidget);
      expect(find.textContaining('does not have this card'), findsNothing);
      expect(tester.takeException(), isNull, reason: card.id);
    }
  });
}
