import '../models/app_models.dart';

/// Ranks [cards] for a free-text [query]. Every meaningful word must start a
/// word in the card's id, issuer, network or name. Filler words people type
/// from marketing names ("the", "card", "from") only count when they match,
/// so "the platinum card" still finds a catalog card named "Platinum".
List<CreditCard> searchCards(List<CreditCard> cards, String query) {
  final normalized = _normalize(query);
  final allTokens = normalized
      .split(' ')
      .where((value) => value.isNotEmpty)
      .toList();
  if (allTokens.isEmpty) return const [];
  final required = allTokens.where((token) => !_fillerWords.contains(token));
  // A query made only of filler words ("card") is still a real search.
  final requiredTokens = required.isEmpty ? allTokens : required.toSet();

  final scored = <({CreditCard card, int score, int coreRank})>[];
  for (final card in cards) {
    final fields = [
      card.id,
      card.issuer,
      card.brand,
      card.name,
    ].map(_normalize).toList();
    final words = {
      for (final field in fields) ...field.split(' '),
    }.where((word) => word.isNotEmpty);
    final issuer = _normalize(card.issuer);
    final name = _normalize(card.name);
    final issuerSearch = issuer == normalized;
    final coreRank = _coreCardRank(card);
    final nameKey = _productKey(name, issuer);
    final queryKey = _productKey(normalized, issuer);
    var score = 0;
    var matches = true;
    // A specific card query always wins, including partner cards such as an
    // airline card. The core-card preference only applies to an issuer query.
    if (name == normalized ||
        _normalize('${card.issuer} ${card.name}') == normalized ||
        (queryKey.isNotEmpty && queryKey == nameKey)) {
      score += 1000;
    } else if (queryKey.isNotEmpty && nameKey.startsWith(queryKey)) {
      // "amex plat" names the start of the product, so it beats a co-brand
      // card that only mentions the word later ("Delta SkyMiles Platinum").
      score += 200;
    }
    if (issuerSearch) {
      score += 500;
      score += (100 - coreRank).clamp(0, 100);
      if (_isPartnerCard(card)) score -= 150;
    }
    for (final token in allTokens) {
      if (fields.any((field) => field == token)) {
        score += 30;
      } else if (words.any((word) => word.startsWith(token))) {
        score += 14;
      } else if (requiredTokens.contains(token)) {
        matches = false;
        break;
      }
    }
    if (matches) {
      scored.add((card: card, score: score, coreRank: coreRank));
    }
  }
  scored.sort((a, b) {
    final scoreOrder = b.score.compareTo(a.score);
    if (scoreOrder != 0) return scoreOrder;
    final coreOrder = a.coreRank.compareTo(b.coreRank);
    return coreOrder != 0 ? coreOrder : a.card.name.compareTo(b.card.name);
  });
  return scored.map((entry) => entry.card).toList();
}

/// What someone with a typing mistake probably meant: "saphire" becomes
/// "sapphire". Null when nothing close exists, or nothing was misspelled.
String? suggestedSearch(Iterable<CreditCard> cards, String query) {
  final vocabulary = {
    ..._fillerWords,
    for (final card in cards)
      for (final field in [card.issuer, card.name])
        ..._normalize(field).split(' ').where((word) => word.length > 3),
  };
  var changed = false;
  final words = <String>[];
  for (final token in _normalize(query).split(' ')) {
    if (token.length < 4 || vocabulary.any((word) => word.startsWith(token))) {
      words.add(token);
      continue;
    }
    final allowed = token.length < 7 ? 1 : 2;
    String? closest;
    var distance = allowed + 1;
    for (final word in vocabulary) {
      if ((word.length - token.length).abs() > allowed) continue;
      final found = _editDistance(token, word);
      if (found < distance) {
        distance = found;
        closest = word;
      }
    }
    if (closest == null) return null;
    words.add(closest);
    changed = true;
  }
  return changed ? words.join(' ') : null;
}

/// Letters to add, drop or change to turn [a] into [b].
int _editDistance(String a, String b) {
  var previous = [for (var i = 0; i <= b.length; i++) i];
  for (var i = 1; i <= a.length; i++) {
    final current = [i];
    for (var j = 1; j <= b.length; j++) {
      current.add(
        [
          previous[j] + 1,
          current[j - 1] + 1,
          previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
        ].reduce((x, y) => x < y ? x : y),
      );
    }
    previous = current;
  }
  return previous.last;
}

