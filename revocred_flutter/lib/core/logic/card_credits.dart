import 'dart:convert';

import '../data/reviewed_benefits.dart';
import 'card_detail_text.dart';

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
    final money = formatCreditMoney(amountCents);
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

  /// Sum of credits with a known yearly face value. Others are left out.
  int get knownAnnualCreditCents =>
      credits.fold(0, (sum, credit) => sum + (credit.annualCents ?? 0));

  /// Whether some credit has no yearly amount and so is not in the total.
  bool get hasUncountedCredits =>
      credits.any((credit) => credit.annualCents == null);
}

String formatCreditMoney(int cents) {
  final whole = (cents ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final rest = cents % 100;
  return rest == 0 ? '\$$whole' : '\$$whole.${rest.toString().padLeft(2, '0')}';
}

/// Sorts a card's benefit lines into credits, rewards, benefits and notes.
///
/// Credits come first from the reviewed benefit rules (face value and
/// cadence), matched by [productId] or [cardId] and used only while their
/// evidence line is still among [benefits]. Lines that state a dollar credit
/// with a recognisable name are read conservatively as a fallback.
CardDetailGroups organizeCardDetails({
  String cardId = '',
  String productId = '',
  List<String> rewards = const [],
  List<String> benefits = const [],
  String annualFee = '',
}) {
  final lines = _distinct(benefits).expand(_splitApplicationFeeLine).toList();
  final rewardLines = _distinct(rewards);
  final lineKeys = lines.map(_key).toSet();

  final builders = <_CreditBuilder>[];
  final consumed = <String>{};

  // 1. Reviewed, structured credits whose evidence is still on the card.
  final reviewed = _reviewedCredits(
    cardId,
    productId,
  ).where((rule) => lineKeys.contains(_key(rule.evidence))).toList();
  final evidenceUse = <String, int>{};
  for (final rule in reviewed) {
    evidenceUse.update(_key(rule.evidence), (n) => n + 1, ifAbsent: () => 1);
  }
  for (final rule in reviewed) {
    final builder = _CreditBuilder(
      name: _cleanName(rule.title),
      amountCents: rule.faceCents,
      period: CreditPeriod.year,
      cadence: _frequencyLabel(rule.freq),
    )..sources.add(rule.evidence);
    // A shared evidence line (a bundle) cannot describe each credit.
    if (evidenceUse[_key(rule.evidence)] == 1) {
      final description = _split(cardDetailText(rule.evidence)).$2;
      if (description != null) {
        final again = _parsePiece(description, fallbackName: rule.title);
        if (again != null && again.amountCents == rule.faceCents) {
          builder.addDetail(again.detail, parsed: true);
        } else {
          builder.addDetail(_cleanDetail(description), parsed: false);
        }
      }
    }
    builders.add(builder);
    consumed.add(_key(rule.evidence));
  }

  // 2. Conservative text reading for every other line.
  for (final line in lines) {
    if (consumed.contains(_key(line))) continue;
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
            ..addDetail(credit.detail, parsed: true),
        );
      } else {
        match
          ..sources.add(line)
          ..addDetail(credit.detail, parsed: true);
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

  // 3. Everything else, in source order.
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
      if (_earnLineCovered(line, rewardLines)) {
        hidden.add(line);
      } else {
        extraRewards.add(line);
      }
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

  return CardDetailGroups(
    credits: ordered,
    rewards: _highestFirst([...rewardLines, ...extraRewards]),
    addedRewards: extraRewards,
    benefits: benefitOut,
    notes: notes,
    hidden: hidden,
  );
}

/// Drops community lines about a benefit the reviewed catalog terms already
/// describe, so a card does not list its lounges or fee credit twice.
List<String> withoutCatalogRepeats(
  Iterable<String> lines,
  List<String> catalogBenefits,
) => [
  for (final line in lines)
    if (!_benefitTopics.any(
      (topic) =>
          topic.hasMatch(_split(line).$1) &&
          catalogBenefits.any(topic.hasMatch),
    ))
      line,
];

final _benefitTopics = [
  for (final pattern in const [
    r'\blounges?\b|priority pass',
    r'global entry|precheck|\bnexus\b',
    r'anniversary (?:bonus )?miles',
    r'\brental\b',
    r'trip cancell?ation',
    r'dashpass',
    r'cell phone protection',
  ])
    RegExp(pattern, caseSensitive: false),
];

/// Reads a Global Entry / TSA PreCheck / NEXUS application fee credit. It is
/// granted once every four years, so it never counts toward a yearly total.
/// Null when the line is something else or states no dollar amount.
CardCredit? parseApplicationFeeCredit(String line) {
  final text = cardDetailText(line);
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
      ? ' (TSA PreCheck up to ${formatCreditMoney(amounts.first)})'
      : '';
  return CardCredit(
    name: 'Global Entry / TSA PreCheck${nexus ? ' / NEXUS' : ''} credit',
    amountCents: cents,
    period: fourYears ? CreditPeriod.fourYears : CreditPeriod.unknown,
    detail: fourYears
        ? 'One application fee every four years$lower'
        : 'Application fee credit$lower',
    sources: [line],
  );
}

/// Reads dollar credits stated in one benefit line, conservatively.
///
/// A credit needs a leading dollar amount (optionally "Up to") followed by a
/// name containing credit, cash or benefit. Multi-year credits are not read;
/// see [parseApplicationFeeCredit]. A yearly period is only set when the text says so.
List<CardCredit> parseDollarCredits(String line) {
  final text = cardDetailText(line);
  if (_notACredit.hasMatch(text)) return const [];
  final (title, description) = _split(text);

  // "Title — Up to $N ... credit" (title without an amount).
  if (!_creditStart.hasMatch(title)) {
    if (description == null || !_creditStart.hasMatch(description)) {
      return const [];
    }
    final piece = _parsePiece(description, fallbackName: title);
    return piece == null ? const [] : [piece.toCredit(line)];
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
      ).toCredit(line),
    ];
  }

  // Plain line; may list two credits ("... and up to $120 Uber One Credit").
  final pieces = _topLevelPieces(text);
  if (pieces.length > 1) {
    final parsed = pieces.map(_parsePiece).toList();
    if (parsed.every((p) => p != null)) {
      return [for (final p in parsed) p!.toCredit(line)];
    }
  }
  final piece = _parsePiece(text);
  return piece == null ? const [] : [piece.toCredit(line)];
}

