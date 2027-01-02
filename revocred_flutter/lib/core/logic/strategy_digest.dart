import '../models/app_models.dart';
import 'playbook.dart';

class StrategyDigest {
  const StrategyDigest({
    required this.title,
    required this.goal,
    required this.currentCards,
    required this.spending,
    required this.nextMove,
    required this.usage,
    required this.order,
    required this.annualValue,
  });

  final String title;
  final String goal;
  final List<String> currentCards;
  final List<(String, int)> spending;
  final String nextMove;
  final List<String> usage;
  final List<String> order;
  final int annualValue;
}

enum StrategySlotStatus { completed, substituted, next, later, unavailable }

String strategyTimingCaption(StrategyRoadmapSlot slot) => switch (slot.status) {
  StrategySlotStatus.completed =>
    slot.completedRecommendation
        ? 'Completed — now in your wallet'
        : 'Already in your wallet',
  StrategySlotStatus.substituted => 'Covered by your current card',
  StrategySlotStatus.next =>
    slot.timing == 'Timing not available'
        ? 'Check eligibility first'
        : slot.timing,
  StrategySlotStatus.later =>
    slot.timing == 'Timing not available' ? 'Date not set' : slot.timing,
  StrategySlotStatus.unavailable => 'No application recommended',
};

/// The wait the plan asks for before its next card ("Apply 4+ months after
/// opening Citi Double Cash"), or null when the card can come first.
String? strategyNextWait(AppData data) {
  final next = strategyRoadmapSlots(
    data,
  ).where((slot) => slot.status == StrategySlotStatus.next).firstOrNull;
  if (next == null || !next.timing.contains('months after')) return null;
  return next.timing;
}

/// The application spacing rule, in the member's terms.
const strategySpacingRule =
    'Space applications at least ${StrategyPlan.firstGapMonths} months apart between card 1 and card 2, then at least ${StrategyPlan.laterGapMonths} months apart for each card after that.';

const _creditTiers = ['building', 'fair', 'good', 'excellent'];

String _creditTier(AppData data) =>
    data.questionnaireAnswers?.creditTier ??
    data.strategyPreferences?.creditTier ??
    '';

/// The member's own credit answer, falling back to the ladder.
String strategyCreditStage(AppData data) => switch (_creditTier(data)) {
  'building' => 'Beginner',
  'fair' => 'Fair credit',
  'good' => 'Good credit',
  'excellent' => 'Excellent credit',
  _ => data.strategyPlan?.userType ?? 'Unknown',
};

/// What credit a card still to get asks for, when it is more than the member
/// said they have. Null when their answer already meets it.
String? strategyCreditNeeded(AppData data, CreditCard? card) {
  final needed = _creditTiers.indexOf(card?.minimumCreditTier ?? '');
  if (needed < 2 || _creditTiers.indexOf(_creditTier(data)) >= needed) {
    return null;
  }
  return needed == 3 ? 'excellent credit' : 'good credit or better';
}

/// Names of the spending categories with the most money, highest first.
List<String> strategyTopSpending(AppData data) {
  final spending =
      data.monthlySpend.entries.where((entry) => entry.value > 0).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final entry in spending.take(3)) spendingCategoryLabel(entry.key),
  ];
}

/// What a card is for. A card whose rates the member typed has no written use,
/// so its best rates say it.
String cardUseLabel(CreditCard card) {
  if (card.bestUse.trim().isNotEmpty) return card.bestUse.trim();
  if (card.termsUnknown) return 'No rates entered';
  final base = card.modeledRates['other'] ?? 1;
  final best =
      card.modeledRates.entries
          .where((entry) => entry.key != 'other' && entry.value > base)
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
  if (best.isEmpty) return 'Everyday spending';
  final words = [
    for (final entry in best.take(2)) entry.key.replaceAll('_', ' '),
  ].join(' and ');
  return '${words[0].toUpperCase()}${words.substring(1)}';
}

