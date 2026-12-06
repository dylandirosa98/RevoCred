import '../data/demo_seed.dart';
import '../models/app_models.dart';
import 'playbook.dart';

/// Demo-mode next card. Like the API, the strategy ladder decides it: credit
/// stage, travel vs cash back and travel focus pick the ladder, cards already
/// held are skipped, and housing of $1+ adds Bilt Blue at the end. Spending
/// amounts never change the card, only the labeled demo value estimate.
DemoRecommendation computeDemoRecommendation(
  QuestionnaireAnswers answers, {
  List<CreditCard> catalog = demoCatalog,
}) {
  final totalMonthly = answers.monthlySpend.values.fold<int>(
    0,
    (a, b) => a + b,
  );
  final plan = StrategyPlan.fromAnswers(answers);
  final held = catalog
      .where((card) => answers.existingCardIds.contains(card.id))
      .map((card) => card.name)
      .toList();
  final playbook = buildPlaybook(
    code: plan.code,
    walletNames: held,
    monthlySpend: answers.monthlySpend,
  )!;
  final next = playbook.nextStep;
  final reasons = <String>[
    ...ladderReasons(playbook),
    'Spending amounts do not change your ladder.',
  ];
  if (next == null) {
    reasons
      ..clear()
      ..add('Every card in your ${plan.title} ladder is already covered.');
  }

  final rewardRate = answers.rewardsGoal == 'travel' ? 0.025 : 0.02;
  final estimatedValue = (totalMonthly * 12 * rewardRate).round();
  return DemoRecommendation(
    cardId: next == null ? '' : _catalogId(catalog, next.name),
    cardName: next?.name ?? '',
    estimatedYearlyValue: estimatedValue,
    reasons: reasons,
    formula:
        'Entered monthly spend (\$$totalMonthly) x 12 x ${(rewardRate * 100).toStringAsFixed(1)}% demo value rate.',
  );
}

/// The demo catalog row for a ladder card, or a slug when the demo catalog
/// does not list it.
String _catalogId(List<CreditCard> catalog, String name) {
  String key(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final wanted = key(name);
  for (final card in catalog) {
    final have = key(card.name);
    if (have == wanted || have == 'citi$wanted') return card.id;
  }
  return name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
}
