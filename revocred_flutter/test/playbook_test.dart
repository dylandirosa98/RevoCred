import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/playbook.dart';

void main() {
  test('S16 marks Freedom Unlimited as owned and Flex as next', () {
    final got = buildPlaybook(
      code: 'S16',
      walletNames: const ['Freedom Unlimited', 'Amex Gold'],
    )!;
    expect(got.nextCard, 'Freedom Flex');
    expect(got.steps.first.status, 'have');
    expect(got.steps.first.coveredBy, 'Freedom Unlimited');
    expect(got.unused.single.name, 'Amex Gold');
    expect(got.alternatives.map((item) => item.code), ['S17', 'S15']);
    expect(got.preStep, isNull);
  });

  test('spacing is 4 months to card 2, then 6 months for each card', () {
    final got = buildPlaybook(
      code: 'S13',
      walletNames: const [],
      monthlySpend: const {'housing': 1200},
    )!;
    expect(got.steps.map((step) => step.earliestMonth), [0, 4, 10, 16, 22, 28]);
    expect(got.steps.map((step) => step.minMonthsAfterPrevious), [
      0,
      4,
      6,
      6,
      6,
      6,
    ]);
    expect(got.steps.map((step) => step.timing), [
      'Apply first',
      'Month 4: 4+ months after Freedom Rise',
      'Month 10: 6+ months after Freedom Flex',
      'Month 16: 6+ months after Double Cash',
      'Month 22: 6+ months after Sapphire Reserve',
      'Month 28: 6+ months after Strata Premier',
    ]);
  });

  test('the next card waits from the previous held card', () {
    final got = buildPlaybook(code: 'S14', walletNames: const ['Double Cash'])!;
    final next = got.nextStep!;
    expect(next.name, 'Freedom Flex');
    expect(next.timing, 'Apply 4+ months after opening Double Cash');
    expect(next.afterCard, 'Double Cash');
    expect(next.earliestMonth, 0);
    expect(got.steps.first.earliestMonth, isNull);
    expect(got.steps.last.timing, 'Month 6: 6+ months after Freedom Flex');
    expect(ladderReasons(got), [
      'Card 2 in your Cash back strategy ladder.',
      'Rotating quarterly categories and dining.',
    ]);
  });

  test('card 1 waits after a later card that is already held', () {
    final got = buildPlaybook(
      code: 'S14',
      walletNames: const ['Freedom Flex'],
    )!;
    expect(got.nextStep!.name, 'Double Cash');
    expect(got.nextStep!.afterCard, 'Freedom Flex');
    expect(got.nextStep!.timing, 'Apply 4+ months after opening Freedom Flex');
  });

  test('beginner ladders open a Chase checking account first', () {
    final fresh = buildPlaybook(code: 'S10', walletNames: const [])!;
    expect(fresh.preStep?.action, 'Open a Chase checking account first');
    expect(fresh.preStep?.note, contains('not a credit card'));
    expect(fresh.preStep?.isFirst, isTrue);
    expect(fresh.steps.first.timingNote, contains('Chase checking account'));
    expect(fresh.steps.map((step) => step.name), isNot(contains('Chase')));

    final started = buildPlaybook(
      code: 'S10',
      walletNames: const ['Freedom Rise'],
    )!;
    expect(started.preStep?.status, 'past');
    expect(started.nextCard, 'Freedom Flex');
  });

  test('another bank\'s Strata or Savor covers nothing', () {
    for (final code in ['S10', 'S12', 'S14', 'S17']) {
      for (final name in ['Union Bank Strata', 'Union Bank Savor']) {
        final plan = buildPlaybook(
          code: code,
          walletNames: [name],
          monthlySpend: const {'other': 100},
        );
        expect(
          plan!.steps.where((step) => step.status == 'have'),
          isEmpty,
          reason: '$code $name',
        );
      }
    }
  });

  test('Strata and Strata Premier never cover each other', () {
    final got = buildPlaybook(
      code: 'S17',
      walletNames: const ['Double Cash', 'Freedom Flex', 'Citi Strata'],
    )!;
    expect(got.nextCard, 'Strata Premier');
    expect(got.unused.single.name, 'Citi Strata');
  });

  test('any Bilt card covers the Bilt Blue role', () {
    final got = buildPlaybook(
      code: 'S15',
      walletNames: const ['Bilt Mastercard'],
      monthlySpend: const {'housing': 1800},
    )!;
    final bilt = got.steps.last;
    expect(bilt.name, 'Bilt Blue');
    expect(bilt.status, 'have');
    expect(bilt.note, contains('covers the Bilt Blue role'));
    expect(got.nextCard, 'Double Cash');
    expect(
      ladderReasons(got),
      contains('Card 1 in your Travel: flights strategy ladder.'),
    );
  });

  test('unknown or retired codes build no playbook', () {
    expect(buildPlaybook(code: 'S03', walletNames: const []), isNull);
    expect(buildPlaybook(code: null, walletNames: const []), isNull);
  });

  test('parses the API ladder fields', () {
    final got = PlaybookAssignment.fromJson({
      'code': 'S10',
      'title': 'Beginner cash back',
      'next_card': 'Freedom Rise',
      'pre_step': {
        'name': 'Chase checking account',
        'action': 'Open a Chase checking account first',
        'note': 'This is a bank account, not a credit card.',
        'status': 'first',
      },
      'steps': [
        {
          'name': 'Freedom Rise',
          'use': 'Starter card to build Chase credit history.',
          'status': 'next',
          'position': 1,
          'earliest_month': 0,
          'timing': 'Apply first',
        },
        {
          'name': 'Freedom Flex',
          'use': 'Rotating quarterly categories and dining.',
          'status': 'later',
          'position': 2,
          'min_months_after_previous': 4,
          'after_card': 'Freedom Rise',
          'earliest_month': 4,
        },
      ],
      'category_guide': [
        {
          'category': 'housing',
          'label': 'Housing',
          'cards': ['Bilt Blue'],
        },
      ],
    });
    expect(got.preStep?.isFirst, isTrue);
    expect(got.nextStep?.name, 'Freedom Rise');
    expect(got.steps.last.minMonthsAfterPrevious, 4);
    expect(got.steps.last.afterCard, 'Freedom Rise');
    expect(got.steps.last.earliestMonth, 4);
    expect(got.categoryGuide.single.cards, ['Bilt Blue']);
  });
}
