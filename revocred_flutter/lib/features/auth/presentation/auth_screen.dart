import 'dart:async';
import 'dart:math' as math;

import '../../../core/logic/person_name.dart';
import '../../../core/logic/friendly_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/app_repository.dart';
import '../../../core/data/demo_seed.dart';
import '../../../core/data/onboarding_draft_store.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_logo.dart';
import '../../../shared/widgets/credit_card_view.dart';
import 'check_email_page.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    this.savePlan = false,
    this.returnToReport = false,
    this.signIn = false,
    super.key,
  });
  final bool savePlan;

  /// Opens on the sign-in form, for an email verified on another device.
  final bool signIn;
  final bool returnToReport;
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  bool submitting = false;
  bool showForm = false;
  bool signingUp = true;
  bool obscurePassword = true;
  bool notificationsOptIn = false;
  String? message;
  bool messageIsError = true;
  String? emailError;

  /// Set after a sign-up that still needs its emailed link.
  String? awaitingEmail;
  bool emailJustSent = true;
  bool startedBefore = false;

  @override
  void initState() {
    super.initState();
    // An error is about what was typed before, so typing clears it.
    email.addListener(_clearError);
    password.addListener(_clearError);
    showForm = widget.savePlan || widget.signIn;
    if (widget.signIn) signingUp = false;
    // Carry the guest's own strategy name into the editable sign-up field.
    // AuthScreen can also be embedded by previews/tests before the repository
    // provider is installed. Prefill opportunistically without making the
    // account form depend on that optional context.
    try {
      final controller = ref.read(appControllerProvider.notifier);
      final state = ref.read(appControllerProvider);
      if (!widget.signIn && !state.isAuthenticated) {
        awaitingEmail = controller.draftStore.awaitingEmail;
        emailJustSent = awaitingEmail == null;
      }
      final savedName =
          (state.isAuthenticated ? null : controller.draftStore.answers)
              ?.displayName ??
          state.data?.questionnaireAnswers?.displayName ??
          '';
      if (savedName.trim().isNotEmpty) name.text = savedName.trim();
    } catch (_) {
      // The field remains editable and empty when no app repository exists.
    }
  }

  String _typed = '';
  void _clearError() {
    final typed = '${email.text}\n${password.text}';
    if (typed == _typed) return;
    _typed = typed;
    if (submitting || (emailError == null && message == null)) return;
    setState(() {
      emailError = null;
      message = null;
    });
  }

  @override
  void didUpdateWidget(AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.signIn && !oldWidget.signIn) {
      awaitingEmail = null;
      showForm = true;
      signingUp = false;
      message = null;
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.product.canvas,
    body: _AuthBackdrop(
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: awaitingEmail != null
                    ? CheckEmailPage(
                        key: const ValueKey('auth-check-email'),
                        email: awaitingEmail!,
                        justSent: emailJustSent,
                        startedBefore: startedBefore,
                        onCode: _verifyCode,
                        onResend: () => ref
                            .read(appRepositoryProvider)
                            .resendVerification(awaitingEmail!),
                        onChangeEmail: () => _leaveCheckEmail(signUp: true),
                        onSignIn: () => _leaveCheckEmail(signUp: false),
                      )
                    : showForm
                    ? _AuthFormPage(
                        key: ValueKey('auth-form-$signingUp'),
                        email: email,
                        password: password,
                        signingUp: signingUp,
                        name: name,
                        submitting: submitting,
                        obscurePassword: obscurePassword,
                        finishingAccount: widget.returnToReport,
                        notificationsOptIn: notificationsOptIn,
                        onNotificationsChanged: (value) =>
                            setState(() => notificationsOptIn = value),
                        message: message,
                        messageIsError: messageIsError,
                        emailError: emailError,
                        onBack: () {
                          if (widget.returnToReport) {
                            context.go('/strategy-report');
                            return;
                          }
                          setState(() {
                            showForm = false;
                            message = null;
                            emailError = null;
                          });
                        },
                        onTogglePassword: () =>
                            setState(() => obscurePassword = !obscurePassword),
                        onSubmit: () => _submit(signUp: signingUp),
                        onSwitchMode: () => setState(() {
                          signingUp = !signingUp;
                          password.clear();
                          obscurePassword = true;
                          message = null;
                          emailError = null;
                        }),
                      )
                    : _WelcomePage(
                        key: const ValueKey('auth-welcome'),
                        onCreateAccount: () => context.go('/questionnaire'),
                        onSignIn: () => _openForm(signUp: false),
                      ),
              ),
            ),
            // One line: account help on the left, legal on the right.
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Width is shared in proportion to each label's length, so
                  // if a narrow phone or large text forces them to shrink,
                  // both shrink by the same amount and stay matched.
                  Flexible(
                    flex: 31,
                    child: TextButton(
                      key: const ValueKey('footer-account-help'),
                      style: _footerLink,
                      onPressed: () => context.push(
                        '/account-recovery',
                        extra: email.text.trim(),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Trouble signing in?',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 17,
                    child: TextButton(
                      key: const ValueKey('footer-legal'),
                      style: _footerLink,
                      onPressed: () => context.push('/legal'),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Privacy and terms',
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _openForm({required bool signUp}) {
    if (ref.read(appConfigProvider).useMocks) {
      context.go(signUp ? '/questionnaire' : '/home');
      return;
    }
    setState(() {
      showForm = true;
      signingUp = signUp;
      message = null;
    });
  }

  Future<AuthResult> _verifyCode(String code) async {
    final result = await ref
        .read(appControllerProvider.notifier)
        .verifyEmailCode(awaitingEmail!, code);
    if (mounted && result.success) _openAccount();
    return result;
  }

  /// Without loaded account data (slow or failed load) stay here: an existing
  /// member must not land on a blank questionnaire. The app shell routes away
  /// from /welcome once the account data arrives.
  void _openAccount() {
    final state = ref.read(appControllerProvider);
    if (!state.isAuthenticated || state.data == null) return;
    context.go(
      state.data!.questionnaireAnswers == null ? '/questionnaire' : '/home',
    );
  }

  void _leaveCheckEmail({required bool signUp}) {
    unawaited(ref.read(onboardingDraftStoreProvider).saveAwaiting(null));
    setState(() {
      awaitingEmail = null;
      showForm = true;
      signingUp = signUp;
      message = null;
    });
  }

  Future<void> _submit({required bool signUp}) async {
    if (submitting) return;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.text.trim())) {
      setState(() {
        message = null;
        emailError = 'Enter a valid email address.';
      });
      return;
    }
    emailError = null;
    if (password.text.isEmpty || (signUp && password.text.length < 12)) {
      setState(() {
        messageIsError = true;
        message = signUp
            ? 'Choose a password of at least 12 characters.'
            : 'Enter your password.';
      });
      return;
    }
    // The name is optional; when given it survives the email-confirmation
    // round trip with the saved plan.
    final displayName = name.text.trim();
    if (signUp && displayName.runes.length > 60) {
      setState(() {
        messageIsError = true;
        message = 'That name is too long.';
      });
      return;
    }
    setState(() {
      submitting = true;
      message = null;
    });
    try {
      final controller = ref.read(appControllerProvider.notifier);
      final result = signUp
          ? await controller.signUp(
              email.text.trim(),
              password.text,
              displayName: displayName,
              notificationsOptIn: notificationsOptIn,
            )
          : await controller.signIn(email.text.trim(), password.text);
      if (mounted) {
        final authenticated = ref.read(appControllerProvider).isAuthenticated;
        if (!authenticated &&
            ((result.success && signUp) || result.needsVerification)) {
          unawaited(
            ref
                .read(onboardingDraftStoreProvider)
                .saveAwaiting(email.text.trim()),
          );
        }
        startedBefore = result.startedBefore;
        setState(() {
          messageIsError = !result.success;
          if (result.success && signUp && !authenticated) {
            password.clear();
            obscurePassword = true;
            awaitingEmail = email.text.trim();
            emailJustSent = true;
            message = null;
            return;
          }
          if (result.needsVerification) {
            password.clear();
            obscurePassword = true;
            awaitingEmail = email.text.trim();
            emailJustSent = false;
            message = null;
            return;
          }
          message =
              result.message ??
              (result.success
                  ? 'Signed in.'
                  : 'Could not sign you in. Please try again.');
        });
        if (result.success) _openAccount();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          messageIsError = true;
          message = 'Could not connect. Check your internet and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({
    required this.onCreateAccount,
    required this.onSignIn,
    super.key,
  });

  final VoidCallback onCreateAccount;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      if (!wide) {
        // Phones: one screen. The actions sit at the bottom, the headline at
        // the top, and the hero cards shrink to the space left between them,
        // so nothing scrolls or hides behind the buttons. Only an extreme
        // text size makes the headline scroll on its own.
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: CustomMultiChildLayout(
            delegate: _WelcomePhoneLayout(),
            children: [
              LayoutId(
                id: _WelcomeSlot.copy,
                child: SingleChildScrollView(
                  key: const ValueKey('welcome-copy-scroll'),
                  child: _WelcomeCopy(
                    wide: false,
                    onCreateAccount: onCreateAccount,
                    onSignIn: onSignIn,
                    showActions: false,
                  ),
                ),
              ),
              LayoutId(
                id: _WelcomeSlot.cards,
                child: LayoutBuilder(
                  builder: (context, space) => space.maxHeight < 72
                      ? const SizedBox.shrink()
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: space.maxWidth,
                            child: const _HeroCards(),
                          ),
                        ),
                ),
              ),
              LayoutId(
                id: _WelcomeSlot.actions,
                child: _WelcomeActions(
                  onCreateAccount: onCreateAccount,
                  onSignIn: onSignIn,
                ),
              ),
            ],
          ),
        );
      }
      return SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 1180,
              minHeight: constraints.maxHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 42),
              child: Row(
                children: [
                  Expanded(
                    child: _WelcomeCopy(
                      wide: true,
                      onCreateAccount: onCreateAccount,
                      onSignIn: onSignIn,
                    ),
                  ),
                  const SizedBox(width: 48),
                  const Expanded(child: _HeroCards(wide: true)),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

// Footer links stay on one line each, shrinking slightly on narrow phones
// rather than wrapping.
final _footerLink = TextButton.styleFrom(
  minimumSize: const Size(0, 44),
  padding: const EdgeInsets.symmetric(horizontal: 4),
);

enum _WelcomeSlot { copy, cards, actions }

/// Actions pinned to the bottom, headline from the top (never taller than
/// the space above the actions), hero cards in whatever is left.
class _WelcomePhoneLayout extends MultiChildLayoutDelegate {
  static const gap = 8.0;

  @override
  void performLayout(Size size) {
    final actions = layoutChild(
      _WelcomeSlot.actions,
      BoxConstraints.tightFor(width: size.width),
    );
    final above = math.max(0.0, size.height - actions.height - gap);
    final copy = layoutChild(
      _WelcomeSlot.copy,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: above,
      ),
    );
    final cardsTop = copy.height + gap;
    layoutChild(
      _WelcomeSlot.cards,
      BoxConstraints.tightFor(
        width: size.width,
        height: math.max(0.0, above - cardsTop),
      ),
    );
    positionChild(_WelcomeSlot.copy, Offset.zero);
    positionChild(_WelcomeSlot.cards, Offset(0, cardsTop));
    positionChild(
      _WelcomeSlot.actions,
      Offset(0, size.height - actions.height),
    );
  }

  @override
  bool shouldRelayout(_WelcomePhoneLayout oldDelegate) => false;
}

class _WelcomeCopy extends StatelessWidget {
  const _WelcomeCopy({
    required this.wide,
    required this.onCreateAccount,
    required this.onSignIn,
    this.showActions = true,
  });

  final bool wide;
  final bool showActions;
  final VoidCallback onCreateAccount;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final headline = switch (product.heroTreatment) {
      HeroTreatment.market => 'Make every\ncard move\ncount.\n',
      HeroTreatment.editorial =>
        'A more thoughtful\nway to build\nyour wallet.\n',
      HeroTreatment.terminal => 'OPTIMIZE_WALLET\nMAXIMIZE_VALUE\n',
      HeroTreatment.wallet => 'Your wallet.\nOne clear\nstrategy.\n',
      HeroTreatment.walletStudio => 'Every card.\nOne smarter\nwallet.\n',
      HeroTreatment.decision => 'The right card.\nRight when\nyou need it.\n',
      HeroTreatment.balanced =>
        wide
            ? 'Smarter credit card\nstrategy.\n'
            : 'Smarter\ncredit card\nstrategy.\n',
    };
    final accent = switch (product.heroTreatment) {
      HeroTreatment.market => 'Own your upside.',
      HeroTreatment.editorial => 'Clarity, beautifully considered.',
      HeroTreatment.terminal => 'SIGNAL_READY.',
      HeroTreatment.wallet => 'Everything in view.',
      HeroTreatment.walletStudio => 'Designed around you.',
      HeroTreatment.decision => 'Decide with confidence.',
      HeroTreatment.balanced => 'More value for you.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AppLogo(onDark: dark, markSize: 46),
        SizedBox(height: wide ? 64 : 22),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: headline),
              TextSpan(
                text: accent,
                style: TextStyle(color: product.brightAccent),
              ),
            ],
          ),
          style: TextStyle(
            color: product.ink,
            fontFamily: product.headingFontFamily,
            fontSize: wide
                ? product.heroTreatment == HeroTreatment.terminal
                      ? 50
                      : 62
                : product.heroTreatment == HeroTreatment.terminal
                ? 34
                : 43,
            height: product.heroTreatment == HeroTreatment.editorial
                ? 1.05
                : .98,
            fontWeight: product.heroTreatment == HeroTreatment.editorial
                ? FontWeight.w600
                : FontWeight.w800,
            letterSpacing: product.heroTreatment == HeroTreatment.terminal
                ? -1
                : wide
                ? -2.8
                : -2,
          ),
        ),
        SizedBox(height: wide ? 28 : 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Text(
            'Personalized recommendations built around your goals, spending, and wallet.',
            style: TextStyle(color: product.muted, fontSize: 17, height: 1.5),
          ),
        ),
        if (showActions) ...[
          const SizedBox(height: 38),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: _WelcomeActions(
              onCreateAccount: onCreateAccount,
              onSignIn: onSignIn,
            ),
          ),
        ],
      ],
    );
  }
}

