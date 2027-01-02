import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logic/card_line.dart';
import '../../../core/logic/card_search.dart';
import '../../../core/logic/strategy_digest.dart';
import '../../../core/models/app_models.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/content_layout.dart';
import '../../../shared/widgets/issuer_mark.dart';
import '../../cards/presentation/card_details_sheet.dart';
import '../../education/presentation/cheat_sheet_entry.dart';
import '../../explore/presentation/explore_rewards_entry.dart';
import 'strategy_checklist.dart';

class StrategyScreen extends ConsumerStatefulWidget {
  const StrategyScreen({super.key});

  @override
  ConsumerState<StrategyScreen> createState() => _StrategyScreenState();
}

class _StrategyScreenState extends ConsumerState<StrategyScreen> {
  final searchController = TextEditingController();
  String query = '';

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appControllerProvider).data!;
    final product = context.product;
    final results = searchCards(data.catalog, query).take(8).toList();
    final playbook = data.playbook;
    final popular = strategyComparisonCards(data);

    return ContentLayout(
      maxWidth: 1040,
      children: [
        if (data.strategyPlan != null) ...[
          StrategyChecklist(data: data, onCardDetails: _showDetails),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('strategy-open-share-report'),
            onPressed: () => context.push('/strategy-report'),
            icon: const Icon(Icons.ios_share_outlined),
            label: const Text('See the full plan & share it'),
          ),
        ] else
          AppPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Build your personalized strategy',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 7),
                const Text(
                  'Complete the questionnaire to create your application roadmap.',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => context.push('/questionnaire'),
                  child: const Text('Build my strategy'),
                ),
              ],
            ),
          ),
        // Points Simulator: what the plan's cards earn and where it goes.
        SizedBox(height: product.sectionGap),
        const SectionLabel('Your rewards'),
        const SizedBox(height: 10),
        const ExploreRewardsEntry(panel: true),
        const SizedBox(height: 14),
        const CheatSheetEntry(),
        if (playbook != null && playbook.unused.isNotEmpty) ...[
          SizedBox(height: product.sectionGap),
          const SectionLabel('Your other cards'),
          const SizedBox(height: 10),
          AppPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final card in playbook.unused)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('${card.name}: ${card.note}'),
                  ),
              ],
            ),
          ),
        ],
        SizedBox(height: product.sectionGap),
        const SectionLabel('Look up a card'),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('card-search-field'),
          controller: searchController,
          onChanged: (value) => setState(() => query = value),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Card, bank or reward',
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    key: const ValueKey('strategy-clear-search'),
                    tooltip: 'Clear search',
                    onPressed: () {
                      searchController.clear();
                      setState(() => query = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        if (query.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _SearchResults(results: results, onDetails: _showDetails),
        ],
        SizedBox(height: product.sectionGap),
        Row(
          children: [
            const Expanded(child: SectionLabel('Cards worth comparing')),
            if (ref.watch(appConfigProvider).useMocks)
              Text(
                'DEMO CATALOG',
                style: TextStyle(
                  color: product.muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .8,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 12.0;
            final columns = constraints.maxWidth >= 700 ? 2 : 1;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final card in popular)
                  SizedBox(
                    width: width,
                    child: _PopularCard(
                      card: card,
                      onDetails: () => _showDetails(card),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  void _showDetails(CreditCard card) => showCatalogCardDetails(context, card);
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.results, required this.onDetails});

  final List<CreditCard> results;
  final ValueChanged<CreditCard> onDetails;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return AppPanel(
        child: Row(
          children: [
            Icon(Icons.search_off, color: context.product.muted),
            const SizedBox(width: 11),
            const Expanded(child: Text('No cards match this search yet.')),
          ],
        ),
      );
    }
    return AppPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: SectionLabel(
              results.length == 1
                  ? '1 matching card'
                  : '${results.length} matching cards',
            ),
          ),
          for (var index = 0; index < results.length; index++) ...[
            if (index > 0) Divider(height: 1, color: context.product.border),
            _SearchResult(
              card: results[index],
              onTap: () => onDetails(results[index]),
            ),
          ],
        ],
      ),
    );
  }
}

class _SearchResult extends StatelessWidget {
  const _SearchResult({required this.card, required this.onTap});

  final CreditCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: ListTile(
      key: ValueKey('search-result-${card.id}'),
      contentPadding: const EdgeInsets.symmetric(vertical: 5),
      onTap: onTap,
      leading: IssuerMark(issuer: card.issuer, size: 44),
      title: Text(
        card.name,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        '${card.issuer} · Up to ${card.multiplier} · ${annualFeeLabel(card.annualFee)}',
      ),
      trailing: const Icon(Icons.arrow_forward, size: 17),
    ),
  );
}

class _PopularCard extends StatelessWidget {
  const _PopularCard({required this.card, required this.onDetails});

  final CreditCard card;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) => Material(
    key: ValueKey('strategy-comparison-${card.id}'),
    color: context.product.surface,
    borderRadius: BorderRadius.circular(context.product.radius),
    child: InkWell(
      onTap: onDetails,
      borderRadius: BorderRadius.circular(context.product.radius),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          children: [
            IssuerMark(issuer: card.issuer, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Up to ${card.multiplier} · ${annualFeeLabel(card.annualFee)}',
                    style: TextStyle(
                      color: context.product.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward, size: 17, color: context.product.action),
          ],
        ),
      ),
    ),
  );
}
