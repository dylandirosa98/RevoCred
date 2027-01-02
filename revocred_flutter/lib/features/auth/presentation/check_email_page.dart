import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Shown right after sign-up, in place of any form: the account only opens
/// once the emailed link is tapped, and that tap signs the member in.
class CheckEmailPage extends StatefulWidget {
  const CheckEmailPage({
    required this.email,
    required this.onResend,
    required this.onChangeEmail,
    required this.onSignIn,
    super.key,
  });

  final String email;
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
    _startCooldown();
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
                        text: 'One last step. We sent a link to ',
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
                      child: Text(
                        'Tap the link in that email to open your account. You’ll be signed in automatically.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: product.ink,
                          fontSize: 16,
                          height: 1.45,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Open it on this device. Can’t find it? Check your spam folder.',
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
            ),
          ),
        ),
      ),
    );
  }
}
