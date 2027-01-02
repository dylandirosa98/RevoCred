/// "$95" becomes "$95 a year"; "$0" becomes "No annual fee".
String annualFeeLabel(String annualFee) =>
    annualFee.trim() == r'$0' || annualFee.trim().isEmpty
    ? 'No annual fee'
    : '$annualFee a year';

/// How a reward category reads on a form.
String rewardRateLabel(String category) => switch (category) {
  'other' => 'Everything else',
  _ when category.isEmpty => category,
  _ => '${category[0].toUpperCase()}${category.substring(1)}'.replaceAll(
    '_',
    ' ',
  ),
};

/// Matches the API: each rate is 0 to 20 and the everything-else rate is at
/// least 1. Returns what to fix, or null.
String? rewardRateError(String category, String text) {
  final rate = double.tryParse(text.trim());
  if (rate == null) return 'Enter a number, like 1 or 1.5.';
  if (rate < 0 || rate > 20) return 'Use a rate from 0 to 20.';
  if (category == 'other' && rate < 1) return 'This rate is at least 1.';
  return null;
}

/// Matches the API's limit for a yearly fee, in dollars.
const maxAnnualFee = 10000;
String? annualFeeError(String text) =>
    (int.tryParse(text.trim()) ?? 0) > maxAnnualFee
    ? r'Enter a yearly fee up to $10,000.'
    : null;
