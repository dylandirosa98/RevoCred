import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/mockup_theme.dart';
import 'cheat_sheet_entry.dart';

/// The client's "Credit Card Cheat Sheet" (PDF, 2027-01-01): general credit
/// card habits. His copy, except that application spacing says four to six
/// months to agree with the strategy ladder. Nothing depends on the member.
class CheatSheetScreen extends StatelessWidget {
  const CheatSheetScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      Theme(data: mockupTheme(Theme.of(context)), child: const _CheatSheet());
}

class _CheatSheet extends StatelessWidget {
  const _CheatSheet();

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final router = GoRouter.maybeOf(context);
    return Scaffold(
      appBar: AppBar(
        leading: !Navigator.canPop(context) && router != null
            ? BackButton(onPressed: () => router.go('/strategy'))
            : null,
        title: const RevoCredWordmark(),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Icon(Icons.menu_book_outlined, color: product.action),
          ),
        ],
      ),
      body: SingleChildScrollView(
        key: const ValueKey('cheat-sheet'),
        padding: EdgeInsets.fromLTRB(
          18,
          20,
          18,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Title(),
                SizedBox(height: 26),
                _SectionTitle(
                  Icons.account_balance_wallet_outlined,
                  'When to use your credit card',
                ),
                _Tip(
                  'Make every purchase count.',
                  'Whenever you’re making a purchase you would normally make and can afford, use your credit card when there are no fees that outweigh the benefits.',
                ),
                _Tip(
                  'Turn everyday expenses into rewards.',
                  'From restaurants and groceries to gas and your monthly Spotify subscription, your everyday spending is an opportunity to earn rewards.',
                ),
                _CategoryTiles(),
                _Rule(),
                _SectionTitle(Icons.credit_card, 'How to use your credit card'),
                _Tip(
                  'Use the right card for every purchase.',
                  'Match your credit card to your spending category to earn the most rewards possible. Aim for these earning rates when building your wallet.',
                ),
                _EarningRates(),
                SizedBox(height: 20),
                _Tip(
                  'Keep your credit utilization below 20%.',
                  'Aim to keep your reported balance below 20% of your total available credit. Lower utilization is generally better for your credit score.',
                ),
                _UtilizationExample(),
                SizedBox(height: 20),
                _Tip(
                  'Enable automatic payments.',
                  'Set up autopay for your full statement balance to avoid missing payments, paying interest, and potentially damaging your credit score.',
                ),
                _Rule(),
                _SectionTitle(
                  Icons.trending_up,
                  'Maximizing your credit cards',
                ),
                _Tip(
                  'Use it or lose it!',
                  'Take advantage of your monthly and annual credit card benefits. Many credits expire at the end of their benefit period and don’t roll over.',
                ),
                _Tip(
                  'Make your points go further.',
                  'If your goal is travel, avoid redeeming transferable points for low-value cash back, statement credits, or gift cards. Flights and hotels can often provide significantly more value through transfer partners.',
                ),
                _PointsValue(),
                _Rule(),
                _SectionTitle(
                  Icons.warning_amber_rounded,
                  'Avoid these common mistakes',
                  warning: true,
                ),
                _Tip(
                  'Avoid unnecessary store-branded credit cards.',
                  'Don’t open a credit card just to receive a one-time discount at checkout. Make sure it provides meaningful long-term value.',
                  mistake: true,
                ),
                _Tip(
                  'Don’t apply for too many cards at once.',
                  'Aim to space out credit card applications by four to six months. Build your wallet strategically, not impulsively.',
                  mistake: true,
                ),
                _Tip(
                  'Credit cards are not free money.',
                  'Treat your credit card like a debit card. Only spend money you already have and can afford to repay.',
                  mistake: true,
                ),
                _Tip(
                  'Never pay interest for the sake of rewards.',
                  'Interest charges can quickly outweigh the value of any points, miles, or cash back you earn.',
                  mistake: true,
                ),
                _Tip(
                  'Never settle for the minimum payment.',
                  'Pay your full statement balance by the due date every month to avoid purchase interest when your grace period applies.',
                  mistake: true,
                ),
                _Philosophy(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: const Text(
          cheatSheetTitle,
          style: TextStyle(
            fontSize: 27,
            height: 1.25,
            fontWeight: FontWeight.w800,
            letterSpacing: -.7,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        cheatSheetSubheading,
        style: TextStyle(
          color: context.product.muted,
          fontSize: 15,
          height: 1.45,
        ),
      ),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.icon, this.text, {this.warning = false});
  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: warning
                  ? product.danger.withValues(alpha: .1)
                  : product.subtle,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: warning ? product.danger : product.action),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.title, this.body, {this.mistake = false});
  final String title;
  final String body;
  final bool mistake;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        Text(
          body,
          style: TextStyle(color: product.muted, fontSize: 14, height: 1.5),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: mistake
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.cancel_outlined, color: product.danger, size: 21),
                const SizedBox(width: 12),
                Expanded(child: copy),
              ],
            )
          : copy,
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 22),
    child: Divider(height: 1, color: context.product.border),
  );
}

