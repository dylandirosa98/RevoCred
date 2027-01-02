import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/models/app_models.dart';
import 'package:revocred_flutter/core/theme/app_theme.dart';
import 'package:revocred_flutter/shared/widgets/custom_card_form.dart';

void main() {
  testWidgets('custom card form explains what is missing or invalid', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    CustomCardDraft? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.decisionFlow,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async =>
                    saved = await showCustomCardSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final save = find.byKey(const ValueKey('custom-card-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter the card name.'), findsOneWidget);
    expect(find.text('Enter the issuer, like Chase.'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('custom-card-name')),
      'Store card',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Issuer'),
      'Example Bank',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Dining'), '45');
    await tester.pump();
    expect(find.text('Enter the card name.'), findsNothing);
    expect(find.text('Use a rate from 0 to 20.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Dining'), '3');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved?.name, 'Store card');
    expect(saved?.rates['dining'], 3);
  });

  testWidgets('a card the server refuses keeps everything that was typed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final sent = <CustomCardDraft>[];
    String? refusal = 'You already have a card with this name.';
    CustomCardDraft? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.decisionFlow,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => saved = await showCustomCardSheet(
                context,
                onSave: (card) async {
                  sent.add(card);
                  return refusal;
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final name = find.byKey(const ValueKey('custom-card-name'));
    final fee = find.widgetWithText(TextField, 'Annual fee (dollars)');
    final save = find.byKey(const ValueKey('custom-card-save'));
    await tester.enterText(name, 'N' * 200);
    await tester.enterText(find.widgetWithText(TextField, 'Issuer'), 'Bank');
    await tester.enterText(fee, '999999');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    expect(find.textContaining(r'up to $10,000'), findsOneWidget);

    await tester.enterText(fee, '95');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sent.single.name.length, 100);
    expect(saved, isNull);
    expect(find.text(refusal), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, 'N' * 100);

    refusal = null;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved?.annualFeeDollars, 95);
    expect(save, findsNothing);
  });
}
