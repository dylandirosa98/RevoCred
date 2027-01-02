import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/data/app_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/tap_guard.dart';
import 'email_code_form.dart';

/// Shown right after sign-up, in place of any form: the account only opens
/// once the emailed link is tapped or its code is typed in here.
class CheckEmailPage extends StatefulWidget {
  const CheckEmailPage({
    required this.email,
    required this.onCode,
    required this.onResend,
    required this.onChangeEmail,
    required this.onSignIn,
    this.justSent = true,
    this.startedBefore = false,
    super.key,
  });

  final String email;
  final Future<AuthResult> Function(String code) onCode;

  /// False when a member signs in to an account they never verified: the
  /// email may be long gone, so another can be sent right away.
  final bool justSent;

  /// This email started signing up earlier, with a password that still counts.
  final bool startedBefore;
  final Future<void> Function() onResend;
  final VoidCallback onChangeEmail;
  final VoidCallback onSignIn;

  @override
  State<CheckEmailPage> createState() => _CheckEmailPageState();
}

class _CheckEmailPageState extends State<CheckEmailPage> {
  // The mail service refuses a second email within a minute of the first.
  static const _cooldown = 60;

  int wait = _cooldown;
  bool sending = false;
  String? note;
  bool noteIsError = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.justSent) {
      _startCooldown();
    } else {
      wait = 0;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    wait = _cooldown;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (wait <= 1) timer.cancel();
      setState(() => wait--);
    });
  }

  Future<void> _resend() async {
    setState(() {
      sending = true;
      note = null;
    });
    var failed = false;
    try {
      await widget.onResend();
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      sending = false;
      noteIsError = failed;
      note = failed
          ? 'Could not send the email. Please try again in a minute.'
          : 'Sent again. Use the newest email.';
      if (!failed) _startCooldown();
    });
  }

  @override
  Widget build(BuildContext context) {
    final product = context.product;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          color: product.action.withValues(alpha: .12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.mark_email_unread_outlined,
                          size: 52,
                          color: product.action,
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        'Verify your email',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: product.ink,
                          fontFamily: product.headingFontFamily,
                          fontSize: 34,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text.rich(
                      TextSpan(
                        text: widget.justSent
                            ? 'One last step. We sent an email to '
                            : 'This account still needs one step. Use the email we sent to ',
                        children: [
                          TextSpan(
                            text: widget.email,
                            style: TextStyle(
                              color: product.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const TextSpan(text: '.'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: product.muted,
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: product.surface,
                        border: Border.all(color: product.action, width: 1.5),
                        borderRadius: BorderRadius.circular(product.radius),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Tap the link in that email to open your account, or type its code here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: product.ink,
                              fontSize: 16,
                              height: 1.45,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          EmailCodeForm(
                            onSubmit: widget.onCode,
                            actionLabel: 'Verify',
                          ),
                        ],
                      ),
                    ),
                    if (widget.startedBefore) ...[
                      const SizedBox(height: 14),
                      Text(
                        'You started signing up with this email before, so the first password you chose is the one that works. You can reset it after you verify.',
                        key: const ValueKey('check-email-started-before'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: product.ink, height: 1.45),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Can’t find it? Check your spam folder. If you already have an account with this email, we do not send a new one: sign in instead.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: product.muted, height: 1.45),
                    ),
                    if (note != null) ...[
                      const SizedBox(height: 14),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          note!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: noteIsError
                                ? product.danger
                                : product.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    OutlinedButton(
                      key: const ValueKey('check-email-resend'),
                      onPressed: sending || wait > 0 ? null : _resend,
                      child: Text(
                        sending
                            ? 'Sending…'
                            : wait > 0
                            ? 'Resend email in ${wait}s'
                            : 'Resend email',
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Where the sign-up button was a moment ago.
                    TapGuard(
                      id: 'check-email',
                      wait: const Duration(seconds: 1),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextButton(
                            key: const ValueKey('check-email-change'),
                            onPressed: widget.onChangeEmail,
                            child: const Text('Use a different email'),
                          ),
                          TextButton(
                            key: const ValueKey('check-email-sign-in'),
                            onPressed: widget.onSignIn,
                            child: const Text('Already verified? Sign in'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
