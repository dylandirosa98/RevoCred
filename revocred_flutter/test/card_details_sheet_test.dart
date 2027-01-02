import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/config/app_config.dart';
import 'package:revocred_flutter/core/models/affiliate_offer.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/state/affiliate_providers.dart';
import 'package:revocred_flutter/core/state/app_controller.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/features/cards/presentation/card_details_sheet.dart';

import 'support/dropdowns.dart';

class _Controller extends AppController {
  _Controller(this.initial);
  final AppState initial;
  @override
  AppState build() => initial;
}

const _offerId = '22222222-2222-4222-8222-222222222222';

const _platinum = {
  'id': 'platinum-id',
  'issuer': 'American Express',
  'network': 'Amex',
  'name': 'Platinum',
  'annual_fee_cents': 89500,
  'best_use': 'Premium travel',
  'reward_rates': {'flights': 5, 'other': 1},
  'benefits': [
    'Up to \$600 Hotel Credit per calendar year',
    'Global Lounge Collection access',
  ],
};

AppData _data({required bool owned}) => AppData.fromApiJson(
  {
    'catalog': [_platinum],
    'wallet': [
      if (owned) {'id': 'wallet-id', 'status': 'active', 'card': _platinum},
    ],
  },
  messages: [],
  email: 'member@example.test',
);

void main() {
  Future<void> mount(
    WidgetTester tester, {
    required bool owned,
    bool withOffer = true,
  }) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = _data(owned: owned);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(
              useMocks: false,
              apiUrl: 'https://api.example.test',
            ),
          ),
          appControllerProvider.overrideWith(
            () => _Controller(
              AppState(isAuthenticated: true, isLoading: false, data: data),
            ),
          ),
          affiliateOffersProvider.overrideWith(
            (ref) async => [
              if (withOffer)
                AffiliateOffer(
                  id: _offerId,
                  cardId: 'platinum-id',
                  endsAt: DateTime.now().add(const Duration(days: 30)),
                  isAffiliate: false,
                ),
            ],
          ),
          applicationLauncherProvider.overrideWithValue((_) async => true),
        ],
        child: MaterialApp(
          theme: AppTheme.decisionFlowDark,
          home: Scaffold(
            body: CatalogCardDetailsSheet(card: data.catalog.single),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a card the user does not own shows Apply and Add to wallet', (
    tester,
  ) async {
    await mount(tester, owned: false);
    expect(find.text('Platinum'), findsWidgets);
    expect(find.text(r'$895'), findsOneWidget);
    await toggleDropdown(tester, 'card-terms-more');
    expect(find.text('REWARDS'), findsOneWidget);
    expect(find.text('BENEFITS & PROTECTIONS'), findsOneWidget);
    expect(find.text('Global Lounge Collection access'), findsOneWidget);
    expect(find.text('Apply for Platinum'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('card-details-add-platinum-id')),
      findsOneWidget,
    );
    expect(find.text('IN YOUR WALLET'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without an official link there is no Apply button', (
    tester,
  ) async {
    await mount(tester, owned: false, withOffer: false);
    expect(find.textContaining('Apply for'), findsNothing);
    expect(find.text('Add to wallet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an owned card shows its benefits as in the wallet', (
    tester,
  ) async {
    await mount(tester, owned: true);
    expect(find.text('IN YOUR WALLET'), findsOneWidget);
    expect(find.text('Add to wallet'), findsNothing);
    // Apply is for cards the user does not hold yet (existing offer rule).
    expect(find.textContaining('Apply for'), findsNothing);
    await toggleDropdown(tester, 'card-terms-more');
    expect(find.text('Global Lounge Collection access'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
