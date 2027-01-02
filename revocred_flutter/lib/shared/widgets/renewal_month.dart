import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Asks in which month a card's annual fee posts. Resolves to 1-12, or null
/// when the member closes it.
Future<int?> pickRenewalMonth(
  BuildContext context, {
  required String cardName,
  int? selected,
}) => showDialog<int>(
  context: context,
  builder: (context) {
    final product = context.product;
    return AlertDialog(
      title: Text('Fee month for $cardName'),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Pick the month your annual fee posts so RevoCred can remind you 30 days ahead.',
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var month = 1; month <= 12; month++)
                    SizedBox(
                      width: 72,
                      child: Semantics(
                        selected: month == selected,
                        child: OutlinedButton(
                          key: ValueKey('renewal-month-option-$month'),
                          onPressed: () => Navigator.of(context).pop(month),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            backgroundColor: month == selected
                                ? product.subtle
                                : null,
                            side: month == selected
                                ? BorderSide(color: product.action, width: 1.5)
                                : null,
                          ),
                          child: Text(
                            monthNames[month - 1].substring(0, 3),
                            semanticsLabel: monthNames[month - 1],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  },
);
