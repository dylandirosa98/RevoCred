import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/api_app_repository.dart';
import 'package:revocred_flutter/core/data/app_repository.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/data/onboarding_draft_store.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';

const answers = QuestionnaireAnswers(
  lifeStage: 'adult',
  existingCardIds: ['owned'],
  feeTolerance: 'none',
  travelScope: 'none',
  creditTier: 'good',
  monthlySpend: {
    'dining': 300,
    'groceries': 450,
    'gas': 120,
    'travel': 50,
    'streaming': 25,
    'other': 200,
  },
  rewardsGoal: 'cash_back',
  idealCardCount: '2-3',
  displayName: 'Avery Chen',
);

Map<String, dynamic> planJson({bool saved = false, String name = ''}) => {
  'profile': {'display_name': name, 'credit_card_strategy': saved ? 'S14' : ''},
  'catalog': [
    {'id': 'owned', 'name': 'Owned card'},
    {'id': 'next', 'name': 'Next card'},
  ],
  'wallet': [
    if (saved)
      {
        'id': 'wallet',
        'status': 'active',
        'card': {'id': 'owned', 'name': 'Owned card'},
      },
  ],
  if (saved) 'latest_questionnaire': answers.toRecommendationJson(),
  if (saved)
    'latest_recommendations': {
      'strategy_code': 'S14',
      'items': [
        {
          'card_id': 'next',
          'card_name': 'Next card',
          'reasons': ['Fits your spending.'],
        },
      ],
    },
};

class PreviewRepository extends MockAppRepository {
  bool authenticated = false;
  String email = 'member@example.test';
  QuestionnaireAnswers? saved;
  QuestionnaireAnswers? previewed;
  String profileName = '';
  int saves = 0;
  bool failSave = false;
  Map<String, dynamic>? handoff;
  @override
  Map<String, dynamic>? get pendingPlan => authenticated ? handoff : null;
  @override
  Future<void> clearPendingPlan() async => handoff = null;
  final sessions = StreamController<AccountSession>.broadcast();
  @override
  Stream<AccountSession> get sessionChanges => sessions.stream;
  @override
  Future<AuthResult> signIn(String email, String password) async {
    authenticated = true;
    this.email = email;
    // Like GoTrue on the web: the signed-in event lands after signIn returns.
    Timer.run(
      () => sessions.add(
        const AccountSession(authenticated: true, userId: 'member'),
      ),
    );
    return const AuthResult(success: true);
  }

  @override
  bool get isAuthenticated => authenticated;
  @override
  String? get accountEmail => authenticated ? email : null;
  @override
  Future<AuthResult> signUp(
    String email,
    String password, {
    String displayName = '',
    bool notificationsOptIn = false,
    Map<String, dynamic>? pendingPlan,
  }) async {
    this.email = email;
    handoff = pendingPlan == null ? null : jsonDecode(jsonEncode(pendingPlan));
    return const AuthResult(success: true, message: 'Confirm email.');
  }

  @override
  Future<AppData> loadAppData() async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return AppData.fromApiJson(
      planJson(saved: saved != null, name: profileName),
      messages: [],
      email: email,
    );
  }

  @override
  Future<AppData> previewQuestionnaire(QuestionnaireAnswers input) async {
    previewed = input;
    return AppData.fromApiJson(
      {
        ...planJson(saved: true, name: input.displayName),
        'latest_questionnaire': input.toRecommendationJson(),
      },
      messages: [],
      email: '',
    ).copyWith(isPersonalPreview: true);
  }

  @override
  Future<DemoRecommendation?> saveQuestionnaire(
    QuestionnaireAnswers input,
  ) async {
    saves++;
    if (failSave) throw StateError('offline');
    saved = input;
    return null;
  }
}

