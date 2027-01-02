import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/logic/money.dart';
import '../../../core/models/ongoing_value.dart';
import '../../../core/theme/app_theme.dart';

/// Where the yearly value on Home comes from: the sum, what it assumes, and
/// each yearly credit it did or did not count.
class OngoingValueBreakdown extends StatelessWidget {
  const OngoingValueBreakdown({super.key, required this.value});
  final OngoingValue value;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      color: context.product.muted,
      fontSize: 12,
      height: 1.4,
    );
    final benefits = value.benefits
        .where((benefit) => benefit['kind'] != 'excluded')
        .toList();
    return ExpansionTile(
      key: const ValueKey('ongoing-value-breakdown'),
      tilePadding: EdgeInsets.zero,
      title: const Text(
        'How this is estimated',
        style: TextStyle(fontSize: 13),
      ),
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in [
          ('Spending rewards', value.rewardsCents),
          ('Yearly credits', value.creditsCents),
          if (value.anniversaryCents != 0)
            ('Anniversary rewards', value.anniversaryCents),
          ('Annual fees', -value.feesCents),
        ])
          _AmountRow(label: row.$1, cents: row.$2),
        const Divider(height: 14),
        _AmountRow(
          label: 'Estimated yearly value',
          cents: value.totalCents,
          bold: true,
        ),
        for (final assumption in value.assumptions)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(assumption, style: muted),
          ),
        for (final benefit in benefits)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        [
                          _text(benefit, 'card_name'),
                          _text(benefit, 'title'),
                        ].where((part) => part.isNotEmpty).join(' · '),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      formatCents(_cents(benefit, 'estimated_cents')),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(benefitCountedAs(benefit), style: muted),
                if (_text(benefit, 'conditions').isNotEmpty)
                  Text(_text(benefit, 'conditions'), style: muted),
                if (_text(benefit, 'source_url').isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    onPressed: () =>
                        _openSource(context, _text(benefit, 'source_url')),
                    child: Text(
                      _text(benefit, 'reviewed_on').isEmpty
                          ? 'Source'
                          : 'Source, checked ${formatIsoDate(_text(benefit, 'reviewed_on'))}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static String _text(Map<String, dynamic> benefit, String key) =>
      (benefit[key] ?? '').toString().trim();

  static int _cents(Map<String, dynamic> benefit, String key) =>
      (benefit[key] as num?)?.round() ?? 0;

  static Future<void> _openSource(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return;
    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open this link. Please try again.'),
        ),
      );
    }
  }
}

/// What the estimate did with one yearly credit, in plain words.
@visibleForTesting
String benefitCountedAs(Map<String, dynamic> benefit) {
  final face = (benefit['face_cents'] as num?)?.round() ?? 0;
  final worth = face > 0 ? '${formatCents(face)} a year. ' : '';
  return switch ((benefit['status'] ?? '').toString()) {
    'conditional_70_percent' => '${worth}Counted at up to 70%.',
    'conditional_on_renewal' => '${worth}Counted after you renew the card.',
    'no_relevant_budget' =>
      '${worth}Not counted: you entered no spending it would cover, or other credits already cover it.',
    'incompatible_profile' =>
      '${worth}Not counted: you said you do not travel.',
    _ => '${worth}Not counted.',
  };
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.cents,
    this.bold = false,
  });
  final String label;
  final int cents;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 10),
          Text(formatCents(cents), style: style),
        ],
      ),
    );
  }
}
