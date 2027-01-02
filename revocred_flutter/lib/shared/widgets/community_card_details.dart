import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/logic/card_credits.dart';
import '../../core/logic/card_detail_text.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import 'content_layout.dart';
import 'details_dropdown.dart';

const _noRewards =
    'Reward details are not available yet. Check current issuer terms.';
const _noBenefits =
    'Benefit details are not available yet. This does not mean the card has no benefits.';

/// The three things people check first (best reward rates, yearly credits and
/// top perks), with every term in a dropdown underneath. Cards with nothing
/// more to show skip the dropdown. Display only; never a scoring input.
class CardTermsSections extends StatelessWidget {
  const CardTermsSections({required this.card, super.key});

  final CreditCard card;

  static const _topRewards = 3;
  static const _topBenefits = 2;

  @override
  Widget build(BuildContext context) {
    final data = card.communityData;
    final groups = _groupsFor(card);
    final full = _FullCardTerms(card: card);
    final rewards = groups.rewards.take(_topRewards).toList();
    // Perks stand in for credits on cards that have none.
    final perks = groups.credits.isEmpty
        ? groups.benefits.take(_topBenefits).toList()
        : const <String>[];
    final complete =
        data == null &&
        groups.credits.isEmpty &&
        groups.notes.isEmpty &&
        rewards.length == groups.rewards.length &&
        perks.length == groups.benefits.length;
    if (complete) return full;
    final product = context.product;
    return Column(
      key: const ValueKey('card-terms-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        const SectionLabel('Top rewards'),
        const SizedBox(height: 8),
        if (rewards.isEmpty)
          Text(_noRewards, style: TextStyle(color: product.muted)),
        for (final rate in rewards)
          _DetailRow(
            icon: Icons.bolt_outlined,
            iconColor: product.action,
            text: rate,
            maxLines: 2,
          ),
        for (final perk in perks)
          _DetailRow(
            icon: Icons.check_circle_outline,
            iconColor: product.success,
            text: perk,
            maxLines: 2,
          ),
        if (groups.credits.isNotEmpty) ...[
          const SizedBox(height: 4),
          _CreditsGlance(groups: groups),
        ],
        const SizedBox(height: 12),
        DetailsDropdown(
          key: const ValueKey('card-terms-more'),
          title: 'All rewards, credits and benefits',
          child: full,
        ),
      ],
    );
  }
}

CardDetailGroups _groupsFor(CreditCard card) {
  final data = card.communityData;
  final rates = card.pointMultipliers.isEmpty
      ? [card.multiplier]
      : card.pointMultipliers;
  return organizeCardDetails(
    cardId: card.id,
    productId: data?.id ?? '',
    rewards: data != null && data.rewardRates.isNotEmpty
        ? data.rewardRates
        : rates,
    benefits: [
      if (data != null) ...withoutCatalogRepeats(data.benefits, card.benefits),
      ...card.benefits,
    ],
    annualFee: card.annualFee,
  );
}

/// Yearly credit total and the names of the biggest credits, in two lines.
class _CreditsGlance extends StatelessWidget {
  const _CreditsGlance({required this.groups});

  final CardDetailGroups groups;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final total = groups.knownAnnualCreditCents;
    final credits = [...groups.credits]
      ..sort((a, b) => (b.annualCents ?? 0).compareTo(a.annualCents ?? 0));
    final more = credits.length - 3;
    return Column(
      key: const ValueKey('card-credits-glance'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          total > 0
              ? 'Up to ${formatCreditMoney(total)}/yr in credits'
              : '${credits.length} ${credits.length == 1 ? 'credit' : 'credits'}',
          style: TextStyle(
            color: product.success,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${credits.take(3).map((credit) => credit.name).join(', ')}'
          '${more > 0 ? ' +$more more' : ''}',
          style: TextStyle(color: product.muted, fontSize: 12.5, height: 1.35),
        ),
      ],
    );
  }
}

/// Every card term in reading order: Credits, Rewards, Benefits &
/// protections, then notes. Picks the community layout when the card has
/// source data and the catalog layout otherwise.
class _FullCardTerms extends StatelessWidget {
  const _FullCardTerms({required this.card});

  final CreditCard card;

