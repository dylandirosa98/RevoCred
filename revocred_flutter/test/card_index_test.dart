import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:revocred_flutter/core/data/api_app_repository.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/shared/widgets/card_terms_sheet.dart';

ReferenceCard _reference({bool withTerms = true}) => ReferenceCard.fromJson({
  'id': '22222222-2222-4222-8222-222222222222',
  'issuer': 'Chase',
  'name': 'Freedom Unlimited',
  'network': 'Visa',
  'rewards_type': 'cash_back',
  'annual_fee_cents': withTerms ? 0 : 9500,
  'reward_rates': withTerms ? {'other': 1.5, 'dining': 3} : <String, dynamic>{},
  'terms_status': withTerms ? 'verified' : 'partial',
  'source_url': 'https://creditcards.chase.com/all-credit-cards',
  'source_captured_on': '2026-09-26',
});

/// What the last sheet returned.
TermsChoice? _choice;

Widget _sheet(ReferenceCard card) => ProviderScope(
  child: MaterialApp(
    // The sheet reads the product theme extension, so it needs the app theme.
    theme: AppTheme.decisionFlow,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              _choice = await showCardTermsSheet(context, card),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('skipping the terms is allowed and explained', (tester) async {
    await tester.pumpWidget(_sheet(_reference(withTerms: false)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining("We don't have verified rates for this card"),
      findsOneWidget,
    );
    // That date is about the list of cards, not about these terms.
    expect(find.textContaining('Checked'), findsNothing);
    // The reason skipping is offered must be stated on the sheet itself.
    expect(find.textContaining('left out of your score'), findsOneWidget);
    expect(find.byKey(const ValueKey('index-card-skip-terms')), findsOneWidget);
    expect(find.byKey(const ValueKey('index-card-save-terms')), findsOneWidget);
  });

  testWidgets('public data is filled in and called unchecked', (tester) async {
    final card = ReferenceCard.fromJson({
      'id': '33333333-3333-4333-8333-333333333333',
      'issuer': 'American Express',
      'name': 'Hilton Honors Surpass',
      'network': 'Amex',
      'terms_status': 'partial',
      'source_url': 'https://github.com/thedavidweng/opencard-db',
      'source_captured_on': '2026-10-13',
      'community_terms': {
        'annual_fee_cents': 15000,
        'rewards_type': 'travel',
        'reward_rates': {'other': 3, 'dining': 6},
        'issuer_url': 'https://www.americanexpress.com/surpass',
      },
    });
    // The data project is not the issuer.
    expect(card.issuerUrl, 'https://www.americanexpress.com/surpass');
    expect(_reference().issuerUrl, contains('creditcards.chase.com'));
    await tester.pumpWidget(_sheet(card));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('not checked with the bank'), findsOneWidget);
    String text(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
    expect(text('index-card-fee'), '150');
    expect(text('index-card-rate-dining'), '6');
    // A category without its own rate earns the base rate.
    expect(text('index-card-rate-groceries'), '3');
  });

  testWidgets('pre-fills published rates and returns the entered terms', (
    tester,
  ) async {
    await tester.pumpWidget(_sheet(_reference()));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining("pre-filled the issuer's published earn rates"),
      findsOneWidget,
    );
    final other = tester.widget<TextField>(
      find.byKey(const ValueKey('index-card-rate-other')),
    );
    expect(other.controller?.text, '1.5');
    final dining = tester.widget<TextField>(
      find.byKey(const ValueKey('index-card-rate-dining')),
    );
    expect(dining.controller?.text, '3');

    await tester.enterText(
      find.byKey(const ValueKey('index-card-rate-groceries')),
      '3',
    );
    await tester.enterText(find.byKey(const ValueKey('index-card-fee')), '95');
    final saveTerms = find.byKey(const ValueKey('index-card-save-terms'));
    await tester.ensureVisible(saveTerms);
    await tester.tap(saveTerms);
    await tester.pumpAndSettle();
    expect(_choice?.skipped, isFalse);
    expect(_choice?.annualFeeCents, 9500);
    expect(_choice?.rewardRates['other'], 1.5);
    expect(_choice?.rewardRates['dining'], 3);
  });

  testWidgets('the index search endpoint is anonymous and bounded', (
    tester,
  ) async {
    final paths = <String>[];
    final repository = ApiAppRepository(
      baseUrl: 'https://api.example.test',
      supabaseClient: null,
      httpClient: MockClient((request) async {
        paths.add(request.url.toString());
        expect(request.headers.containsKey('Authorization'), isFalse);
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': '22222222-2222-4222-8222-222222222222',
                'issuer': 'Chase',
                'name': 'Freedom Unlimited',
                'network': 'Visa',
                'rewards_type': 'cash_back',
                'annual_fee_cents': 0,
                'reward_rates': {'other': 1.5},
                'terms_status': 'verified',
                'source_url': 'https://creditcards.chase.com/',
                'source_captured_on': '2026-09-26',
              },
            ],
          }),
          200,
        );
      }),
    );
    final results = await repository.searchCardIndex('freedom');
    expect(results.single.name, 'Freedom Unlimited');
    expect(results.single.hasTerms, isTrue);
    expect(
      paths.single,
      'https://api.example.test/v1/public/card-index?q=freedom&limit=50',
    );
  });

  test('an unknown-terms card is marked so the UI can exclude it', () {
    final card = CreditCard.fromApiJson({
      'id': 'x',
      'name': 'My card',
      'terms_unknown': true,
    });
    expect(card.termsUnknown, isTrue);
    expect(
      CreditCard.fromApiJson({'id': 'y', 'name': 'Other'}).termsUnknown,
      isFalse,
    );
  });
}
