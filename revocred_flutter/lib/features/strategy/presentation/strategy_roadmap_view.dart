import 'package:flutter/material.dart';

import '../../../core/logic/money.dart';
import '../../../core/logic/playbook.dart';
import '../../../core/logic/strategy_digest.dart';
import '../../../core/logic/strategy_report_copy.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/content_layout.dart';
import '../../../shared/widgets/credit_card_view.dart';
import '../../../shared/widgets/details_dropdown.dart';
import 'report_branding.dart';

/// The canonical, reusable presentation of a RevoCred strategy.
///
/// Leads with the next move and a short card plan; everything else sits in
/// labeled dropdowns. The PDF export keeps the full details written out.
class StrategyRoadmapView extends StatelessWidget {
  const StrategyRoadmapView({
    super.key,
    required this.data,
    this.showStatus = true,
  });

  final AppData data;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final digest = strategyDigest(data);
    final plan = data.strategyPlan!;
    final slots = strategyRoadmapSlots(data);
    final covered = slots.where((slot) => slot.isCovered).length;
    final product = context.product;

    return Column(
      key: const ValueKey('strategy-roadmap-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 20,
            runSpacing: 16,
            children: [
              const SizedBox(
                width: 290,
                child: FittedBox(
                  alignment: Alignment.center,
                  fit: BoxFit.scaleDown,
                  child: ReportBrand(),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) => SizedBox(
                  width: constraints.maxWidth.clamp(0, 290),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ReportScore(score: data.pointsValue),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: product.sectionGap),
        _StrategyHero(data: data, digest: digest, showStatus: showStatus),
        if (data.wallet.isNotEmpty) ...[
          const SizedBox(height: 12),
          _YearlyValue(value: data.projectedYearlyValue),
        ],
        SizedBox(height: product.sectionGap),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            const SectionLabel('Your strategy roadmap'),
            Text(
              '$covered OF ${slots.length} CARDS IN PLACE',
              style: TextStyle(
                color: product.muted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (data.playbook?.preStep case final preStep?) ...[
          _PreStepTile(preStep: preStep),
          const SizedBox(height: 12),
        ],
        if (slots.isEmpty)
          AppPanel(
            child: Text(
              'No new application is recommended right now. Keep using your current wallet and review the plan when your needs change.',
              style: TextStyle(color: product.muted, height: 1.45),
            ),
          )
        else
          Column(
            key: const ValueKey('strategy-timeline'),
            children: [
              for (final (index, slot) in slots.indexed) ...[
                if (index > 0) const SizedBox(height: 10),
                _PlanStep(
                  number: index + 1,
                  slot: slot,
                  card: strategySlotCard(data, slot),
                  creditNeeded: strategyCreditNeeded(
                    data,
                    strategySlotCard(data, slot),
                  ),
                ),
              ],
            ],
          ),
        SizedBox(height: product.sectionGap),
        const SectionLabel('More details'),
        const SizedBox(height: 10),
        for (final (index, section) in [
          if (data.wallet.isNotEmpty)
            DetailsDropdown(
              key: const ValueKey('report-section-wallet'),
              icon: Icons.credit_card_outlined,
              title: 'Cards you already have',
              summary:
                  '${data.wallet.length} ${data.wallet.length == 1 ? 'card' : 'cards'} in your wallet',
              child: _OwnedWallet(data: data),
            ),
          if (slots.isNotEmpty)
            DetailsDropdown(
              key: const ValueKey('report-section-together'),
              icon: Icons.settings_suggest_outlined,
              title: 'How your cards work together',
              summary: 'Which card to use for what',
              child: _HowTheyWorkTogether(data: data),
            ),
          if (data.playbook?.categoryGuide case final guide?
              when guide.isNotEmpty)
            DetailsDropdown(
              key: const ValueKey('report-section-categories'),
              icon: Icons.category_outlined,
              title: 'Best cards by spending category',
              summary: '${guide.length} categories',
              child: _CategoryGuide(guide: guide),
            ),
          DetailsDropdown(
            key: const ValueKey('report-section-answers'),
            icon: Icons.person_outline,
            title: 'Your answers',
            summary: 'Goal, credit and spending',
            child: _OverviewGrid(data: data, plan: plan),
          ),
          DetailsDropdown(
            key: const ValueKey('report-section-method'),
            icon: Icons.info_outline,
            title: 'How this plan works',
            summary: data.wallet.isEmpty
                ? 'Card order and spacing'
                : 'Card order, spacing and the yearly estimate',
            child: _PlanMethod(data: data),
          ),
        ].indexed) ...[if (index > 0) const SizedBox(height: 10), section],
        SizedBox(height: product.sectionGap),
        const _EducationReminder(),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xff101018),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 24,
            runSpacing: 12,
            children: [
              const SizedBox(width: 205, child: ReportBrand(onDark: true)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SAME SPENDING. MORE REWARDS.',
                    style: TextStyle(
                      color: reportPurpleOnDark,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Text(
                    'Plan today. Earn more tomorrow.',
                    style: TextStyle(fontSize: 12, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OwnedWallet extends StatelessWidget {
  const _OwnedWallet({required this.data});

  final AppData data;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strategyOwnedCardsExplanation,
          style: TextStyle(color: product.muted, fontSize: 12, height: 1.4),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(12) > 16;
            final columns = largeText
                ? 1
                : constraints.maxWidth >= 700
                ? 3
                : constraints.maxWidth >= 320
                ? 2
                : 1;
            const gap = 12.0;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in data.wallet)
                  SizedBox(
                    width: width,
                    child: AppPanel(
                      key: ValueKey('strategy-owned-card-${card.id}'),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                color: product.success,
                                size: 16,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'Already owned',
                                  maxLines: 2,
                                  style: TextStyle(
                                    color: product.success,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          LayoutBuilder(
                            builder: (context, constraints) => CreditCardArt(
                              card: card,
                              width: constraints.maxWidth,
                              height: constraints.maxWidth / 1.586,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            card.name,
                            maxLines: 3,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          if (data.playbook?.steps.any(
                                (step) =>
                                    step.completedRecommendation &&
                                    step.cardId == card.id,
                              ) ==
                              true) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Done: this was in your plan',
                              maxLines: 3,
                              style: TextStyle(
                                color: product.success,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          if (card.termsUnknown) ...[
                            const SizedBox(height: 6),
                            Text(
                              'No rates entered, so it is not in your score.',
                              style: TextStyle(
                                color: product.muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _StrategyHero extends StatelessWidget {
  const _StrategyHero({
    required this.data,
    required this.digest,
    required this.showStatus,
  });

  final AppData data;
  final StrategyDigest digest;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final plan = data.strategyPlan!;
    return Container(
      key: const ValueKey('strategy-summary'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: product.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showStatus)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // Ladder codes (S10-S17) are internal; members see the title.
                _HeroPill(
                  label: plan.title.isEmpty
                      ? 'YOUR STRATEGY'
                      : plan.title.toUpperCase(),
                ),
              ],
            ),
          if (showStatus) const SizedBox(height: 18),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: digest.title
                      .replaceFirst('Credit Card Strategy', '')
                      .toUpperCase(),
                ),
                TextSpan(
                  text: 'CREDIT CARD STRATEGY',
                  style: TextStyle(color: product.action),
                ),
              ],
            ),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: product.ink,
              fontFamily: 'Anton',
              fontSize: MediaQuery.sizeOf(context).width >= 800 ? 48 : 34,
              fontWeight: FontWeight.w400,
              height: 1.04,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'A ${strategyRoadmapSlots(data).length}-card plan to get more rewards and reach your goals. You have ${data.wallet.length} ${data.wallet.length == 1 ? 'card' : 'cards'} now.',
            style: TextStyle(color: product.ink, fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('strategy-next-action'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_awesome, color: product.action, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'YOUR NEXT MOVE',
                        style: TextStyle(
                          color: product.action,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: .9,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        digest.nextMove,
                        style: TextStyle(
                          color: product.ink,
                          fontWeight: FontWeight.w800,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: context.product.action.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: context.product.action,
        fontSize: 10,
        fontWeight: FontWeight.w900,
        letterSpacing: .6,
      ),
    ),
  );
}

class _OverviewGrid extends StatelessWidget {
  const _OverviewGrid({required this.data, required this.plan});
  final AppData data;
  final StrategyPlan plan;

  @override
  Widget build(BuildContext context) {
    final spending = strategyTopSpending(data);
    // Only what the member answered. Cash-back ladders have no travel
    // follow-up, and someone may enter no spending at all.
    final items = [
      (Icons.track_changes, 'Your goal', plan.goal),
      (Icons.insights_outlined, 'Credit', strategyCreditStage(data)),
      if (strategyShowsTravelFocus(data))
        (Icons.flight_takeoff, 'Travel focus', strategyTravelFocus(data)),
      if (spending.isNotEmpty)
        (Icons.shopping_cart_outlined, 'Top spending', spending.join(', ')),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? items.length
            : constraints.maxWidth >= 480
            ? 2
            : 1;
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        // A lone tile on the last row spans it, so an odd count leaves no gap.
        final orphan = items.length % columns == 1 && columns > 1;
        return Wrap(
          key: const ValueKey('strategy-overview-grid'),
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (index, item) in items.indexed)
              SizedBox(
                width: orphan && index == items.length - 1
                    ? constraints.maxWidth
                    : width,
                child: _OverviewTile(
                  icon: item.$1,
                  label: item.$2,
                  value: item.$3,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _OverviewTile extends StatelessWidget {
  const _OverviewTile({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => _ReportPanel(
    padding: const EdgeInsets.all(15),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: context.product.action, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  fontSize: 17,
                  fontFamily: 'Anton',
                  letterSpacing: .65,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: TextStyle(
                  color: context.product.muted,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One card in the plan: art, status, name and timing at a glance, with the
/// reason, eligibility and benefits in its dropdown.
class _PlanStep extends StatelessWidget {
  const _PlanStep({
    required this.number,
    required this.slot,
    required this.card,
    required this.creditNeeded,
  });

  final int number;
  final StrategyRoadmapSlot slot;
  final CreditCard? card;

  /// The credit this card asks for, when it is more than the member has.
  final String? creditNeeded;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final benefits = card?.benefits.take(3).toList() ?? const <String>[];
    final isNext = slot.status == StrategySlotStatus.next;
    final substituted = slot.status == StrategySlotStatus.substituted;
    final header = slot.completedRecommendation
        ? 'COMPLETED'
        : switch (slot.status) {
            StrategySlotStatus.completed => 'IN YOUR WALLET',
            StrategySlotStatus.substituted => 'YOUR CARD DOES THIS JOB',
            StrategySlotStatus.next => 'RECOMMENDED NEXT',
            StrategySlotStatus.later => 'LATER',
            StrategySlotStatus.unavailable => 'NOT NEEDED NOW',
          };
    final eligibility =
        slot.status == StrategySlotStatus.next ||
            slot.status == StrategySlotStatus.later
        ? creditNeeded
        : null;
    final muted = TextStyle(color: product.muted, fontSize: 13, height: 1.4);
    return Material(
      key: isNext
          ? const ValueKey('strategy-next-details')
          : ValueKey('strategy-roadmap-card-$number'),
      color: product.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: isNext ? product.action : product.border,
          width: isNext ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(product.radius),
      ),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Row(
          children: [
            if (card case final card?) ...[
              CreditCardArt(card: card, width: 72, height: 72 / 1.586),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slot.position > 0
                        ? 'CARD ${slot.position}: $header'
                        : header,
                    style: TextStyle(
                      color: slot.isCovered
                          ? product.success
                          : isNext
                          ? product.action
                          : product.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    card?.name ?? slot.displayName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    strategyTimingCaption(slot),
                    style: TextStyle(
                      color: product.muted,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                  // The cost of a card still to get, visible without opening.
                  if (card case final card? when !slot.isCovered)
                    Text(
                      '${card.annualFee} annual fee',
                      style: TextStyle(
                        color: product.muted,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  // Visible without opening, so nobody applies too early.
                  if (eligibility != null)
                    Text(
                      'Needs $eligibility',
                      style: TextStyle(
                        color: product.warning,
                        fontSize: 12,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        children: [
          Text(
            slot.note.isNotEmpty
                ? slot.note
                : slot.isCovered
                ? 'This role is already covered by your current wallet.'
                : 'This card fills the ${slot.targetName} role in your strategy.',
            style: muted,
          ),
          if (substituted) ...[
            const SizedBox(height: 8),
            Text(
              'Keep this card for the ${slot.targetName} role. No replacement application is needed.',
              style: muted,
            ),
          ] else if (!slot.isCovered) ...[
            const SizedBox(height: 8),
            Text(slot.timingNote, style: muted),
          ],
          if (eligibility != null) ...[
            const SizedBox(height: 8),
            Text(
              number == 1
                  ? 'This card usually needs $eligibility. First pay every bill on time and keep your balances low. Many banks can show your chances before you apply, without affecting your score.'
                  : 'This card usually needs $eligibility. Paying the earlier cards on time helps you get there, so wait until your credit is ready.',
              style: TextStyle(
                color: product.warning,
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (benefits.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final benefit in benefits) _CheckLine(text: benefit),
          ],
        ],
      ),
    );
  }
}

/// The non-card step before card 1 on beginner ladders. Shown as an action,
/// never as a card application.
class _PreStepTile extends StatelessWidget {
  const _PreStepTile({required this.preStep});
  final PlaybookPreStep preStep;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final first = preStep.isFirst;
    return Container(
      key: const ValueKey('strategy-pre-step'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: first ? product.action.withValues(alpha: .08) : product.surface,
        borderRadius: BorderRadius.circular(product.radius),
        border: Border.all(color: first ? product.action : product.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            first ? Icons.account_balance_outlined : Icons.check_circle,
            color: product.action,
            size: 26,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  first ? 'BEFORE CARD 1' : 'BEFORE CARD 1: DONE OR SKIPPED',
                  style: TextStyle(
                    color: product.action,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: .8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  preStep.action,
                  style: const TextStyle(
                    fontFamily: 'Anton',
                    fontSize: 19,
                    letterSpacing: .3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  preStep.note,
                  style: TextStyle(
                    color: product.muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The client's best-card-per-category table. Reference only; the ladder
/// above decides what to apply for.
class _CategoryGuide extends StatelessWidget {
  const _CategoryGuide({required this.guide});
  final List<CategoryPick> guide;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Column(
      key: const ValueKey('strategy-category-guide'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Strong cards for each kind of spending. This list does not change your plan or its order.',
          style: TextStyle(color: product.muted, fontSize: 12, height: 1.4),
        ),
        const SizedBox(height: 10),
        for (final row in guide)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 118,
                  child: Text(
                    row.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    row.cards.join(', '),
                    style: TextStyle(color: product.muted, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CheckLine extends StatelessWidget {
  const _CheckLine({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_circle, color: context.product.action, size: 17),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
      ],
    ),
  );
}

class _HowTheyWorkTogether extends StatelessWidget {
  const _HowTheyWorkTogether({required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final slots = strategyUsageSlots(data);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = MediaQuery.textScalerOf(context).scale(12) > 16
            ? 1
            : constraints.maxWidth >= 420
            ? 4
            : constraints.maxWidth >= 240
            ? 2
            : 1;
        final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 14,
          children: [
            for (final slot in slots)
              SizedBox(
                width: width,
                child: _UsageTile(data: data, slot: slot, width: width),
              ),
          ],
        );
      },
    );
  }
}

class _UsageTile extends StatelessWidget {
  const _UsageTile({
    required this.data,
    required this.slot,
    required this.width,
  });
  final AppData data;
  final StrategyRoadmapSlot slot;
  final double width;

  @override
  Widget build(BuildContext context) {
    final card = strategySlotCard(data, slot);
    final use = card == null ? slot.use : cardUseLabel(card);
    return Column(
      children: [
        Icon(_useIcon(use), color: context.product.action, size: 30),
        const SizedBox(height: 6),
        Text(
          use,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        if (card != null)
          CreditCardArt(card: card, width: width, height: width / 1.6),
        const SizedBox(height: 8),
        Text(
          slot.displayName,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          slot.isCovered
              ? 'Ready to use'
              : slot.status == StrategySlotStatus.unavailable
              ? 'Not needed now'
              : 'Once you have it',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: context.product.muted),
        ),
      ],
    );
  }
}

/// The yearly estimate in one line; "How this plan works" explains it.
class _YearlyValue extends StatelessWidget {
  const _YearlyValue({required this.value});
  final int value;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Container(
      key: const ValueKey('strategy-net-value'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: Border.all(color: product.action),
        color: product.action.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(product.radius),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Estimated yearly value of your current cards',
              style: TextStyle(fontSize: 13, height: 1.3),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            formatDollars(value),
            style: TextStyle(
              fontFamily: 'Anton',
              fontSize: 26,
              color: product.action,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanMethod extends StatelessWidget {
  const _PlanMethod({required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final parts = [
      ('Card order', strategyRolesExplanation),
      ('Application spacing', strategyEligibilityExplanation),
      if (data.wallet.isNotEmpty)
        ('Yearly estimate', strategyValueExplanation(data)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, part) in parts.indexed) ...[
          if (index > 0) const SizedBox(height: 12),
          Text(
            part.$1,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 3),
          Text(
            part.$2,
            style: TextStyle(color: product.muted, fontSize: 12, height: 1.45),
          ),
        ],
      ],
    );
  }
}

class _EducationReminder extends StatelessWidget {
  const _EducationReminder();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('strategy-education-reminder'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.product.action.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(context.product.radius),
      border: Border.all(color: context.product.action.withValues(alpha: .2)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.school_outlined,
              color: context.product.action,
              size: 22,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Keep rewards in perspective',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Pay every statement balance in full, space applications, and verify current issuer terms before applying. Interest can erase the value of rewards.',
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: context.product.muted,
          ),
        ),
      ],
    ),
  );
}

IconData _useIcon(String use) {
  final text = use.toLowerCase();
  if (text.contains('travel') || text.contains('transfer')) return Icons.flight;
  if (text.contains('dining')) return Icons.restaurant;
  if (text.contains('grocer')) return Icons.shopping_cart_outlined;
  if (text.contains('rotating')) return Icons.category_outlined;
  return Icons.shopping_bag_outlined;
}

class _ReportPanel extends StatelessWidget {
  const _ReportPanel({
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xff211a30)
          : const Color(0xfff6f2ff),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}
