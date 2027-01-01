import 'package:flutter/material.dart';

import '../../../core/logic/strategy_digest.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';

/// The member's ladder plan, reduced to what Home shows: the plan's name,
/// how many cards are in place, and the next card with its timing. Counts
/// match the Strategy tab's checklist.
@immutable
class HomeStrategySummary {
  const HomeStrategySummary({
    required this.title,
    required this.done,
    required this.needed,
    this.nextCard,
    this.nextWhen = '',
  });

  final String title;
  final int done;
  final int needed;

  /// The first card the member can act on, or null when nothing is next.
  final String? nextCard;
  final String nextWhen;

  bool get complete => needed > 0 && done >= needed;

  /// Null when the member has no strategy yet (questionnaire not done).
  static HomeStrategySummary? fromData(AppData data) {
    final plan = data.strategyPlan;
    if (plan == null) return null;
    final slots = strategyRoadmapSlots(data);
    final next = slots
        .where((slot) => slot.status == StrategySlotStatus.next)
        .firstOrNull;
    final title = plan.title.trim().isNotEmpty
        ? plan.title.trim()
        : data.playbook?.title.trim() ?? '';
    return HomeStrategySummary(
      title: title.isEmpty ? 'Your card plan' : title,
      done: slots.where((slot) => slot.isCovered).length,
      needed: slots
          .where((slot) => slot.status != StrategySlotStatus.unavailable)
          .length,
      nextCard: next?.displayName,
      nextWhen: next == null ? '' : strategyTimingCaption(next),
    );
  }
}

/// A quiet "Your strategy" block for Home, styled like the other Home panels
/// (surface fill, 17 radius, muted small caps header). It points into the
/// Strategy tab; applying stays there, so there is no Apply button here.
class HomeStrategyPanel extends StatelessWidget {
  const HomeStrategyPanel({
    required this.summary,
    required this.onViewStrategy,
    required this.onBuildStrategy,
    super.key,
  });

  /// Null shows the invitation to build a strategy.
  final HomeStrategySummary? summary;
  final VoidCallback onViewStrategy;
  final VoidCallback onBuildStrategy;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final summary = this.summary;
    return Column(
      key: const ValueKey('home-strategy'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          action: summary == null ? null : 'View strategy',
          onAction: onViewStrategy,
        ),
        const SizedBox(height: 11),
        Material(
          color: product.surface,
          borderRadius: BorderRadius.circular(17),
          child: summary == null
              ? _BuildPrompt(onBuild: onBuildStrategy)
              : InkWell(
                  key: const ValueKey('home-strategy-panel'),
                  onTap: onViewStrategy,
                  borderRadius: BorderRadius.circular(17),
                  child: _PlanBody(summary: summary),
                ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.action, required this.onAction});

  final String? action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Row(
      children: [
        Expanded(
          child: Text(
            'YOUR STRATEGY',
            style: TextStyle(
              color: product.muted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: .3,
            ),
          ),
        ),
        if (action != null)
          InkWell(
            key: const ValueKey('home-strategy-view'),
            onTap: onAction,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                action!,
                style: TextStyle(
                  color: product.action,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PlanBody extends StatelessWidget {
  const _PlanBody({required this.summary});

  final HomeStrategySummary summary;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final progress = '${summary.done} of ${summary.needed} in place';
    final next = summary.nextCard;
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            summary.title,
            key: const ValueKey('home-strategy-title'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: product.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          // Same order as the Strategy checklist: plan, count, then bar.
          Text(
            progress,
            key: const ValueKey('home-strategy-progress'),
            style: TextStyle(
              color: product.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            label: '${summary.done} of ${summary.needed} cards in place',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: summary.needed == 0
                    ? 0
                    : (summary.done / summary.needed).clamp(0, 1).toDouble(),
                minHeight: 5,
                backgroundColor: product.subtle,
                color: product.success,
              ),
            ),
          ),
          const SizedBox(height: 11),
          if (next != null)
            Text.rich(
              key: const ValueKey('home-strategy-next'),
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Next: ',
                    style: TextStyle(color: product.muted),
                  ),
                  TextSpan(
                    text: next,
                    style: TextStyle(
                      color: product.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (summary.nextWhen.isNotEmpty)
                    TextSpan(
                      text: ' · ${summary.nextWhen}',
                      style: TextStyle(color: product.muted),
                    ),
                ],
              ),
              style: const TextStyle(fontSize: 12, height: 1.35),
            )
          else
            Text(
              summary.complete
                  ? 'Every card in your plan is in place.'
                  : 'No new application is recommended right now.',
              key: const ValueKey('home-strategy-next'),
              style: TextStyle(
                color: product.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
        ],
      ),
    );
  }
}

class _BuildPrompt extends StatelessWidget {
  const _BuildPrompt({required this.onBuild});

  final VoidCallback onBuild;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Answer a few questions and RevoCred will lay out which cards to get, and in what order.',
            key: const ValueKey('home-strategy-empty'),
            style: TextStyle(color: product.muted, fontSize: 12, height: 1.35),
          ),
          TextButton(
            key: const ValueKey('home-strategy-build'),
            onPressed: onBuild,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Build my strategy'),
          ),
        ],
      ),
    );
  }
}
