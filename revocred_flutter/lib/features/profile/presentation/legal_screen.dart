import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/app_config.dart';
import '../../../core/models/affiliate_offer.dart';
import '../../../core/models/chat_disclosure.dart';
import '../../../core/state/app_controller.dart';

// Reads only the public notice; opening legal information never grants consent.
final legalChatDisclosureProvider = FutureProvider.autoDispose<ChatDisclosure>(
  (ref) => ref.watch(appRepositoryProvider).loadChatDisclosure(),
);

class LegalScreen extends ConsumerWidget {
  const LegalScreen({
    super.key,
    this.config = const AppConfig.fromEnvironment(),
  });
  final AppConfig config;
  String value(String configured, String demo) =>
      config.useMocks ? 'Demo: $demo' : configured;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = GoRouter.maybeOf(context);
    final canPop = Navigator.canPop(context);
    return Scaffold(
      appBar: AppBar(
        leading: !canPop && router != null
            ? BackButton(
                onPressed: () {
                  final signedIn = ref
                      .read(appControllerProvider)
                      .isAuthenticated;
                  router.go(signedIn ? '/profile' : '/welcome');
                },
              )
            : null,
        title: const Text('Privacy & Terms'),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  value(config.legalEntity, 'RevoCred demonstration operator'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Effective date: ${value(config.legalEffectiveDate, "demonstration only")}',
                ),
                Text(
                  'Governing jurisdiction: ${value(config.legalJurisdiction, "no production jurisdiction")}',
                ),
                const SizedBox(height: 12),
                _LegalLink(
                  icon: Icons.privacy_tip_outlined,
                  label: config.useMocks
                      ? 'Full privacy policy (demo)'
                      : 'Full privacy policy',
                  onTap: config.useMocks
                      ? null
                      : () => _openLegalLink(context, config.privacyUrl),
                ),
                _LegalLink(
                  icon: Icons.description_outlined,
                  label: config.useMocks ? 'Full terms (demo)' : 'Full terms',
                  onTap: config.useMocks
                      ? null
                      : () => _openLegalLink(context, config.termsUrl),
                ),
                _LegalLink(
                  icon: Icons.help_outline,
                  label: config.useMocks
                      ? 'Support page (demo)'
                      : 'Support page',
                  onTap: config.useMocks
                      ? null
                      : () => _openLegalLink(context, config.supportUrl),
                ),
                const _LegalSection('Data and your choices', [
                  'We use your email, name, answers, cards, saved plans and REVO messages to run the service and personalize it.',
                  'We do not pull your credit, and we do not ask for card numbers.',
                  'Update emails are optional. Turn them off any time in Profile.',
                  'You can export your data or delete your account in Account settings. Deleted data may remain in backups for up to 7 days.',
                  'We keep your latest 1,000 chat messages and up to 100 saved plans.',
                  'Error reports contain the type of error and where in our code it happened, never what you typed.',
                  'This version sells nothing and takes no payments.',
                ]),
                const _LegalHeading('REVO and external services'),
                ref
                    .watch(legalChatDisclosureProvider)
                    .when(
                      loading: () =>
                          const Text('Loading the current AI sharing notice…'),
                      error: (_, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'The current AI sharing notice is unavailable. REVO shows it before any AI is used. Opening this page does not turn on AI.',
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.invalidate(legalChatDisclosureProvider),
                            child: const Text('Retry AI sharing notice'),
                          ),
                        ],
                      ),
                      data: (notice) => notice.external
                          ? _LegalPoints([
                              'Current AI service: ${notice.recipient}. Model: ${notice.model}.',
                              if (notice.dataUsePoints.isEmpty)
                                notice.dataUse
                              else
                                ...notice.dataUsePoints,
                              if (notice.searchProvider.isNotEmpty)
                                'Search service: ${notice.searchProvider}.',
                              'AI is used only after you agree, and needs a free account.',
                              'The AI service keeps data under its own agreement. We do not promise zero retention.',
                            ])
                          : const Text(
                              'REVO currently uses basic replies from our server without external AI.',
                            ),
                    ),
                const _LegalSection('Using RevoCred', [
                  'RevoCred is for adults 18 or older in the United States.',
                  'It gives educational estimates, not financial, tax or legal advice.',
                  'Approval, rewards and savings are not guaranteed. Check the card issuer’s current terms.',
                  'Never spend or borrow only to earn rewards.',
                  'Scores and recommendations follow fixed rules on our server. AI never chooses them.',
                  'Use only your own account, and keep your password private.',
                ]),
                const _LegalSection('How values are estimated', [
                  'Yearly wallet value is the rewards on your spending, plus 70% of the credits you are likely to use and anniversary rewards after a renewal, minus annual fees.',
                  'Points count as 1 cent each. Rent rewards, welcome bonuses and higher rates with conditions are left out.',
                  'Application rankings use a more careful model: rewards minus fees, without credits.',
                  'Merchant, portal, enrollment and spending limits can apply.',
                ]),
                const _LegalSection('Apply links', [
                  affiliateDisclosure,
                  'Links open the issuer’s or a partner’s website, which has its own privacy policy.',
                  'We count how often a link is opened by card, day and screen. We do not store who opened it, and we do not send your cards, spending or chats with it.',
                ]),
                const _LegalHeading('Contact'),
                Text(value(config.supportEmail, 'support@example.invalid')),
                TextButton(
                  onPressed: config.useMocks
                      ? null
                      : () => _openLegalLink(
                          context,
                          Uri(
                            scheme: 'mailto',
                            path: config.supportEmail,
                          ).toString(),
                          mail: true,
                        ),
                  child: const Text('Contact support'),
                ),
                const SizedBox(height: 16),
                const _CardDataCredit(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegalHeading extends StatelessWidget {
  const _LegalHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _LegalSection extends StatelessWidget {
  const _LegalSection(this.title, this.points);

  final String title;
  final List<String> points;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [_LegalHeading(title), _LegalPoints(points)],
  );
}

class _LegalPoints extends StatelessWidget {
  const _LegalPoints(this.points);

  final List<String> points;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final point in points)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(child: Text('•')),
              const SizedBox(width: 10),
              Expanded(child: Text(point)),
            ],
          ),
        ),
    ],
  );
}

