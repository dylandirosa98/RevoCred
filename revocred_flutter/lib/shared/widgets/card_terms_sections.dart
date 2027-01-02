import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/logic/card_credits.dart';
import '../../core/logic/money.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import 'content_layout.dart';
import 'details_dropdown.dart';
import 'notice.dart';

const _noRewards =
    'RevoCred does not have this card’s reward details yet. Check with the issuer.';
const _noBenefits =
    'RevoCred does not have this card’s benefits yet. Check with the issuer.';

/// Closes every card view.
const cardTermsReminder =
    'Rates, fees and benefits can change. Check the issuer’s terms before you apply. For education only.';

/// Opens the issuer's own page for a card in the browser.
class IssuerTermsLink extends StatelessWidget {
  const IssuerTermsLink({required this.url, super.key});

  final String url;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: () => _open(context),
      child: const Text('See the issuer’s terms'),
    ),
  );

  Future<void> _open(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (_) {
      /* Explained below. */
    }
    if (opened || !context.mounted) return;
    showNotice(context, 'Could not open this link. Please try again.');
  }
}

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
    final groups = _groupsFor(card);
    final full = _FullCardTerms(card: card);
    final rewards = groups.topRewards(_topRewards);
    // Perks stand in for credits on cards that have none.
    final perks = groups.credits.isEmpty
        ? groups.benefits.take(_topBenefits).toList()
        : const <String>[];
    final complete =
        card.sourceUrl.isEmpty &&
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
            maxLines: _briefLines(context),
          ),
        for (final perk in perks)
          _DetailRow(
            icon: Icons.check_circle_outline,
            iconColor: product.success,
            text: perk,
            maxLines: _briefLines(context),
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

/// Two lines, or enough for the same words when the phone's text is larger.
int _briefLines(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) > 19 ? 6 : 2;

CardDetailGroups _groupsFor(CreditCard card) => organizeCardDetails(
  rewards: card.pointMultipliers.isEmpty
      ? [card.multiplier]
      : card.pointMultipliers,
  benefits: card.benefits,
  annualFee: card.annualFee,
);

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
              ? 'Up to ${formatCents(total)}/yr in credits'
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
/// protections, then notes and a link to the issuer's own page.
class _FullCardTerms extends StatelessWidget {
  const _FullCardTerms({required this.card});

  final CreditCard card;

  @override
  Widget build(BuildContext context) {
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
        if (groups.benefits.isNotEmpty ||
            (groups.credits.isEmpty && groups.notes.isEmpty)) ...[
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
        if (card.sourceUrl.startsWith('https://'))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: IssuerTermsLink(
              key: ValueKey('card-issuer-terms-${card.id}'),
              url: card.sourceUrl,
            ),
          ),
      ],
    );
  }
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
                  'Up to ${formatCents(total)}/yr in credits',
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
            'This is the full amount if you use every credit. Some need enrollment or certain purchases.',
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