/// A spending key as the questionnaire and the report name it.
String spendingCategoryLabel(String key) => switch (key) {
  'housing' => 'Rent or mortgage',
  'dining' => 'Dining and takeout',
  'groceries' => 'Groceries',
  'gas' => 'Gas & EV charging',
  'travel' => 'Travel',
  'streaming' => 'Streaming subscriptions',
  _ => 'Other everyday spending',
};

/// Whether the report should show a travel focus at all. Cash-back ladders
/// never asked the flights / hotels / both follow-up.
bool strategyShowsTravelFocus(AppData data) {
  final plan = data.strategyPlan;
  if (plan != null) return plan.goal != 'Cash back';
  return data.questionnaireAnswers?.rewardsGoal != 'cash_back';
}

/// The member's own flights / hotels / both answer, not the strategy's travel
/// profile, so the summary repeats what they told us. The questionnaire no
/// longer asks domestic vs international, so that legacy answer is never shown.
String strategyTravelFocus(AppData data) {
  final answers = data.questionnaireAnswers;
  final focus = answers?.travelFocus.isNotEmpty == true
      ? answers!.travelFocus
      : data.strategyPreferences?.travelFocus ?? '';
  if (answers?.rewardsGoal == 'cash_back') return 'Not a priority';
  return switch (focus) {
    'flights' => 'Flights',
    'hotels' => 'Hotels',
    'both' => 'Flights and hotels',
    _ => data.strategyPlan?.travelScope ?? 'Not a priority',
  };
}

class StrategyRoadmapSlot {
  const StrategyRoadmapSlot({
    required this.targetName,
    required this.displayName,
    required this.use,
    required this.note,
    required this.status,
    this.cardId = '',
    this.completedRecommendation = false,
    this.completedOrder = 0,
    this.position = 0,
    this.timing = 'Timing not available',
    this.timingNote =
        'Check your past applications and the issuer’s rules before you apply.',
  });

  final String targetName;
  final String displayName;
  final String use;
  final String note;
  final StrategySlotStatus status;
  final String cardId;
  final bool completedRecommendation;
  final int completedOrder;

  /// 1-based place in the strategy ladder; 0 for a card outside the ladder.
  final int position;
  final String timing;
  final String timingNote;

  bool get isCovered =>
      status == StrategySlotStatus.completed ||
      status == StrategySlotStatus.substituted;
}

/// The plan's cards, then the member's own cards that are outside the plan.
List<StrategyRoadmapSlot> strategyUsageSlots(AppData data) {
  final slots = strategyRoadmapSlots(data);
  final shown = {
    for (final slot in slots)
      if (strategySlotCard(data, slot) case final card?) card.id,
  };
  return [
    ...slots,
    for (final card in data.wallet)
      if (!shown.contains(card.id))
        StrategyRoadmapSlot(
          cardId: card.id,
          targetName: card.name,
          displayName: card.name,
          use: card.bestUse,
          note: card.bestUse,
          status: StrategySlotStatus.completed,
        ),
  ];
}