  @override
  Widget build(BuildContext context) {
    final rates = card.pointMultipliers.isEmpty
        ? [card.multiplier]
        : card.pointMultipliers;
    final data = card.communityData;
    if (data != null) {
      return CommunityCardDetails(
        data: data,
        catalogBenefits: card.benefits,
        fallbackRewardRates: rates,
        cardId: card.id,
        annualFee: card.annualFee,
      );
    }
    final product = context.product;
    final groups = _groupsFor(card);
    final pills = groups.rewards
        .where((rate) => !groups.addedRewards.contains(rate))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardCreditsSummary(credits: groups.credits),
        if (pills.isNotEmpty || groups.addedRewards.isNotEmpty) ...[
          const SizedBox(height: 18),
          const SectionLabel('Rewards'),
          const SizedBox(height: 9),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final rate in pills) StatusPill(label: rate)],
        ),
        if (pills.isNotEmpty && groups.addedRewards.isNotEmpty)
          const SizedBox(height: 10),
        for (final rate in groups.addedRewards)
          _DetailRow(icon: Icons.bolt_outlined, text: rate),
        if (groups.benefits.isNotEmpty || groups.credits.isEmpty) ...[
          const SizedBox(height: 16),
          const SectionLabel('Benefits & protections'),
          const SizedBox(height: 9),
          if (groups.benefits.isEmpty)
            Text(_noBenefits, style: TextStyle(color: product.muted)),
          for (final benefit in groups.benefits)
            _DetailRow(
              icon: Icons.check_circle_outline,
              iconColor: product.success,
              text: benefit,
            ),
        ],
        _NotesSection(notes: groups.notes),
      ],
    );
  }
}

/// Card terms for display only; never changes the inputs used for scoring.
class CommunityCardDetails extends StatelessWidget {
  const CommunityCardDetails({
    required this.data,
    this.catalogBenefits = const [],
    this.fallbackRewardRates = const [],
    this.cardId = '',
    this.annualFee = '',
    super.key,
  });

  final CommunityCardData data;
  final List<String> catalogBenefits;
  final List<String> fallbackRewardRates;

  /// Catalog card id; matches reviewed credit rules when given.
  final String cardId;

