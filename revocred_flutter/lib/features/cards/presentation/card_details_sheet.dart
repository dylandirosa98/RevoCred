import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logic/card_line.dart';
import '../../../core/logic/money.dart';
import '../../../core/models/affiliate_offer.dart';
import '../../../core/models/app_models.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/apply_offer_button.dart';
import '../../../shared/widgets/card_terms_sections.dart';
import '../../../shared/widgets/content_layout.dart';
import '../../../shared/widgets/credit_card_view.dart';
import '../../../shared/widgets/issuer_mark.dart';
import '../../../shared/widgets/notice.dart';

/// Opens the read-only details of any catalog card, owned or not. Resolves to
/// true when the user added the card to their wallet from the sheet.
Future<bool> showCatalogCardDetails(BuildContext context, CreditCard card) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.product.canvas,
      builder: (context) => CatalogCardDetailsSheet(card: card),
    ).then((added) => added == true);

/// Opens what the search index knows about a card outside the scored catalog.
/// Resolves to true when the user chose to add it (the caller then asks for
/// the card's terms).
Future<bool> showReferenceCardDetails(
  BuildContext context,
  ReferenceCard card, {
  required bool owned,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: context.product.canvas,
  builder: (context) => ReferenceCardDetailsSheet(card: card, owned: owned),
).then((add) => add == true);

class CatalogCardDetailsSheet extends ConsumerStatefulWidget {
  const CatalogCardDetailsSheet({required this.card, super.key});

  final CreditCard card;

  @override
  ConsumerState<CatalogCardDetailsSheet> createState() =>
      _CatalogCardDetailsSheetState();
}

class _CatalogCardDetailsSheetState
    extends ConsumerState<CatalogCardDetailsSheet> {
  bool adding = false;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final state = ref.watch(appControllerProvider);
    final data = state.data;
    final owned =
        data?.wallet.any((item) => item.id == widget.card.id) ?? false;
    final card = widget.card;
    return _SheetFrame(
      title: 'Card details',
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = math.min(constraints.maxWidth, 240.0);
            return Align(
              alignment: Alignment.centerLeft,
              child: CreditCardArt(
                card: card,
                width: width,
                height: width / 1.586,
                preferred: true,
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        Text(card.name, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(card.issuer, style: TextStyle(color: product.muted)),
        if (owned) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: StatusPill(
              key: ValueKey('card-details-owned-${card.id}'),
              label: 'IN YOUR WALLET',
              icon: Icons.check_circle_outline,
              color: product.success,
            ),
          ),
          if (card.termsUnknown) ...[
            const SizedBox(height: 8),
            Text(
              'You did not enter earn rates for this card, so RevoCred leaves it out of your score.',
              style: TextStyle(color: product.muted),
            ),
          ],
        ],
        // Shown only when a current official (or disclosed affiliate) link
        // exists for a card the user does not own; never a made-up link.
        ApplyOfferButton(
          placement: ApplyPlacement.cardDetails,
          cardId: card.id,
        ),
        if (!owned)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: FilledButton.icon(
              key: ValueKey('card-details-add-${card.id}'),
              onPressed: adding || state.isLoading ? null : _add,
              icon: adding
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
              label: Text(adding ? 'Adding…' : 'Add to wallet'),
            ),
          ),
        const SizedBox(height: 18),
        _FeeRow(annualFee: card.annualFee),
        if (card.bestUse.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Best for: ${card.bestUse}',
            style: TextStyle(color: product.muted),
          ),
        ],
        // Key terms first, everything else in its dropdown, as in the wallet.
        CardTermsSections(card: card),
        const SizedBox(height: 18),
        _Disclaimer(
          text: card.sourceDisclaimer.isEmpty
              ? cardTermsReminder
              : card.sourceDisclaimer,
        ),
      ],
    );
  }

  Future<void> _add() async {
    setState(() => adding = true);
    final added = await ref
        .read(appControllerProvider.notifier)
        .addCard(widget.card.id);
    if (!mounted) return;
    setState(() => adding = false);
    if (!added) {
      showNotice(
        context,
        ref.read(appControllerProvider).error ?? 'Could not add this card.',
      );
      return;
    }
    // Closing the sheet meanwhile must not close the page under it as well.
    if (ModalRoute.of(context)?.isCurrent != false) {
      Navigator.pop(context, true);
    }
  }
}

