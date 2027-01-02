import '../models/app_models.dart';
import 'money.dart';

/// How often a credit's face value is granted, as far as the source says.
enum CreditPeriod { year, month, stay, fourYears, unknown }

/// One dollar credit shown in the card's Credits summary. Display only: it is
/// never a scoring or valuation input.
class CardCredit {
  const CardCredit({
    required this.name,
    required this.amountCents,
    required this.period,
    this.detail = '',
    this.sources = const [],
  });

  final String name;

  /// Face value as the source states it, for one [period].
  final int amountCents;
  final CreditPeriod period;

  /// Cadence and conditions, e.g. `$10 monthly · enrollment required`.
  final String detail;

  /// The benefit lines this credit was read from.
  final List<String> sources;

  /// Known yearly face value; null when the source gives no yearly amount.
  int? get annualCents => period == CreditPeriod.year ? amountCents : null;

  String get amountLabel {
    final money = formatCents(amountCents);
    return switch (period) {
      CreditPeriod.year => '$money/yr',
      CreditPeriod.month => '$money/mo',
      CreditPeriod.stay => '$money/stay',
      CreditPeriod.fourYears => '$money/4 yrs',
      CreditPeriod.unknown => money,
    };
  }
}

/// Card benefit lines sorted into the sections shown on card details.
/// Nothing is rewritten at the source; lines that repeat another section are
/// listed in [hidden] rather than dropped silently.
class CardDetailGroups {
  const CardDetailGroups({
    this.credits = const [],
    this.rewards = const [],
    this.addedRewards = const [],
    this.benefits = const [],
    this.notes = const [],
    this.hidden = const [],
  });

  final List<CardCredit> credits;

  /// Reward rows: the card's earn rates plus earn-rate text from the benefit
  /// list that the earn rates do not already state.
  final List<String> rewards;

  /// The part of [rewards] that came from the benefit list.
  final List<String> addedRewards;

  /// Protections, lounges, perks and anything not otherwise classified.
  final List<String> benefits;

  /// Fee remarks and term reminders.
  final List<String> notes;

  /// Lines already represented by Credits, Rewards or the annual fee row.
  final List<String> hidden;

  /// The first [count] reward rows. A card's everything-else rate above 1 is
  /// always among them: it is the reason to hold a flat-rate card.
  List<String> topRewards(int count) {
    final top = rewards.take(count).toList();
    final base = rewards
        .skip(top.length)
        .where((line) => _everythingElse.hasMatch(line) && _rateOf(line) > 1)
        .firstOrNull;
    if (base != null) top.last = base;
    return top;
  }

  /// Sum of credits with a known yearly face value. Others are left out.
  int get knownAnnualCreditCents =>
      credits.fold(0, (sum, credit) => sum + (credit.annualCents ?? 0));

  /// Whether some credit has no yearly amount and so is not in the total.
  bool get hasUncountedCredits =>
      credits.any((credit) => credit.annualCents == null);
}

/// The card's highest rate as its issuer states it, e.g. "8x" for travel booked
/// on the bank's own site. [CreditCard.multiplier] only knows scored rates.
String highestRate(CreditCard card) {
  final top = organizeCardDetails(
    rewards: card.pointMultipliers.isEmpty
        ? [card.multiplier]
        : card.pointMultipliers,
    benefits: card.benefits,
  ).rewards.firstOrNull;
  return (top == null ? null : _leadingRate(top)) ?? card.multiplier;
}