/// Words from marketing names that do not identify a product on their own.
const _fillerWords = {'the', 'card', 'cards', 'credit', 'from', 'rewards'};

/// Issuer names that are dropped when comparing product names, so "Capital
/// One Venture X", "Venture X" and "venture x card" are the same product.
const _issuerWords = [
  'american express',
  'bank of america',
  'capital one',
  'wells fargo',
  'us bank',
  'discover',
  'chase',
  'citi',
];

String _productKey(String normalized, String issuer) {
  var key = ' $normalized ';
  for (final word in [if (issuer.isNotEmpty) issuer, ..._issuerWords]) {
    key = key.replaceAll(' $word ', ' ');
  }
  return key
      .split(' ')
      .where((word) => word.isNotEmpty && !_fillerWords.contains(word))
      .join(' ');
}

String _normalize(String value) {
  // Same rules as the API index search: dots, apostrophes, ampersands and
  // trademark marks are dropped ("U.S. Bank", "Kohl's", "Platinum Card®"),
  // other punctuation separates words.
  var normalized = value
      .toLowerCase()
      .replaceAll(RegExp('[.\'’&®™]'), '')
      .replaceAll(RegExp(r'[^a-z0-9+]+'), ' ');
  normalized = ' ${normalized.trim()} ';
  const aliases = <String, String>{
    ' amex ': ' american express ',
    ' amx ': ' american express ',
    ' capone ': ' capital one ',
    ' cap one ': ' capital one ',
    ' c1 ': ' capital one ',
    ' citibank ': ' citi ',
    ' bofa ': ' bank of america ',
    ' boa ': ' bank of america ',
    ' usbank ': ' us bank ',
    ' wf ': ' wells fargo ',
  };
  for (final alias in aliases.entries) {
    normalized = normalized.replaceAll(alias.key, alias.value);
  }
  return normalized.trim().replaceAll(RegExp(r'\s+'), ' ');
}

int _coreCardRank(CreditCard card) {
  final issuer = _normalize(card.issuer);
  final name = _normalize(card.name);
  final orderedNames = _coreCardsByIssuer[issuer];
  if (orderedNames != null) {
    for (var index = 0; index < orderedNames.length; index++) {
      if (name.contains(orderedNames[index])) return index;
    }
  }
  return _isPartnerCard(card) ? 500 : 100;
}

bool _isPartnerCard(CreditCard card) {
  final name = _normalize(card.name);
  return _partnerNames.any((partner) => name.contains(partner));
}

// Popular issuer-owned products are intentionally a small presentation hint,
// not a claim about approval odds or financial suitability. It only orders
// already-matching search results; the deterministic recommendation engine is
// still responsible for choosing cards for a user.
const _coreCardsByIssuer = <String, List<String>>{
  'american express': [
    'platinum',
    'gold',
    'green',
    'blue cash preferred',
    'blue cash everyday',
    'cash magnet',
  ],
  'bank of america': [
    'premium rewards elite',
    'premium rewards',
    'customized cash rewards',
    'unlimited cash rewards',
    'bankamericard',
  ],
  'capital one': ['venture x', 'venture', 'savor', 'quicksilver', 'platinum'],
  'chase': [
    'sapphire preferred',
    'sapphire reserve',
    'freedom unlimited',
    'freedom flex',
    'freedom rise',
    'slate edge',
  ],
  'citi': [
    'custom cash',
    'double cash',
    'strata premier',
    'strata elite',
    'strata',
    'simplicity',
    'diamond preferred',
  ],
  'discover': [
    'discover it cash back',
    'discover it miles',
    'discover it chrome',
  ],
  'wells fargo': ['active cash', 'autograph journey', 'autograph', 'reflect'],
};

const _partnerNames = <String>[
  'aadvantage',
  'amazon',
  'atmos',
  'best buy',
  'bjs',
  'choice privileges',
  'costco',
  'delta',
  'hilton',
  'home depot',
  'hyatt',
  'kohls',
  'macys',
  'marriott',
  'one key',
  'rei',
  'southwest',
  'spirit',
  't mobile',
  'united',
];
