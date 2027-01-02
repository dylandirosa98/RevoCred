import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/app_models.dart';
import '../../../core/models/affiliate_offer.dart';
import '../../../core/state/affiliate_providers.dart';
import '../../../shared/widgets/apply_offer_button.dart';
import '../../../core/services/strategy_report_export.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/content_layout.dart';
import '../../education/presentation/cheat_sheet_entry.dart';
import '../../explore/presentation/explore_rewards_entry.dart';
import 'strategy_roadmap_view.dart';
import '../../../core/logic/friendly_error.dart';

class StrategyReportScreen extends ConsumerStatefulWidget {
  const StrategyReportScreen({super.key});

  @override
  ConsumerState<StrategyReportScreen> createState() =>
      _StrategyReportScreenState();
}

class _StrategyReportScreenState extends ConsumerState<StrategyReportScreen> {
  bool exporting = false;

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appControllerProvider);
    final data = appState.data!;
    final plan = data.strategyPlan;
    if (plan == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Strategy report')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'You do not have a plan yet. Answer five short steps to get one.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/questionnaire'),
                  child: const Text('Build my strategy'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final product = context.product;
    // On iPhone both actions open the share sheet, where "Save to Files" keeps
    // a copy, so one button covers them.
    final oneButton =
        !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS;
    return Scaffold(
      appBar: AppBar(
        // Scale down instead of truncating when large text meets the actions.
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Strategy report'),
        ),
        actions: [
          // Right after the questionnaire there is nothing to go back to, so
          // offer the way on; opened from another page, Back is enough.
          if (!appState.isAuthenticated || !context.canPop())
            TextButton(
              key: const ValueKey('continue-strategy-report'),
              onPressed: () => context.go(
                appState.isAuthenticated
                    ? '/home'
                    : '/welcome?save=true&from=report',
              ),
              child: Text(
                appState.isAuthenticated ? 'Continue' : 'Finish account',
              ),
            ),
          Builder(
            builder: (shareContext) => IconButton(
              key: const ValueKey('share-strategy-report'),
              tooltip: 'Share report',
              onPressed: exporting
                  ? null
                  : () =>
                        _export(data, share: true, shareContext: shareContext),
              icon: const Icon(Icons.ios_share_outlined),
            ),
          ),
        ],
      ),
      body: ContentLayout(
        key: const ValueKey('strategy-report'),
        maxWidth: 920,
        padding: EdgeInsets.fromLTRB(
          product.pagePadding,
          product.pagePadding,
          product.pagePadding,
          product.pagePadding * 2,
        ),
        children: [
          StrategyRoadmapView(data: data),
          SizedBox(height: product.sectionGap),
          if (!appState.isAuthenticated) ...[
            FilledButton.icon(
              key: const ValueKey('finish-account-bottom'),
              onPressed: () => context.go('/welcome?save=true&from=report'),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Finish creating my account'),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const ValueKey('change-answers'),
              onPressed: () => context.go('/questionnaire'),
              child: const Text('Change my answers'),
            ),
            const SizedBox(height: 8),
          ],
          // Side by side normally; stacked when large text would otherwise
          // break "Download PDF" mid-word.
          _ExportButtons(
            stacked:
                MediaQuery.textScalerOf(context).scale(16) > 20 ||
                MediaQuery.sizeOf(context).width < 340,
            download: Builder(
              builder: (shareContext) => FilledButton.icon(
                key: const ValueKey('download-strategy-report'),
                onPressed: exporting
                    ? null
                    : () => _export(
                        data,
                        share: oneButton,
                        shareContext: shareContext,
                      ),
                icon: exporting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        oneButton
                            ? Icons.ios_share_outlined
                            : Icons.download_outlined,
                      ),
                label: Text(
                  exporting
                      ? 'Making your PDF…'
                      : oneButton
                      ? 'Save or share PDF'
                      : 'Download PDF',
                ),
              ),
            ),
            share: oneButton
                ? null
                : Builder(
                    builder: (shareContext) => OutlinedButton.icon(
                      onPressed: exporting
                          ? null
                          : () => _export(
                              data,
                              share: true,
                              shareContext: shareContext,
                            ),
                      icon: const Icon(Icons.ios_share_outlined),
                      label: const Text('Share'),
                    ),
                  ),
          ),
          SizedBox(height: product.sectionGap),
          const ApplyOfferButton(placement: ApplyPlacement.report),
          // Members open these from Strategy, Home and Profile.
          if (!appState.isAuthenticated) ...[
            SizedBox(height: product.sectionGap),
            const ExploreRewardsEntry(panel: true),
            const SizedBox(height: 14),
            const CheatSheetEntry(),
          ],
          SizedBox(height: product.sectionGap),
          Text(
            'Educational information, not financial advice. Pay your statements in full, and check the issuer’s current terms before you apply.',
            textAlign: TextAlign.center,
            style: TextStyle(color: product.muted, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  Future<void> _export(
    AppData data, {
    bool share = false,
    BuildContext? shareContext,
  }) async {
    // Two taps in one frame both see an enabled button.
    if (exporting) return;
    final shareBox = shareContext?.findRenderObject() as RenderBox?;
    final shareBounds = shareBox == null
        ? null
        : shareBox.localToGlobal(Offset.zero) & shareBox.size;
    setState(() => exporting = true);
    try {
      if (data.recommendedCardId != null &&
          !ref.read(appConfigProvider).useMocks &&
          (ref.read(appControllerProvider).isAuthenticated ||
              data.isPersonalPreview)) {
        await ref.read(affiliateOffersProvider.future);
        if (!mounted) return;
      }
      final application = ref.read(
        recommendedApplicationProvider(ApplyPlacement.report),
      );
      if (share) {
        await shareStrategyReport(
          data,
          application: application,
          bounds: shareBounds,
        );
      } else {
        await downloadStrategyReport(data, application: application);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not export the report. ${friendlyError(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }
}

class _ExportButtons extends StatelessWidget {
  const _ExportButtons({
    required this.stacked,
    required this.download,
    required this.share,
  });

  final bool stacked;
  final Widget download;
  final Widget? share;

  @override
  Widget build(BuildContext context) => stacked
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            download,
            if (share case final share?) ...[const SizedBox(height: 10), share],
          ],
        )
      : Row(
          children: [
            Expanded(child: download),
            if (share case final share?) ...[
              const SizedBox(width: 10),
              Expanded(child: share),
            ],
          ],
        );
}
