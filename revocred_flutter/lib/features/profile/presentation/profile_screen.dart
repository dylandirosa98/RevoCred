import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/logic/person_name.dart';
import '../../../core/config/app_config.dart';
import '../../../core/models/chat_errors.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/state/chat_consent.dart';
import '../../../core/logic/strategy_digest.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/content_layout.dart';
import '../../../shared/widgets/theme_switcher.dart';
import '../../education/presentation/cheat_sheet_entry.dart';
import '../../auth/presentation/email_notifications_setting.dart';
import '../../subscription/presentation/revo_ai_paywall.dart';
import '../../../core/logic/friendly_error.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);
    final data = state.data!;
    final config = ref.watch(appConfigProvider);
    final profile = data.profile;
    final product = context.product;
    final rows = {
      'Email': profile.email,
      'Goal': profile.goal,
      'Setup':
          '${data.wallet.length} active ${data.wallet.length == 1 ? 'card' : 'cards'}',
      'Top spending': profile.topSpendCategories.isEmpty
          ? ''
          : '${profile.topSpendCategories[0].toUpperCase()}${profile.topSpendCategories.substring(1).replaceAll('_', ' ')}',
      'Next card in your plan':
          strategyNextCardName(data) ?? 'No application recommended',
    };
    return ContentLayout(
      maxWidth: 860,
      children: [
        const SectionLabel('Profile'),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                profile.name.isEmpty ? 'No name yet' : profile.name,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            TextButton.icon(
              key: const ValueKey('edit-display-name'),
              onPressed: () => _editName(context, ref, profile.name),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          config.useMocks
              ? 'Demo mode'
              : !state.isAuthenticated
              ? 'Guest preview · Sign in to save your plan'
              : 'Signed in',
          style: TextStyle(color: product.success, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: product.sectionGap),
        const SectionLabel('Appearance'),
        const SizedBox(height: 10),
        AppPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Light or dark',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Match your phone, or always use light or dark.',
                style: TextStyle(color: product.muted),
              ),
              const SizedBox(height: 16),
              const ThemeSwitcher(),
            ],
          ),
        ),
        SizedBox(height: product.sectionGap),
        const SectionLabel('Account summary'),
        const SizedBox(height: 10),
        AppPanel(
          child: Column(
            children: [
              for (final row in rows.entries.indexed) ...[
                if (row.$1 > 0) Divider(height: 1, color: product.border),
                _ProfileRow(label: row.$2.key, value: row.$2.value),
              ],
            ],
          ),
        ),
        if (data.strategyPlan != null) ...[
          const SizedBox(height: 14),
          InkWell(
            key: const ValueKey('view-strategy-report'),
            onTap: () => context.push('/strategy-report'),
            borderRadius: BorderRadius.circular(product.radius),
            child: AppPanel(
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: product.success.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(product.radius * .6),
                    ),
                    child: Icon(
                      Icons.description_outlined,
                      color: product.success,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Your strategy report',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'View, download, or share your saved personalized plan.',
                          style: TextStyle(color: product.muted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        InkWell(
          key: const ValueKey('questionnaire-launcher'),
          // go, not push: the questionnaire is a full-screen route outside the
          // shell, so pushing it left the URL on /profile and stacked a screen
          // the back button would return to.
          onTap: () => context.go('/questionnaire?from=profile'),
          borderRadius: BorderRadius.circular(product.radius),
          child: AppPanel(
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: product.action.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(product.radius * .6),
                  ),
                  child: Icon(Icons.tune, color: product.action),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Tune your recommendation',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Update your cards, credit stage, spending, and rewards goal.',
                        style: TextStyle(color: product.muted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const CheatSheetEntry(),
        if (state.isAuthenticated) const _AiAnswersSetting(),
        if (state.isAuthenticated) const RevoAIPlanRow(),
        if (state.isAuthenticated && !config.useMocks) ...[
          SizedBox(height: product.sectionGap),
          const SectionLabel('Email updates'),
          const SizedBox(height: 10),
          const AppPanel(
            child: EmailNotificationsToggle(
              toggleKey: ValueKey('profile-email-notifications-toggle'),
            ),
          ),
        ],
        SizedBox(height: product.sectionGap),
        const SectionLabel('Expert help'),
        const SizedBox(height: 10),
        AppPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Talk to a credit card expert',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Want a human review of your setup? A credit card expert can answer questions your roadmap cannot. This opens a separate service with its own prices and privacy policy. Nothing from your account is sent.',
                textAlign: TextAlign.center,
                style: TextStyle(color: product.muted),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                key: const ValueKey('expert-link'),
                onPressed: () async {
                  final opened = await launchUrl(
                    Uri.parse('https://thecreditcardstrategist.com'),
                    mode: LaunchMode.externalApplication,
                    webOnlyWindowName: '_blank',
                  );
                  if (!opened && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Could not open this link. Please try again.',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('thecreditcardstrategist.com'),
              ),
            ],
          ),
        ),
        SizedBox(height: product.sectionGap),
        const SectionLabel('Legal and support'),
        if (!config.useMocks)
          TextButton(
            onPressed: () => context.push('/account'),
            child: const Text('Account settings, export and deletion'),
          ),
        TextButton(
          onPressed: () => context.push('/legal'),
          child: const Text('Privacy and terms'),
        ),
        const SizedBox(height: 10),
        AppPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Educational use only',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'REVO estimates are not financial, tax, or legal advice. Card terms, approval, and redemption value are not guaranteed.',
                style: TextStyle(color: product.muted),
              ),
              const Divider(height: 28),
              const Text(
                'Support',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              SelectionArea(
                child: Text(
                  config.supportEmail.isEmpty
                      ? defaultSupportEmail
                      : config.supportEmail,
                  style: TextStyle(color: product.action),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            await ref.read(appControllerProvider.notifier).signOut();
            if (!context.mounted) return;
            // Leaving a signed-in screen for a signed-out one must not strand
            // the visitor on an account page.
            if (config.useMocks) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Demo session reset locally.')),
              );
            } else {
              context.go('/welcome');
            }
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: product.danger,
            side: BorderSide(color: product.danger),
          ),
          icon: const Icon(Icons.logout),
          label: Text(config.useMocks ? 'Log out and reset demo' : 'Log out'),
        ),
      ],
    );
  }
}