/// Sorts a card's benefit lines into credits, rewards, benefits and notes.
/// Lines that state a dollar credit with a recognisable name become credits;
/// every other line stays as the issuer wrote it.
CardDetailGroups organizeCardDetails({
  List<String> rewards = const [],
  List<String> benefits = const [],
  String annualFee = '',
}) {
  final lines = _distinct(benefits).expand(_splitApplicationFeeLine).toList();
  final rewardLines = _distinct(rewards);
  final builders = <_CreditBuilder>[];
  final consumed = <String>{};

  // 1. Dollar credits, read conservatively.
  for (final line in lines) {
    final feeCredit = parseApplicationFeeCredit(line);
    final parsed = feeCredit != null ? [feeCredit] : parseDollarCredits(line);
    if (parsed.isEmpty) continue;
    consumed.add(_key(line));
    for (final credit in parsed) {
      final match = builders
          .where((b) => b.matches(credit.amountCents, credit.name))
          .firstOrNull;
      if (match == null) {
        builders.add(
          _CreditBuilder(
              name: credit.name,
              amountCents: credit.amountCents,
              period: credit.period,
            )
            ..sources.add(line)
            ..addDetail(credit.detail),
        );
      } else {
        match
          ..sources.add(line)
          ..addDetail(credit.detail);
      }
    }
  }

  final credits = [for (final b in builders) b.build()];
  // Yearly credits first, larger first; the rest keep their source order.
  final ordered = [
    ...credits.where((c) => c.annualCents != null).toList()
      ..sort((a, b) => b.amountCents.compareTo(a.amountCents)),
    ...credits.where((c) => c.annualCents == null),
  ];
  final creditTokens = {
    for (final credit in ordered) ..._tokens(credit.name, strict: true),
  };

  // 2. Everything else, in source order.
  final extraRewards = <String>[];
  final benefitOut = <String>[];
  final notes = <String>[];
  final hidden = <String>[];
  for (final line in lines) {
    if (consumed.contains(_key(line))) {
      hidden.add(line);
      continue;
    }
    if (_isEarnLine(line)) {
      extraRewards.add(line);
      continue;
    }
    final fee = _feeLine(line, annualFee);
    if (fee != null) {
      if (fee.isEmpty) hidden.add(line);
      notes.addAll(fee);
      continue;
    }
    if (_isVagueCredit(line) &&
        _tokens(_split(line).$1, strict: true).any(creditTokens.contains)) {
      hidden.add(line);
      continue;
    }
    if (_noteLine.hasMatch(line)) {
      notes.add(line);
    } else {
      benefitOut.add(line);
    }
  }

  // The issuer's own line says more than a short rate ("4x dining" against
  // "4x at restaurants worldwide (up to $50,000 ...)"), so it takes its place.
  rewardLines.removeWhere(
    (rate) => extraRewards.any((line) => _sameEarnRate(rate, line)),
  );

  return CardDetailGroups(
    credits: ordered,
    rewards: _highestFirst([...rewardLines, ...extraRewards]),
    addedRewards: extraRewards,
    benefits: benefitOut,
    notes: notes,
    hidden: hidden,
  );
}

/// Reads a Global Entry / TSA PreCheck / NEXUS application fee credit. It is
/// granted once every four years, so it never counts toward a yearly total.
/// Null when the line is something else or states no dollar amount.
CardCredit? parseApplicationFeeCredit(String text) {
  if (!_applicationFee.hasMatch(text) ||
      !RegExp(r'\bcredit', caseSensitive: false).hasMatch(text)) {
    return null;
  }
  final amounts = [
    for (final match in _dollarAmount.allMatches(text))
      _cents(match.group(1)!, match.group(2)),
  ];
  if (amounts.isEmpty) return null;
  amounts.sort();
  final cents = amounts.last;
  final fourYears = RegExp(
    r'every\s+(?:4|four)\s+years',
    caseSensitive: false,
  ).hasMatch(text);
  final nexus = RegExp(r'\bnexus\b', caseSensitive: false).hasMatch(text);
  final lower = amounts.first < cents
      ? ' (TSA PreCheck up to ${formatCents(amounts.first)})'
      : '';
  return CardCredit(
    name: 'Global Entry / TSA PreCheck${nexus ? ' / NEXUS' : ''} credit',
    amountCents: cents,
    period: fourYears ? CreditPeriod.fourYears : CreditPeriod.unknown,
    detail: fourYears
        ? 'One application fee every four years$lower'
        : 'Application fee credit$lower',
    sources: [text],
  );
}

