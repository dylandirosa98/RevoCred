import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_url_cleanup.dart';

/// Why an emailed link could not sign the member in.
enum AuthLinkProblem {
  /// Expired, already used, or damaged.
  expired,

  /// The email was verified, but this device did not start the sign-up.
  verifiedSignIn,

  /// The password reset was requested on another device or browser.
  resetElsewhere,

  /// An email change: the other address still has to confirm.
  otherInboxNext,

  /// No connection while the link was being opened.
  offline,
}

/// One opened link that needs explaining. Not comparable on purpose: opening
/// the same dead link twice must be explained twice.
class AuthLinkEvent {
  AuthLinkEvent(this.problem);
  final AuthLinkProblem problem;
}

/// Watches the links that open the app. The auth library only signs the member
/// in when a link works; it stays silent when one does not, so the failures
/// are collected here for the app to explain.
class AuthLinkInbox {
  // Buffers until the app listens: a link can arrive before the first frame.
  final _events = StreamController<AuthLinkEvent>();
  Uri? _pending;

  Stream<AuthLinkEvent> get events => _events.stream;

  /// Whether the auth library should exchange this link for a session.
  bool accepts(Uri uri) {
    final values = _parameters(uri);
    if (values.keys.any(
      const {'error', 'error_code', 'error_description'}.contains,
    )) {
      _report(AuthLinkProblem.expired);
      return false;
    }
    if (values.containsKey('code') || values.containsKey('access_token')) {
      _pending = uri;
      return true;
    }
    if ((values['message'] ?? '').contains('other email')) {
      _report(AuthLinkProblem.otherInboxNext);
    }
    return false;
  }

  /// The auth library reported an error. Explains it only when it came from a
  /// link; background session refreshes use the same error stream.
  void failed(Object error) {
    final uri = _pending;
    if (uri == null || error is! AuthException) return;
    _pending = null;
    _report(
      error is AuthRetryableFetchException
          ? AuthLinkProblem.offline
          : _parameters(uri)['recovery'] == 'true'
          ? AuthLinkProblem.resetElsewhere
          : AuthLinkProblem.verifiedSignIn,
    );
  }

  /// The pending link signed the member in.
  void succeeded() => _pending = null;

  void _report(AuthLinkProblem problem) {
    _events.add(AuthLinkEvent(problem));
    clearAuthLinkFromUrl();
  }

  static Map<String, String> _parameters(Uri uri) {
    Map<String, String> read(String text) {
      try {
        return Uri.splitQueryString(text);
      } catch (_) {
        return const {};
      }
    }

    return {...read(uri.fragment), ...read(uri.query)};
  }
}
