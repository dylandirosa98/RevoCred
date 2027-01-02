import 'package:flutter/material.dart';

import '../../../core/data/app_repository.dart';

/// What to tell someone whose emailed link opened the app but did not sign
/// them in, and where the button should take them.
({String title, String body, String action, String? path}) linkProblemCopy(
  AuthLinkProblem problem,
) => switch (problem) {
  AuthLinkProblem.expired => (
    title: 'This link no longer works',
    body:
        'It has expired or was already used. If you already confirmed your email, just sign in. Otherwise send yourself a new one.',
    action: 'Send a new email',
    path: '/account-recovery',
  ),
  AuthLinkProblem.verifiedSignIn => (
    title: 'Your email is verified',
    body: 'Sign in with your password to open your account.',
    action: 'Sign in',
    path: '/welcome?signin=true',
  ),
  AuthLinkProblem.resetElsewhere => (
    title: 'Ask for the reset here',
    body:
        'A reset link only works where it was requested. Send a new email from this device, then tap its link or type its code.',
    action: 'Send a new email',
    path: '/account-recovery',
  ),
  AuthLinkProblem.otherInboxNext => (
    title: 'One more step',
    body:
        'This address is confirmed. Now open the email we sent to the other address to finish the change.',
    action: 'OK',
    path: null,
  ),
  AuthLinkProblem.offline => (
    title: 'No connection',
    body:
        'The link could not be opened. Check your internet connection and tap it again.',
    action: 'OK',
    path: null,
  ),
};

/// Explains a failed link. Resolves to the page to open, if any.
Future<String?> showLinkProblem(
  BuildContext context,
  AuthLinkProblem problem, {
  bool signedIn = false,
  String? account,
}) async {
  final copy = signedIn && problem == AuthLinkProblem.resetElsewhere
      ? (
          title: 'This reset link did not open',
          body:
              'A reset link only works where it was requested. You are still signed in${account == null ? '' : ' as $account'}.',
          action: 'OK',
          path: null,
        )
      : signedIn && problem == AuthLinkProblem.expired
      ? (
          title: 'This link no longer works',
          body:
              'It has expired or was already used. You are still signed in${account == null ? '' : ' as $account'}.',
          action: 'OK',
          path: null,
        )
      : linkProblemCopy(problem);
  // A signed-in member changes their password in Account settings instead.
  final path = signedIn ? null : copy.path;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(copy.title),
      content: Text(copy.body),
      actions: [
        if (path != null && problem == AuthLinkProblem.expired)
          TextButton(
            key: const ValueKey('link-problem-sign-in'),
            onPressed: () => Navigator.pop(context, '/welcome?signin=true'),
            child: const Text('Sign in'),
          )
        else if (path != null)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        FilledButton(
          key: const ValueKey('link-problem-action'),
          onPressed: () => Navigator.pop(context, path),
          child: Text(path == null ? 'OK' : copy.action),
        ),
      ],
    ),
  );
}
