import 'dart:convert';
import 'dart:math' as math;
import '../data/reviewed_benefits.dart';
import '../models/app_models.dart';

/// Mock-only mirror of the wallet server model. Production uses API numbers.
OngoingValue estimateOngoingValue(
  List<CreditCard> wallet,
  Map<String, int> monthlyDollars,
  String travelScope,
) {
  final cards = <String, CreditCard>{
    for (final c in wallet)
      if (c.isActive && !c.termsUnknown) c.id: c,
  }.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  final rates = <String, Map<String, double>>{};
  for (final c in cards) {
    rates[c.id] = c.modeledRates.isNotEmpty
        ? c.modeledRates
        : ratesFromLabels(c.pointMultipliers);
  }
  double rate(Map<String, double> r, String cat) {
    if (cat == 'rent' || cat == 'housing') return 0;
    if (cat == 'food') {
      return math.min(
        r['dining'] ?? r['other'] ?? 0,
        r['groceries'] ?? r['other'] ?? 0,
      );
    }
    return math.max(0, r[cat] ?? r['other'] ?? 0);
  }

  var rewards = 0, fees = 0, credits = 0, anniversary = 0;
  for (final e in monthlyDollars.entries) {
    var best = 0.0;
    for (final card in cards) {
      best = math.max(
        best,
        card.cashEquivalentRate(rate(rates[card.id]!, e.key)),
      );
    }
    rewards += (e.value * 12 * best).round();
  }
  int budget(List<String> keys) =>
      math.max(0, keys.fold<int>(0, (v, k) => v + (monthlyDollars[k] ?? 0))) *
      12 *
      70;
  final budgets = {
    'travel': budget(['travel', 'flights', 'hotels']),
    'food': budget(['food', 'dining', 'groceries']),
    'everyday': budget(['everyday', 'other']),
  };
  final rules = (jsonDecode(reviewedBenefitsJson) as List)
      .cast<Map<String, dynamic>>();
  final benefits = <Map<String, dynamic>>[];
  for (final c in cards) {
    fees +=
        ((double.tryParse(c.annualFee.replaceAll(RegExp(r'[^\d.]'), '')) ?? 0) *
                100)
            .round();
    final matches = rules.where((r) => r['card_id'] == c.id);
    for (final r in matches) {
      final b = <String, dynamic>{
        ...r,
        'card_name': c.name,
        'estimated_cents': 0,
        'status': 'excluded',
      };
      if (r['kind'] == 'anniversary') {
        b['estimated_cents'] = r['face_cents'];
        b['status'] = 'conditional_on_renewal';
        anniversary += r['face_cents'] as int;
      } else if (r['kind'] == 'credit') {
        final category = r['category'] as String;
        // The cash back path never asks about travel, so spending on it says
        // more than the scope.
        if (category == 'travel' &&
            (travelScope == 'none' || travelScope == 'no_travel') &&
            budget(['travel', 'flights', 'hotels']) <= 0) {
          b['status'] = 'incompatible_profile';
        } else {
          final estimate = math.min(
            (r['face_cents'] as int) * 70 ~/ 100,
            budgets[category] ?? 0,
          );
          b['estimated_cents'] = estimate;
          b['status'] = estimate == 0
              ? 'no_relevant_budget'
              : 'conditional_70_percent';
          budgets[category] = (budgets[category] ?? 0) - estimate;
          credits += estimate;
        }
      }
      benefits.add(b);
    }
    if (matches.isEmpty) {
      benefits.add({
        'card_name': c.name,
        'title': 'No yearly credits counted',
        'kind': 'excluded',
        'estimated_cents': 0,
        'status': 'missing_data',
        'conditions': 'RevoCred has no checked yearly credits for this card.',
      });
    }
  }
  return OngoingValue(
    rewardsCents: rewards,
    creditsCents: credits,
    anniversaryCents: anniversary,
    feesCents: fees,
    totalCents: rewards + credits + anniversary - fees,
    benefits: benefits,
    assumptions: const [
      'Rewards use each card\'s regular rates, with one point as one cent unless the card is worth less. Yearly spending limits are applied. Rent and mortgage earn nothing here. Annual fees are subtracted.',
      'Credits count at 70% of their face value, and never for more than 70% of what you spend on that kind of purchase, because few people use every credit. You still have to use each store or service, enroll where needed and follow its monthly limits.',
      'Anniversary rewards count from your first renewal. This is a normal year, not your first one, so welcome offers are left out.',
      'Lounge access, insurance, hotel perks and short offers have no dollar value here.',
    ],
  );
}

/// Turns demo display labels such as `4x U.S. supermarkets` or
/// `1.5% cash back everywhere` into the server's rate keys. Conditional
/// bonuses (portal bookings, rotating categories) are skipped, matching the
/// server's no-conditional-uplift rule.
Map<String, double> ratesFromLabels(Iterable<String> labels) {
  final pattern = RegExp(
    r'^(\d+(?:\.\d+)?)\s*(?:x|%)\s*(?:cash back\s+)?(.+)$',
    caseSensitive: false,
  );
  final rates = <String, double>{};
  for (final label in labels) {
    final match = pattern.firstMatch(label.trim());
    if (match == null) continue;
    final key = _rateKey(match.group(2)!);
    if (key == null) continue;
    final rate = double.parse(match.group(1)!);
    rates[key] = math.max(rates[key] ?? 0, rate);
  }
  return rates;
}

String? _rateKey(String text) {
  final label = text.toLowerCase().trim();
  if (label.startsWith('portal') || label.contains('rotating')) return null;
  if (label.contains('supermarket') || label.contains('grocer')) {
    return 'groceries';
  }
  if (label.startsWith('everywhere') ||
      label.startsWith('everything') ||
      label.contains('all purchases') ||
      label == 'other') {
    return 'other';
  }
  if (label.startsWith('gas')) return 'gas';
  if (label.startsWith('dining') || label.startsWith('restaurant')) {
    return 'dining';
  }
  for (final key in const [
    'flights',
    'hotels',
    'travel',
    'transit',
    'drugstores',
    'entertainment',
    'streaming',
    'rent',
  ]) {
    if (label.startsWith(key)) return key;
  }
  return label.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
}
