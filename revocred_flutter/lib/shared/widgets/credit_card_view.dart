import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/app_models.dart';
import '../../core/logic/card_art.dart';
import '../../core/theme/app_theme.dart';
import 'content_layout.dart';
import 'renewal_month.dart';
import 'card_terms_sections.dart';

class CreditCardArt extends StatelessWidget {
  const CreditCardArt({
    required this.card,
    super.key,
    this.width = 150,
    this.height = 94,
    this.preferred = false,
  });

  final CreditCard card;
  final double width;
  final double height;
  final bool preferred;

  @override
  Widget build(BuildContext context) {
    final asset = cardArtAsset(card);
    return Semantics(
      image: true,
      label: '${card.name}, stylized card illustration',
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * .04),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: preferred ? .24 : .12),
              blurRadius: preferred ? 12 : 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              asset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              excludeFromSemantics: true,
            ),
            // Written where the drawings carry their product name.
            if (asset == genericCardArt)
              Positioned(
                left: width * .055,
                right: width * .055,
                bottom: height * .045,
                child: ExcludeSemantics(
                  child: Text(
                    card.name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: const Color(0xFFF6F9FF),
                      fontFamily: 'SpaceGrotesk',
                      fontSize: width * .055,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class WalletCardStack extends StatefulWidget {
  const WalletCardStack({
    required this.cards,
    super.key,
    this.onAskRevo,
    this.onRemove,
    this.onFeeMonth,
    this.removing = false,
    this.showDetails = true,
    this.show,
  });

  final List<CreditCard> cards;

  /// The card to bring to the front. A new value, even for the same card,
  /// brings it there again.
  final ({String cardId, int request})? show;
  final ValueChanged<String>? onAskRevo;
  final ValueChanged<CreditCard>? onRemove;

  /// Sets the month a card's annual fee posts.
  final ValueChanged<CreditCard>? onFeeMonth;

  /// A card is being removed: the button shows progress and waits.
  final bool removing;
  final bool showDetails;

  @override
  State<WalletCardStack> createState() => _WalletCardStackState();
}

class _WalletCardStackState extends State<WalletCardStack> {
  int selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _bringToFront();
  }

  @override
  void didUpdateWidget(WalletCardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.show != widget.show) _bringToFront();
  }

  void _bringToFront() {
    final index = widget.cards.indexWhere(
      (card) => card.id == widget.show?.cardId,
    );
    if (index >= 0) selectedIndex = index;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cards.isEmpty) return const Text('No cards in this wallet yet.');
    if (selectedIndex >= widget.cards.length) selectedIndex = 0;
    final selected = widget.cards[selectedIndex];
    final ordered = [
      selected,
      ...widget.cards.where((card) => card.id != selected.id),
    ];
    final product = context.product;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = math.min(constraints.maxWidth, 480.0);
        final cardHeight = cardWidth / 1.62;
        // The strip of a card that shows below the one in front of it holds
        // its name, at the bottom of the drawing.
        final stackOffset = math.max(product.cardStackOffset, cardHeight * .22);
        final horizontalStep = switch (product.panelTreatment) {
          PanelTreatment.paper => 8.0,
          PanelTreatment.outlined => 3.0,
          PanelTreatment.flat => 1.5,
          PanelTreatment.technical => 0.0,
          PanelTreatment.wallet => 2.0,
        };
        final widthStep = switch (product.panelTreatment) {
          PanelTreatment.paper => 10.0,
          PanelTreatment.outlined => 6.0,
          PanelTreatment.flat => 3.0,
          PanelTreatment.technical => 0.0,
          PanelTreatment.wallet => 4.0,
        };
        final stackHeight = cardHeight + stackOffset * (ordered.length - 1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: cardWidth,
                height: stackHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var index = ordered.length - 1; index >= 0; index--)
                      AnimatedPositioned(
                        key: ValueKey('wallet-position-${ordered[index].id}'),
                        duration: Duration(
                          milliseconds: product.compact ? 170 : 220,
                        ),
                        curve: Curves.easeOutCubic,
                        top: stackOffset * index,
                        left: index * horizontalStep,
                        child: Semantics(
                          button: true,
                          selected: index == 0,
                          label: ordered[index].name,
                          hint: index == 0 ? null : 'Shows its details',
                          excludeSemantics: true,
                          onTap: () => setState(
                            () => selectedIndex = widget.cards.indexWhere(
                              (card) => card.id == ordered[index].id,
                            ),
                          ),
                          // Reachable with a keyboard on a computer, where
                          // the focus ring is drawn over the card.
                          child: _FocusFrame(
                            key: ValueKey('wallet-card-${ordered[index].id}'),
                            onTap: () => setState(
                              () => selectedIndex = widget.cards.indexWhere(
                                (card) => card.id == ordered[index].id,
                              ),
                            ),
                            radius: (cardWidth - index * widthStep) * .04,
                            child: CreditCardArt(
                              card: ordered[index],
                              width: cardWidth - index * widthStep,
                              height: cardHeight,
                              preferred: index == 0,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (widget.showDetails) ...[
              SizedBox(height: product.compact ? 14 : 20),
              AnimatedSwitcher(
                duration: Duration(milliseconds: product.compact ? 150 : 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: AppPanel(
                  key: ValueKey('wallet-details-${selected.id}'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          selected.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      if (selected.bestUse.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Best for: ${selected.bestUse}',
                          style: TextStyle(color: product.muted),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _WalletDetailRow(
                        icon: Icons.payments_outlined,
                        label: 'Annual fee',
                        value: selected.annualFee,
                        valueColor: selected.annualFee == r'$0'
                            ? product.success
                            : product.warning,
                      ),
                      if (widget.onFeeMonth != null &&
                          selected.annualFee != r'$0' &&
                          selected.annualFee.startsWith(r'$'))
                        _WalletDetailRow(
                          icon: Icons.event_repeat_outlined,
                          label: 'Fee month',
                          action: TextButton(
                            key: ValueKey('fee-month-${selected.id}'),
                            onPressed: () => widget.onFeeMonth!(selected),
                            child: Text(switch (selected.renewalMonth) {
                              final month? when month >= 1 && month <= 12 =>
                                '${monthNames[month - 1]} (change)',
                              _ => 'Set month',
                            }, textAlign: TextAlign.right),
                          ),
                        ),
                      // Key terms first; the rest is in a dropdown.
                      CardTermsSections(card: selected),
                      if (widget.onAskRevo != null) ...[
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () => widget.onAskRevo!(
                            'How should I maximize ${selected.name}?',
                          ),
                          icon: const Icon(Icons.auto_awesome, size: 17),
                          label: const Text('Ask REVO about this card'),
                        ),
                      ],
                      if (widget.onRemove != null) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          key: ValueKey('remove-card-${selected.id}'),
                          onPressed: widget.removing
                              ? null
                              : () => widget.onRemove!(selected),
                          icon: widget.removing
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.remove_circle_outline,
                                  size: 17,
                                ),
                          label: Text(
                            widget.removing
                                ? 'Removing…'
                                : 'Remove from wallet',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A tappable picture that a keyboard can also reach, with a visible ring.
class _FocusFrame extends StatefulWidget {
  const _FocusFrame({
    required this.onTap,
    required this.radius,
    required this.child,
    super.key,
  });

  final VoidCallback onTap;
  final double radius;
  final Widget child;

  @override
  State<_FocusFrame> createState() => _FocusFrameState();
}

class _FocusFrameState extends State<_FocusFrame> {
  bool focused = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    mouseCursor: SystemMouseCursors.click,
    onShowFocusHighlight: (value) => setState(() => focused = value),
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onTap();
          return null;
        },
      ),
      // Enter on the web.
      ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
        onInvoke: (_) {
          widget.onTap();
          return null;
        },
      ),
    },
    child: GestureDetector(
      onTap: widget.onTap,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          border: focused
              ? Border.all(color: context.product.action, width: 3)
              : null,
        ),
        child: widget.child,
      ),
    ),
  );
}

class _WalletDetailRow extends StatelessWidget {
  const _WalletDetailRow({
    required this.icon,
    required this.label,
    this.value = '',
    this.valueColor,
    this.action,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: context.product.muted),
      const SizedBox(width: 8),
      Expanded(child: Text(label)),
      if (action case final action?)
        Flexible(child: action)
      else
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w800, color: valueColor),
        ),
    ],
  );
}
