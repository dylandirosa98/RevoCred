import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A closed-by-default section: a clear title, an optional one-line summary,
/// and the full information only when the member opens it.
class DetailsDropdown extends StatelessWidget {
  const DetailsDropdown({
    required this.title,
    required this.child,
    this.summary = '',
    this.icon,
    super.key,
  });

  final String title;
  final String summary;
  final IconData? icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return Material(
      color: product.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: product.border),
        borderRadius: BorderRadius.circular(product.radius),
      ),
      child: ExpansionTile(
        // The outline above replaces the tile's own divider lines.
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        leading: icon == null
            ? null
            : Icon(icon, color: product.action, size: 22),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        subtitle: summary.isEmpty
            ? null
            : Text(
                summary,
                style: TextStyle(color: product.muted, fontSize: 12),
              ),
        children: [child],
      ),
    );
  }
}
