import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/router/app_router.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/shared/widgets/community_card_details.dart';
import 'package:revocred_flutter/shared/widgets/content_layout.dart';
import 'package:revocred_flutter/shared/widgets/credit_card_view.dart';

import 'support/card_credit_fixtures.dart';
import 'support/dropdowns.dart';

const _sharedBenefit = 'Purchase protection — Eligible purchases only.';
const _catalogBenefit =
    r'Hotel credit — Up to $100 per anniversary year; two-night minimum; enrollment required.';
const _sourceRate =
    '5% — Rotating categories when activated · cap: {"amount":1500,"period":"quarter","currency":"USD"}';

CreditCard _card({bool community = true}) => CreditCard.fromApiJson({
  'id': 'card-presentation-test',
  'name': 'Everyday card',
  'annual_fee_cents': 9500,
  'reward_rates': {'other': 1, 'dining': 3},
  'benefits': [_sharedBenefit, _catalogBenefit],
  if (community)
    'community_data': {
      'attribution': 'OpenCard DB · CC BY 4.0 · adapted for display',
      'warning': 'Technical warning that must not be repeated in Cards.',
      'last_verified': '2020-01-01',
      'retrieved_at': '2026-10-25T23:00:00Z',
      'issuer_url': 'https://issuer.example/terms',
      'reward_rates': [_sourceRate, '1% — Other eligible purchases'],
      'currency_label': 'Cash back',
      'benefits': [_sharedBenefit, 'Extended warranty — Limits apply.'],
      'travel_perks': {
        'hotel_status': 'IHG One Rewards Platinum Elite through 2027-12-31',
        'lounge_access': {
          'program': 'Priority Pass',
          'notes': 'Enrollment required',
        },
      },
      'welcome_offer': {
        'description': 'An offer may be available for eligible new applicants.',
      },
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
  testWidgets('wallet has one complete rewards and merged benefits section', (
    tester,
  ) async {
    final card = _card();
    await _wallet(tester, card);
    expect(find.text('Annual fee'), findsOneWidget);
    expect(find.text(r'$95'), findsOneWidget);
    expect(_heading('Rewards'), findsOneWidget);
    expect(_heading('Reward multipliers'), findsNothing);
    for (final modeledRate in card.pointMultipliers) {
      expect(find.text(modeledRate), findsNothing);
    }
    expect(_heading('Benefits & protections'), findsOneWidget);
    expect(find.text(_sharedBenefit), findsOneWidget);
    // The dollar credit is read out of the benefit list into Credits.
    expect(_sections(tester).take(2), ['Top rewards', 'Credits']);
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
    expect(find.textContaining('Extended warranty'), findsOneWidget);
    expect(
      find.textContaining('IHG One Rewards Platinum Elite'),
      findsOneWidget,
    );
    expect(find.textContaining('Enrollment required'), findsOneWidget);
    expect(_inFull(find.textContaining('when activated')), findsOneWidget);
    expect(_inFull(find.textContaining('1,500')), findsOneWidget);
    expect(_inFull(find.textContaining('quarter')), findsOneWidget);
    final text = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
        .join('\n');
    for (final technical in [
      'OpenCard DB',
      'CC BY',
      'Retrieved',
      'Technical warning',
      'from source',
      'cap:',
      '"amount"',
      '{',
      '}',
    ]) {
      expect(text, isNot(contains(technical)));
    }
    expect(find.text('Issuer terms'), findsOneWidget);
    expect(find.text('Data source'), findsNothing);
    expect(find.text('Data license'), findsNothing);
    expect(
      find.textContaining('excluded from value estimates'),
      findsOneWidget,
    );
    expect(card.communityData!.rewardRates.first, _sourceRate);
    expect(card.pointMultipliers, ['3x dining', '1x other']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('issuer terms and optional first-year offer stay available', (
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
    final card = _card();
    await _wallet(tester, card);
    final offer = card.communityData!.welcomeOfferDescription;
    expect(find.text(offer), findsNothing);
    await tester.ensureVisible(find.text('First-year offer'));
    await tester.tap(find.text('First-year offer'));
    await tester.pumpAndSettle();
    expect(find.text(offer), findsOneWidget);
    expect(
      find.textContaining('excluded from value estimates'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Issuer terms'));
    await tester.tap(find.text('Issuer terms'));
    await tester.pumpAndSettle();
    expect(launched, ['https://issuer.example/terms']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('custom and legacy wallets retain their own terms', (
    tester,
  ) async {
    final card = _card(community: false);
    await _wallet(tester, card);
    for (final rate in card.pointMultipliers) {
      expect(_inFull(find.text(rate)), findsOneWidget);
    }
    expect(_inFull(find.text('Hotel credit')), findsOneWidget);
    expect(find.text(r'$100/yr'), findsOneWidget);
    expect(find.text(_sharedBenefit), findsOneWidget);
    expect(_sections(tester), [
      'Top rewards',
      'Credits',
      'Rewards',
      'Benefits & protections',
    ]);
    expect(find.text('Annual fee'), findsOneWidget);
    expect(find.text(r'$95'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown verification and benefits are not presented as absent', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.decisionFlow,
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommunityCardDetails(data: CommunityCardData.fromJson({})),
          ),
        ),
      ),
    );
    expect(find.textContaining('verification date is unknown'), findsOneWidget);
    expect(
      find.textContaining('does not mean the card has no benefits'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Reward details are not available'),
      findsOneWidget,
    );
    expect(find.text('Issuer terms'), findsNothing);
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
    expect(find.textContaining('adapted for display'), findsOneWidget);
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
    // No vague bundles, earn-rate or fee repeats among benefits.
    expect(find.textContaining('credit bundle'), findsNothing);
    expect(find.textContaining("Dunkin' statement credit"), findsNothing);
    expect(find.textContaining(r'$325 annual fee'), findsNothing);
    expect(find.textContaining('4x at U.S. supermarkets'), findsNothing);
    expect(find.text('No foreign transaction fees'), findsOneWidget);
    expect(find.textContaining('Purchase Protection'), findsOneWidget);
    expect(
      _top(tester, _heading('Rewards')),
      lessThan(_top(tester, find.textContaining('Purchase Protection'))),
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
    // The community and catalog lines about one benefit show once.
    expect(
      find.textContaining('TSA PreCheck or Global Entry credit'),
      findsNothing,
    );
    expect(
      find.textContaining('Global Entry or TSA PreCheck application fee'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Unlimited 2x miles on all other'),
      findsNothing,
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
    expect(find.textContaining('Purchase Protection'), findsNothing);
    await toggleDropdown(tester, _more);
    expect(find.textContaining('Purchase Protection'), findsOneWidget);
    await toggleDropdown(tester, _more);
    expect(find.textContaining('Purchase Protection'), findsNothing);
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