/// Reads dollar credits stated in one benefit line, conservatively.
///
/// A credit needs a leading dollar amount (optionally "Up to") followed by a
/// name containing credit, cash or benefit. Multi-year credits are not read;
/// see [parseApplicationFeeCredit]. A yearly period is only set when the text says so.
List<CardCredit> parseDollarCredits(String text) {
  if (_notACredit.hasMatch(text)) return const [];
  final (title, description) = _split(text);

  // "Title — Up to $N ... credit" (title without an amount).
  if (!_creditStart.hasMatch(title)) {
    if (description == null || !_creditStart.hasMatch(description)) {
      return const [];
    }
    final piece = _parsePiece(description, fallbackName: title);
    return piece == null ? const [] : [piece.toCredit(text)];
  }

  // "$N Title — description" (amount in the title).
  if (description != null) {
    final head = _parsePiece(title);
    if (head == null) return const [];
    final again = _parsePiece(description);
    final sameAmount = again != null && again.amountCents == head.amountCents;
    final scope = _scopeFor(description, head.amountCents);
    final period = head.period != CreditPeriod.unknown
        ? head.period
        : _period(scope);
    return [
      _Parsed(
        name: head.name,
        amountCents: head.amountCents,
        period: period,
        detail: sameAmount ? again.detail : _cleanDetail(description),
      ).toCredit(text),
    ];
  }

  // Plain line; may list two credits ("... and up to $120 Uber One Credit").
  final pieces = _topLevelPieces(text);
  if (pieces.length > 1) {
    final parsed = pieces.map(_parsePiece).toList();
    if (parsed.every((p) => p != null)) {
      return [for (final p in parsed) p!.toCredit(text)];
    }
  }
  final piece = _parsePiece(text);
  return piece == null ? const [] : [piece.toCredit(text)];
}

// ---------------------------------------------------------------------------

class _CreditBuilder {
  _CreditBuilder({
    required this.name,
    required this.amountCents,
    required this.period,
  });

  final String name;
  final int amountCents;
  final CreditPeriod period;
  final sources = <String>[];
  final _details = <String>[];

  void addDetail(String detail) {
    if (detail.trim().isNotEmpty) _details.add(detail.trim());
  }

  bool matches(int cents, String otherName) {
    if (cents != amountCents) return false;
    final mine = _tokens(name);
    final theirs = _tokens(otherName);
    if (mine.isEmpty && theirs.isEmpty) return true;
    return mine.any(theirs.contains);
  }

  CardCredit build() => CardCredit(
    name: name,
    amountCents: amountCents,
    period: period,
    detail: _details.fold(
      '',
      (best, item) => item.length > best.length ? item : best,
    ),
    sources: List.unmodifiable(sources),
  );
}

class _Parsed {
  const _Parsed({
    required this.name,
    required this.amountCents,
    required this.period,
    required this.detail,
  });
  final String name;
  final int amountCents;
  final CreditPeriod period;
  final String detail;

  CardCredit toCredit(String source) => CardCredit(
    name: name,
    amountCents: amountCents,
    period: period,
    detail: detail,
    sources: [source],
  );
}

final _creditStart = RegExp(
  r'^(?:up to\s+)?\$(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{2}))?\s+(.+)$',
  caseSensitive: false,
  dotAll: true,
);
final _nameEnd = RegExp(
  r'\s+(?:per|each|every|for|on|at|when|with|via|through|in|off|once|annually|from|after|toward|towards|to|if|and)\b|[:;(,—]|\.(?:\s|$)|\s-\s',
  caseSensitive: false,
);
final _creditWord = RegExp(
  r'\b(?:credits?|cash|benefit)\b',
  caseSensitive: false,
);
final _genericName = RegExp(
  r'^(?:(?:annual|yearly|monthly)\s+)?(?:statement\s+)?(?:credits?|cash|benefit)$',
  caseSensitive: false,
);
final _applicationFee = RegExp(
  r'global entry|precheck|\bnexus\b',
  caseSensitive: false,
);

