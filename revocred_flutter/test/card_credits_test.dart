import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/card_credits.dart';

import 'support/card_credit_fixtures.dart';

void main() {
  group('organizeCardDetails', () {
    test('Amex Gold: itemized credits, no bundles, earn or fee repeats', () {
      final groups = organizeCardDetails(
        cardId: amexGoldId,
        productId: 'us-amex-gold',
        rewards: amexGoldCommunityRates,
        benefits: [...amexGoldCommunityBenefits, ...amexGoldCatalogBenefits],
        annualFee: r'$325',
      );
      expect(
        [for (final c in groups.credits) '${c.amountLabel} ${c.name}'],
        [
          r'$120/yr Uber Cash',
          r'$120/yr Dining credit',
          r'$100/yr Resy credit',
          r'$84/yr Dunkin credit',
          r'$100/stay Property credit',
        ],
      );
      expect(groups.knownAnnualCreditCents, 42400);
      expect(groups.hasUncountedCredits, isTrue);
      final uber = groups.credits.first;
      expect(uber.detail, startsWith(r'$10 monthly for U.S. rides and orders'));
      expect(uber.detail, contains('add Gold to Uber account'));
      // Reviewed face value plus the issuer line it was matched to.
      expect(uber.sources, hasLength(2));

      // Vague bundle rows and lines already shown elsewhere are hidden.
      for (final shown in [...groups.benefits, ...groups.notes]) {
        expect(shown, isNot(contains('bundle')));
        expect(shown, isNot(startsWith("Dunkin' statement credit")));
        expect(shown, isNot(startsWith('4x')));
        expect(shown, isNot(contains(r'$325')));
      }
      expect(groups.benefits, [
        startsWith('Purchase Protection'),
        startsWith('Car Rental Loss'),
        'Transfer points to participating airline and hotel travel partners',
      ]);
      expect(groups.notes, [
        'No foreign transaction fees',
        startsWith('Verify current terms with American Express'),
      ]);
      // A cap the earn rates do not show, and portal rates, move to Rewards.
      expect(groups.addedRewards, [
        startsWith(r'4x at restaurants worldwide (up to $50,000'),
        startsWith('5x on prepaid hotels'),
      ]);
      // Earn rates stay first, formatted for display.
      expect(groups.rewards, hasLength(amexGoldCommunityRates.length + 2));
      expect(groups.rewards.join('\n'), isNot(contains('cap:')));
      // Nothing disappears: every source line is shown or accounted for.
      final all = [
        ...groups.benefits,
        ...groups.notes,
        ...groups.hidden,
        ...groups.addedRewards,
      ];
      expect(
        all.length,
        amexGoldCommunityBenefits.length + amexGoldCatalogBenefits.length,
      );
    });

    test('Venture X: one travel credit from two sources; PreCheck without an '
        'amount stays a benefit', () {
      final groups = organizeCardDetails(
        cardId: ventureXId,
        productId: 'us-capital-one-venture-x',
        rewards: ventureXCommunityRates,
        benefits: [...ventureXCommunityBenefits, ...ventureXCatalogBenefits],
        annualFee: r'$395',
      );
      expect(groups.credits, hasLength(1));
      final credit = groups.credits.single;
      expect(credit.amountLabel, r'$300/yr');
      expect(credit.name, 'Capital One Travel credit');
      expect(
        credit.detail,
        'Each card anniversary year · for hotels, flights, vacation rentals '
        'and related Capital One Travel purchases',
      );
      expect(groups.knownAnnualCreditCents, 30000);
      expect(
        groups.benefits.where((b) => b.contains('PreCheck')),
        hasLength(2),
      );
      expect(groups.benefits, contains(startsWith('10,000 anniversary')));
      expect(groups.addedRewards, isEmpty);
      expect(groups.notes.first, 'No foreign transaction fees');
    });

    test('only the fee credit is read on cards without yearly credits', () {
      final groups = organizeCardDetails(
        rewards: ['1.5x everywhere'],
        benefits: [
          'Purchase protection — Eligible purchases only.',
          'Cell Phone Protection — Up to \$800 per claim against theft or '
              'damage when you pay your bill with the card.',
          'Up to \$120 Global Entry, TSA PreCheck, or NEXUS application fee '
              'credit every four years',
          '\$25 Statement Credit for Automatic Payments — \$25 statement credit '
              'after you set up automatic payments during the first 3 months '
              'from account opening.',
          'Monthly dining credits',
        ],
        annualFee: r'$0',
      );
      expect(groups.credits.single.amountLabel, r'$120/4 yrs');
      expect(groups.knownAnnualCreditCents, 0);
      expect(groups.benefits, hasLength(4));
    });

    test('application fee credits leave the rest of their line in benefits', () {
      final groups = organizeCardDetails(
        benefits: const [
          r'Up to $120 Global Entry or TSA PreCheck application fee credit every four years; transferable ThankYou Points',
        ],
      );
      expect(groups.credits.single.name, 'Global Entry / TSA PreCheck credit');
      expect(groups.credits.single.annualCents, isNull);
      expect(groups.benefits, ['Transferable ThankYou Points']);
    });

    test('rewards run from the highest rate to the lowest', () {
      final groups = organizeCardDetails(
        rewards: const ['1x other', '3x dining', '2x travel', '10x portal'],
        benefits: const ['3x on gas stations'],
      );
      expect(groups.rewards, [
        '10x portal',
        '3x dining',
        '3x on gas stations',
        '2x travel',
        '1x other',
      ]);
    });

    test('catalog terms replace community lines on the same benefit', () {
      expect(
        withoutCatalogRepeats(
          const [
            'Priority Pass lounges — 1,300+ lounges.',
            'Baggage Delay Insurance — Essentials, not lounge access.',
            r'Uber Cash — Up to $200 annually.',
          ],
          const ['Lounge access at 1,300+ locations'],
        ),
        [startsWith('Baggage'), startsWith('Uber Cash')],
      );
    });

    test('reviewed credits need their evidence line on the card', () {
      final groups = organizeCardDetails(
        cardId: amexGoldId,
        productId: 'us-amex-gold',
        benefits: const ['Purchase Protection — Covers eligible purchases.'],
      );
      expect(groups.credits, isEmpty);
    });

    test('fee lines stay whole when the header fee differs or is unknown', () {
      for (final fee in ['', r'$95']) {
        final groups = organizeCardDetails(
          benefits: const [r'$325 annual fee; no foreign transaction fees'],
          annualFee: fee,
        );
        expect(groups.notes, [r'$325 annual fee; no foreign transaction fees']);
      }
    });

    test('earn lines are hidden only when the earn rates show them', () {
      final groups = organizeCardDetails(
        rewards: const ['4x dining', '2x everywhere'],
        benefits: const ['4x dining', '2x everywhere', '3x drugstores'],
      );
      expect(groups.hidden, ['4x dining', '2x everywhere']);
      expect(groups.addedRewards, ['3x drugstores']);
    });
  });

  group('parseDollarCredits', () {
    test('reads amount, cadence and conditions', () {
      final credit = parseDollarCredits(
        r'Up to $84 Dunkin credit per year ($7 monthly at U.S. Dunkin '
        'locations; enrollment required)',
      ).single;
      expect(credit.amountCents, 8400);
      expect(credit.period, CreditPeriod.year);
      expect(credit.name, 'Dunkin credit');
      expect(
        credit.detail,
        r'$7 monthly at U.S. Dunkin locations · enrollment required',
      );
    });

    test('splits two credits on one line', () {
      final credits = parseDollarCredits(
        r'Up to $200 Uber Cash per year ($15 monthly plus $20 December bonus) '
        r'and up to $120 Uber One Credit per calendar year',
      );
      expect(
        [for (final c in credits) c.amountLabel],
        [r'$200/yr', r'$120/yr'],
      );
      expect(credits.last.name, 'Uber One Credit');
    });

    test('a later yearly cap does not make a per-booking amount yearly', () {
      final credit = parseDollarCredits(
        r'The Edit credit — Up to $250 statement credit per prepaid booking '
        r'(two-night minimum), up to $500 annually.',
      ).single;
      expect(credit.amountLabel, r'$250/stay');
      expect(credit.annualCents, isNull);
    });

    test('no yearly amount without a stated yearly cadence', () {
      final credit = parseDollarCredits(
        r'Up to $155 Walmart+ Credit ($12.95/month plus taxes)',
      ).single;
      expect(credit.annualCents, isNull);
      expect(credit.amountLabel, r'$155');
    });

    test('rejects fees, earn rates, protections and multi-year credits', () {
      for (final line in [
        r'$325 annual fee; no foreign transaction fees',
        r'4x at U.S. supermarkets (up to $25,000 per calendar year, then 1x)',
        r'Cell phone protection up to $800 (terms apply)',
        r'$800 cell phone protection per claim',
        r'Global Entry ($120 every 4 years) or TSA PreCheck application fee credit',
        r'Purchase Protection — Covers up to $500 per item.',
        r'Capital One separately offers $0 annual fee Savor Rewards',
        r'Holding at least $250 in Chase checking can increase approval odds',
      ]) {
        expect(parseDollarCredits(line), isEmpty, reason: line);
      }
    });
  });

  test('money labels', () {
    expect(formatCreditMoney(42400), r'$424');
    expect(formatCreditMoney(123456), r'$1,234.56');
    expect(formatCreditMoney(1295), r'$12.95');
  });
}
