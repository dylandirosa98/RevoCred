import 'package:flutter_test/flutter_test.dart';
import 'package:revocred_flutter/core/logic/money.dart';

void main() {
  test('whole dollars use commas and a real minus sign', () {
    expect(formatDollars(0), r'$0');
    expect(formatDollars(325), r'$325');
    expect(formatDollars(2516), r'$2,516');
    expect(formatDollars(1234567), r'$1,234,567');
    expect(formatDollars(-325), r'−$325');
    expect(formatDollars(-2516.4), r'−$2,516');
    expect(formatDollars(-0.4), r'$0');
  });

  test('cents are left out of whole amounts', () {
    expect(formatCents(42400), r'$424');
    expect(formatCents(123456), r'$1,234.56');
    expect(formatCents(1295), r'$12.95');
    expect(formatCents(-9505), r'−$95.05');
  });

  test('dates read as people write them', () {
    expect(formatIsoDate('2027-01-02'), 'Jan 2, 2027');
    expect(formatIsoDate('2026-10-25T23:00:00Z'), 'Oct 25, 2026');
    expect(formatIsoDate('soon'), 'soon');
  });
}
