import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logic/card_art.dart';
import '../../../core/models/affiliate_offer.dart';
import '../../../core/models/app_models.dart';
import '../../../core/state/affiliate_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../logic/category_top_cards.dart';

/// "Top cards for {category}": the client's category table on Home. These are
/// strong cards for the purchase type, owned or not. They are guidance; the
/// strategy ladder still decides what to apply for next.
class CategoryTopCardsSection extends ConsumerWidget {
  const CategoryTopCardsSection({
    required this.category,
    required this.cards,
    required this.onDetails,
    super.key,
  });

  /// The Home category label, e.g. "Dining".
  final String category;
  final List<CategoryTopCard> cards;
  final ValueChanged<CreditCard> onDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (cards.isEmpty) return const SizedBox.shrink();
    final product = context.product;
    final links = [
      for (final item in cards)
        if (item.card != null && !item.owned)
          ref.watch(
            applicationForCardProvider((
              placement: ApplyPlacement.recommendation,
              cardId: item.card!.id,
            )),
          ),
    ].whereType<ApplicationLink>().where((link) => link.isCurrent).toList();
    final description = homeCategoryDescriptions[category]?.trim() ?? '';
    // Not an Ink: that is painted by the page, which leaves it behind when the
    // section moves.
    return Container(
      key: const ValueKey('home-category-top-cards'),
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 8),
      decoration: BoxDecoration(
        color: product.surface,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Top cards for $category',
              key: const ValueKey('home-category-top-cards-title'),
              style: TextStyle(
                color: product.ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description.isNotEmpty
                  ? description
                  : 'Cards that stand out for this kind of purchase, whether or not you have them. Your strategy still decides what to apply for next.',
              style: TextStyle(
                color: product.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) Divider(height: 1, color: product.border),
              _TopCardRow(item: cards[i], onDetails: onDetails),
            ],
            if (links.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                child: Text(
                  '${links.any((link) => link.isAffiliate) ? affiliateDisclosure : 'Official issuer links. RevoCred earns no commission from these links.'} Apply opens an external site. Review current terms; approval is not guaranteed.',
                  key: const ValueKey('home-category-top-cards-disclosure'),
                  style: TextStyle(color: product.muted, fontSize: 10.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TopCardRow extends ConsumerStatefulWidget {
  const _TopCardRow({required this.item, required this.onDetails});

  final CategoryTopCard item;
  final ValueChanged<CreditCard> onDetails;

  @override
  ConsumerState<_TopCardRow> createState() => _TopCardRowState();
}

class _TopCardRowState extends ConsumerState<_TopCardRow> {
  bool opening = false;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final item = widget.item;
    final card = item.card;
    final link = card == null || item.owned
        ? null
        : ref.watch(
            applicationForCardProvider((
              placement: ApplyPlacement.recommendation,
              cardId: card.id,
            )),
          );
    final detail = [
      if (item.earnLabel.isNotEmpty) item.earnLabel,
      if (item.note.isNotEmpty) item.note,
    ].join(' · ');
    final keyId = card?.id ?? item.tableName;
    return Semantics(
      button: card != null,
      child: InkWell(
        key: ValueKey('home-top-card-$keyId'),
        onTap: card == null ? null : () => widget.onDetails(card),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 68,
                child: AspectRatio(
                  aspectRatio: 2400 / 1512,
                  child: Image.asset(
                    card == null
                        ? cardArtAssetForName(item.tableName)
                        : cardArtAsset(card),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          item.displayName,
                          style: TextStyle(
                            color: product.ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (item.owned)
                          Container(
                            key: ValueKey('home-top-card-owned-$keyId'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: product.success.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'IN YOUR WALLET',
                              style: TextStyle(
                                color: product.success,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .4,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: product.muted,
                          fontSize: 11.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      card == null
                          ? 'Not in the RevoCred catalog yet'
                          : 'Annual fee ${card.annualFee}',
                      style: TextStyle(color: product.muted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              if (link != null && link.isCurrent)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: OutlinedButton.icon(
                    key: ValueKey('home-top-card-apply-$keyId'),
                    onPressed: opening ? null : () => _open(link),
                    style: OutlinedButton.styleFrom(
                      // Apple's smallest comfortable tap size.
                      minimumSize: const Size(64, 44),
                      visualDensity: VisualDensity.standard,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.open_in_new, size: 14),
                    label: const Text('Apply'),
                  ),
                )
              else if (card != null)
                Icon(Icons.chevron_right, color: product.muted),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _open(ApplicationLink link) async {
    if (!link.isCurrent) {
      ref.invalidate(affiliateOffersProvider);
      return;
    }
    setState(() => opening = true);
    try {
      if (!await ref.read(applicationLauncherProvider)(link.uri)) {
        throw StateError('Cannot open browser');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open the application link. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }
}
