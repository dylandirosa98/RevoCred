/// Whole dollars the way the app writes them: "$2,516", "−$325".
String formatDollars(num value) {
  final rounded = value.round();
  final sign = rounded < 0 ? '−' : '';
  return '$sign\$${groupThousands(rounded.abs().toString())}';
}

/// Dollars and cents, without ".00" on whole amounts: "$84", "−$12.50".
String formatCents(int cents) {
  final sign = cents < 0 ? '−' : '';
  final whole = groupThousands((cents.abs() ~/ 100).toString());
  final rest = cents.abs() % 100;
  return rest == 0
      ? '$sign\$$whole'
      : '$sign\$$whole.${rest.toString().padLeft(2, '0')}';
}

/// Puts commas between each group of three digits.
String groupThousands(String digits) => digits.replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (match) => '${match.group(1)},',
);

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// An ISO date ("2027-01-02") as people write it: "Jan 2, 2027". Anything
/// else comes back unchanged.
String formatIsoDate(String value) {
  final date = DateTime.tryParse(value.trim());
  if (date == null) return value.trim();
  return '${_months[date.month - 1]} ${date.day}, ${date.year}';
}
