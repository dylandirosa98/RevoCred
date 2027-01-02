import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/shared/widgets/content_layout.dart';
import 'package:revocred_flutter/shared/widgets/credit_card_view.dart';

import 'support/card_credit_fixtures.dart';
import 'support/dropdowns.dart';

const _sharedBenefit = 'Purchase protection — Eligible purchases only.';
const _catalogBenefit =
    r'Hotel credit — Up to $100 per anniversary year; two-night minimum; enrollment required.';

CreditCard _card({String sourceUrl = ''}) => CreditCard.fromApiJson({
  'id': 'card-presentation-test',
  'name': 'Everyday card',
  'annual_fee_cents': 9500,
  'reward_rates': {'other': 1, 'dining': 3},
  'benefits': [_sharedBenefit, _catalogBenefit],
  'source_url': sourceUrl,
  // Older servers still send the community snapshot. It is not shown.
  'community_data': {
    'attribution': 'OpenCard DB · CC BY 4.0 · adapted for display',
    'benefits': ['Extended warranty — Limits apply.'],
  },
});

Future<void> _wallet(
  WidgetTester tester,
  CreditCard card, {
  ThemeData? theme,
  bool open = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.decisionFlow,
      home: Scaffold(
        body: SingleChildScrollView(child: WalletCardStack(cards: [card])),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (open && find.byKey(const ValueKey(_more)).evaluate().isNotEmpty) {
    await toggleDropdown(tester, _more);
  }
}

const _more = 'card-terms-more';

/// Matches inside the open dropdown, leaving out the short summary above it.
Finder _inFull(Finder finder) =>
    find.descendant(of: find.byKey(const ValueKey(_more)), matching: finder);

Finder _heading(String label) => find.byWidgetPredicate(
  (widget) => widget is SectionLabel && widget.text == label,
);

List<String> _sections(WidgetTester tester) => [
  for (final label in tester.widgetList<SectionLabel>(
    find.byType(SectionLabel),
  ))
    label.text,
];

double _top(WidgetTester tester, Finder finder) =>
    tester.getTopLeft(finder.first).dy;

void main() {
  testWidgets('a card lists its credits, rewards and benefits once', (
    tester,
  ) async {
    final card = _card();
    await _wallet(tester, card);
    expect(find.text('Annual fee'), findsOneWidget);
    expect(find.text(r'$95'), findsOneWidget);
    expect(_sections(tester), [
      'Top rewards',
      'Credits',
      'Rewards',
      'Benefits & protections',
    ]);
    for (final rate in card.pointMultipliers) {
      expect(_inFull(find.text(rate)), findsOneWidget);
    }
    expect(find.text(_sharedBenefit), findsOneWidget);
    // The dollar credit is read out of the benefit list into Credits.
    expect(find.text(_catalogBenefit), findsNothing);
    expect(_inFull(find.text('Hotel credit')), findsOneWidget);
    expect(find.text(r'$100/yr'), findsOneWidget);
    expect(
      find.text(
        'Each card anniversary year · two-night minimum · enrollment required',
      ),
      findsOneWidget,
    );
    expect(_inFull(find.text(r'Up to $100/yr in credits')), findsOneWidget);
    expect(find.textContaining('OpenCard DB'), findsNothing);
    expect(find.textContaining('Extended warranty'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the issuer’s page opens from the full terms', (tester) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launched = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'launch') {
            launched.add((call.arguments as Map)['url'] as String);
          }
          return true;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    await _wallet(tester, _card(sourceUrl: 'https://issuer.example/terms'));
    await tester.ensureVisible(find.text('See the issuer’s terms'));
    await tester.tap(find.text('See the issuer’s terms'));
    await tester.pumpAndSettle();
    expect(launched, ['https://issuer.example/terms']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('provider credit and working links are reachable at /legal', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launched = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'launch') {
            launched.add((call.arguments as Map)['url'] as String);
          }
          return true;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    appRouter.go('/legal');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(const AppConfig(useMocks: true)),
        ],
        child: MaterialApp.router(routerConfig: appRouter),
      ),
    );
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/legal');
    await tester.scrollUntilVisible(find.textContaining('OpenCard DB'), 400);
    expect(find.textContaining('CC BY 4.0'), findsWidgets);
    expect(find.textContaining('We changed how it is shown'), findsOneWidget);
    for (final label in ['Original card data', 'CC BY 4.0 license']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(launched, [
      'https://github.com/thedavidweng/opencard-db',
      'https://creativecommons.org/licenses/by/4.0/',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Amex Gold shows credits first, then rewards and benefits', (
    tester,
  ) async {
    await _wallet(tester, amexGoldCard());
    expect(_sections(tester), [
      'Top rewards',
      'Credits',
      'Rewards',
      'Benefits & protections',
      'Good to know',
    ]);
    expect(_inFull(find.text(r'Up to $424/yr in credits')), findsOneWidget);
    for (final (amount, name) in [
      (r'$120/yr', 'Uber Cash'),
      (r'$120/yr', 'Dining credit'),
      (r'$100/yr', 'Resy credit'),
      (r'$84/yr', 'Dunkin credit'),
      (r'$100/stay', 'Property credit'),
    ]) {
      expect(find.text(amount), findsWidgets);
      expect(_inFull(find.text(name)), findsOneWidget);
    }
    expect(
      find.textContaining('not in the total'),
      findsOneWidget,
      reason: 'The per-stay credit has no yearly amount',
    );
    // Credits sit right under the annual fee and above Rewards.
    expect(
      _top(tester, find.text('Annual fee')),
      lessThan(_top(tester, _inFull(find.text(r'Up to $424/yr in credits')))),
    );
    expect(
      _top(tester, find.text('Dunkin credit')),
      lessThan(_top(tester, _heading('Rewards'))),
    );
    // The issuer's rate replaces the short one, and the fee shows once.
    expect(
      _inFull(find.textContaining('4x at U.S. supermarkets')),
      findsOneWidget,
    );
    expect(find.textContaining('4x groceries'), findsNothing);
    expect(find.textContaining(r'$325 annual fee'), findsNothing);
    expect(find.text('No foreign transaction fees'), findsOneWidget);
    expect(
      _top(tester, _heading('Rewards')),
      lessThan(_top(tester, find.textContaining('Transfer points'))),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Venture X shows its travel credit above rewards and lounges', (
    tester,
  ) async {
    await _wallet(tester, ventureXCard(), theme: AppTheme.decisionFlowDark);
    expect(_sections(tester), [
      'Top rewards',
      'Credits',
      'Rewards',
      'Benefits & protections',
      'Good to know',
    ]);
    expect(_inFull(find.text(r'Up to $300/yr in credits')), findsOneWidget);
    expect(_inFull(find.text('Capital One Travel credit')), findsOneWidget);
    expect(
      find.textContaining(r'$300 Capital One Travel credit —'),
      findsNothing,
    );
    expect(find.textContaining('Priority Pass lounges'), findsWidgets);
    expect(
      find.textContaining('Global Entry or TSA PreCheck application fee'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card opens with only its key terms and one dropdown', (
    tester,
  ) async {
    await _wallet(tester, amexGoldCard(), open: false);
    expect(_sections(tester), ['Top rewards']);
    expect(find.byIcon(Icons.bolt_outlined), findsNWidgets(3));
    expect(find.text(r'Up to $424/yr in credits'), findsOneWidget);
    expect(
      find.text('Uber Cash, Dining credit, Resy credit +2 more'),
      findsOneWidget,
    );
    expect(find.textContaining('Transfer points'), findsNothing);
    await toggleDropdown(tester, _more);
    expect(find.textContaining('Transfer points'), findsOneWidget);
    await toggleDropdown(tester, _more);
    expect(find.textContaining('Transfer points'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cards without dollar credits show no Credits block', (
    tester,
  ) async {
    await _wallet(
      tester,
      CreditCard.fromApiJson({
        'id': 'no-credits',
        'name': 'Plain card',
        'annual_fee_cents': 0,
        'reward_rates': {'other': 1.5},
        'benefits': [r'$0 annual fee', 'Purchase protection'],
      }),
    );
    expect(_heading('Credits'), findsNothing);
    expect(find.byKey(const ValueKey('card-credits-summary')), findsNothing);
    expect(_sections(tester), ['Rewards', 'Benefits & protections']);
    expect(find.text(r'$0 annual fee'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
