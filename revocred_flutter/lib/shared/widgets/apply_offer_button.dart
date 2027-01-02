import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/affiliate_offer.dart';
import '../../core/logic/strategy_digest.dart';
import '../../core/state/affiliate_providers.dart';
import '../../core/state/app_controller.dart';

class ApplyOfferButton extends ConsumerStatefulWidget {
  const ApplyOfferButton({required this.placement, this.cardId, super.key});
  final ApplyPlacement placement;
  final String? cardId;

  @override
  ConsumerState<ApplyOfferButton> createState() => _ApplyOfferButtonState();
}

class _ApplyOfferButtonState extends ConsumerState<ApplyOfferButton> {
  bool opening = false;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appControllerProvider).data;
    final strategyTarget = data == null
        ? 'your recommended next move'
        : strategyNextCardName(data) ?? 'your current wallet';
    final link = ref.watch(
      applicationForCardProvider((
        placement: widget.placement,
        cardId: widget.cardId,
      )),
    );
    if (link == null || !link.isCurrent) return const SizedBox.shrink();
    // The plan may say to wait before this card. Then the wait comes first
    // and the button steps back, so nobody applies too early.
    final wait = link.isRecommended && data != null
        ? strategyNextWait(data)
        : null;
    final label = Text('Apply for ${link.cardName}');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (link.isRecommended)
            const Text(
              'RECOMMENDED NEXT MOVE',
              style: TextStyle(fontWeight: FontWeight.bold),
            )
          else
            Text(
              'Exploring another option. Your plan still prioritizes $strategyTarget.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          if (wait != null) ...[
            const SizedBox(height: 4),
            Text(
              '$wait.',
              key: const ValueKey('apply-offer-wait'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 8),
          if (link.isRecommended && wait == null)
            FilledButton.icon(
              onPressed: opening ? null : () => _open(link),
              icon: const Icon(Icons.open_in_new),
              label: label,
            )
          else
            OutlinedButton.icon(
              onPressed: opening ? null : () => _open(link),
              icon: const Icon(Icons.open_in_new),
              label: label,
            ),
          const SizedBox(height: 8),
          Text(link.disclosure, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
          const Text(
            'Opens an external site. Review current terms; approval is not guaranteed.',
            style: TextStyle(fontSize: 12),
          ),
        ],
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
