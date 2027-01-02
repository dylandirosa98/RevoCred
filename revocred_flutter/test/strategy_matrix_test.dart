import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/playbook.dart';
import 'package:revocred_flutter/core/models/app_models.dart';

QuestionnaireAnswers _answers({
  required String credit,
  required String goal,
  String focus = '',
  String travelScope = 'none',
  Map<String, int> spend = const {'other': 100},
  String fee = 'none',
}) => QuestionnaireAnswers(
  lifeStage: 'adult-building',
  existingCardIds: const [],
  feeTolerance: fee,
  travelScope: travelScope,
  travelFocus: focus,
  creditTier: credit,
  monthlySpend: spend,
  rewardsGoal: goal,
);

void main() {
  // The client's ladders, verbatim, in application order. The Chase checking
  // account is a pre-step, never a card.
  const ladders = {
    'S10': ['Freedom Rise', 'Freedom Flex', 'Strata'],
    'S11': ['Freedom Rise', 'Double Cash', 'Strata Premier'],
    'S12': ['Freedom Rise', 'Freedom Flex', 'Sapphire Reserve'],
    'S13': [
      'Freedom Rise',
      'Freedom Flex',
      'Double Cash',
      'Sapphire Reserve',
      'Strata Premier',
    ],
    'S14': ['Double Cash', 'Freedom Flex', 'Strata'],
    'S15': ['Double Cash', 'Strata Premier'],
    'S16': ['Freedom Unlimited', 'Freedom Flex', 'Sapphire Reserve'],
    'S17': [
      'Double Cash',
      'Freedom Flex',
      'Strata Premier',
      'Sapphire Reserve',
    ],
  };

  test('every ladder matches the client spec, mirroring the API', () {
    expect(StrategyPlan.codes, ladders.keys.toList());
    for (final MapEntry(key: code, value: cards) in ladders.entries) {
      final plan = StrategyPlan.maybeForCode(code)!;
      expect(plan.cards, cards, reason: code);
      expect(plan.cards, isNot(contains(StrategyPlan.chaseChecking)));
      final beginner = ['S10', 'S11', 'S12', 'S13'].contains(code);
      expect(plan.isBeginner, beginner, reason: code);
      expect(
        plan.preStep,
        beginner ? StrategyPlan.chaseChecking : isEmpty,
        reason: code,
      );
    }
  });

  test('retired S01-S09 codes no longer resolve', () {
    for (var i = 1; i <= 9; i++) {
      expect(StrategyPlan.maybeForCode('S0$i'), isNull);
    }
  });

  test('the factoring questions select each ladder', () {
    final cases = [
      ('S10', _answers(credit: 'building', goal: 'cash_back')),
      ('S11', _answers(credit: 'building', goal: 'travel', focus: 'flights')),
      ('S12', _answers(credit: 'building', goal: 'travel', focus: 'hotels')),
      ('S13', _answers(credit: 'building', goal: 'travel', focus: 'both')),
      ('S14', _answers(credit: 'fair', goal: 'cash_back')),
      ('S15', _answers(credit: 'good', goal: 'travel', focus: 'flights')),
      ('S16', _answers(credit: 'excellent', goal: 'travel', focus: 'hotels')),
      ('S17', _answers(credit: 'good', goal: 'travel', focus: 'both')),
      // A travel answer saved before the follow-up existed.
      ('S17', _answers(credit: 'good', goal: 'travel', travelScope: 'both')),
      ('S13', _answers(credit: 'building', goal: 'travel')),
      // Legacy hybrid counts as travel only with a travel answer.
      (
        'S17',
        _answers(credit: 'fair', goal: 'hybrid', travelScope: 'international'),
      ),
      ('S10', _answers(credit: 'building', goal: 'hybrid')),
    ];
    for (final (code, answers) in cases) {
      expect(
        StrategyPlan.fromAnswers(answers).code,
        code,
        reason:
            '${answers.creditTier}/${answers.rewardsGoal}/${answers.travelFocus}',
      );
    }
  });

  test('spending amounts and fee comfort never change the ladder', () {
    final baseline = StrategyPlan.fromAnswers(
      _answers(credit: 'good', goal: 'travel', focus: 'flights'),
    );
    for (final spend in const [
      {'other': 0},
      {'dining': 5000, 'groceries': 2000},
      {'gas': 900, 'travel': 4000, 'streaming': 50},
    ]) {
      for (final fee in const ['none', 'low', 'mid', 'high']) {
        final plan = StrategyPlan.fromAnswers(
          _answers(
            credit: 'good',
            goal: 'travel',
            focus: 'flights',
            spend: spend,
            fee: fee,
          ),
        );
        expect(plan.code, baseline.code);
        expect(
          buildPlaybook(
            code: plan.code,
            walletNames: const [],
            monthlySpend: spend,
          )!.steps.map((step) => step.name),
          ['Double Cash', 'Strata Premier'],
        );
      }
    }
  });

  test('housing of \$1 or more adds Bilt Blue to every ladder', () {
    for (final code in StrategyPlan.codes) {
      final cards = ladders[code]!;
      for (final spend in const [
        <String, int>{},
        {'housing': 0},
        {'housing': 0, 'rent': 0},
      ]) {
        expect(
          buildPlaybook(
            code: code,
            walletNames: const [],
            monthlySpend: spend,
          )!.steps.map((step) => step.name),
          cards,
          reason: '$code $spend',
        );
      }
      for (final spend in const [
        {'housing': 1},
        {'rent': 1},
        {'housing': 2500},
      ]) {
        final playbook = buildPlaybook(
          code: code,
          walletNames: const [],
          monthlySpend: spend,
        )!;
        expect(playbook.steps.map((step) => step.name), [
          ...cards,
          'Bilt Blue',
        ], reason: '$code $spend');
        final bilt = playbook.steps.last;
        expect(bilt.addedFor, 'housing');
        expect(bilt.position, cards.length + 1);
        expect(bilt.minMonthsAfterPrevious, 6);
      }
    }
  });

  test('the category guide is the client table and reference only', () {
    expect(
      {for (final row in categoryGuide) row.category: row.cards},
      {
        'beginner': ['Freedom Rise', 'Discover it Cash Back'],
        'dining': ['Amex Gold', 'Freedom Flex', 'Strata Premier', 'Savor'],
        'groceries': ['Amex Gold', 'Strata Premier', 'Savor'],
        'gas': ['Sapphire Preferred', 'Strata Premier'],
        'streaming': ['Sapphire Preferred', 'Strata', 'Savor'],
        'other': ['Double Cash', 'Venture X', 'Freedom Unlimited'],
        'travel': ['Sapphire Reserve', 'Platinum', 'Venture X'],
        'housing': ['Bilt Blue'],
        'online_shopping': ['Blue Cash Everyday'],
        'entertainment': ['SavorOne', 'Freedom Flex', 'Double Cash'],
        'drugstores': ['Freedom Flex', 'Freedom Unlimited'],
        'wholesale_clubs': ['Venture X', 'Freedom Unlimited'],
        'utilities': ['Double Cash', 'Venture X', 'Freedom Unlimited'],
        'phone_internet': ['Venture X', 'Double Cash'],
      },
    );
  });
}
