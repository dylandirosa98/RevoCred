import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/content_layout.dart';

const cheatSheetTitle = 'Credit Card Cheat Sheet';
const cheatSheetSubheading =
    'Everything you need to know to spend smarter, earn more, and avoid costly mistakes.';

/// Panel on Strategy and Profile that opens the cheat sheet.
class CheatSheetEntry extends StatelessWidget {
  const CheatSheetEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return AppPanel(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const ValueKey('cheat-sheet-entry'),
          borderRadius: BorderRadius.circular(product.radius),
          onTap: () => context.push('/cheat-sheet'),
          child: Padding(
            padding: EdgeInsets.all(product.panelPadding),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: product.action.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.menu_book_outlined, color: product.action),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cheatSheetTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cheatSheetSubheading,
                        style: TextStyle(color: product.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: product.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
