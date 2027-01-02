import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/auth_link.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/logic/auth_error.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _app = 'com.revocred.app://auth-callback/';

void main() {
  test('links that cannot sign in are explained, each time', () async {
    final inbox = AuthLinkInbox();
    final seen = <AuthLinkProblem>[];
    inbox.events.listen((event) => seen.add(event.problem));
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    // Used or expired: reported in the query on iPhone and the fragment on web.
    for (final link in [
      '$_app?error=access_denied&error_code=otp_expired&error_description=x',
      'https://app.example/#error=access_denied&error_code=otp_expired',
    ]) {
      expect(inbox.accepts(Uri.parse(link)), isFalse);
    }
    await settle();
    expect(seen, [AuthLinkProblem.expired, AuthLinkProblem.expired]);
    seen.clear();

    // Opened somewhere other than where it was requested.
    const wrongDevice = AuthException('Code verifier could not be found');
    expect(inbox.accepts(Uri.parse('$_app?recovery=true&code=abc')), isTrue);
    inbox.failed(wrongDevice);
    expect(inbox.accepts(Uri.parse('$_app?code=abc')), isTrue);
    inbox.failed(wrongDevice);
    expect(inbox.accepts(Uri.parse('$_app?code=abc')), isTrue);
    inbox.failed(AuthRetryableFetchException());
    await settle();
    expect(seen, [
      AuthLinkProblem.resetElsewhere,
      AuthLinkProblem.verifiedSignIn,
      AuthLinkProblem.offline,
    ]);
    seen.clear();

    // First of the two email-change links.
    expect(
      inbox.accepts(
        Uri.parse(
          '$_app#message=Confirmation+link+accepted.+Please+proceed+to+confirm+link+sent+to+the+other+email',
        ),
      ),
      isFalse,
    );
    await settle();
    expect(seen, [AuthLinkProblem.otherInboxNext]);
    seen.clear();

    // Ordinary pages and failed background refreshes say nothing.
    expect(inbox.accepts(Uri.parse('https://app.example/#/welcome')), isFalse);
    inbox.failed(AuthRetryableFetchException());
    expect(inbox.accepts(Uri.parse('$_app?code=abc')), isTrue);
    inbox.succeeded();
    inbox.failed(AuthRetryableFetchException());
    await settle();
    expect(seen, isEmpty);
  });

  testWidgets('a dead link says so and leads to a new email', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final inbox = AuthLinkInbox()
      ..accepts(Uri.parse('$_app?error=access_denied&error_code=otp_expired'));
    appRouter.go('/welcome');
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: false),
        repository: _LinkRepository(inbox),
        preferences: await SharedPreferences.getInstance(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('This link no longer works'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('link-problem-action')));
    await tester.pumpAndSettle();
    expect(find.text('Send password reset'), findsOneWidget);

    inbox
      ..accepts(Uri.parse('$_app?code=abc'))
      ..failed(const AuthException('Code verifier could not be found'));
    await tester.pumpAndSettle();
    expect(find.text('Your email is verified'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('link-problem-action')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    // A used confirmation link: the account is fine, so offer to sign in.
    appRouter.go('/account-recovery');
    await tester.pumpAndSettle();
    inbox.accepts(
      Uri.parse('$_app?error=access_denied&error_code=otp_expired'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('link-problem-sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('a reset link for someone else is explained while signed in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final inbox = AuthLinkInbox()
      ..accepts(Uri.parse('$_app?recovery=true&code=abc'))
      ..failed(const AuthException('Code verifier could not be found'));
    appRouter.go('/welcome');
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: false),
        repository: _SignedInLinkRepository(inbox),
        preferences: await SharedPreferences.getInstance(),
      ),
    );
    // The account takes a while to load and then replaces the page.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(
      appRouter.routeInformationProvider.value.uri.path,
      isNot('/welcome'),
    );
    expect(
      find.textContaining('You are still signed in as bianca@example.test'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('link-problem-action')));
    await tester.pumpAndSettle();
    expect(find.textContaining('still signed in'), findsNothing);
  });

  test('sign-in errors never show raw library text', () {
    final offline = AuthRetryableFetchException(
      message:
          'ClientException: Failed to fetch, uri=https://x.supabase.co/auth/v1/token',
    );
    expect(friendlyAuthError(offline), startsWith('Unable to connect.'));
    expect(
      friendlyAuthError(
        const AuthException(
          'Invalid login credentials',
          code: 'invalid_credentials',
        ),
      ),
      'That email or password is incorrect.',
    );
    expect(
      friendlyAuthError(
        AuthUnknownException(
          message: 'oops',
          originalError: http.Response('', 503),
        ),
      ),
      isNot(contains('oops')),
    );
  });
}

class _LinkRepository extends MockAppRepository {
  _LinkRepository(this.inbox);
  final AuthLinkInbox inbox;
  @override
  bool get isAuthenticated => false;
  @override
  Stream<AuthLinkEvent> get linkEvents => inbox.events;
}

class _SignedInLinkRepository extends _LinkRepository {
  _SignedInLinkRepository(super.inbox);
  @override
  bool get isAuthenticated => true;
  @override
  String? get accountEmail => 'bianca@example.test';
  @override
  Future<AppData> loadAppData() =>
      Future.delayed(const Duration(seconds: 1), createDemoAppData);
}