class _LegalLink extends StatelessWidget {
  const _LegalLink({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(label),
    trailing: const Icon(Icons.open_in_new, size: 18),
    enabled: onTap != null,
    onTap: onTap,
  );
}

class _CardDataCredit extends StatelessWidget {
  const _CardDataCredit();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _LegalHeading('Data credits'),
      const Text(
        'Some card information comes from OpenCard DB under the Creative Commons Attribution 4.0 International license (CC BY 4.0). We changed how it is shown and combined it with issuer information we checked ourselves. OpenCard DB does not endorse RevoCred. Card terms can be incomplete or out of date, so check with the issuer.',
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          TextButton(
            onPressed: () => _openLegalLink(
              context,
              'https://github.com/thedavidweng/opencard-db',
            ),
            child: const Text('Original card data'),
          ),
          TextButton(
            onPressed: () => _openLegalLink(
              context,
              'https://creativecommons.org/licenses/by/4.0/',
            ),
            child: const Text('CC BY 4.0 license'),
          ),
        ],
      ),
    ],
  );
}

Future<void> _openLegalLink(
  BuildContext context,
  String url, {
  bool mail = false,
}) async {
  try {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (mail
            ? uri.scheme != 'mailto' || uri.path.trim().isEmpty
            : uri.scheme != 'https' || uri.host.isEmpty)) {
      throw const FormatException('Unavailable link');
    }
    if (await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: mail ? null : '_blank',
    )) {
      return;
    }
  } catch (_) {
    // Show the same actionable failure for platform errors and invalid config.
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Could not open this link. Please try again later.'),
    ),
  );
}
