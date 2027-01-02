import '../../../core/logic/playbook.dart';
import '../../../core/models/app_models.dart';

/// Home purchase categories that have a row in the client's best-card-per-
/// category table (strategy.CategoryTable in revocred-api/internal/strategy/
/// matrix.go, mirrored as [categoryGuide]). A category missing here (Transit)
/// shows no "Top cards" section rather than an empty one.
const homeCategoryTableRows = <String, String>{
  'Dining': 'dining',
  'Groceries': 'groceries',
  'Gas': 'gas',
  'Travel': 'travel',
  'Streaming': 'streaming',
  'Rent': 'housing',
  'Online shopping': 'online_shopping',
  'Entertainment': 'entertainment',
  'Drugstores': 'drugstores',
  'Wholesale clubs': 'wholesale_clubs',
  'Utilities': 'utilities',
  'Phone & internet': 'phone_internet',
  'General purchases': 'other',
};

/// Hand-picked category copy from the client (feedback item 8), keyed by the
/// Home category label, e.g. `'Dining': '...'`. Empty until he sends it; the
/// section then shows its plain default subtitle.
const homeCategoryDescriptions = <String, String>{};

/// Hand-picked one-line reasons per card, keyed by table row id and then by
/// the table's card name, e.g. `{'dining': {'Amex Gold': '...'}}`. When a
/// card has no entry its catalog "best use" and earn rate are shown instead.
const homeCategoryCardNotes = <String, Map<String, String>>{
  // Chase's calendar lists live entertainment for Apr-Jun 2027 (read
  // 2027-01-01); other quarters vary, so the note stays general.
  'entertainment': {
    'Freedom Flex': 'Rotating 5% category in some quarters; activate first',
  },
};

/// The issuer each table name belongs to. Resolution never crosses issuers,
/// so "Platinum" cannot become Capital One Platinum and "Strata" never becomes
/// another bank's card.
const _tableIssuers = <String, String>{
  'Freedom Rise': 'chase',
  'Freedom Flex': 'chase',
  'Freedom Unlimited': 'chase',
  'Sapphire Preferred': 'chase',
  'Sapphire Reserve': 'chase',
  'Discover it Cash Back': 'discover',
  'Amex Gold': 'americanexpress',
  'Platinum': 'americanexpress',
  'Double Cash': 'citi',
  'Strata': 'citi',
  'Strata Premier': 'citi',
  'Savor': 'capitalone',
  'SavorOne': 'capitalone',
  'Blue Cash Everyday': 'americanexpress',
  'Venture X': 'capitalone',
  StrategyPlan.biltBlue: 'bilt',
};

/// Catalog reward-rate keys that describe each table row.
const _rowRateKeys = <String, List<String>>{
  'dining': ['dining'],
  'groceries': ['groceries'],
  'gas': ['gas'],
  'streaming': ['streaming'],
  'other': ['other'],
  'travel': ['travel', 'flights', 'hotels'],
  'housing': ['rent'],
  // No catalog rate of their own means the flat rate is why the card is here.
  'online_shopping': ['online_shopping', 'other'],
  'entertainment': ['entertainment', 'other'],
  'drugstores': ['drugstores', 'other'],
  'wholesale_clubs': ['other'],
  'utilities': ['other'],
  'phone_internet': ['other'],
};

const _rateKeyLabels = <String, String>{
  'other': 'everything',
  'rent': 'rent',
  'flights': 'flights',
  'hotels': 'hotels',
};

/// One card from the category table, resolved against the user's data.
class CategoryTopCard {
  const CategoryTopCard({
    required this.tableName,
    required this.card,
    required this.owned,
    required this.note,
    required this.earnLabel,
  });

  /// The card as the client's table names it.
  final String tableName;

  /// The catalog (or wallet) card, or null when the catalog lacks it.
  final CreditCard? card;
  final bool owned;

  /// Hand-picked note, else the catalog's "best use". May be empty.
  final String note;

