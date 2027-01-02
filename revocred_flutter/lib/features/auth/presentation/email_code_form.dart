import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/data/app_repository.dart';
import '../../../core/theme/app_theme.dart';

/// Types in the code from an email. The link beside it only works in the app
/// or browser that asked for it; the code works from any device or mail app.
class EmailCodeForm extends StatefulWidget {
  const EmailCodeForm({
    required this.onSubmit,
    this.actionLabel = 'Continue',
    super.key,
  });

  final Future<AuthResult> Function(String code) onSubmit;
  final String actionLabel;

  @override
  State<EmailCodeForm> createState() => _EmailCodeFormState();
}

class _EmailCodeFormState extends State<EmailCodeForm> {
  final code = TextEditingController();
  bool submitting = false;
  String? error;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (submitting) return;
    final value = code.text.trim();
    if (value.length < 6) {
      setState(() => error = 'Enter the full code from the email.');
      return;
    }
    setState(() {
      submitting = true;
      error = null;
    });
    String? failure;
    try {
      final result = await widget.onSubmit(value);
      if (!result.success) {
        failure = result.message ?? 'That code did not work. Try again.';
      }
    } catch (_) {
      failure =
          'Unable to connect. Check your internet connection and try again.';
    }
    if (!mounted) return;
    setState(() {
      submitting = false;
      error = failure;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const ValueKey('email-code'),
        controller: code,
        enabled: !submitting,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.oneTimeCode],
        // Pasted codes often carry spaces.
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(10),
        ],
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 22,
          letterSpacing: 4,
          fontWeight: FontWeight.w700,
        ),
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(labelText: 'Code from the email'),
      ),
      if (error != null) ...[
        const SizedBox(height: 10),
        Semantics(
          liveRegion: true,
          child: Text(
            error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.product.danger),
          ),
        ),
      ],
      const SizedBox(height: 12),
      FilledButton(
        key: const ValueKey('email-code-submit'),
        onPressed: submitting ? null : _submit,
        child: Text(submitting ? 'Checking…' : widget.actionLabel),
      ),
    ],
  );
}