class ReferenceCardDetailsSheet extends StatelessWidget {
  const ReferenceCardDetailsSheet({
    required this.card,
    required this.owned,
    super.key,
  });

  final ReferenceCard card;
  final bool owned;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final public = card.hasTerms ? null : card.publicTerms;
    final cashBack = (public?.rewardsType ?? card.rewardsType) == 'cash_back';
    final rates = [
      for (final entry in (public?.rewardRates ?? card.rewardRates).entries)
        '${_rate(entry.value)}${cashBack ? '%' : 'x'} ${rewardRateLabel(entry.key).toLowerCase()}',
    ];
    return _SheetFrame(
      title: 'Card details',
      children: [
        Row(
          children: [
            IssuerMark(issuer: card.issuer, size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [card.issuer, ?_networkName(card.network)].join(' · '),
                    style: TextStyle(color: product.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (owned) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: StatusPill(
              key: ValueKey('reference-details-owned-${card.id}'),
              label: 'IN YOUR WALLET',
              icon: Icons.check_circle_outline,
              color: product.success,
            ),
          ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: FilledButton.icon(
              key: ValueKey('reference-details-add-${card.id}'),
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.add),
              label: const Text('Add to wallet'),
            ),
          ),
        const SizedBox(height: 18),
        if (card.hasTerms || public != null) ...[
          _FeeRow(
            annualFee: formatDollars(
              (public?.annualFeeCents ?? card.annualFeeCents) / 100,
            ),
          ),
          const SizedBox(height: 18),
          const SectionLabel('Rewards'),
          const SizedBox(height: 8),
          for (final rate in rates)
            _DetailRow(icon: Icons.bolt_outlined, text: rate),
          if (public != null)
            Text(
              'From public data. We have not checked it with the bank, and you can correct it when you add the card.',
              style: TextStyle(color: product.muted),
            ),
        ] else
          Text(
            'RevoCred does not have this card’s fee and rewards yet. You can still add it and enter what it earns.',
            style: TextStyle(color: product.muted),
          ),
        if (card.issuerUrl.isNotEmpty) ...[
          const SizedBox(height: 14),
          if (card.hasTerms && card.sourceCapturedOn.isNotEmpty)
            Text(
              'Checked ${formatIsoDate(card.sourceCapturedOn)}.',
              style: TextStyle(color: product.muted, fontSize: 12),
            ),
          IssuerTermsLink(
            key: ValueKey('card-issuer-terms-${card.id}'),
            url: card.issuerUrl,
          ),
        ],
        const SizedBox(height: 18),
        const _Disclaimer(text: cardTermsReminder),
      ],
    );
  }

  /// The card network as people write it, or null when it is not known.
  static String? _networkName(String network) =>
      switch (network.toLowerCase()) {
        'visa' => 'Visa',
        'mastercard' => 'Mastercard',
        'amex' || 'american express' => 'American Express',
        'discover' => 'Discover',
        _ => null,
      };

  static String _rate(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .92,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            product.pagePadding,
            4,
            product.pagePadding,
            product.pagePadding,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close card details',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow({required this.annualFee});

  final String annualFee;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Row(
      children: [
        Icon(Icons.payments_outlined, size: 18, color: product.muted),
        const SizedBox(width: 8),
        const Expanded(child: Text('Annual fee')),
        Text(
          annualFee,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: annualFee == r'$0' ? product.success : product.warning,
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: context.product.action),
        const SizedBox(width: 9),
        Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
      ],
    ),
  );
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: product.warning.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(product.radius),
      ),
      child: Text(
        text,
        style: TextStyle(color: product.muted, fontSize: 11, height: 1.4),
      ),
    );
  }
}
