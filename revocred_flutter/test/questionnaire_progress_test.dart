import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/data/app_repository.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/data/onboarding_draft_store.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/shared/widgets/card_terms_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _GuestRepository extends MockAppRepository {
  @override
  bool get isAuthenticated => false;

  /// As Supabase does at start when nobody is signed in.
  @override
  Stream<AccountSession> get sessionChanges => Stream.fromFuture(
    Future.delayed(
      const Duration(milliseconds: 300),
      () => const AccountSession(authenticated: false),
    ),
  );

  @override
  Future<AppData> previewQuestionnaire(QuestionnaireAnswers answers) async =>
      createDemoAppData().copyWith(
        isPersonalPreview: true,
        questionnaireAnswers: answers,
      );
}

/// A member who verified their email but has not finished the questions.
class _NewMember extends MockAppRepository {
  _NewMember(this.accountEmail);
  @override
  final String accountEmail;
  @override
  Future<AppData> loadAppData() async => createGuestAppData();
}

void main() {
  testWidgets('a new member keeps unfinished answers, for that account only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    Future<void> open(String email) async {
      await tester.pumpWidget(const SizedBox());
      appRouter.go('/questionnaire');
      await tester.pumpWidget(
        RevoCredBootstrap(
          key: UniqueKey(),
          config: const AppConfig(useMocks: false),
          repository: _NewMember(email),
          preferences: preferences,
        ),
      );
      await tester.pumpAndSettle();
    }

    await open('dana@example.test');
    await tester.enterText(
      find.byKey(const ValueKey('onboarding-first-name')),
      'Dana',
    );
    await tester.tap(find.text('Experienced and optimizing'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Step 2 of 5'), findsOneWidget);

    await open('dana@example.test');
    expect(find.text('Step 2 of 5'), findsOneWidget);
    await open('ben@example.test');
    expect(find.text('Step 1 of 5'), findsOneWidget);
    expect(find.text('Dana'), findsNothing);
  });

  testWidgets('a visitor picks up an unfinished questionnaire', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    Future<void> open() async {
      await tester.pumpWidget(const SizedBox());
      appRouter.go('/questionnaire');
      await tester.pumpWidget(
        RevoCredBootstrap(
          key: UniqueKey(),
          config: const AppConfig(useMocks: false),
          repository: _GuestRepository(),
          preferences: preferences,
        ),
      );
      await tester.pumpAndSettle();
    }

    final next = find.byKey(const ValueKey('questionnaire-next'));
    await open();
    expect(find.text('Add your first name to continue.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('onboarding-first-name')),
      'Dana',
    );
    await tester.pumpAndSettle();
    expect(find.text('Choose the closest fit to continue.'), findsOneWidget);
    await tester.tap(find.text('Experienced and optimizing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('questionnaire-missing')), findsNothing);
    await tester.tap(next);
    await tester.pumpAndSettle();
    final none = find.byKey(const ValueKey('no-existing-cards'));
    await tester.ensureVisible(none);
    await tester.tap(none);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Good credit'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    // The page is reloaded, or the phone closed the app.
    await open();
    expect(find.text('Step 3 of 5'), findsOneWidget);
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Dana'), findsOneWidget);
  });

  testWidgets('a visitor finds the finished plan again after a restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await OnboardingDraftStore(preferences).save(
      const QuestionnaireAnswers(
        lifeStage: 'adult-optimizing',
        existingCardIds: [],
        feeTolerance: 'none',
        idealCardCount: '',
        travelScope: 'none',
        creditTier: 'good',
        monthlySpend: {'dining': 300},
        rewardsGoal: 'cash_back',
        displayName: 'Dana',
      ),
    );
    appRouter.go('/welcome');
    await tester.pumpWidget(
      RevoCredBootstrap(
        key: UniqueKey(),
        config: const AppConfig(useMocks: false),
        repository: _GuestRepository(),
        preferences: preferences,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final plan = find.byKey(const ValueKey('see-plan-action'));
    expect(plan, findsOneWidget);
    await tester.tap(plan);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(
      appRouter.routeInformationProvider.value.uri.path,
      '/strategy-report',
    );
  });

  testWidgets('a rate the server would refuse is caught in the terms sheet', (
    tester,
  ) async {
    TermsChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.decisionFlow,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => choice = await showCardTermsSheet(
                context,
                const ReferenceCard(
                  id: 'x',
                  issuer: 'Citi',
                  name: 'Example',
                  network: 'Visa',
                  rewardsType: 'points',
                  annualFeeCents: 0,
                  rewardRates: {},
                  termsStatus: 'unknown',
                  sourceUrl: '',
                  sourceCapturedOn: '',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final dining = find.byKey(const ValueKey('index-card-rate-dining'));
    final save = find.byKey(const ValueKey('index-card-save-terms'));
    await tester.enterText(dining, '99');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Use a rate from 0 to 20.'), findsOneWidget);
    await tester.enterText(dining, '3');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(choice?.rewardRates['dining'], 3);
  });
}
