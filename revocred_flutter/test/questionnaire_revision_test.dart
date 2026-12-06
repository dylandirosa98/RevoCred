import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/spend_scale.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(r'onboarding asks only the factoring questions, with housing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    appRouter.go('/questionnaire');

    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('18+ and currently a student'), findsNothing);
    expect(find.byKey(const ValueKey('onboarding-first-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-last-name')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('questionnaire-next')),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const ValueKey('onboarding-first-name')),
      'Javed',
    );
    await tester.enterText(
      find.byKey(const ValueKey('onboarding-last-name')),
      'Khan',
    );
    await tester.tap(find.text('Adult and building a foundation'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
    await tester.pumpAndSettle();

    // The signed-in demo wallet already has cards; otherwise confirm none.
    final noCards = find.text('I do not have any credit cards');
    if (noCards.evaluate().isNotEmpty) {
      await tester.ensureVisible(noCards);
      await tester.tap(noCards);
      await tester.pump();
    }
    await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
    await tester.pumpAndSettle();

    // Only the client's factoring questions follow: credit stage, spending,
    // and travel vs cash back with the flights / hotels / both follow-up.
    expect(find.text('Step 3 of 5'), findsOneWidget);
    expect(
      find.text('How many cards would you like to ideally stay within?'),
      findsNothing,
    );
    expect(
      find.text('How much are you comfortable paying in annual fees?'),
      findsNothing,
    );
    expect(find.text('Where do you plan to travel?'), findsNothing);
    expect(find.text('Where are you in your credit journey?'), findsOneWidget);
    await tester.tap(find.text('Good credit'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
    await tester.pumpAndSettle();

    expect(find.text('Rent or mortgage'), findsOneWidget);
    expect(find.textContaining('adds Bilt Blue'), findsOneWidget);
    final dining = find.descendant(
      of: find.byKey(const ValueKey('spend-dining')),
      matching: find.byType(Slider),
    );
    expect(dining, findsOneWidget);
    final slider = tester.widget<Slider>(dining);
    expect(slider.divisions, SpendScale.divisions);
    slider.onChanged!(SpendScale.positionOf(130).toDouble());
    await tester.pump();
    expect(find.text(r'$130'), findsOneWidget);
    expect(find.text(r'$0'), findsWidgets);
    expect(find.text(r'$1,000'), findsWidgets);
    expect(find.text(r'$5,000+'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
    await tester.pumpAndSettle();
    expect(find.text('Step 5 of 5'), findsOneWidget);
    expect(find.byKey(const ValueKey('question-travel-focus')), findsNothing);
    await tester.tap(find.text('Travel rewards'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('question-travel-focus')), findsOneWidget);
    // Travel needs the follow-up before the plan can be built.
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('questionnaire-next')),
          )
          .onPressed,
      isNull,
    );
    final hotels = find.text('Hotels');
    await tester.ensureVisible(hotels);
    await tester.tap(hotels);
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('questionnaire-next')),
          )
          .onPressed,
      isNotNull,
    );
    // Cash back drops the travel follow-up.
    await tester.tap(find.text('Simple cash back'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('question-travel-focus')), findsNothing);
  });
}