/// Gives an application fee credit that shares a line with other benefits
/// ("... every 4 years; transfer miles to 15+ programs") its own line.
List<String> _splitApplicationFeeLine(String line) {
  if (!_applicationFee.hasMatch(line) || line.contains(' — ')) return [line];
  final parts = _semicolonParts(line);
  if (parts.length < 2 || parts.where(_applicationFee.hasMatch).length != 1) {
    return [line];
  }
  return [
    for (final part in parts) '${part[0].toUpperCase()}${part.substring(1)}',
  ];
}

final _notACredit = RegExp(
  r'global entry|precheck|nexus|application[- ]fee|\bannual fee\b|'
  r'every\s+(?:\d+(?:\.\d+)?|two|three|four|five)\s+years|'
  // One-time or introductory credits are not recurring card credits.
  r'\bfirst[- ]year\b|\bfirst\s+\d+\s+months\b|from account opening|\bone[- ]time\b',
  caseSensitive: false,
);
final _annual = RegExp(
  r'\bannual(?:ly)?\b|\byearly\b|/\s*(?:yr|year)\b|'
  r'\b(?:per|each|every|a)\s+(?:calendar\s+|account\s+anniversary\s+|anniversary\s+|cardmember\s+|membership\s+)?year\b',
  caseSensitive: false,
);
final _monthly = RegExp(
  r'\bmonthly\b|\b(?:per|each|a)\s+month\b|/\s*mo(?:nth)?\b',
  caseSensitive: false,
);
final _perStay = RegExp(
  r'\b(?:per|each)\s+(?:eligible\s+|prepaid\s+|qualifying\s+)?(?:stay|booking)\b|\bstays\b',
  caseSensitive: false,
);
final _leadingCadence = RegExp(
  r'^(?:annually|yearly|a\s+year|once\s+per\s+calendar\s+year|'
  r'(?:per|each|every)\s+(?:calendar\s+|account\s+anniversary\s+|anniversary\s+|cardmember\s+)?year)\b[\s,:;.]*',
  caseSensitive: false,
);
final _dollarAmount = RegExp(r'\$(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{2}))?');
final _noteLine = RegExp(
  r'^(?:verify\b|terms apply\b|see\s.*\bterms\b|confirm current\b)',
  caseSensitive: false,
);

int _cents(String whole, String? fraction) =>
    int.parse(whole.replaceAll(',', '')) * 100 +
    (fraction == null ? 0 : int.parse(fraction));

_Parsed? _parsePiece(String piece, {String fallbackName = ''}) {
  final match = _creditStart.firstMatch(piece.trim());
  if (match == null) return null;
  final cents = _cents(match.group(1)!, match.group(2));
  if (cents <= 0) return null;
  var rest = match
      .group(3)!
      .replaceFirst(RegExp(r'^(?:in|of)\s+', caseSensitive: false), '');
  // Search with a leading space so "per year ..." ends an empty name.
  final end = _nameEnd.firstMatch(' $rest');
  final cut = end == null
      ? rest.length
      : end.start == 0
      ? 0
      : end.start - 1;
  var name = rest.substring(0, cut).trim();
  var after = rest.substring(cut);
  if (!_creditWord.hasMatch(name) || _genericName.hasMatch(name)) {
    final fallback = _cleanName(fallbackName);
    if (fallback.isNotEmpty && _creditWord.hasMatch(fallbackName)) {
      // The title names the credit; keep the whole phrase as conditions.
      if (!_creditWord.hasMatch(name)) after = rest;
      name = fallback;
    } else if (_genericName.hasMatch(name)) {
      // "$500 annual credit for stays with The Edit": name it by its use.
      final use = RegExp(
        r'^\s+(?:for|on|at|toward|towards)\s+[^(;,:]+',
      ).firstMatch(after);
      if (use == null) return null;
      name = 'Credit ${use.group(0)!.trim()}';
      after = after.substring(use.end);
    } else {
      return null;
    }
  }
  name = _cleanName(name);
  if (name.isEmpty ||
      (RegExp(r'\bfee\b', caseSensitive: false).hasMatch(name) &&
          !RegExp(r'\bcredit', caseSensitive: false).hasMatch(name))) {
    return null;
  }
  final scope = _scopeFor(rest, cents);
  return _Parsed(
    name: name,
    amountCents: cents,
    period: _period(scope),
    detail: _cleanDetail(after),
  );
}

