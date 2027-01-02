import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/app_repository.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';
import 'package:revocred_flutter/shared/widgets/custom_card_form.dart';
import 'package:revocred_flutter/features/revo/presentation/message_feedback.dart';
import 'package:revocred_flutter/features/cards/presentation/card_details_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const mid = '11111111-1111-4111-8111-111111111111';

class Repo extends MockAppRepository {
  final events = StreamController<AccountSession>.broadcast();
  bool signedIn = true;
  Object? failure;
  Completer<void>? gate;
  @override
  bool get isAuthenticated => signedIn;
  @override
  String? get accountEmail => signedIn ? 'dana@x.test' : null;
  @override
  Stream<AccountSession> get sessionChanges => events.stream;
  @override
  Future<AppData> loadAppData() async => createDemoAppData().copyWith(
    messages: [
      ChatMessage(
        id: mid,
        role: MessageRole.assistant,
        content: 'Hi',
        createdAt: DateTime(2027),
      ),
    ],
  );
  @override
  Future<AppData> previewQuestionnaire(QuestionnaireAnswers a) async =>
      createGuestAppData().copyWith(
        questionnaireAnswers: a,
        isPersonalPreview: true,
      );
  Completer<ChatMessage>? reply;
  @override
  Future<ChatMessage> sendMessage(String p, {String? aiConsentVersion}) =>
      reply!.future;
  @override
  Future<void> sendChatFeedback(
    String id, {
    required String rating,
    String? reason,
  }) async {}
  @override
  Future<void> addCard(String id) async {
    await gate?.future;
    if (failure != null) throw failure!;
  }

  // Same order as ApiAppRepository.deleteAccount + gotrue's signOut: the
  // signed-out event first, then the network call that revokes the token.
  @override
  Future<void> deleteAccount(String password) async {
    signedIn = false;
    events.add(const AccountSession(authenticated: false));
    await Future<void>.delayed(const Duration(milliseconds: 1200));
  }

  @override
  Future<void> signOut() async => signedIn = false;
}

Future<Repo> start(
  WidgetTester t,
  String path, {
  Size size = const Size(375, 667),
  bool guest = false,
  Map<String, Object> prefs = const {},
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final repo = Repo()..signedIn = !guest;
  appRouter.go(path);
  await t.pumpWidget(
    RevoCredBootstrap(
      config: const AppConfig(useMocks: false),
      repository: repo,
      preferences: await SharedPreferences.getInstance(),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  return repo;
}

List<String?> snacks(WidgetTester t) => [
  for (final s in t.widgetList<SnackBar>(find.byType(SnackBar)))
    (s.content as Text).data,
];

void main() {
  testWidgets('deleting the account says so', (t) async {
    await start(t, '/account', size: const Size(390, 2400));
    await t.enterText(find.byType(TextField).last, 'current');
    await t.tap(find.text('Delete my account'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Delete account'));
    final seen = <String?>{};
    for (var i = 0; i < 80; i++) {
      await t.pump(const Duration(milliseconds: 50));
      seen.addAll(snacks(t));
    }
    expect(seen, {'Your account was deleted.'});
  });

  testWidgets('a failed add is visible over the sheet', (t) async {
    final repo = await start(t, '/cards');
    repo.failure = ApiRequestException('Down.', 503, 'unavailable');
    final context = t.element(find.byType(Scaffold).last);
    final card = createDemoAppData().catalog.firstWhere(
      (c) => !createDemoAppData().wallet.any((w) => w.id == c.id),
    );
    unawaited(showCatalogCardDetails(context, card));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    final add = find.byKey(ValueKey('card-details-add-${card.id}'));
    await t.ensureVisible(add);
    await t.pump();
    await t.tap(add);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Could not add').hitTestable(), findsOneWidget);
  });

  testWidgets('a save that ends while the sheet closes pops only the sheet', (
    t,
  ) async {
    final repo = await start(t, '/cards');
    repo.gate = Completer();
    final context = t.element(find.byType(Scaffold).last);
    final card = createDemoAppData().catalog.firstWhere(
      (c) => !createDemoAppData().wallet.any((w) => w.id == c.id),
    );
    unawaited(showCatalogCardDetails(context, card));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    final add = find.byKey(ValueKey('card-details-add-${card.id}'));
    await t.ensureVisible(add);
    await t.pump();
    await t.tap(add);
    await t.pump();
    await t.tapAt(const Offset(180, 5)); // the barrier
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    repo.gate!.complete();
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(Scaffold), findsWidgets);
  });
  testWidgets('a thumbs up stays after the next question', (t) async {
    final repo = await start(t, '/revo');
    await t.tap(find.byTooltip('Helpful'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    bool? up() => t
        .widget<IconButton>(
          find
              .descendant(
                of: find.byType(MessageFeedback).first,
                matching: find.byType(IconButton),
              )
              .first,
        )
        .isSelected;
    final c = ProviderScope.containerOf(t.element(find.byType(RevoCredApp)));
    repo.reply = Completer();
    unawaited(c.read(appControllerProvider.notifier).sendMessage('next?'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    final kept = up();
    repo.reply!.complete(
      ChatMessage(
        id: 'x',
        role: MessageRole.assistant,
        content: 'ok',
        createdAt: DateTime(2027),
      ),
    );
    await t.pump(const Duration(seconds: 5));
    expect(kept, isTrue);
  });

  testWidgets('a custom card saved while its form closes pops only the form', (
    t,
  ) async {
    await start(t, '/cards', size: const Size(390, 1400));
    final gate = Completer<String?>();
    unawaited(
      showCustomCardSheet(
        t.element(find.byType(Scaffold).last),
        onSave: (_) => gate.future,
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.enterText(
      find.byKey(const ValueKey('custom-card-name')),
      'Store card',
    );
    await t.enterText(find.widgetWithText(TextField, 'Bank'), 'Example Bank');
    final save = find.byKey(const ValueKey('custom-card-save'));
    await t.ensureVisible(save);
    await t.pump();
    await t.tap(save);
    await t.pump();
    await t.tapAt(const Offset(180, 5));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    gate.complete(null);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(t.takeException(), isNull);
    expect(find.byType(Scaffold), findsWidgets);
  });
}