class _CategoryTiles extends StatelessWidget {
  const _CategoryTiles();

  static const _items = [
    (Icons.restaurant, 'Dining'),
    (Icons.shopping_cart_outlined, 'Groceries'),
    (Icons.local_gas_station_outlined, 'Gas'),
    (Icons.music_note_outlined, 'Subscriptions'),
  ];

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Row(
      children: [
        for (final (index, (icon, label)) in _items.indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 13),
              decoration: BoxDecoration(
                color: product.subtle,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Column(
                children: [
                  Icon(icon, color: product.action, size: 23),
                  const SizedBox(height: 8),
                  // Same height for all four, even when a label shrinks to fit.
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(16),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label, style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _EarningRates extends StatelessWidget {
  const _EarningRates();

  static const _rates = [
    (Icons.restaurant, 'Dining', '3x+'),
    (Icons.shopping_cart_outlined, 'Groceries', '3x+'),
    (Icons.local_gas_station_outlined, 'Gas', '3x+'),
    (Icons.flight, 'Travel', '3x+'),
    (Icons.credit_card, 'Everyday spending', '2x+'),
  ];

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: product.subtle,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          for (final (icon, label, rate) in _rates)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(icon, color: product.action, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(label, style: const TextStyle(fontSize: 14)),
                  ),
                  Text(
                    rate,
                    style: TextStyle(
                      color: product.action,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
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

/// White bordered card with a small letter-spaced heading and a footnote.
class _ExampleCard extends StatelessWidget {
  const _ExampleCard({
    required this.title,
    required this.footnote,
    required this.children,
  });
  final String title;
  final String footnote;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: product.surface,
        border: Border.all(color: product.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              color: product.muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: .6,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
          const SizedBox(height: 10),
          Text(
            footnote,
            style: TextStyle(color: product.muted, fontSize: 12, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.value);
  final double value;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LinearProgressIndicator(
      value: value,
      minHeight: 9,
      borderRadius: BorderRadius.circular(9),
      color: context.product.action,
      backgroundColor: context.product.subtle,
    ),
  );
}

class _UtilizationExample extends StatelessWidget {
  const _UtilizationExample();

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final small = TextStyle(color: product.muted, fontSize: 12);
    Widget figure(String label, String value, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: small),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -.5,
              ),
            ),
          ),
        ],
      ),
    );
    return _ExampleCard(
      title: 'CREDIT UTILIZATION EXAMPLE',
      footnote:
          'You can pay your balance before your statement closes to reduce reported utilization.',
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            figure('Total credit limit', r'$5,000', product.ink),
            const SizedBox(width: 12),
            figure('Target reported balance', r'Under $1,000', product.action),
          ],
        ),
        const SizedBox(height: 12),
        const _Bar(.2),
        const SizedBox(height: 6),
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: Stack(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('0%', style: small),
                  Text('100%', style: small),
                ],
              ),
              // Centered at 20% of the bar, under the end of the filled part.
              FractionallySizedBox(
                widthFactor: .4,
                child: Text(
                  '20%',
                  textAlign: TextAlign.center,
                  style: small.copyWith(
                    color: product.action,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PointsValue extends StatelessWidget {
  const _PointsValue();

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return _ExampleCard(
      title: 'THE POTENTIAL VALUE OF 50,000 POINTS',
      footnote:
          'Illustrative redemption values. Actual value varies by rewards program and redemption.',
      children: [
        for (final (index, (label, value, cents)) in const [
          ('Cash redemption', r'$500', 1),
          ('Flight redemption', r'$1,000', 2),
          ('Hotel redemption', r'$1,500', 3),
        ].indexed) ...[
          if (index > 0) const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: product.action,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _Bar(cents / 3),
          const SizedBox(height: 4),
          Text(
            '$cents¢ per point',
            style: TextStyle(color: product.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

/// Dark in both themes, like the PDF's closing card.
class _Philosophy extends StatelessWidget {
  const _Philosophy();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 6),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: const Color(0xFF21182F),
      borderRadius: BorderRadius.circular(14),
      border: Theme.of(context).brightness == Brightness.dark
          ? Border.all(color: context.product.border)
          : null,
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'THE REVOCRED PHILOSOPHY',
          style: TextStyle(
            color: Color(0xFFBFA2FF),
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: .6,
          ),
        ),
        SizedBox(height: 9),
        Text(
          'Don’t spend more. Earn more from what you already spend.',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            height: 1.35,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}
