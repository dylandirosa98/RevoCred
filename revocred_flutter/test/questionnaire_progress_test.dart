import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _GuestRepository extends MockAppRepository {
  @override
  bool get isAuthenticated => false;
}

void main() {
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
}