/// Resolves the selected strategy into wallet-aware roles. Substitutes only
/// appear when the server/playbook has matched one of the member's owned cards;
/// this helper never advertises an unowned alternative.
List<StrategyRoadmapSlot> strategyRoadmapSlots(AppData data) {
  final playbook = data.playbook;
  if (playbook != null) {
    final orderedSteps = playbook.steps
        .where(
          (step) =>
              !step.completedRecommendation ||
              (step.cardId.isNotEmpty &&
                  data.wallet.any((card) => card.id == step.cardId)),
        )
        .toList();
    bool owned(PlaybookStep step) => step.cardId.isEmpty
        ? _walletCardFor(data, step.name) != null
        : data.wallet.any((card) => card.id == step.cardId);
    // Steps run in the plan's own order (card 1, 2, 3 ...). Cards outside the
    // numbered plan follow: owned ones first, then next, later and unavailable.
    int rank(PlaybookStep step) => step.position > 0
        ? step.position
        : 100 +
              (owned(step)
                  ? 0
                  : switch (step.status) {
                      'have' => 0,
                      'next' => 1,
                      'later' => 2,
                      _ => 3,
                    });
    final indexed = orderedSteps.indexed.toList()
      ..sort((a, b) {
        final result = rank(a.$2).compareTo(rank(b.$2));
        return result == 0 ? a.$1.compareTo(b.$1) : result;
      });
    final slots = indexed.map((entry) {
      final step = entry.$2;
      final held = step.cardId.isEmpty
          ? _walletCardFor(data, step.name)
          : data.wallet.where((card) => card.id == step.cardId).firstOrNull;
      final status = held == null ? step.status : 'have';
      final coveredBy = held?.name ?? step.coveredBy.trim();
      final substituted =
          status == 'have' &&
          coveredBy.isNotEmpty &&
          _normalizeCard(coveredBy) != _normalizeCard(step.name);
      return StrategyRoadmapSlot(
        cardId: step.cardId,
        completedRecommendation: step.completedRecommendation,
        completedOrder: step.completedOrder,
        position: step.position,
        targetName: step.name,
        displayName: coveredBy.isNotEmpty
            ? coveredBy
            : step.cardId.isEmpty
            ? step.name
            : data.catalog
                      .where((card) => card.id == step.cardId)
                      .firstOrNull
                      ?.name ??
                  step.name,
        use: step.use,
        note: step.note.isEmpty ? step.use : step.note,
        timing: status == 'have'
            ? step.completedRecommendation
                  ? 'Done'
                  : 'Already covered'
            : status == 'unavailable'
            ? 'Do not apply now'
            : step.timing.isEmpty
            ? 'Timing not available'
            : step.timing,
        timingNote: status == 'have'
            ? 'No new application needed.'
            : step.timingNote.isEmpty
            ? 'RevoCred does not see your past applications. Check the issuer’s rules before you apply.'
            : step.timingNote,
        status: substituted
            ? StrategySlotStatus.substituted
            : switch (status) {
                'have' => StrategySlotStatus.completed,
                'next' => StrategySlotStatus.next,
                'unavailable' => StrategySlotStatus.unavailable,
                _ => StrategySlotStatus.later,
              },
      );
    }).toList();
    final unique = <StrategyRoadmapSlot>[];
    final indexes = <String, int>{};
    for (final slot in slots) {
      final id = slot.cardId.isNotEmpty
          ? slot.cardId
          : strategySlotCard(data, slot)?.id;
      final existing = id == null ? null : indexes[id];
      if (existing == null) {
        if (id != null) indexes[id] = unique.length;
        unique.add(slot);
      } else if (slot.completedRecommendation &&
          !unique[existing].completedRecommendation) {
        unique[existing] = slot;
      }
    }
    // Safety net: one card, one role. A completed recommendation wins over any
    // other slot rendering the same card, matched by exact ID or card name, so
    // a stale family-covered template role can never repeat an issued card.
    final completedIds = <String>{};
    final completedNames = <String>{};
    for (final slot in unique) {
      if (slot.completedRecommendation) {
        if (slot.cardId.isNotEmpty) completedIds.add(slot.cardId);
        completedNames.add(_normalizeCard(slot.displayName));
      }
    }
    final deduped = unique.where((slot) {
      if (slot.completedRecommendation) return true;
      final id = slot.cardId.isNotEmpty
          ? slot.cardId
          : strategySlotCard(data, slot)?.id;
      if (id != null && completedIds.contains(id)) return false;
      return !completedNames.contains(_normalizeCard(slot.displayName));
    }).toList();
    final completed =
        deduped.where((slot) => slot.completedRecommendation).toList()
          ..sort((a, b) {
            final order = a.completedOrder.compareTo(b.completedOrder);
            return order == 0 ? a.cardId.compareTo(b.cardId) : order;
          });
    var index = 0;
    return [
      for (final slot in deduped)
        slot.completedRecommendation ? completed[index++] : slot,
    ];
  }

  final slots = <StrategyRoadmapSlot>[];
  final ladder = data.strategyPlan?.cards ?? const <String>[];
  for (final (index, target) in ladder.indexed) {
    final owned = _walletCardFor(data, target);
    final step = _roadmapStepFor(data, target);
    final status = owned != null
        ? StrategySlotStatus.completed
        : switch (step?.stage.toLowerCase() ?? '') {
            final stage
                when stage.contains('unavailable') ||
                    stage.contains('not currently') =>
              StrategySlotStatus.unavailable,
            final stage when stage.contains('later') =>
              StrategySlotStatus.later,
            _ => StrategySlotStatus.next,
          };
    slots.add(
      StrategyRoadmapSlot(
        targetName: target,
        displayName: owned?.name ?? target,
        position: index + 1,
        use: step?.note ?? '',
        note: step?.note ?? '',
        status: status,
      ),
    );
  }
  if (slots.isNotEmpty) return slots;

  return data.roadmap
      .map(
        (step) => StrategyRoadmapSlot(
          targetName: step.cardId,
          displayName: strategyCardFor(data, step.cardId)?.name ?? step.cardId,
          use: step.note,
          note: step.note,
          status: step.stage.toLowerCase().contains('unavailable')
              ? StrategySlotStatus.unavailable
              : StrategySlotStatus.next,
        ),
      )
      .toList();
}