Future<void> _editName(BuildContext context, WidgetRef ref, String current) =>
    showDialog<void>(
      context: context,
      builder: (context) => _NameDialog(current: current),
    );

/// Stays open while the name is saved, and says so when that fails.
class _NameDialog extends ConsumerStatefulWidget {
  const _NameDialog({required this.current});

  final String current;

  @override
  ConsumerState<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends ConsumerState<_NameDialog> {
  late final name = TextEditingController(text: widget.current);
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = name.text.trim();
    if (saving) return;
    if (value.isEmpty) {
      setState(() => error = 'Enter a name.');
      return;
    }
    if (value == widget.current.trim()) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref.read(appControllerProvider.notifier).updateDisplayName(value);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = friendlyError(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Your name'),
    content: TextField(
      key: const ValueKey('display-name-field'),
      controller: name,
      autofocus: true,
      maxLength: 60,
      inputFormatters: [personNameFormatter],
      textCapitalization: TextCapitalization.words,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'Name',
        errorText: error,
        errorMaxLines: 4,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('display-name-save'),
        onPressed: saving ? null : _save,
        child: Text(saving ? 'Saving…' : 'Save'),
      ),
    ],
  );
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: context.product.compact ? 8 : 11),
    child: LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 500) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.product.muted, fontSize: 12),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.product.muted),
              ),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Lets a signed-in member turn REVO's external AI answers on or off. Shown
/// only when the server has an external AI configured.
class _AiAnswersSetting extends ConsumerStatefulWidget {
  const _AiAnswersSetting();

  @override
  ConsumerState<_AiAnswersSetting> createState() => _AiAnswersSettingState();
}

class _AiAnswersSettingState extends ConsumerState<_AiAnswersSetting> {
  bool saving = false;

  @override
  void initState() {
    super.initState();
    // One visit without a connection must not hide this setting for good.
    Future.microtask(() {
      if (mounted && ref.read(chatConsentProvider).hasError) {
        ref.invalidate(chatConsentProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(chatConsentProvider).value;
    if (consent == null || !consent.external) return const SizedBox.shrink();
    final product = context.product;
    return Padding(
      padding: EdgeInsets.only(top: product.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('REVO'),
          const SizedBox(height: 10),
          AppPanel(
            // Its own Material keeps the tile's ink visible on the panel.
            child: Material(
              type: MaterialType.transparency,
              child: SwitchListTile.adaptive(
                key: const ValueKey('ai-answers-toggle'),
                contentPadding: EdgeInsets.zero,
                value: consent.granted,
                onChanged: saving ? null : (on) => _change(on, consent),
                title: const Text('AI answers (REVO)'),
                subtitle: Text(
                  'Uses ${consent.disclosure.recipient} to answer in more depth. '
                  'Off = basic answers from your plan.',
                  style: TextStyle(color: product.muted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _change(bool on, ChatConsentState consent) async {
    final notifier = ref.read(chatConsentProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    if (on) {
      final agreed = await showChatConsentSheet(
        context,
        consent.disclosure,
        forMessage: false,
      );
      if (agreed != true || !mounted) return;
    }
    setState(() => saving = true);
    try {
      on ? await notifier.grant() : await notifier.revoke();
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(chatErrorMessage(error))));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}
