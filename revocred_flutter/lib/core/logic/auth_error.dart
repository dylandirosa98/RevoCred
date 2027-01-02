import 'package:supabase_flutter/supabase_flutter.dart';

import 'friendly_error.dart';

/// Plain copy for sign-in, sign-up and code errors. Raw library messages can
/// contain addresses and exception names, so they are never shown.
String friendlyAuthError(AuthException error) {
  if (error is AuthRetryableFetchException) return friendlyError(error);
  return switch (error.code) {
    'invalid_credentials' => 'That email or password is incorrect.',
    'email_not_confirmed' => 'Verify your email before signing in.',
    'otp_expired' =>
      'That code is wrong or has expired. Use the newest email, or send a new one.',
    'email_address_invalid' ||
    'validation_failed' => 'Enter a valid email address.',
    'weak_password' =>
      'Choose a stronger password: at least 12 characters, and not one that is easy to guess.',
    'email_exists' ||
    'user_already_exists' => "You can't use that email. Try another one.",
    'same_password' =>
      'Choose a password that is different from your current one.',
    'over_email_send_rate_limit' =>
      'Too many emails were sent. Wait a minute and try again.',
    'over_request_rate_limit' =>
      'Too many attempts. Wait a few minutes and try again.',
    'signup_disabled' || 'email_provider_disabled' =>
      'New accounts are paused right now. Please try again later.',
    'user_banned' => 'This account is disabled. Contact support for help.',
    _ =>
      error.statusCode == '429'
          ? 'Too many attempts. Wait a few minutes and try again.'
          : friendlyError(error),
  };
}
