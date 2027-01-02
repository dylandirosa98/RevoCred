import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/app_repository.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/data/onboarding_draft_store.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

QuestionnaireAnswers a(String name) => QuestionnaireAnswers(
  lifeStage: 'adult',
  existingCardIds: const [],
  feeTolerance: 'none',
  travelScope: 'none',
  creditTier: 'good',
  monthlySpend: const {'other': 100},
  rewardsGoal: 'cash_back',
  displayName: name,
);

class Server extends MockAppRepository {
  final events = StreamController<AccountSession>.broadcast(sync: true);
  final meta = <String, Map<String, dynamic>?>{};
  final plans = <String, QuestionnaireAnswers>{};
  String? me;
  Completer<void>? slowPreview;
  @override
  bool get isAuthenticated => me != null;
  @override
  String? get accountEmail => me;
  @override
  Stream<AccountSession> get sessionChanges => events.stream;
  @override
  Map<String, dynamic>? get pendingPlan => meta[me];
  @override
  Future<void> clearPendingPlan() async => meta[me!] = null;
  @override
  Future<AuthResult> signUp(
    String email,
    String password, {
    String displayName = '',
    bool notificationsOptIn = false,
    Map<String, dynamic>? pendingPlan,
  }) async {
    meta[email] = pendingPlan;
    return const AuthResult(success: true, message: 'check email');
  }

  final known = <String>{};
  @override
  Future<AuthResult> signIn(String email, String password) async {
    if (!known.contains(email)) {
      return const AuthResult(success: false, message: 'no');
    }
    me = email;
    return const AuthResult(success: true, message: 'ok');
  }

  void verify(String email) {
    me = email;
    events.add(AccountSession(authenticated: true, userId: email));
  }

  @override
  Future<AppData> previewQuestionnaire(QuestionnaireAnswers x) async {
    if (x.displayName == 'Old') await slowPreview?.future;
    return createGuestAppData().copyWith(
      questionnaireAnswers: x,
      isPersonalPreview: true,
    );
  }

  @override
  Future<DemoRecommendation?> saveQuestionnaire(QuestionnaireAnswers x) async {
    plans[me!] = x;
    return null;
  }

  @override
  Future<AppData> loadAppData() async => plans[me] == null
      ? createGuestAppData()
      : createGuestAppData().copyWith(questionnaireAnswers: plans[me]);
}

(ProviderContainer, Server, AppController) open() {
  final repo = Server();
  final c = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(const AppConfig(useMocks: false)),
      appRepositoryProvider.overrideWithValue(repo),
      onboardingDraftStoreProvider.overrideWithValue(OnboardingDraftStore()),
    ],
  );
  addTearDown(c.dispose);
  return (c, repo, c.read(appControllerProvider.notifier));
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  test('a confirmed sign-up keeps the plan', () async {
    final (_, repo, app) = open();
    await app.initialize();
    await app.completeQuestionnaire(a('Dana'));
    await app.signUp('dana@x.test', 'p');
    repo.verify('dana@x.test');
    await settle();
    expect(repo.plans['dana@x.test']?.displayName, 'Dana');
  });
  test('a mistyped email at sign-up does not lose the plan', () async {
    final (_, repo, app) = open();
    await app.initialize();
    await app.completeQuestionnaire(a('Dana'));
    await app.signUp('dnaa@x.test', 'p');
    await app.signUp('dana@x.test', 'p');
    repo.verify('dana@x.test');
    await settle();
    expect(repo.plans['dana@x.test']?.displayName, 'Dana');
  });
  test('a plan already in the account is kept, and said so', () async {
    final (container, repo, app) = open();
    repo.known.add('dana@x.test');
    repo.plans['dana@x.test'] = a('First');
    await app.initialize();
    await app.completeQuestionnaire(a('Second'));
    await app.signIn('dana@x.test', 'p');
    await settle();
    expect(repo.plans['dana@x.test']?.displayName, 'First');
    expect(
      container.read(appControllerProvider).actionMessage,
      contains('We kept the plan already in your account'),
    );
    expect(app.draftStore.answers, isNull);
  });
  test('the address to verify survives a restart until it is used', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await OnboardingDraftStore(preferences).saveAwaiting('dana@x.test');
    final reopened = OnboardingDraftStore(preferences);
    expect(reopened.awaitingEmail, 'dana@x.test');
    await reopened.clear();
    expect(reopened.awaitingEmail, 'dana@x.test');
    await reopened.saveAwaiting(null);
    expect(OnboardingDraftStore(preferences).awaitingEmail, isNull);
  });
  test('a failed sign-in does not claim the plan', () async {
    final (_, repo, app) = open();
    await app.initialize();
    await app.completeQuestionnaire(a('Dana'));
    await app.signIn('dnaa@x.test', 'p');
    await app.signUp('dana@x.test', 'p');
    repo.verify('dana@x.test');
    await settle();
    expect(repo.plans['dana@x.test']?.displayName, 'Dana');
  });
  test('answers of a second person stay out of the first account', () async {
    final (_, repo, app) = open();
    await app.initialize();
    await app.completeQuestionnaire(a('Ana'));
    await app.signUp('ana@x.test', 'p');
    await app.completeQuestionnaire(a('Ben'));
    await app.signUp('ben@x.test', 'p');
    repo.verify('ana@x.test');
    await settle();
    expect(repo.plans['ana@x.test']?.displayName, 'Ana');
  });
  test('a slow restore does not replace newer answers', () async {
    final (_, repo, app) = open();
    await app.draftStore.save(a('Old'));
    repo.slowPreview = Completer();
    final init = app.initialize();
    await settle();
    await app.completeQuestionnaire(a('New'));
    repo.slowPreview!.complete();
    await init;
    expect(app.draftStore.answers?.displayName, 'New');
  });

  test('new answers by the same person still reach their account', () async {
    final (_, repo, app) = open();
    await app.initialize();
    await app.completeQuestionnaire(a('Dana'));
    await app.signUp('dana@x.test', 'p', displayName: 'Dana Lee');
    await app.completeQuestionnaire(a('Dana'));
    expect(app.draftStore.email, 'dana@x.test');
    repo.verify('dana@x.test');
    await settle();
    expect(repo.plans['dana@x.test'], isNotNull);
  });
}
