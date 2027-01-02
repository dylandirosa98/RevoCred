import 'package:flutter/material.dart';

import '../../../core/logic/wallet_score.dart';
import '../../../core/theme/app_theme.dart';

/// Says where the wallet score comes from and what would raise it.
Future<void> showWalletScoreSheet(
  BuildContext context, {
  required int score,
  required WalletCapabilities wallet,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: context.product.canvas,
  builder: (context) => _WalletScoreSheet(score: score, wallet: wallet),
);

class _WalletScoreSheet extends StatelessWidget {
  const _WalletScoreSheet({required this.score, required this.wallet});

  final int score;
  final WalletCapabilities wallet;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final penalties = scoreWallet(wallet).penalties;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .9,
          maxWidth: 640,
        ),
        child: SingleChildScrollView(
          key: const ValueKey('wallet-score-sheet'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      'Wallet score: $score',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close wallet score',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                'How well your cards cover everyday spending. It is not your credit score.',
                style: TextStyle(color: product.muted),
              ),
              const SizedBox(height: 16),
              for (final part in walletScoreParts(wallet))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: MergeSemantics(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          part.points == part.most
                              ? Icons.check_circle
                              : part.points > 0
                              ? Icons.timelapse
                              : Icons.circle_outlined,
                          size: 20,
                          color: part.points > 0
                              ? product.success
                              : product.muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(part.label)),
                        const SizedBox(width: 10),
                        Text(
                          '${part.points} of ${part.most}',
                          style: TextStyle(
                            color: part.points > 0
                                ? product.ink
                                : product.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (penalties < 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: MergeSemantics(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.remove_circle_outline,
                          size: 20,
                          color: product.danger,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('Purchases where you earn nothing extra'),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '−${-penalties}',
                          style: TextStyle(
                            color: product.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Text(
                'Every score starts at 50 and can reach 95. Annual fees are not part of it, so look at your estimated yearly value too.',
                style: TextStyle(color: product.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