ProviderContainer containerFor(
  PreviewRepository repo,
  OnboardingDraftStore drafts,
) => ProviderContainer(
  overrides: [
    appConfigProvider.overrideWithValue(const AppConfig(useMocks: false)),
    appRepositoryProvider.overrideWithValue(repo),
    onboardingDraftStoreProvider.overrideWithValue(drafts),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final firstName = find.byKey(const ValueKey('onboarding-first-name'));
  final lastName = find.byKey(const ValueKey('onboarding-last-name'));
  final next = find.byKey(const ValueKey('questionnaire-next'));

  Future<void> openQuestionnaire(
    WidgetTester tester,
    PreviewRepository repository, {
    QuestionnaireAnswers? draft,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    if (draft != null) await OnboardingDraftStore(preferences).save(draft);
    appRouter.go('/questionnaire');
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: false),
        repository: repository,
        preferences: preferences,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a guest starts blank and can build a strategy with first name only',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = PreviewRepository();
      await openQuestionnaire(tester, repo);
      expect(tester.widget<TextField>(firstName).controller!.text, isEmpty);
      expect(tester.widget<TextField>(lastName).controller!.text, isEmpty);

      final label = find.text('Last name (optional)');
      final labelSize = tester.getSize(label);
      final labelText = tester.widget<Text>(label);
      final painter = TextPainter(
        text: TextSpan(
          text: labelText.data,
          style: DefaultTextStyle.of(tester.element(label)).style,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(labelSize.width, greaterThanOrEqualTo(painter.width));
      painter.dispose();
      expect(
        tester.getRect(label).right,
        lessThan(tester.getRect(lastName).right),
      );
      expect(tester.getTopLeft(firstName).dy, tester.getTopLeft(lastName).dy);

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('18+ and learning credit basics'));
      expect(tester.widget<FilledButton>(next).onPressed, isNull);
      await tester.enterText(firstName, 'Dana');
      await tester.pumpAndSettle();
      await tap(next);
      expect(find.text('Which cards do you already have?'), findsOneWidget);

      await tap(find.byKey(const ValueKey('no-existing-cards')));
      await tap(next);
      await tap(find.text('Good credit'));
      await tap(next);
      await tap(next);
      await tap(find.text('Simple cash back'));
      await tap(next);
      expect(repo.previewed?.displayName, 'Dana');
      expect(
        find.text(
          'DANA’S PERSONALIZED CREDIT CARD STRATEGY',
          findRichText: true,
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('a new signed-in account without a profile name starts blank', (
    tester,
  ) async {
    await openQuestionnaire(tester, PreviewRepository()..authenticated = true);
    expect(tester.widget<TextField>(firstName).controller!.text, isEmpty);
    expect(tester.widget<TextField>(lastName).controller!.text, isEmpty);
  });

  testWidgets('a real signed-in profile name prefills the questionnaire', (
    tester,
  ) async {
    await openQuestionnaire(
      tester,
      PreviewRepository()
        ..authenticated = true
        ..profileName = 'Dana',
    );
    expect(tester.widget<TextField>(firstName).controller!.text, 'Dana');
    expect(tester.widget<TextField>(lastName).controller!.text, isEmpty);
  });

  testWidgets('saved questionnaire answers supply the name', (tester) async {
    await openQuestionnaire(
      tester,
      PreviewRepository()
        ..authenticated = true
        ..saved = answers,
    );
    expect(tester.widget<TextField>(firstName).controller!.text, 'Avery');
    expect(tester.widget<TextField>(lastName).controller!.text, 'Chen');
  });

  testWidgets('a guest draft supplies the name', (tester) async {
    await openQuestionnaire(tester, PreviewRepository(), draft: answers);
    expect(tester.widget<TextField>(firstName).controller!.text, 'Avery');
    expect(tester.widget<TextField>(lastName).controller!.text, 'Chen');
  });

  test(
    'guest plan survives email confirmation and saves selected wallet once',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = PreviewRepository();
      var container = containerFor(repo, OnboardingDraftStore(prefs));
      final controller = container.read(appControllerProvider.notifier);
      await controller.completeQuestionnaire(answers);
      expect(repo.saves, 0);
      expect(
        container.read(appControllerProvider).data!.isPersonalPreview,
        isTrue,
      );
      await controller.signUp('member@example.test', 'longpassword123');
      container.dispose();
      repo.authenticated = true;
      final drafts = OnboardingDraftStore(prefs);
      container = containerFor(repo, drafts);
      addTearDown(container.dispose);
      final restored = container.read(appControllerProvider.notifier);
      await Future.wait([restored.initialize(), restored.refresh()]);
      expect(repo.saves, 1);
      expect(repo.saved!.existingCardIds, ['owned']);
      expect(repo.saved!.monthlySpend['groceries'], 450);
      expect(repo.saved!.idealCardCount, '2-3');
      expect(repo.saved!.displayName, 'Avery Chen');
      expect(
        container.read(appControllerProvider).data!.wallet.single.id,
        'owned',
      );
      expect(
        container.read(appControllerProvider).data!.isPersonalPreview,
        isFalse,
      );
      expect(drafts.answers, isNull);
    },
  );
  test(
    'guest plan survives confirming the email in another browser or device',
    () async {
      final repo = PreviewRepository();
      var container = containerFor(repo, OnboardingDraftStore());
      final controller = container.read(appControllerProvider.notifier);
      await controller.completeQuestionnaire(answers);
      await controller.signUp(
        'member@example.test',
        'longpassword123',
        displayName: 'Avery Chen',
      );
      container.dispose();
      // The confirmation link opens somewhere with no local draft.
      repo.authenticated = true;
      container = containerFor(repo, OnboardingDraftStore());
      addTearDown(container.dispose);
      await container.read(appControllerProvider.notifier).initialize();
      expect(repo.saves, 1);
      expect(repo.saved!.existingCardIds, ['owned']);
      expect(repo.saved!.monthlySpend['groceries'], 450);
      expect(repo.saved!.displayName, 'Avery Chen');
      expect(repo.handoff, isNull);
      expect(
        container.read(appControllerProvider).data!.questionnaireAnswers,
        isNotNull,
      );
    },
  );
  test(
    'signing in on a fresh device returns only after the handoff is imported',
    () async {
      final repo = PreviewRepository();
      var container = containerFor(repo, OnboardingDraftStore());
      final controller = container.read(appControllerProvider.notifier);
      await controller.completeQuestionnaire(answers);
      await controller.signUp('member@example.test', 'longpassword123');
      container.dispose();
      container = containerFor(repo, OnboardingDraftStore());
      addTearDown(container.dispose);
      final fresh = container.read(appControllerProvider.notifier);
      await fresh.initialize();
      final result = await fresh.signIn(
        'member@example.test',
        'longpassword123',
      );
      expect(result.success, isTrue);
      // The sign-in screen routes on exactly this state.
      final state = container.read(appControllerProvider);
      expect(state.isLoading, isFalse);
      expect(state.data?.questionnaireAnswers, isNotNull);
      expect(repo.saves, 1);
    },
  );
  test('sign-up handoff never overwrites a saved plan', () async {
    final repo = PreviewRepository()
      ..authenticated = true
      ..saved = answers
      ..handoff = {'answers': answers.toRecommendationJson()};
    final container = containerFor(repo, OnboardingDraftStore());
    addTearDown(container.dispose);
    await container.read(appControllerProvider.notifier).initialize();
    expect(repo.saves, 0);
    expect(repo.handoff, isNull);
  });
  test(
    'draft never imports into a different email or overwrites a saved plan',
    () async {
      for (final hasSaved in [false, true]) {
        final drafts = OnboardingDraftStore();
        await drafts.save(answers, email: 'member@example.test');
        final repo = PreviewRepository()
          ..authenticated = true
          ..email = (hasSaved ? 'member@example.test' : 'other@example.test')
          ..saved = (hasSaved ? answers : null);
        final container = containerFor(repo, drafts);
        await container.read(appControllerProvider.notifier).initialize();
        expect(repo.saves, 0);
        container.dispose();
      }
    },
  );
  test('a draft from an older build drops the prefilled demo name', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final drafts = OnboardingDraftStore(preferences);
    await drafts.save(answers);
    expect(drafts.answers!.displayName, 'Avery Chen');
    final key = preferences.getKeys().single;
    await preferences.setString(
      key,
      preferences.getString(key)!.replaceAll('Avery Chen', 'Alex Morgan'),
    );
    expect(drafts.answers!.displayName, isEmpty);
    expect(drafts.answers!.existingCardIds, ['owned']);
    expect(jsonEncode(drafts.handoff), isNot(contains('Alex Morgan')));
  });
  test('failed import retains the draft for a safe retry', () async {
    final drafts = OnboardingDraftStore();
    await drafts.save(answers, email: 'member@example.test');
    final repo = PreviewRepository()
      ..authenticated = true
      ..failSave = true;
    final container = containerFor(repo, drafts);
    addTearDown(container.dispose);
    final controller = container.read(appControllerProvider.notifier);
    await controller.initialize();
    expect(container.read(appControllerProvider).error, isNotNull);
    expect(drafts.answers, isNotNull);
    repo.failSave = false;
    await controller.refresh();
    expect(drafts.answers, isNull);
  });
  test(
    'API preview is anonymous and saving uses atomic onboarding endpoint',
    () async {
      final paths = <String>[];
      final repo = ApiAppRepository(
        baseUrl: 'https://api.example.test',
        supabaseClient: null,
        accessTokenProvider: () => 'test-token',
        httpClient: MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path == '/v1/public/plan') {
            expect(request.headers.containsKey('Authorization'), isFalse);
            expect(jsonDecode(request.body)['existing_card_ids'], ['owned']);
            return http.Response(
              jsonEncode({'data': planJson(saved: true)}),
              200,
            );
          }
          expect(request.headers['Authorization'], 'Bearer test-token');
          return http.Response('{"data":{"items":[]}}', 201);
        }),
      );
      expect(
        (await repo.previewQuestionnaire(answers)).isPersonalPreview,
        isTrue,
      );
      expect(await repo.saveQuestionnaire(answers), isNull);
      expect(paths, ['/v1/public/plan', '/v1/onboarding']);
    },
  );
}
