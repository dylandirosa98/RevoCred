import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/spend_scale.dart';
import 'package:revocred_flutter/app.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/data/mock_app_repository.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dropdowns.dart';

void main() {
  testWidgets('mobile routes fit common phone widths in light and dark', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    await tester.pumpAndSettle();

    const routes = [
      '/welcome',
      '/home',
      '/cards',
      '/strategy',
      '/revo',
      '/profile',
      '/questionnaire',
      '/strategy-report',
    ];
    for (final width in [320.0, 360.0, 390.0, 430.0]) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpAndSettle();
      for (final route in routes) {
        appRouter.go(route);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$route overflowed at ${width.toInt()}px',
        );
      }
    }

    tester.view.physicalSize = const Size(320, 844);
    for (final variant in const ['decisionFlowDark']) {
      appRouter.go('/profile');
      await tester.pumpAndSettle();
      final option = find.byKey(ValueKey('theme-option-$variant'));
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pumpAndSettle();
      for (final route in routes) {
        appRouter.go(route);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$route overflowed in $variant at 320px',
        );
      }
    }
  });

  testWidgets('welcome actions are on screen without scrolling on iPhones', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    appRouter.go('/welcome');
    tester.view.physicalSize = const Size(402, 874);
    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    await tester.pumpAndSettle();
    // iPhone SE (1st, 2nd/3rd gen), 13 mini, 16, 17 Pro and 17 Pro Max points.
    const phones = [
      (Size(320, 568), FakeViewPadding(top: 20)),
      (Size(375, 667), FakeViewPadding(top: 20)),
      (Size(375, 812), FakeViewPadding(top: 50, bottom: 34)),
      (Size(390, 844), FakeViewPadding(top: 47, bottom: 34)),
      (Size(402, 874), FakeViewPadding(top: 62, bottom: 34)),
      (Size(440, 956), FakeViewPadding(top: 62, bottom: 34)),
    ];
    for (final (size, padding) in phones) {
      tester.view.physicalSize = size;
      tester.view.padding = padding;
      await tester.pumpAndSettle();
      final visible = Rect.fromLTRB(
        0,
        padding.top,
        size.width,
        size.height - padding.bottom,
      );
      expect(tester.takeException(), isNull, reason: 'overflow at $size');
      // One screen: the welcome page itself does not scroll.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('auth-welcome')),
          matching: find.byType(Scrollable),
        ),
        findsOneWidget,
        reason: 'only the headline may scroll, and only at extreme text sizes',
      );
      // The footer links share one line, on opposite sides.
      final help = tester.getRect(
        find.byKey(const ValueKey('footer-account-help')),
      );
      final legal = tester.getRect(find.byKey(const ValueKey('footer-legal')));
      expect(help.center.dy, legal.center.dy);
      expect(help.height, legal.height, reason: 'footer links must not wrap');
      expect(
        help.left < size.width / 2 && legal.right > size.width / 2,
        isTrue,
      );
      for (final key in [
        'build-strategy-action',
        'existing-account-action',
        'footer-account-help',
        'footer-legal',
      ]) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        expect(
          visible.contains(rect.topLeft) && visible.contains(rect.bottomRight),
          isTrue,
          reason:
              '$key is off screen at ${size.width.toInt()}x'
              '${size.height.toInt()}: $rect',
        );
      }
    }
  });

  testWidgets(
    'welcome questionnaire flow completes and opens strategy report',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      appRouter.go('/welcome');

      await tester.pumpWidget(
        RevoCredBootstrap(
          config: const AppConfig(useMocks: true),
          repository: MockAppRepository(),
          preferences: preferences,
        ),
      );
      await tester.pumpAndSettle();

      final start = find.byKey(const ValueKey('build-strategy-action'));
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(
        appRouter.routeInformationProvider.value.uri.path,
        '/questionnaire',
      );

      for (var step = 0; step < 5; step++) {
        if (step == 0) {
          await tester.enterText(
            find.byKey(const ValueKey('onboarding-first-name')),
            'Taylor',
          );
          await tester.enterText(
            find.byKey(const ValueKey('onboarding-last-name')),
            'Morgan',
          );
        }
        final choice = switch (step) {
          0 => 'Adult and building a foundation',
          1 => 'I do not have any credit cards',
          2 => 'Good credit',
          4 => 'Travel rewards',
          _ => null,
        };
        // A signed-in demo wallet already has cards, so step 2 can continue.
        if (choice != null &&
            !(step == 1 && find.text(choice).evaluate().isEmpty)) {
          final option = find.text(choice);
          await tester.ensureVisible(option);
          await tester.tap(option);
          await tester.pumpAndSettle();
        }
        if (step == 3) {
          // Gas covers EV charging too, as the client asked.
          expect(find.text('Gas & EV charging'), findsOneWidget);
          for (final (category, dollars) in const [
            ('dining', 350),
            ('housing', 1200),
          ]) {
            final slider = find.descendant(
              of: find.byKey(ValueKey('spend-$category')),
              matching: find.byType(Slider),
            );
            tester.widget<Slider>(slider).onChanged!(
              SpendScale.positionOf(dollars).toDouble(),
            );
            await tester.pump();
          }
          expect(find.text(r'$350'), findsOneWidget);
        }
        if (step == 4) {
          final both = find.text('Both flights and hotels');
          // Only the combined travel focus carries the Recommended pill.
          expect(
            find.byKey(const ValueKey('choice-recommended-both')),
            findsOneWidget,
          );
          expect(find.text('Recommended'), findsOneWidget);
          await tester.ensureVisible(both);
          await tester.tap(both);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
        await tester.pumpAndSettle();
      }
      expect(
        appRouter.routeInformationProvider.value.uri.path,
        '/strategy-report',
      );
      expect(find.byKey(const ValueKey('strategy-report')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('strategy-roadmap-view')),
        findsOneWidget,
      );
      // Established credit + flights and hotels is ladder S17; paying rent
      // adds Bilt Blue at the end, and there is no beginner pre-step. The
      // ladder code stays internal.
      expect(find.text('TRAVEL: FLIGHTS AND HOTELS'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\bS1\d\b')), findsNothing);
      expect(find.textContaining('CARD 5'), findsOneWidget);
      expect(find.text('Bilt Blue'), findsWidgets);
      expect(find.byKey(const ValueKey('strategy-pre-step')), findsNothing);
      await toggleDropdown(tester, 'report-section-categories');
      expect(
        find.byKey(const ValueKey('strategy-category-guide')),
        findsOneWidget,
      );
    },
  );

  testWidgets('onboarding lists catalog cards before any search is typed', (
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

    // A user must be able to say which cards they own without typing a search.
    final firstName = find.byKey(const ValueKey('onboarding-first-name'));
    expect(tester.widget<TextField>(firstName).controller!.text, isEmpty);
    await tester.enterText(firstName, 'Dana');
    await tester.tap(find.text('Adult and building a foundation'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('questionnaire-next')));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('questionnaire-card-search'));
    expect(search, findsOneWidget);
    expect(
      tester.widget<TextField>(search).controller?.text ?? '',
      isEmpty,
      reason: 'the search box must start empty for this test to be meaningful',
    );
    final cards = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .where((tile) => tile.title is Text)
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(
      cards.length,
      greaterThan(3),
      reason: 'the owned-card step must show the catalog, not an empty list',
    );
    // A wallet with saved cards can only add here; otherwise "no cards" shows.
    expect(
      find.text('I do not have any credit cards').evaluate().length +
          find
              .textContaining('To remove a card, use the Cards tab')
              .evaluate()
              .length,
      1,
    );
  });

  testWidgets('REVO remains usable when the mobile keyboard opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    appRouter.go('/revo');
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('revo-composer')), findsOneWidget);
    expect(find.byKey(const ValueKey('revo-send')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('REVO shows one thinking state per request', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    appRouter.go('/revo');
    await tester.pumpAndSettle();

    await tester.tap(find.text('What card should I use for groceries?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // The label starts as "REVO is thinking…" and then shows live progress.
    expect(find.textContaining('hinking', skipOffstage: false), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('primary routes support larger mobile text', (tester) async {
    tester.view.physicalSize = const Size(360, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      RevoCredBootstrap(
        config: const AppConfig(useMocks: true),
        repository: MockAppRepository(),
        preferences: preferences,
      ),
    );
    await tester.pumpAndSettle();

    for (final route in const [
      '/welcome',
      '/home',
      '/cards',
      '/strategy',
      '/revo',
      '/profile',
      '/questionnaire',
      '/strategy-report',
    ]) {
      appRouter.go(route);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: '$route overflowed at 1.6x text scaling',
      );
    }
  });
}