int strategyCoveredRoleCount(AppData data) =>
    strategyRoadmapSlots(data).where((slot) => slot.isCovered).length;

/// The first card the member can act on in the currently displayed roadmap.
///
/// UI surfaces must use this instead of [UserProfile.nextTarget]. The profile
/// field is persisted independently and can lag behind a newly generated
/// roadmap.
RoadmapStep? strategyNextActionStep(AppData data) {
  final playbook = data.playbook;
  if (playbook != null) {
    // Use the same wallet-aware roles as Strategy; an owned card cannot stay
    // actionable while a just-finished mutation waits for fresh server data.
    for (final slot in strategyRoadmapSlots(data)) {
      if (slot.status != StrategySlotStatus.next) continue;
      return RoadmapStep(
        id: '${playbook.code}-next',
        cardId: slot.cardId.isEmpty ? slot.targetName : slot.cardId,
        stage: 'Consider next',
        note: slot.note,
        estimatedValue: 0,
      );
    }
    return null;
  }
  for (final step in data.roadmap) {
    final stage = step.stage.toLowerCase();
    if (stage.contains('already') ||
        stage.contains('in wallet') ||
        stage.contains('unavailable') ||
        stage.contains('not currently')) {
      continue;
    }
    final card = strategyCardFor(data, step.cardId);
    if (card?.isActive == true || _walletContains(data, step.cardId)) continue;
    return step;
  }
  return null;
}

CreditCard? strategyNextCard(AppData data) {
  if (data.playbook != null) {
    final slot = strategyRoadmapSlots(
      data,
    ).where((slot) => slot.status == StrategySlotStatus.next).firstOrNull;
    return slot == null ? null : strategySlotCard(data, slot);
  }
  final step = strategyNextActionStep(data);
  if (step == null) return null;
  return strategyCardFor(data, step.cardId);
}

String? strategyNextCardName(AppData data) {
  final card = strategyNextCard(data);
  if (card != null) return card.name;
  if (data.playbook != null) {
    return strategyRoadmapSlots(data)
        .where((slot) => slot.status == StrategySlotStatus.next)
        .firstOrNull
        ?.displayName;
  }
  return strategyNextActionStep(data)?.cardId;
}

CreditCard? strategySlotCard(AppData data, StrategyRoadmapSlot slot) {
  if (slot.cardId.isNotEmpty) {
    return [
      ...data.wallet,
      ...data.catalog,
    ].where((card) => card.id == slot.cardId).firstOrNull;
  }
  return strategyCardFor(data, slot.displayName);
}

/// Catalog cards ordered for the strategy screen rather than by seed order.
/// Roadmap cards lead, followed by the remaining cards for broader discovery.
List<CreditCard> strategyComparisonCards(AppData data, {int limit = 4}) {
  final cards = <CreditCard>[];
  void add(CreditCard? card) {
    if (card == null || card.isActive) return;
    if (cards.any((item) => item.id == card.id)) return;
    cards.add(card);
  }

  for (final slot in strategyRoadmapSlots(data)) {
    if (!slot.isCovered) add(strategySlotCard(data, slot));
  }
  final owned = {for (final card in data.wallet) card.id};
  for (final card in data.catalog) {
    if (!owned.contains(card.id)) add(card);
  }
  return cards.take(limit).toList();
}