// ---------------------------------------------------------------------------

class _ReviewedCredit {
  const _ReviewedCredit(this.title, this.evidence, this.faceCents, this.freq);
  final String title, evidence, freq;
  final int faceCents;
}

final List<Map<String, dynamic>> _reviewedRules =
    (jsonDecode(reviewedBenefitsJson) as List).cast<Map<String, dynamic>>();

List<_ReviewedCredit> _reviewedCredits(String cardId, String productId) => [
  for (final rule in _reviewedRules)
    if (rule['kind'] == 'credit' &&
        (rule['face_cents'] as num? ?? 0) > 0 &&
        ((productId.isNotEmpty && rule['product_id'] == productId) ||
            (cardId.isNotEmpty && rule['card_id'] == cardId)))
      _ReviewedCredit(
        (rule['title'] ?? '').toString(),
        (rule['evidence'] ?? '').toString(),
        (rule['face_cents'] as num).round(),
        (rule['frequency'] ?? '').toString(),
      ),
];

class _CreditBuilder {
  _CreditBuilder({
    required this.name,
    required this.amountCents,
    required this.period,
    this.cadence = '',
  });

  final String name;
  final int amountCents;
  final CreditPeriod period;
  final String cadence;
  final sources = <String>[];
  final _parsed = <String>[];
  final _raw = <String>[];

  void addDetail(String detail, {required bool parsed}) {
    if (detail.trim().isEmpty) return;
    (parsed ? _parsed : _raw).add(detail.trim());
  }

  bool matches(int cents, String otherName) {
    if (cents != amountCents) return false;
    final mine = _tokens(name);
    final theirs = _tokens(otherName);
    if (mine.isEmpty && theirs.isEmpty) return true;
    return mine.any(theirs.contains);
  }

