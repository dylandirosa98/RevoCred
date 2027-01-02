import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/api_app_repository.dart';
import 'package:revocred_flutter/core/data/app_repository.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/data/onboarding_draft_store.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/models/chat_disclosure.dart';
import 'package:revocred_flutter/core/models/chat_errors.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';
import 'package:revocred_flutter/core/state/chat_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _version = 'a' * 64;

/// A member whose AI permission can be taken away on another device.
class _ConsentRepository extends MockAppRepository {
  bool granted = true;
  int sends = 0;

  @override
  Future<ChatDisclosure> loadChatDisclosure() async => ChatDisclosure(
    version: _version,
    recipient: 'OpenAI',
    model: 'm',
    dataUse: 'Shared.',
    dataUsePoints: const ['Shared.'],
    searchProvider: 'Brave Search',
  );

  @override
  Future<ChatConsentStatus> loadChatConsent() async =>
      ChatConsentStatus(granted: granted, version: granted ? _version : '');

  @override
  Stream<ChatStreamEvent> streamMessage(
    String prompt, {
    String? aiConsentVersion,
    bool basicAtLimit = false,
    String? retryAfter,
  }) async* {
    sends++;
    if (!granted && aiConsentVersion != null) {
      throw const ChatSendException('ai_consent_changed', 'off');
    }
    yield ChatDoneEvent(
      reply: ChatMessage(
        id: 'r$sends',
        role: MessageRole.assistant,
        content: 'Answer $sends',
        createdAt: DateTime(2026),
      ),
    );
  }
}

/// Two people, one phone, and an answer that fails late.
class _SharedPhone extends MockAppRepository {
  final events = StreamController<AccountSession>.broadcast(sync: true);
  final answer = Completer<void>();
  String? email = 'ana@x.test';

  @override
  bool get isAuthenticated => email != null;

  @override
  String? get accountEmail => email;

  @override
  Stream<AccountSession> get sessionChanges => events.stream;

  @override
  Stream<ChatStreamEvent> streamMessage(
    String prompt, {
    String? aiConsentVersion,
    bool basicAtLimit = false,
    String? retryAfter,
  }) async* {
    await answer.future;
    throw const ChatSendException('offline', 'x');
  }
}

class _Api extends ApiAppRepository {
  _Api(http.Client client)
    : super(
        baseUrl: 'https://api.example',
        supabaseClient: null,
        httpClient: client,
        accessTokenProvider: () => 'token',
        emailProvider: () => 'a@x.test',
      );

  @override
  bool get isAuthenticated => true;
}

Future<void> _openChat(
  WidgetTester tester,
  AppRepository repository, {
  bool useMocks = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    RevoCredBootstrap(
      config: AppConfig(useMocks: useMocks),
      repository: repository,
      preferences: await SharedPreferences.getInstance(),
    ),
  );
  await tester.pumpAndSettle();
  appRouter.go('/revo');
  await tester.pumpAndSettle();
}

Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byKey(const ValueKey('revo-composer')), question);
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('revo-send')));
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final cancel in [true, false]) {
    testWidgets(
      'closing the AI notice after a refused send ends the wait (cancel: $cancel)',
      (tester) async {
        final repository = _ConsentRepository();
        await _openChat(tester, repository);
        await _ask(tester, 'one');
        expect(find.textContaining('Answer 1'), findsOneWidget);

        repository.granted = false;
        await _ask(tester, 'two');
        expect(find.byKey(const ValueKey('ai-consent-cancel')), findsOneWidget);
        if (cancel) {
          await tester.tap(find.byKey(const ValueKey('ai-consent-cancel')));
        } else {
          await tester.tapAt(const Offset(10, 10));
        }
        await tester.pumpAndSettle();
        expect(find.text('REVO is thinking…'), findsNothing);
        expect(find.byTooltip('Stop'), findsNothing);

        // The next question goes out again, and asks for permission first.
        await _ask(tester, 'three');
        expect(find.byKey(const ValueKey('ai-consent-agree')), findsOneWidget);
      },
    );
  }

  testWidgets('a question never shows to the next person on the phone', (
    tester,
  ) async {
    final repository = _SharedPhone();
    await _openChat(tester, repository, useMocks: false);
    await tester.enterText(
      find.byKey(const ValueKey('revo-composer')),
      'Ana private question',
    );
    await tester.tap(find.byKey(const ValueKey('revo-send')));
    await tester.pump(const Duration(milliseconds: 200));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    expect(container.read(chatProgressProvider).waiting, isTrue);

    // Another account can replace this one without a sign-out in between.
    repository.email = 'ben@x.test';
    repository.events.add(
      const AccountSession(authenticated: true, userId: 'ben'),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(chatProgressProvider).waiting, isFalse);

    repository.answer.complete();
    await tester.pump(const Duration(seconds: 1));
    final progress = container.read(chatProgressProvider);
    expect(progress.waiting, isFalse);
    expect(progress.prompt, isNull);
    expect(progress.error, isNull);
    expect(find.textContaining('Ana private question'), findsNothing);
  });

  test('a conversation that fails to load keeps the one on screen', () async {
    var down = false;
    final client = MockClient((request) async {
      if (request.url.path != '/v1/chat/messages') {
        return http.Response('{"data":{"catalog":[],"wallet":[]}}', 200);
      }
      if (down) {
        return http.Response(
          '{"error":{"code":"internal_error","message":"x"}}',
          503,
        );
      }
      return http.Response(
        jsonEncode({
          'data': [
            for (final role in ['user', 'assistant'])
              {
                'id': role,
                'role': role,
                'content': 'hi',
                'created_at': '2027-01-01T00:00:00Z',
              },
          ],
        }),
        200,
      );
    });
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(useMocks: false)),
        appRepositoryProvider.overrideWithValue(_Api(client)),
        onboardingDraftStoreProvider.overrideWithValue(OnboardingDraftStore()),
      ],
    );
    addTearDown(container.dispose);
    final app = container.read(appControllerProvider.notifier);
    int shown() => container.read(appControllerProvider).data!.messages.length;
    await app.refresh();
    expect(shown(), 2);
    down = true;
    await app.catchUp(after: Duration.zero);
    expect(shown(), 2);
    await app.refresh();
    expect(shown(), 2);
  });
}