class _WelcomeActions extends ConsumerWidget {
  const _WelcomeActions({
    required this.onCreateAccount,
    required this.onSignIn,
  });

  final VoidCallback onCreateAccount;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // A visitor who already made a plan goes back to it, not to the
      // questions.
      if (ref.watch(
        appControllerProvider.select(
          (state) =>
              !state.isAuthenticated && state.data?.isPersonalPreview == true,
        ),
      ))
        _GradientAction(
          key: const ValueKey('see-plan-action'),
          label: 'See my plan',
          onPressed: () => context.go('/strategy-report'),
          trailing: Icons.arrow_forward,
        )
      else
        _GradientAction(
          key: const ValueKey('build-strategy-action'),
          label: 'Build my strategy',
          onPressed: onCreateAccount,
          trailing: Icons.arrow_forward,
        ),
      const SizedBox(height: 4),
      TextButton(
        key: const ValueKey('existing-account-action'),
        onPressed: onSignIn,
        style: TextButton.styleFrom(
          foregroundColor: context.product.action,
          minimumSize: const Size.fromHeight(44),
        ),
        child: const Text('I already have an account'),
      ),
    ],
  );
}

class _HeroCards extends StatelessWidget {
  const _HeroCards({this.wide = false});

  final bool wide;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final cardWidth = (width * (wide ? .66 : .68)).clamp(200.0, 330.0);
      final cardHeight = cardWidth / 1.62;
      final frontCardTop = wide ? 210.0 : 105.0;
      final height = wide ? 410.0 : frontCardTop + cardHeight;
      final amex = demoCatalog.firstWhere((card) => card.id == 'amex-gold');
      final sapphire = demoCatalog.firstWhere(
        (card) => card.id == 'sapphire-preferred',
      );
      final freedom = demoCatalog.firstWhere(
        (card) => card.id == 'freedom-unlimited',
      );
      return IgnorePointer(
        child: SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: wide ? 40 : 8,
                left: wide ? 18 : 5,
                child: Transform.rotate(
                  angle: -.1,
                  child: CreditCardArt(
                    card: amex,
                    width: cardWidth,
                    height: cardHeight,
                  ),
                ),
              ),
              Positioned(
                top: wide ? 102 : 44,
                right: wide ? 0 : 4,
                child: Transform.rotate(
                  angle: .07,
                  child: CreditCardArt(
                    card: sapphire,
                    width: cardWidth,
                    height: cardHeight,
                  ),
                ),
              ),
              Positioned(
                top: frontCardTop,
                left: width * .15,
                child: Transform.rotate(
                  angle: -.03,
                  child: CreditCardArt(
                    card: freedom,
                    width: cardWidth,
                    height: cardHeight,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _AuthFormPage extends StatelessWidget {
  const _AuthFormPage({
    required this.email,
    required this.password,
    required this.signingUp,
    required this.name,
    required this.submitting,
    required this.obscurePassword,
    required this.onBack,
    required this.onTogglePassword,
    required this.onSubmit,
    required this.onSwitchMode,
    required this.finishingAccount,
    required this.notificationsOptIn,
    required this.onNotificationsChanged,
    this.message,
    this.messageIsError = true,
    this.emailError,
    super.key,
  });

  final TextEditingController email;
  final TextEditingController password;
  final bool signingUp;
  final TextEditingController name;
  final bool submitting;
  final bool obscurePassword;
  final String? message;
  final bool messageIsError;
  final String? emailError;
  final VoidCallback onBack;
  final VoidCallback onTogglePassword;
  final VoidCallback onSubmit;
  final VoidCallback onSwitchMode;
  final bool finishingAccount;
  final bool notificationsOptIn;
  final ValueChanged<bool> onNotificationsChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      return SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 1080,
              minHeight: constraints.maxHeight,
            ),
            child: Padding(
              padding: EdgeInsets.all(wide ? 48 : 20),
              child: wide
                  ? Row(
                      children: [
                        const Expanded(child: _AuthSideNote()),
                        const SizedBox(width: 70),
                        SizedBox(width: 460, child: _buildForm(context)),
                      ],
                    )
                  : _buildForm(context),
            ),
          ),
        ),
      );
    },
  );

  Widget _buildForm(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: IconButton(
          key: const ValueKey('auth-back'),
          onPressed: submitting ? null : onBack,
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      const SizedBox(height: 12),
      AppLogo(
        onDark: Theme.of(context).brightness == Brightness.dark,
        markSize: 46,
      ),
      const SizedBox(height: 34),
      Text(
        signingUp
            ? (finishingAccount
                  ? 'Finish creating your account'
                  : 'Build your strategy')
            : 'Welcome back',
        style: TextStyle(
          color: context.product.ink,
          fontFamily: context.product.headingFontFamily,
          fontSize: 34,
          height: 1.05,
          fontWeight: context.product.heroTreatment == HeroTreatment.editorial
              ? FontWeight.w600
              : FontWeight.w800,
          letterSpacing: -1,
        ),
      ),
      const SizedBox(height: 9),
      Text(
        signingUp
            ? 'Create your account to save your wallet and recommendations.'
            : 'Sign in to continue where you left off.',
        style: TextStyle(color: context.product.muted, height: 1.5),
      ),
      const SizedBox(height: 26),
      if (signingUp) ...[
        TextField(
          key: const ValueKey('auth-name'),
          controller: name,
          enabled: !submitting,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => FocusScope.of(context).nextFocus(),
          maxLength: 60,
          inputFormatters: [personNameFormatter],
          decoration: const InputDecoration(
            labelText: 'Name (optional)',
            helperText: 'Used for your greeting. Never shown publicly.',
            helperMaxLines: 2,
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        key: const ValueKey('auth-email'),
        controller: email,
        enabled: !submitting,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        onSubmitted: (_) => FocusScope.of(context).nextFocus(),
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        decoration: InputDecoration(labelText: 'Email', errorText: emailError),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('auth-password'),
        controller: password,
        enabled: !submitting,
        enableSuggestions: false,
        autocorrect: false,
        obscureText: obscurePassword,
        textInputAction: TextInputAction.done,
        autofillHints: signingUp
            ? const [AutofillHints.newPassword]
            : const [AutofillHints.password],
        onSubmitted: (_) => submitting ? null : onSubmit(),
        decoration: InputDecoration(
          labelText: 'Password',
          helperText: signingUp ? 'Use at least 12 characters.' : null,
          suffixIcon: IconButton(
            onPressed: submitting ? null : onTogglePassword,
            tooltip: obscurePassword ? 'Show password' : 'Hide password',
            icon: Icon(
              obscurePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
      ),
      if (message != null) ...[
        const SizedBox(height: 14),
        Semantics(
          liveRegion: true,
          child: Text(
            message!,
            style: TextStyle(
              color: messageIsError
                  ? context.product.danger
                  : context.product.muted,
            ),
          ),
        ),
      ],
      if (signingUp) ...[
        const SizedBox(height: 16),
        CheckboxListTile(
          key: const ValueKey('auth-notifications-opt-in'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: notificationsOptIn,
          onChanged: submitting
              ? null
              : (value) => onNotificationsChanged(value ?? false),
          title: const Text(
            'Email me RevoCred updates',
            style: TextStyle(fontSize: 14),
          ),
          subtitle: const Text(
            'Optional. You can create an account without opting in.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ],
      const SizedBox(height: 20),
      _GradientAction(
        key: const ValueKey('auth-submit'),
        label: signingUp ? 'Create account' : 'Sign in',
        onPressed: submitting ? null : onSubmit,
        loading: submitting,
        trailing: Icons.arrow_forward,
      ),
      const SizedBox(height: 10),
      TextButton(
        key: const ValueKey('auth-switch-mode'),
        onPressed: submitting ? null : onSwitchMode,
        child: Text(
          signingUp
              ? 'Already have an account? Sign in'
              : 'New to RevoCred? Create an account',
        ),
      ),
      if (signingUp) ...[
        const SizedBox(height: 14),
        Text(
          'By creating an account, you confirm that you are 18 or older and agree to RevoCred’s Terms and Privacy Policy, linked below. Recommendations are educational estimates.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.product.muted,
            fontSize: 12,
            height: 1.45,
          ),
        ),
      ],
    ],
  );
}

class _AuthSideNote extends StatelessWidget {
  const _AuthSideNote();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'A clearer next move\nfor every card.',
        style: TextStyle(
          color: context.product.ink,
          fontFamily: context.product.headingFontFamily,
          fontSize: 48,
          height: 1.03,
          fontWeight: context.product.heroTreatment == HeroTreatment.editorial
              ? FontWeight.w600
              : FontWeight.w800,
          letterSpacing: -2,
        ),
      ),
      const SizedBox(height: 18),
      Text(
        'Compare value, fill wallet gaps, and understand every recommendation.',
        style: TextStyle(
          color: context.product.muted,
          fontSize: 16,
          height: 1.55,
        ),
      ),
      const SizedBox(height: 30),
      for (final item in const [
        'The same clear rules for everyone',
        'Value estimates you can check',
        'A plan built on the cards you have',
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Icon(Icons.check, size: 17, color: context.product.action),
              const SizedBox(width: 10),
              Expanded(
                child: Text(item, style: TextStyle(color: context.product.ink)),
              ),
            ],
          ),
        ),
    ],
  );
}

class _GradientAction extends StatelessWidget {
  const _GradientAction({
    required this.label,
    required this.onPressed,
    super.key,
    this.trailing,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? trailing;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    final radius = product.panelTreatment == PanelTreatment.flat
        ? 999.0
        : product.panelTreatment == PanelTreatment.outlined
        ? 18.0
        : product.panelTreatment == PanelTreatment.wallet
        ? 16.0
        : 2.0;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Opacity(
        opacity: onPressed == null ? .55 : 1,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              color: product.panelTreatment == PanelTreatment.outlined
                  ? null
                  : product.action,
              gradient: product.panelTreatment == PanelTreatment.outlined
                  ? LinearGradient(colors: [product.action, product.secondary])
                  : null,
              border: product.panelTreatment == PanelTreatment.technical
                  ? Border.all(color: product.brightAccent)
                  : null,
              borderRadius: BorderRadius.circular(radius),
              boxShadow: product.panelTreatment == PanelTreatment.technical
                  ? null
                  : [
                      BoxShadow(
                        color: product.action.withValues(alpha: .2),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
            ),
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(radius),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 58),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 15,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(width: 24),
                      Expanded(
                        child: Center(
                          child: loading
                              ? SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: product.actionInk,
                                  ),
                                )
                              : Text(
                                  label,
                                  style: TextStyle(
                                    color: product.actionInk,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                      SizedBox(
                        width: 24,
                        child: trailing == null
                            ? null
                            : Icon(
                                trailing,
                                color: product.actionInk,
                                size: 21,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthBackdrop extends StatelessWidget {
  const _AuthBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [product.canvas, product.subtle, product.canvas],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _SignalPainter(
                color: product.action,
                technical: product.panelTreatment == PanelTreatment.technical,
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _SignalPainter extends CustomPainter {
  const _SignalPainter({required this.color, required this.technical});

  final Color color;
  final bool technical;

  @override
  void paint(Canvas canvas, Size size) {
    if (technical) {
      final paint = Paint()
        ..color = color.withValues(alpha: .08)
        ..strokeWidth = .7;
      for (var x = 0.0; x < size.width; x += 32) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
      for (var y = 0.0; y < size.height; y += 32) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
      return;
    }
    for (var index = 0; index < 18; index++) {
      final progress = index / 17;
      final path = Path()
        ..moveTo(size.width * (.48 + progress * .03), size.height * 1.02)
        ..cubicTo(
          size.width * (.5 + progress * .18),
          size.height * .72,
          size.width * (.82 + progress * .12),
          size.height * (.68 - progress * .18),
          size.width * 1.04,
          size.height * (.42 - progress * .06),
        );
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: .025 + progress * .018)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SignalPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.technical != technical;
}

class BrandedLoadingScreen extends StatelessWidget {
  const BrandedLoadingScreen({super.key, this.error, this.onRetry});

  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.product.canvas,
    body: _AuthBackdrop(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 56,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppLogo(
                        onDark: Theme.of(context).brightness == Brightness.dark,
                        markSize: 72,
                      ),
                      const SizedBox(height: 34),
                      if (error == null) ...[
                        LinearProgressIndicator(
                          minHeight: 3,
                          color: context.product.action,
                          backgroundColor: context.product.border,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Loading your account',
                          style: TextStyle(
                            color: context.product.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ] else ...[
                        Text(
                          friendlyError(error),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: context.product.danger,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: 180,
                          child: _GradientAction(
                            label: 'Try again',
                            onPressed: onRetry,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
