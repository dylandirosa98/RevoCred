import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/demo_recommendation.dart';
import 'package:revocred_flutter/core/models/app_models.dart';

void main() {
  test('same questionnaire answers always produce same transparent result', () {
    const answers = QuestionnaireAnswers(
      lifeStage: 'adult-building',
      existingCardIds: [],
      feeTolerance: 'none',
      travelScope: 'both',
      travelFocus: 'hotels',
      creditTier: 'good',
      monthlySpend: {'housing': 1000, 'dining': 500, 'travel': 100},
      rewardsGoal: 'travel',
    );

    final first = computeDemoRecommendation(answers);
    final second = computeDemoRecommendation(answers);

    // Ladder S16: Freedom Unlimited first, whatever the spending.
    expect(first.cardId, 'freedom-unlimited');
    expect(first.cardName, 'Freedom Unlimited');
    expect(first.cardId, second.cardId);
    expect(
      first.reasons.first,
      'Card 1 in your Travel: hotels strategy ladder.',
    );
    expect(first.estimatedYearlyValue, 480);
    expect(
      first.formula,
      contains(r'Entered monthly spend ($1600) x 12 x 2.5%'),
    );
  });

  test('beginners start with Freedom Rise whatever they spend', () {
    for (final spend in const [
      {'travel': 2000},
      {'dining': 100},
      {'housing': 3000},
    ]) {
      final answers = QuestionnaireAnswers(
        lifeStage: 'adult-learning',
        existingCardIds: const [],
        feeTolerance: 'none',
        travelScope: 'both',
        travelFocus: 'flights',
        creditTier: 'building',
        monthlySpend: spend,
        rewardsGoal: 'travel',
      );
      expect(computeDemoRecommendation(answers).cardId, 'freedom-rise');
    }
  });

  test('held ladder cards are skipped in order', () {
    const answers = QuestionnaireAnswers(
      lifeStage: 'adult-building',
      existingCardIds: ['freedom-unlimited', 'freedom-flex'],
      feeTolerance: 'none',
      travelScope: 'both',
      travelFocus: 'hotels',
      creditTier: 'excellent',
      monthlySpend: {'other': 300},
      rewardsGoal: 'travel',
    );
    final result = computeDemoRecommendation(answers);
    expect(result.cardName, 'Sapphire Reserve');
    expect(result.cardId, 'sapphire-reserve');
  });
}
