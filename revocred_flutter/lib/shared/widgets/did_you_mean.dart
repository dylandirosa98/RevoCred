import 'package:flutter/material.dart';

import '../../core/logic/card_search.dart';
import '../../core/models/app_models.dart';

/// Offers the closest spelling when a card search finds nothing.
class DidYouMean extends StatelessWidget {
  const DidYouMean({
    required this.cards,
    required this.query,
    required this.onPick,
    super.key,
  });

  final Iterable<CreditCard> cards;
  final String query;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final suggestion = suggestedSearch(cards, query);
    if (suggestion == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        key: const ValueKey('did-you-mean'),
        onPressed: () => onPick(suggestion),
        child: Text('Did you mean “$suggestion”?'),
      ),
    );
  }
}
