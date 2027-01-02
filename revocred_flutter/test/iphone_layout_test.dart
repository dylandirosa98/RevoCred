import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(WidgetTester tester, Size size, double top) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: top);
  tester.view.viewPadding = FakeViewPadding(top: top);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  appRouter.go('/home');
  await tester.pumpWidget(
    RevoCredBootstrap(
      config: const AppConfig(useMocks: true),
      repository: MockAppRepository(),
      preferences: await SharedPreferences.getInstance(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('nothing scrolls under the clock', (tester) async {
    await _open(tester, const Size(440, 956), 62);
    for (final tab in ['/home', '/cards', '/strategy', '/profile']) {
      appRouter.go(tab);
      await tester.pumpAndSettle();
      final list = find.byType(SingleChildScrollView).hitTestable().first;
      await tester.drag(list, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(list).dy, greaterThanOrEqualTo(62), reason: tab);
    }
  });

  testWidgets('the answers get the room while typing on a small phone', (
    tester,
  ) async {
    await _open(tester, const Size(375, 667), 20);
    appRouter.push<void>('/questionnaire');
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('questionnaire-next'));
    expect(next, findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('onboarding-first-name')),
      'Jordan',
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(next, findsNothing);
    expect(
      find.text('18+ and learning credit basics').hitTestable(),
      findsOneWidget,
    );

    await tester.tap(find.text('18+ and learning credit basics'));
    await tester.pumpAndSettle();
    expect(next.hitTestable(), findsOneWidget);
  });
}