/// The complete target wallet for the selected strategy, including cards the
/// member already owns. This is distinct from the application roadmap, which
/// should contain only missing cards.
List<CreditCard> strategyTargetCards(AppData data) {
  final targets = <CreditCard>[];
  for (final slot in strategyRoadmapSlots(data)) {
    final card = strategySlotCard(data, slot);
    if (card != null && !targets.any((item) => item.id == card.id)) {
      targets.add(card);
    }
  }
  if (targets.isNotEmpty) return targets;
  for (final step in data.roadmap) {
    final card = strategyCardFor(data, step.cardId);
    if (card != null && !targets.any((item) => item.id == card.id)) {
      targets.add(card);
    }
  }
  return targets;
}

CreditCard? strategyCardFor(AppData data, String identity) {
  final needle = _normalizeCard(identity);
  for (final card in [...data.wallet, ...data.catalog]) {
    if (card.id == identity || _normalizeCard(card.name) == needle) return card;
  }
  for (final card in [...data.wallet, ...data.catalog]) {
    final name = _normalizeCard(card.name);
    if (needle.contains(name) || name.contains(needle)) return card;
  }
  return null;
}

StrategyDigest strategyDigest(AppData data) {
  final plan = data.strategyPlan;
  final nextStep = strategyNextActionStep(data);
  final nextCard = strategyNextCardName(data);
  final questionnaireName = data.questionnaireAnswers?.displayName.trim() ?? '';
  final spending =
      data.monthlySpend.entries.where((entry) => entry.value > 0).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
  return StrategyDigest(
    title: _strategyTitle(
      questionnaireName.isNotEmpty ? questionnaireName : data.profile.name,
    ),
    goal:
        '${plan?.goal ?? 'Rewards'} • ${strategyCreditStage(data)}${strategyShowsTravelFocus(data) ? ' • ${strategyTravelFocus(data)}' : ''}',
    currentCards: data.wallet
        .map(
          (card) => card.termsUnknown
              ? '${card.name} (terms not entered)'
              : card.name,
        )
        .toList(),
    spending: spending
        .take(5)
        .map((entry) => (entry.key, entry.value))
        .toList(),
    nextMove: nextStep == null || nextCard == null
        ? 'No new application is recommended right now. Keep using your current wallet.'
        : 'Consider next: $nextCard${nextStep.note.trim().isEmpty ? '' : ' — ${nextStep.note.trim()}'}',
    usage: data.wallet
        .map((card) => '${card.bestUse}: ${card.name}')
        .where((line) => !line.startsWith(':'))
        .toList(),
    order: data.roadmap.map((step) => '${step.stage}: ${step.cardId}').toList(),
    annualValue: data.projectedYearlyValue,
  );
}

bool _walletContains(AppData data, String identity) {
  final needle = _normalizeCard(identity);
  return data.wallet.any(
    (card) => card.id == identity || _normalizeCard(card.name) == needle,
  );
}

CreditCard? _walletCardFor(AppData data, String identity) {
  final needle = _normalizeCard(identity);
  for (final card in data.wallet) {
    if (card.id == identity || _normalizeCard(card.name) == needle) return card;
  }
  return null;
}

RoadmapStep? _roadmapStepFor(AppData data, String identity) {
  final needle = _normalizeCard(identity);
  for (final step in data.roadmap) {
    if (step.cardId == identity || _normalizeCard(step.cardId) == needle) {
      return step;
    }
    final card = strategyCardFor(data, step.cardId);
    if (card != null && _normalizeCard(card.name) == needle) return step;
  }
  return null;
}

String _normalizeCard(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

String _strategyTitle(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) {
    return 'Your Personalized Credit Card Strategy';
  }
  final firstName = trimmed.split(RegExp(r'\s+')).first;
  final possessive = firstName.toLowerCase().endsWith('s')
      ? "$firstName’"
      : "$firstName’s";
  return '$possessive Personalized Credit Card Strategy';
}