/// Text that still describes the credit at [cents]: up to the next different
/// dollar amount, so "$250 per booking, up to $500 annually" is not yearly.
String _scopeFor(String text, int cents) {
  for (final match in _dollarAmount.allMatches(text)) {
    if (_cents(match.group(1)!, match.group(2)) != cents) {
      return text.substring(0, match.start);
    }
  }
  return text;
}

CreditPeriod _period(String scope) {
  if (_annual.hasMatch(scope)) return CreditPeriod.year;
  if (_monthly.hasMatch(scope)) return CreditPeriod.month;
  if (_perStay.hasMatch(scope)) return CreditPeriod.stay;
  return CreditPeriod.unknown;
}

String _cleanName(String value) {
  var name = value
      .trim()
      .replaceFirst(
        RegExp(r'^(?:up to\s+)?\$[\d,]+(?:\.\d\d)?\s+', caseSensitive: false),
        '',
      )
      .replaceFirst(
        RegExp(r'^(?:annual|yearly|monthly)\s+', caseSensitive: false),
        '',
      )
      .trim();
  if (name.isEmpty) return name;
  return '${name[0].toUpperCase()}${name.substring(1)}';
}

/// Turns the words after a credit's name into a short, dot-separated line.
/// A parenthesis that opens the conditions ("($10 monthly; enrollment
/// required)") becomes its own parts; one mid-sentence stays inline.
String _cleanDetail(String value) {
  var text = value.trim().replaceFirst(RegExp(r'^[\s,:;.—-]+'), '');
  final anniversary = RegExp(
    r'^(?:per|each|every)\s+(?:account\s+)?anniversary\s+year',
    caseSensitive: false,
  ).hasMatch(text);
  text = text.replaceFirst(_leadingCadence, '').trim();
  final parts = <String>[];
  if (text.startsWith('(')) {
    final close = _closingParen(text);
    if (close > 0) {
      parts
        ..addAll(_semicolonParts(text.substring(1, close)))
        ..addAll(_semicolonParts(text.substring(close + 1)));
    } else {
      parts.addAll(_semicolonParts(text.substring(1)));
    }
  } else {
    parts.addAll(_semicolonParts(text));
  }
  final segments = <String>[
    if (anniversary) 'Each card anniversary year',
    for (final part in parts)
      if (part.replaceFirst(_leadingCadence, '').trim().isNotEmpty) part,
  ];
  final joined = segments.join(' · ');
  if (joined.isEmpty) return joined;
  return '${joined[0].toUpperCase()}${joined.substring(1)}';
}

int _closingParen(String text) {
  var depth = 0;
  for (var i = 0; i < text.length; i++) {
    if (text[i] == '(') depth++;
    if (text[i] == ')' && --depth == 0) return i;
  }
  return -1;
}