  /// The fee already shown above these details (e.g. `$325`). When given, a
  /// benefit line that only restates it is not repeated.
  final String annualFee;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final checked = DateTime.tryParse(data.lastVerified);
    final stale =
        checked != null &&
        DateTime.now().toUtc().difference(checked.toUtc()).inDays > 90;
    final groups = organizeCardDetails(
      cardId: cardId,
      productId: data.id,
      rewards: data.rewardRates.isNotEmpty
          ? data.rewardRates
          : fallbackRewardRates,
      benefits: [
        ...withoutCatalogRepeats(data.benefits, catalogBenefits),
        ...catalogBenefits,
      ],
      annualFee: annualFee,
    );
    final shownKeys = {
      for (final line in [
        ...groups.benefits,
        ...groups.hidden,
        ...groups.notes,
        ...groups.rewards,
        for (final credit in groups.credits) credit.name,
      ])
        _detailKey(line),
    };
    final seenPerks = <String>{};
    final travelPerks = [
      for (final perk in withoutCatalogRepeats(
        cardTravelPerkText(data.travelPerks),
        catalogBenefits,
      ))
        if (perk.trim().isNotEmpty &&
            !shownKeys.contains(_detailKey(perk)) &&
            seenPerks.add(_detailKey(perk)))
          perk,
    ];
    final hasBenefits = groups.benefits.isNotEmpty || travelPerks.isNotEmpty;
    final issuerUri = Uri.tryParse(data.issuerUrl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardCreditsSummary(credits: groups.credits),
        const SizedBox(height: 18),
        const SectionLabel('Rewards'),
        if (data.currencyLabel.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            cardDetailText(data.currencyLabel),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
        const SizedBox(height: 8),
        if (groups.rewards.isEmpty)
          Text(_noRewards, style: TextStyle(color: product.muted)),
        for (final rate in groups.rewards)
          _DetailRow(icon: Icons.bolt_outlined, text: rate),
        if (data.redemptionNotes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              cardDetailText(data.redemptionNotes),
              style: TextStyle(color: product.muted, fontSize: 12),
            ),
          ),
        if (hasBenefits || groups.credits.isEmpty) ...[
          const SizedBox(height: 14),
          const SectionLabel('Benefits & protections'),
          const SizedBox(height: 8),
          if (!hasBenefits)
            Text(_noBenefits, style: TextStyle(color: product.muted)),
          for (final benefit in groups.benefits)
            _DetailRow(icon: Icons.info_outline, text: benefit),
          for (final perk in travelPerks)
            _DetailRow(icon: Icons.flight_outlined, text: perk),
          if (travelPerks.isNotEmpty)
            Text(
              'Perks are not extra cash value. Missing details are unknown; check eligibility and current issuer terms.',
              style: TextStyle(color: product.muted, fontSize: 12),
            ),
        ],
        _NotesSection(notes: groups.notes),
        if (data.welcomeOfferDescription.isNotEmpty)
          Material(
            color: Colors.transparent,
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('First-year offer'),
              subtitle: const Text(
                'Not guaranteed; excluded from value estimates',
              ),
              children: [
                Text(cardDetailText(data.welcomeOfferDescription)),
                const SizedBox(height: 10),
              ],
            ),
          ),
        const SizedBox(height: 12),
        if (checked != null)
          Text(
            'Details last verified ${MaterialLocalizations.of(context).formatShortDate(checked)}',
            style: TextStyle(fontSize: 12, color: product.muted),
          ),
        if (stale || checked == null)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(
              checked == null
                  ? 'The verification date is unknown. Check current issuer terms.'
                  : 'These details are over 90 days old. Check current issuer terms.',
              style: TextStyle(color: product.warning, fontSize: 12),
            ),
          ),
        if (issuerUri != null &&
            issuerUri.scheme == 'https' &&
            issuerUri.host.isNotEmpty)
          TextButton(
            onPressed: () async {
              final opened = await launchUrl(
                issuerUri,
                mode: LaunchMode.externalApplication,
                webOnlyWindowName: '_blank',
              );
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Could not open this link. Please try again.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Issuer terms'),
          ),
      ],
    );
  }

  String _detailKey(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

/// The card's dollar credits as a short, scannable list with a yearly total.
/// Renders nothing when the card has no dollar credits.
class CardCreditsSummary extends StatelessWidget {
  const CardCreditsSummary({required this.credits, super.key});

  final List<CardCredit> credits;

  @override
  Widget build(BuildContext context) {
    if (credits.isEmpty) return const SizedBox.shrink();
    final product = context.product;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final total = credits.fold<int>(0, (sum, c) => sum + (c.annualCents ?? 0));
    final uncounted = credits.any((c) => c.annualCents == null);
    return Column(
      key: const ValueKey('card-credits-summary'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        const SectionLabel('Credits'),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          decoration: BoxDecoration(
            color: product.success.withValues(alpha: dark ? .12 : .06),
            border: Border.all(
              color: product.success.withValues(alpha: dark ? .35 : .22),
            ),
            borderRadius: BorderRadius.circular(product.radius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (total > 0)
                Text(
                  'Up to ${formatCreditMoney(total)}/yr in credits',
                  key: const ValueKey('card-credits-total'),
                  style: TextStyle(
                    color: product.success,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              for (var i = 0; i < credits.length; i++) ...[
                if (i > 0 || total > 0)
                  Divider(
                    height: 18,
                    thickness: 1,
                    color: product.border.withValues(alpha: .7),
                  ),
                _CreditRow(credit: credits[i]),
              ],
              const SizedBox(height: 10),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Text(
          [
            'Face value if you use each credit. Enrollment and eligible purchases may be required; terms apply.',
            if (uncounted && total > 0)
              'Credits without a yearly amount are not in the total.',
          ].join(' '),
          style: TextStyle(color: product.muted, fontSize: 12, height: 1.35),
        ),
      ],
    );
  }
}

class _CreditRow extends StatelessWidget {
  const _CreditRow({required this.credit});

  final CardCredit credit;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                credit.amountLabel,
                style: TextStyle(
                  color: product.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  credit.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (credit.detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    credit.detail,
                    style: TextStyle(
                      color: product.muted,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotesSection extends StatelessWidget {
  const _NotesSection({required this.notes});

  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        const SectionLabel('Good to know'),
        const SizedBox(height: 8),
        for (final note in notes)
          _DetailRow(icon: Icons.notes_outlined, text: note),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.text,
    this.iconColor,
    this.maxLines,
  });

  final IconData icon;
  final String text;
  final Color? iconColor;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: iconColor),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}