  CardCredit build() {
    String longest(List<String> items) =>
        items.fold('', (best, item) => item.length > best.length ? item : best);
    final detail = _parsed.isNotEmpty ? longest(_parsed) : longest(_raw);
    return CardCredit(
      name: name,
      amountCents: amountCents,
      period: period,
      detail: _withCadence(cadence, detail),
      sources: List.unmodifiable(sources),
    );
  }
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

/// Short cadence from the reviewed rule's `frequency` field.
String _frequencyLabel(String frequency) {
  final f = frequency.trim().toLowerCase();
  final monthly = RegExp(r'^monthly,?\s*(\$\d+)$').firstMatch(f);
  if (monthly != null) return '${monthly.group(1)} monthly';
  final half = RegExp(r'^half-year,\s*(\$\d+) each half$').firstMatch(f);
  if (half != null) return '${half.group(1)} each half-year';
  final plus = RegExp(r'^monthly (\$\d+) plus (\$\d+) december$').firstMatch(f);
  if (plus != null) {
    return '${plus.group(1)} monthly plus ${plus.group(2)} in December';
  }
  final booking = RegExp(r'up to (\$\d+) per qualifying booking').firstMatch(f);
  if (booking != null) return 'Up to ${booking.group(1)} per booking';
  return switch (f) {
    'calendar year' => 'Each calendar year',
    'account anniversary year' => 'Each card anniversary year',
    _ => '',
  };
}

/// Prefixes the reviewed cadence unless the detail already states it.
String _withCadence(String cadence, String detail) {
  if (cadence.isEmpty) return detail;
  if (detail.isEmpty) return cadence;
  final lower = detail.toLowerCase();
  final amount = _dollarAmount.firstMatch(cadence)?.group(0);
  if (amount != null && lower.contains(amount.toLowerCase())) return detail;
  if (cadence.startsWith('Each calendar year') &&
      lower.contains('calendar year')) {
    return detail;
  }
  if (cadence.startsWith('Each card anniversary year') &&
      lower.contains('anniversary')) {
    return detail;
  }
  if (amount == null && cadence == 'Each calendar year') return detail;
  return '$cadence · ${detail[0].toLowerCase()}${detail.substring(1)}';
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
final _multiplier = RegExp(
  r'(\d+(?:\.\d+)?)\s*(x|%)(?![a-z])',
  caseSensitive: false,
);

bool _isEarnLine(String line) => _earnStart.hasMatch(line.trim());

/// Highest earn rate first; equal rates keep their source order and lines
/// without a leading rate go last.
List<String> _highestFirst(List<String> lines) {
  num rate(String line) {
    final text = _leadingRate(line);
    return text == null ? -1 : num.parse(text.substring(0, text.length - 1));
  }

  final indexed = lines.indexed.toList()
    ..sort((a, b) {
      final order = rate(b.$2).compareTo(rate(a.$2));
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  return [for (final (_, line) in indexed) line];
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

/// An earn line repeats the earn rates when every rate it names is already
/// shown, the first rate's row shares a word with it, and any dollar cap it
/// states is shown there too. Otherwise it keeps information and is moved
/// into Rewards.
bool _earnLineCovered(String line, List<String> rewardLines) {
  if (rewardLines.isEmpty) return false;
  final shown = <String>{
    for (final reward in rewardLines) ?_leadingRate(reward),
  };
  final rates = [
    for (final match in _multiplier.allMatches(line))
      '${num.parse(match.group(1)!)}${match.group(2)!.toLowerCase()}',
  ];
  if (rates.isEmpty || !rates.every(shown.contains)) return false;
  final words = _tokens(line, earn: true);
  final sameRate = rewardLines.where((r) => _leadingRate(r) == rates.first);
  // A line with no distinctive words ("Unlimited 2x miles, every day") only
  // restates the rate.
  if (words.isNotEmpty &&
      !sameRate.any((r) => _tokens(r, earn: true).any(words.contains))) {
    return false;
  }
  final rewardText = rewardLines.join(' ');
  return _dollarAmount
      .allMatches(line)
      .every((match) => rewardText.contains(match.group(0)!));
}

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
    for (final value in values.map(cardDetailText))
      if (value.trim().isNotEmpty && seen.add(_key(value))) value,
  ];
}
