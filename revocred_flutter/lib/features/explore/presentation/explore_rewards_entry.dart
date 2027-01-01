import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logic/explore_rewards.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/content_layout.dart';

/// User-facing name of the simulator (route and code keep "explore rewards").
const pointsSimulatorTitle = 'Points Simulator';

/// The client's subheading for the simulator, on its entry cards and screen.
const pointsSimulatorSubheading =
    'See how many points your cards can earn you, and see where those points can take you.';

/// Card that opens the Points Simulator with the member's own annual points.
/// Home shows it as a bordered card; Strategy passes [panel] so it matches
/// the other Strategy panels.
class ExploreRewardsEntry extends ConsumerWidget {
  const ExploreRewardsEntry({super.key, this.panel = false});

  /// Render as an [AppPanel], like the Strategy screen's sections.
  final bool panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = context.product;
    final state = ref.watch(appControllerProvider);
    final data = state.data;
    final wallet = data == null
        ? WalletEarning.example
        : walletEarning(
            data,
            ownWallet: isOwnWallet(data, authenticated: state.isAuthenticated),
          );
    final points = wallet.annualPoints.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final content = Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: product.action.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.travel_explore, color: product.action),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pointsSimulatorTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                pointsSimulatorSubheading,
                style: TextStyle(color: product.muted, fontSize: 13),
              ),
              if (wallet.personalized) ...[
                const SizedBox(height: 6),
                Text(
                  wallet.cashBack
                      ? 'Your cards earn about \$${wallet.annualDollars.round()} cash back a year.'
                      : 'Your cards earn about $points points a year.',
                  style: TextStyle(
                    color: product.action,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
        Icon(Icons.chevron_right, color: product.muted),
      ],
    );
    void open() => context.push('/explore-rewards');
    if (panel) {
      return AppPanel(
        key: const ValueKey('strategy-points-simulator'),
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('strategy-points-simulator-open'),
            borderRadius: BorderRadius.circular(product.radius),
            onTap: open,
            child: Padding(
              padding: EdgeInsets.all(product.panelPadding),
              child: content,
            ),
          ),
        ),
      );
    }
    return Material(
      color: product.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(product.radius),
        side: BorderSide(color: product.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('explore-rewards-entry'),
        onTap: open,
        child: Padding(padding: const EdgeInsets.all(16), child: content),
      ),
    );
  }
}
