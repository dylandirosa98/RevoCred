import 'dart:math' as math;

import '../models/app_models.dart';

/// A strategy ladder as the API returns it (or as [buildPlaybook] mirrors it
/// in demo mode). The ladder, not the modeled ranking, decides the next card.
class PlaybookAssignment {
  const PlaybookAssignment({
    required this.code,
    required this.title,
    required this.ecosystem,
    required this.steps,
    required this.unused,
    required this.alternatives,
    this.nextCard = '',
    this.preStep,
    this.categoryGuide = const [],
  });

  factory PlaybookAssignment.fromJson(Map<String, dynamic> json) {
    return PlaybookAssignment(
      code: (json['code'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      ecosystem: (json['ecosystem'] ?? '').toString(),
      nextCard: (json['next_card'] ?? '').toString(),
      preStep: json['pre_step'] is Map
          ? PlaybookPreStep.fromJson(
              (json['pre_step'] as Map).cast<String, dynamic>(),
            )
          : null,
      steps: (json['steps'] as List? ?? const [])
          .map(
            (item) =>
                PlaybookStep.fromJson((item as Map).cast<String, dynamic>()),
          )
          .toList(),
      unused: (json['unused_cards'] as List? ?? const [])
          .map(
            (item) => UnusedPlaybookCard.fromJson(
              (item as Map).cast<String, dynamic>(),
            ),
          )
          .toList(),
      alternatives: (json['alternatives'] as List? ?? const [])
          .map(
            (item) => PlaybookAlternative.fromJson(
              (item as Map).cast<String, dynamic>(),
            ),
          )
          .toList(),
      categoryGuide: (json['category_guide'] as List? ?? const [])
          .map(
            (item) =>
                CategoryPick.fromJson((item as Map).cast<String, dynamic>()),
          )
          .toList(),
    );
  }

  final String code;
  final String title;
  final String ecosystem;
  final String nextCard;

  /// A non-card action before card 1 (beginner ladders: a Chase checking
  /// account). It never counts as a card application.
  final PlaybookPreStep? preStep;
  final List<PlaybookStep> steps;
  final List<UnusedPlaybookCard> unused;
  final List<PlaybookAlternative> alternatives;

  /// The client's best-card-per-category table. Reference only: it never
  /// changes the ladder.
  final List<CategoryPick> categoryGuide;

  PlaybookStep? get nextStep =>
      steps.where((step) => step.status == 'next').firstOrNull;
}

class PlaybookPreStep {
  const PlaybookPreStep({
    required this.name,
    required this.action,
    required this.note,
    required this.status,
  });

  factory PlaybookPreStep.fromJson(Map<String, dynamic> json) =>
      PlaybookPreStep(
        name: (json['name'] ?? '').toString(),
        action: (json['action'] ?? '').toString(),
        note: (json['note'] ?? '').toString(),
        status: (json['status'] ?? '').toString(),
      );

  final String name;
  final String action;
  final String note;

  /// "first" until the ladder's first card is held, then "past".
  final String status;

  bool get isFirst => status == 'first';
}

class PlaybookStep {
  const PlaybookStep({
    required this.name,
    required this.use,
    required this.status,
    this.note = '',
    this.coveredBy = '',
    this.timing = '',
    this.timingNote = '',
    this.cardId = '',
    this.completedRecommendation = false,
    this.completedOrder = 0,
    this.position = 0,
    this.minMonthsAfterPrevious = 0,
    this.afterCard = '',
    this.earliestMonth,
    this.addedFor = '',
  });

  factory PlaybookStep.fromJson(Map<String, dynamic> json) => PlaybookStep(
    name: (json['name'] ?? '').toString(),
    use: (json['use'] ?? '').toString(),
    status: (json['status'] ?? '').toString(),
    note: (json['note'] ?? '').toString(),
    coveredBy: (json['covered_by'] ?? '').toString(),
    timing: (json['timing'] ?? '').toString(),
    timingNote: (json['timing_note'] ?? '').toString(),
    cardId: (json['card_id'] ?? '').toString(),
    completedRecommendation: json['completed_recommendation'] == true,
    completedOrder: (json['completed_order'] as num?)?.toInt() ?? 0,
    position: (json['position'] as num?)?.toInt() ?? 0,
    minMonthsAfterPrevious:
        (json['min_months_after_previous'] as num?)?.toInt() ?? 0,
    afterCard: (json['after_card'] ?? '').toString(),
    earliestMonth: (json['earliest_month'] as num?)?.toInt(),
    addedFor: (json['added_for'] ?? '').toString(),
  );

  final String name;
  final String use;
  final String status;
  final String note;
  final String coveredBy;
  final String timing;
  final String timingNote;
  final String cardId;
  final bool completedRecommendation;
  final int completedOrder;

  /// 1-based place in the ladder; 0 for a step outside the ladder.
  final int position;

  /// Spacing rule for this position: 0, then 4, then 6 months.
  final int minMonthsAfterPrevious;

  /// The card the wait is counted from.
  final String afterCard;

  /// Planning month counted from the next application (the next card is
  /// month 0). Null for cards that need no application.
  final int? earliestMonth;

  /// Why the questionnaire added this step, e.g. "housing" for Bilt Blue.
  final String addedFor;

  PlaybookStep copyWith({
    String? status,
    String? timing,
    String? timingNote,
    int? minMonthsAfterPrevious,
    String? afterCard,
    int? Function()? earliestMonth,
  }) => PlaybookStep(
    name: name,
    use: use,
    status: status ?? this.status,
    note: note,
    coveredBy: coveredBy,
    timing: timing ?? this.timing,
    timingNote: timingNote ?? this.timingNote,
    cardId: cardId,
    completedRecommendation: completedRecommendation,
    completedOrder: completedOrder,
    position: position,
    minMonthsAfterPrevious:
        minMonthsAfterPrevious ?? this.minMonthsAfterPrevious,
    afterCard: afterCard ?? this.afterCard,
    earliestMonth: earliestMonth != null ? earliestMonth() : this.earliestMonth,
    addedFor: addedFor,
  );
}

class UnusedPlaybookCard {
  const UnusedPlaybookCard({
    required this.name,
    required this.action,
    required this.note,
  });

  factory UnusedPlaybookCard.fromJson(Map<String, dynamic> json) =>
      UnusedPlaybookCard(
        name: (json['name'] ?? '').toString(),
        action: (json['action'] ?? '').toString(),
        note: (json['note'] ?? '').toString(),
      );

  final String name;
  final String action;
  final String note;
}

class PlaybookAlternative {
  const PlaybookAlternative({
    required this.code,
    required this.title,
    required this.reason,
  });

  factory PlaybookAlternative.fromJson(Map<String, dynamic> json) =>
      PlaybookAlternative(
        code: (json['code'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        reason: (json['reason'] ?? '').toString(),
      );

  final String code;
  final String title;
  final String reason;
}

/// One row of the client's best-card-per-category table.
class CategoryPick {
  const CategoryPick({
    required this.category,
    required this.label,
    required this.cards,
  });

  factory CategoryPick.fromJson(Map<String, dynamic> json) => CategoryPick(
    category: (json['category'] ?? '').toString(),
    label: (json['label'] ?? '').toString(),
    cards: (json['cards'] as List? ?? const [])
        .map((item) => item.toString())
        .toList(),
  );

  final String category;
  final String label;
  final List<String> cards;
}

/// The client's category table, verbatim. Mirrors strategy.CategoryTable.
const categoryGuide = [
  CategoryPick(
    category: 'beginner',
    label: 'Beginner',
    cards: ['Freedom Rise', 'Discover it Cash Back'],
  ),
  CategoryPick(
    category: 'dining',
    label: 'Dining',
    cards: ['Amex Gold', 'Freedom Flex', 'Strata Premier', 'Savor'],
  ),
  CategoryPick(
    category: 'groceries',
    label: 'Groceries',
    cards: ['Amex Gold', 'Strata Premier', 'Savor'],
  ),
  CategoryPick(
    category: 'gas',
    label: 'Gas / EV',
    cards: ['Sapphire Preferred', 'Strata Premier'],
  ),
  CategoryPick(
    category: 'streaming',
    label: 'Streaming',
    cards: ['Sapphire Preferred', 'Strata', 'Savor'],
  ),
  CategoryPick(
    category: 'other',
    label: 'Everything else',
    cards: ['Double Cash', 'Venture X', 'Freedom Unlimited'],
  ),
  CategoryPick(
    category: 'travel',
    label: 'Travel',
    cards: ['Sapphire Reserve', 'Platinum', 'Venture X'],
  ),
  CategoryPick(
    category: 'housing',
    label: 'Housing',
    cards: [StrategyPlan.biltBlue],
  ),
  CategoryPick(
    category: 'online_shopping',
    label: 'Online shopping',
    cards: ['Blue Cash Everyday'],
  ),
  CategoryPick(
    category: 'entertainment',
    label: 'Entertainment',
    cards: ['Savor', 'Freedom Flex', 'Double Cash'],
  ),
  CategoryPick(
    category: 'drugstores',
    label: 'Drugstores',
    cards: ['Freedom Flex', 'Freedom Unlimited'],
  ),
  CategoryPick(
    category: 'wholesale_clubs',
    label: 'Wholesale clubs',
    cards: ['Venture X', 'Freedom Unlimited'],
  ),
  CategoryPick(
    category: 'utilities',
    label: 'Utilities',
    cards: ['Double Cash', 'Venture X', 'Freedom Unlimited'],
  ),
  CategoryPick(
    category: 'phone_internet',
    label: 'Phone & internet',
    cards: ['Venture X', 'Double Cash'],
  ),
];

const _chaseCheckingAction = 'Open a Chase checking account first';
const _chaseCheckingNote =
    'This is a bank account, not a credit card. Chase says holding at least \$250 in a Chase checking or savings account can improve approval odds for Freedom Rise. Skip it if you already bank with Chase.';
const _housingNote = 'Added because you pay rent or a mortgage.';

/// Builds a ladder playbook locally for demo and preview mode. Mirrors
/// strategy.Build and strategy.Schedule in the API; the API is the source of
/// truth for signed-in members.
PlaybookAssignment? buildPlaybook({
  required String? code,
  required List<String> walletNames,
  Map<String, int> monthlySpend = const {},
}) {
  final plan = StrategyPlan.maybeForCode(code);
  if (plan == null) return null;
  final cards = plan.ladder(
    includeBilt: StrategyPlan.includesBilt(monthlySpend),
  );
  final used = <String>{};
  final steps = <PlaybookStep>[];
  var nextCard = '';
  for (var index = 0; index < cards.length; index++) {
    final name = cards[index];
    final position = index + 1;
    final bilt = name == StrategyPlan.biltBlue;
    final match = _matchWallet(name, walletNames);
    var status = 'later';
    var note = bilt ? _housingNote : '';
    if (match != null) {
      status = 'have';
      used.add(_normalize(match));
      if (_normalize(match) != _normalize(name)) {
        note = 'Keep your $match; it covers the $name role in this strategy.';
      }
    } else if (nextCard.isEmpty) {
      status = 'next';
      nextCard = name;
    }
    steps.add(
      PlaybookStep(
        name: name,
        use: _cardUse[name] ?? '',
        status: status,
        note: note,
        coveredBy: match ?? '',
        position: position,
        minMonthsAfterPrevious: StrategyPlan.gapMonths(position),
        addedFor: bilt ? 'housing' : '',
      ),
    );
  }
  final preStep = plan.preStep.isEmpty
      ? null
      : PlaybookPreStep(
          name: plan.preStep,
          action: _chaseCheckingAction,
          note: _chaseCheckingNote,
          status: steps.isNotEmpty && steps.first.status == 'have'
              ? 'past'
              : 'first',
        );
  final unused = [
    for (final held in walletNames)
      if (held.isNotEmpty && !used.contains(_normalize(held)))
        UnusedPlaybookCard(
          name: held,
          action: 'avoid_for_this_strategy',
          note: 'Keep it if you like. Your plan uses other cards first.',
        ),
  ];
  return PlaybookAssignment(
    code: plan.code,
    title: plan.title,
    ecosystem: plan.ecosystem,
    nextCard: nextCard,
    preStep: preStep,
    steps: scheduleLadder(steps, preStep: preStep),
    unused: unused,
    alternatives: _alternatives(plan),
    categoryGuide: categoryGuide,
  );
}

/// Applies the spacing rule: at least 4 months between card 1 and card 2,
/// then at least 6 months before each later card. Mirrors strategy.Schedule.
List<PlaybookStep> scheduleLadder(
  List<PlaybookStep> steps, {
  PlaybookPreStep? preStep,
}) {
  var lastHeld = '';
  var lastPlanned = '';
  var month = 0;
  String heldName(PlaybookStep step) =>
      step.coveredBy.trim().isNotEmpty ? step.coveredBy : step.name;
  // A card from later in the plan also counts as an application to wait after.
  final laterHeld = steps
      .where((step) => step.status == 'have' && step.position > 0)
      .map(heldName)
      .lastOrNull;
  final out = <PlaybookStep>[];
  for (final step in steps) {
    final gap = step.position > 0
        ? StrategyPlan.gapMonths(step.position)
        : step.minMonthsAfterPrevious;
    switch (step.status) {
      case 'have':
        if (step.position > 0) lastHeld = heldName(step);
        out.add(
          step.copyWith(
            timing: step.completedRecommendation ? 'Done' : 'Already covered',
            timingNote: 'No new application needed.',
            minMonthsAfterPrevious: gap,
            afterCard: '',
            earliestMonth: () => null,
          ),
        );
      case 'next':
        month = 0;
        var wait = gap;
        if (step.position > 0 && lastHeld.isEmpty && laterHeld != null) {
          lastHeld = laterHeld;
          wait = math.max(gap, StrategyPlan.firstGapMonths);
        }
        final waitFromHeld = wait > 0 && lastHeld.isNotEmpty;
        out.add(
          step.copyWith(
            timing: waitFromHeld
                ? 'Apply $wait+ months after opening $lastHeld'
                : 'Apply first',
            timingNote: waitFromHeld
                ? 'Your plan spaces cards at least ${StrategyPlan.firstGapMonths} months apart between card 1 and card 2, and at least ${StrategyPlan.laterGapMonths} months apart after that. If you opened $lastHeld $wait or more months ago, you can apply now. RevoCred does not know when you opened it, so check the date yourself.'
                : preStep?.isFirst == true
                ? 'Open your Chase checking account first, then apply. RevoCred does not see your past applications, so check those, the issuer’s rules and your budget before you apply.'
                : 'Card 1 of your plan. RevoCred does not see your past applications, so check those, the issuer’s rules and your budget before you apply.',
            minMonthsAfterPrevious: gap,
            afterCard: waitFromHeld ? lastHeld : '',
            earliestMonth: () => 0,
          ),
        );
        lastPlanned = step.name;
      case 'later':
        final wait = gap == 0 ? StrategyPlan.firstGapMonths : gap;
        month += wait;
        final after = lastPlanned.isNotEmpty ? lastPlanned : lastHeld;
        final earliest = month;
        out.add(
          step.copyWith(
            timing: after.isEmpty
                ? 'Month $month or later'
                : 'Month $month: $wait+ months after $after',
            timingNote:
                'An estimate, counted from your next application. Check the issuer’s rules again before you apply.',
            minMonthsAfterPrevious: gap,
            afterCard: after,
            earliestMonth: () => earliest,
          ),
        );
        lastPlanned = step.name;
      default:
        out.add(step);
    }
  }
  return out;
}

/// Explains the next card in the ladder's own terms. Mirrors the API's
/// ladderReasons.
List<String> ladderReasons(PlaybookAssignment playbook) {
  final step = playbook.nextStep;
  if (step == null) return const [];
  return [
    if (step.position > 0)
      'Card ${step.position} in your ${playbook.title} strategy ladder.',
    if (step.use.isNotEmpty) step.use,
    if (step.addedFor == 'housing') _housingNote,
  ];
}

const _cardUse = {
  'Freedom Rise': 'Starter card to build Chase credit history.',
  'Freedom Flex': 'Rotating quarterly categories and dining.',
  'Freedom Unlimited': 'Everyday catch-all in the Chase ecosystem.',
  'Double Cash': 'Flat cash back on every purchase.',
  'Strata': 'No-fee Citi points on groceries, gas and dining.',
  'Strata Premier':
      'Citi travel points on flights, hotels, dining, groceries and gas.',
  'Sapphire Reserve': 'Premium Chase travel card for flights and hotels.',
  StrategyPlan.biltBlue:
      'Earn points on rent or mortgage paid through Bilt, with no transaction fee.',
};

const _nearby = {
  'S10': ['S13', 'S14'],
  'S11': ['S13', 'S12'],
  'S12': ['S13', 'S11'],
  'S13': ['S11', 'S12'],
  'S14': ['S17', 'S10'],
  'S15': ['S17', 'S16'],
  'S16': ['S17', 'S15'],
  'S17': ['S15', 'S16'],
};

List<PlaybookAlternative> _alternatives(StrategyPlan current) {
  final out = <PlaybookAlternative>[];
  for (final other in _nearby[current.code] ?? const <String>[]) {
    final plan = StrategyPlan.maybeForCode(other);
    if (plan == null) continue;
    out.add(
      PlaybookAlternative(
        code: plan.code,
        title: plan.title,
        reason: _alternativeReason(current, plan),
      ),
    );
  }
  return out;
}

String _alternativeReason(StrategyPlan current, StrategyPlan other) {
  if (current.userType != other.userType) {
    return other.isBeginner
        ? 'The beginner version of this ladder.'
        : 'The established-credit version of this ladder.';
  }
  if (current.goal != other.goal) {
    return 'Same credit stage with a different rewards goal.';
  }
  if (current.travelScope != other.travelScope) {
    return 'Same credit stage with a different travel focus.';
  }
  return 'A nearby ladder you can switch to later.';
}

String? _matchWallet(String target, List<String> held) {
  final want = _family(target);
  for (final name in held) {
    if (_family(name) == want && want.isNotEmpty) return name;
  }
  return null;
}

String _family(String name) {
  final key = _normalize(name);
  if (_ownBrand(key, 'savor', 'capitalone')) return 'savor';
  if (_ownBrand(key, 'quicksilver', 'capitalone')) return 'quicksilver';
  if (key.contains('freedomrise') || key == 'rise') return 'freedomrise';
  if (key.contains('freedomflex') || key == 'flex') return 'freedomflex';
  if (key.contains('freedomunlimited') || key == 'unlimited') {
    return 'freedomunlimited';
  }
  if (key.contains('sapphirepreferred') || key == 'csp') {
    return 'sapphirepreferred';
  }
  if (key.contains('sapphirereserve') || key == 'csr') return 'sapphirereserve';
  if (key.contains('venturex')) return 'venturex';
  if (_amexMetal(key, 'platinum')) return 'platinum';
  if (_amexMetal(key, 'gold')) return 'gold';
  if (key.contains('doublecash')) return 'doublecash';
  if (key.contains('strataelite')) return 'strataelite';
  // Strata Premier (\$95 travel card) and Strata (\$0) are different products;
  // one must never cover the other's ladder role.
  if (key.contains('stratapremier')) return 'stratapremier';
  if (_ownBrand(key, 'strata', 'citi')) return 'strata';
  // Any current Bilt card already routes rent or mortgage through Bilt.
  if (key.contains('bilt')) return 'bilt';
  return key;
}

// Mirrors ownBrand in the API: the product word comes first, with or without
// its own bank in front. "Union Bank Strata" is not Citi's Strata.
bool _ownBrand(String key, String product, String bank) {
  final rest = key.startsWith('the') ? key.substring(3) : key;
  return (rest.startsWith(bank) ? rest.substring(bank.length) : rest)
      .startsWith(product);
}

// Mirrors amexMetal in the API: other banks' "Gold" and "Platinum" cards, and
// Amex's Delta cards, never cover the Amex Gold or Platinum role.
bool _amexMetal(String key, String metal) {
  if (!key.contains(metal) || key.contains('delta')) return false;
  if (key.contains('americanexpress')) return true;
  final rest = key.replaceFirst(RegExp('^(the)?(business)?'), '');
  return rest == metal || rest == '${metal}card';
}

String _normalize(String value) {
  var key = value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  for (final prefix in const ['amex', 'chase', 'citi']) {
    if (key.startsWith(prefix)) key = key.substring(prefix.length);
  }
  return key;
}