/// Splits on semicolons outside parentheses and tidies each part.
List<String> _semicolonParts(String text) {
  final parts = <String>[];
  final buffer = StringBuffer();
  var depth = 0;
  void flush() {
    final part = buffer
        .toString()
        .trim()
        .replaceAll(RegExp(r'^[\s,:;.—-]+|[\s,:;—-]+$'), '')
        .replaceAll(RegExp(r'\.$'), '')
        .trim();
    buffer.clear();
    if (part.isNotEmpty) parts.add(part);
  }

  for (final char in text.split('')) {
    if (char == '(') depth++;
    if (char == ')' && depth > 0) depth--;
    if (char == ';' && depth == 0) {
      flush();
    } else {
      buffer.write(char);
    }
  }
  flush();
  return parts;
}

(String, String?) _split(String text) {
  final at = text.indexOf(' — ');
  if (at < 0) return (text, null);
  return (text.substring(0, at).trim(), text.substring(at + 3).trim());
}

/// Splits "A credit ... and up to $N B credit" at top level (not inside
/// parentheses). Callers keep the split only if every piece is a credit.
List<String> _topLevelPieces(String text) {
  final pieces = <String>[];
  var depth = 0;
  var start = 0;
  final splitter = RegExp(
    r'\s+and\s+(?=(?:up to\s+)?\$\d)',
    caseSensitive: false,
  );
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (char == '(') depth++;
    if (char == ')' && depth > 0) depth--;
    if (depth != 0) continue;
    final match = splitter.matchAsPrefix(text, i);
    if (match == null) continue;
    pieces.add(text.substring(start, i));
    start = match.end;
    i = match.end - 1;
  }
  pieces.add(text.substring(start));
  return pieces.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
}

// ---------------------------------------------------------------------------
// Earn rates, fee lines and vague credit rows.

final _earnStart = RegExp(
  r'^(?:unlimited\s+|earn\s+)?\d+(?:\.\d+)?\s*(?:x|%)(?=\s|$|\b)',
  caseSensitive: false,
);
bool _isEarnLine(String line) => _earnStart.hasMatch(line.trim());

