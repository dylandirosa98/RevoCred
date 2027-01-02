import 'package:flutter/foundation.dart';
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

Future<void> _open(WidgetTester tester, String path) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  appRouter.go(path);
  await tester.pumpWidget(
    RevoCredBootstrap(
      key: UniqueKey(),
      config: const AppConfig(useMocks: false),
      repository: _GuestRepository(),
      preferences: await SharedPreferences.getInstance(),
    ),
  );
  await tester.pumpAndSettle();
}

String get _path => appRouter.routerDelegate.currentConfiguration.uri.path;

void main() {
  // First in this file: the app's theme remembers the platform it is first
  // built for.
  testWidgets('swiping from the left edge goes back on iPhone', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await _open(tester, '/welcome');
      appRouter.push<void>('/cheat-sheet');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cheat-sheet')), findsOneWidget);
      await tester.timedDragFrom(
        const Offset(4, 400),
        const Offset(320, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cheat-sheet')), findsNothing);
      expect(_path, '/welcome');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final (path, key) in [
    ('/cheat-sheet', 'cheat-sheet'),
    ('/explore-rewards', 'explore-rewards'),
  ]) {
    testWidgets('$path opens without an account and leads back', (
      tester,
    ) async {
      await _open(tester, path);
      expect(_path, path);
      expect(find.byKey(ValueKey(key)), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(_path, '/welcome');
    });
  }

  testWidgets('pages with account data still need a sign-in', (tester) async {
    for (final path in ['/home', '/cards', '/revo', '/profile', '/account']) {
      await _open(tester, path);
      expect(_path, '/welcome', reason: path);
    }
  });
}
