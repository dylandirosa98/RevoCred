import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/data/demo_seed.dart';
import 'package:revocred_flutter/core/logic/card_search.dart';
import 'package:revocred_flutter/core/models/app_models.dart';

void main() {
  test('search ranks exact card name and supports issuer tokens', () {
    final exact = searchCards(demoCatalog, 'Venture X');
    expect(exact.first.id, 'venture-x');

    final issuer = searchCards(demoCatalog, 'Chase freedom');
    expect(
      issuer.map((card) => card.id),
      containsAll(['freedom-unlimited', 'freedom-flex', 'freedom-rise']),
    );
  });

  test('a typing mistake gets the closest spelling', () {
    expect(suggestedSearch(demoCatalog, 'saphire'), 'sapphire');
    expect(suggestedSearch(demoCatalog, 'chase freedm'), 'chase freedom');
    expect(suggestedSearch(demoCatalog, 'sapphire'), isNull);
    expect(suggestedSearch(demoCatalog, 'zzzzzz'), isNull);
    expect(searchCards(demoCatalog, 'amx gold'), isNotEmpty);
  });

  test('empty and unrelated searches return no results', () {
    expect(searchCards(demoCatalog, '  '), isEmpty);
    expect(searchCards(demoCatalog, 'not-a-real-card'), isEmpty);
  });

  test('issuer search puts popular issuer-owned cards before partners', () {
    final cards = [
      _searchCard('costco', 'Citi', 'Costco Anywhere Visa'),
      _searchCard('custom-cash', 'Citi', 'Custom Cash'),
      _searchCard('aadvantage', 'Citi', 'AAdvantage Platinum Select'),
      _searchCard('double-cash', 'Citi', 'Double Cash'),
    ];

    expect(searchCards(cards, 'citibank').map((card) => card.id), [
      'custom-cash',
      'double-cash',
      'aadvantage',
      'costco',
    ]);
    // A specific partner-card search must still surface the exact card first.
    expect(searchCards(cards, 'Costco Anywhere Visa').first.id, 'costco');
  });

  test('search recognizes Bilt and Atmos card names', () {
    final cards = [
      _searchCard('bilt', 'Bilt', 'Bilt Mastercard'),
      _searchCard(
        'atmos-ascent',
        'Bank of America',
        'Atmos Rewards Ascent Visa Signature',
      ),
    ];

    expect(searchCards(cards, 'Bilt').single.id, 'bilt');
    expect(searchCards(cards, 'Atmos').single.id, 'atmos-ascent');
  });

  group('client feedback 2026-12-19 queries', () {
    // Names as the API catalog stores them: the Amex card is just "Platinum",
    // and catalog ids are UUIDs, so the id adds nothing to matching.
    final catalog = [
      _searchCard('c-delta', 'American Express', 'Delta SkyMiles Platinum'),
      _searchCard('c-gold', 'American Express', 'Amex Gold'),
      _searchCard('c-platinum', 'American Express', 'Platinum'),
      _searchCard('c-venture', 'Capital One', 'Venture'),
      _searchCard('c-venture-x', 'Capital One', 'Venture X'),
      _searchCard('c-savor', 'Capital One', 'Savor Rewards'),
      _searchCard('c-reserve', 'Chase', 'Sapphire Reserve'),
      _searchCard('c-preferred', 'Chase', 'Sapphire Preferred'),
    ];

    for (final query in [
      'amex plat',
      'platinum',
      'amex platinum',
      'Amex Platinum',
      'the platinum card',
      'The Platinum Card® from American Express',
      'american express platinum card',
    ]) {
      test('"$query" puts The Platinum Card first', () {
        final results = searchCards(catalog, query);
        expect(results.first.id, 'c-platinum', reason: '$results');
        // The co-brand card that also says "Platinum" ranks after it.
        final delta = results.indexWhere((card) => card.id == 'c-delta');
        expect(delta == -1 || delta > 0, isTrue);
      });
    }

    for (final query in [
      'venture x',
      'Venture X',
      'capital one venture x',
      'cap one venture x',
      'venture x card',
    ]) {
      test('"$query" puts Venture X first', () {
        expect(searchCards(catalog, query).first.id, 'c-venture-x');
      });
    }

    test('a shorter product name still beats its longer sibling', () {
      expect(searchCards(catalog, 'venture').map((card) => card.id).take(2), [
        'c-venture',
        'c-venture-x',
      ]);
      expect(searchCards(catalog, 'sapphire').first.id, 'c-preferred');
    });

    test('issuer queries keep core cards before co-brand cards', () {
      final amex = searchCards(catalog, 'amex').map((card) => card.id);
      expect(amex, ['c-platinum', 'c-gold', 'c-delta']);
    });

    test('filler words alone are still a search, not a wildcard', () {
      expect(searchCards(catalog, 'the card'), isEmpty);
      expect(searchCards(catalog, 'rewards').single.id, 'c-savor');
    });
  });
}

const _emptyBenefits = <String>[];

CreditCard _searchCard(String id, String issuer, String name) => CreditCard(
  id: id,
  issuer: issuer,
  brand: 'Visa',
  name: name,
  annualFee: r'$0',
  bestUse: '',
  multiplier: '1x',
  benefits: _emptyBenefits,
);