/// Highest earn rate first; equal rates keep their source order and lines
/// without a leading rate go last.
List<String> _highestFirst(List<String> lines) {
  final indexed = lines.indexed.toList()
    ..sort((a, b) {
      final order = _rateOf(b.$2).compareTo(_rateOf(a.$2));
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  return [for (final (_, line) in indexed) line];
}

num _rateOf(String line) {
  final text = _leadingRate(line);
  return text == null ? -1 : num.parse(text.substring(0, text.length - 1));
}

String? _leadingRate(String line) {
  final match = RegExp(
    r'^(\d+(?:\.\d+)?)\s*(x|%)',
    caseSensitive: false,
  ).firstMatch(line.trim());
  return match == null
      ? null
      : '${num.parse(match.group(1)!)}${match.group(2)!.toLowerCase()}';
}

/// Whether an issuer line states a short rate label: the same leading rate for
/// the same kind of purchase, in the issuer's words.
bool _sameEarnRate(String rate, String line) {
  final amount = _leadingRate(rate);
  if (amount == null || amount != _leadingRate(line)) return false;
  if (_everythingElse.hasMatch(rate)) return _everythingElse.hasMatch(line);
  final text = line.toLowerCase();
  for (final entry in _issuerWords.entries) {
    if (!rate.toLowerCase().contains(entry.key)) continue;
    return entry.value.any(text.contains);
  }
  final words = _tokens(rate, earn: true);
  return words.isNotEmpty && _tokens(line, earn: true).any(words.contains);
}

/// The words issuers use for RevoCred's rate names.
const _issuerWords = {
  'dining': ['dining', 'restaurant'],
  'groceries': ['grocer', 'supermarket'],
  'flights': ['flight', 'air travel'],
  'online shopping': ['online'],
  'gas': ['gas station', 'gas and ev', 'at gas'],
};

final _everythingElse = RegExp(
  // Not "other travel" or "at any other time": those are their own rates.
  r'\bother(?:(?:\s+eligible)?\s+(?:purchases|spending)\b|$)|'
  r'\b(?:every|everything|everywhere|everyday|all purchases)\b',
  caseSensitive: false,
);

/// Returns null when [line] is not a fee line; otherwise the parts worth
/// keeping as notes once the fee already shown in the header is removed.
List<String>? _feeLine(String line, String annualFee) {
  final clauses = line
      .split(';')
      .map((c) => c.trim())
      .where((c) => c.isNotEmpty)
      .toList();
  if (clauses.isEmpty) return null;
  final first = clauses.first;
  final fee = RegExp(
    r'^\$([\d,]+(?:\.\d\d)?) annual fee$',
    caseSensitive: false,
  ).firstMatch(first);
  final noFee = RegExp(
    r'^no annual fee$',
    caseSensitive: false,
  ).hasMatch(first);
  if (!RegExp(
    r'^(?:\$[\d,.]+ annual fee|no annual fee)\b',
    caseSensitive: false,
  ).hasMatch(first)) {
    return null;
  }
  final shownFee = _normalizeFee(annualFee);
  final repeated =
      shownFee != null &&
      ((fee != null && _normalizeFee('\$${fee.group(1)}') == shownFee) ||
          (noFee && shownFee == '0'));
  if (!repeated) return [line];
  return [
    for (final clause in clauses.skip(1))
      '${clause[0].toUpperCase()}${clause.substring(1)}',
  ];
}

String? _normalizeFee(String fee) {
  final digits = fee.replaceAll(RegExp(r'[^\d.]'), '');
  if (digits.isEmpty) return null;
  final value = double.tryParse(digits);
  if (value == null) return null;
  return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
}

bool _isVagueCredit(String line) {
  if (line.contains(r'$')) return false;
  if (_notACredit.hasMatch(line)) return false;
  return RegExp(
    r'\b(?:credits?|cash)\b',
    caseSensitive: false,
  ).hasMatch(_split(line).$1);
}

// ---------------------------------------------------------------------------

const _stopwords = {
  'the',
  'and',
  'for',
  'per',
  'each',
  'every',
  'with',
  'via',
  'through',
  'credit',
  'credits',
  'statement',
  'annual',
  'annually',
  'monthly',
  'yearly',
  'year',
  'calendar',
  'account',
  'anniversary',
  'cash',
  'benefit',
  'card',
  'eligible',
  'purchases',
  'purchase',
  'when',
  'enrolled',
  'enrollment',
  'required',
  'terms',
  'apply',
  'bundle',
  'periodic',
  'qualifying',
  'your',
  'you',
  'are',
  'can',
  'from',
  'after',
  'off',
  'into',
  'any',
  'more',
};
const _strictStopwords = {'travel', 'hotel', 'hotels', 'one', 'stay', 'stays'};
const _earnStopwords = {
  'miles',
  'points',
  'point',
  'mile',
  'rewards',
  'reward',
  'back',
  'then',
  'all',
  'other',
  'day',
  'booked',
  'directly',
  'unlimited',
  'earn',
  'spending',
  'limit',
  'cap',
  'per',
  'calendar',
  'year',
  'quarter',
  'up',
  'on',
  'at',
};

Set<String> _tokens(String text, {bool strict = false, bool earn = false}) {
  final words = text
      .toLowerCase()
      .replaceAll(RegExp(r"['’]"), '')
      .split(RegExp(r'[^a-z0-9]+'))
      .where(
        (w) =>
            w.length >= 3 &&
            !RegExp(r'^\d').hasMatch(w) &&
            !_stopwords.contains(w) &&
            !(strict && _strictStopwords.contains(w)) &&
            !(earn && _earnStopwords.contains(w)),
      );
  return words.toSet();
}

String _key(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

List<String> _distinct(Iterable<String> values) {
  final seen = <String>{};
  return [
    for (final value in values.map((value) => value.trim()))
      if (value.isNotEmpty && seen.add(_key(value))) value,
  ];
}