  /// Catalog earn rate for this row, e.g. "4x on dining". May be empty.
  final String earnLabel;

  String get displayName => card?.name ?? tableName;
}

/// The category table to show: the API playbook's copy when present, else
/// the bundled mirror so guests and members without a strategy still see it.
/// Rows an older API copy lacks come from the mirror.
List<CategoryPick> homeCategoryGuide(PlaybookAssignment? playbook) {
  final fromApi = playbook?.categoryGuide ?? const <CategoryPick>[];
  if (fromApi.isEmpty) return categoryGuide;
  final known = {for (final row in fromApi) row.category};
  return [
    ...fromApi,
    for (final row in categoryGuide)
      if (!known.contains(row.category)) row,
  ];
}

/// Resolves the table row for a Home category. Returns an empty list when the
/// category has no table row.
List<CategoryTopCard> categoryTopCards({
  required String homeCategory,
  required List<CategoryPick> guide,
  required List<CreditCard> wallet,
  required List<CreditCard> catalog,
}) {
  final rowId = homeCategoryTableRows[homeCategory];
  if (rowId == null) return const [];
  final row = guide.where((item) => item.category == rowId).firstOrNull;
  if (row == null) return const [];
  final notes = homeCategoryCardNotes[rowId] ?? const <String, String>{};
  final out = <CategoryTopCard>[];
  for (final name in row.cards) {
    final held = resolveTableCard(name, wallet);
    final card = held ?? resolveTableCard(name, catalog);
    if (card != null && out.any((item) => item.card?.id == card.id)) continue;
    final picked = notes[name];
    out.add(
      CategoryTopCard(
        tableName: name,
        card: card,
        owned: held != null,
        note: picked ?? card?.bestUse.trim() ?? '',
        // A hand-picked reason replaces a flat rate that is not the reason.
        earnLabel: card == null
            ? ''
            : _earnLabel(card, rowId, bonusOnly: picked != null),
      ),
    );
  }
  return out;
}

/// Finds the card a table name means: the exact name first (the API catalog
/// uses the table's names), then the name without its issuer prefix (the
/// demo catalog's "Citi Strata"). Never substring-matches, so "Strata" cannot
/// resolve to Strata Premier.
CreditCard? resolveTableCard(String tableName, List<CreditCard> cards) {
  final issuer = _tableIssuers[tableName];
  bool sameIssuer(CreditCard card) =>
      issuer == null || _key(card.issuer).contains(issuer);
  final exact = _key(tableName);
  for (final card in cards) {
    if (_key(card.name) == exact && sameIssuer(card)) return card;
  }
  final bare = _withoutIssuer(exact);
  for (final card in cards) {
    if (_withoutIssuer(_key(card.name)) == bare && sameIssuer(card)) {
      return card;
    }
  }
  return null;
}

String _earnLabel(CreditCard card, String rowId, {bool bonusOnly = false}) {
  final rates = card.modeledRates;
  if (rates.isEmpty) return '';
  final base = rates['other'] ?? 0;
  String? bestKey;
  var best = 0.0;
  for (final key in _rowRateKeys[rowId] ?? const <String>[]) {
    final rate = rates[key];
    if (rate == null || rate <= best) continue;
    if (key == 'other' && bonusOnly) continue;
    if (key != 'other' && rate <= base) continue;
    best = rate;
    bestKey = key;
  }
  if (bestKey == null) return '';
  final unit = card.rewardsType == 'cash_back' ? '%' : 'x';
  final number = best == best.roundToDouble()
      ? best.toInt().toString()
      : best.toString();
  final label = _rateKeyLabels[bestKey] ?? bestKey.replaceAll('_', ' ');
  return '$number$unit on $label';
}

String _key(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

String _withoutIssuer(String key) {
  for (final prefix in const [
    'americanexpress',
    'amex',
    'chase',
    'citi',
    'capitalone',
    'discover',
  ]) {
    if (key.startsWith(prefix) && key.length > prefix.length) {
      return key.substring(prefix.length);
    }
  }
  return key;
}
