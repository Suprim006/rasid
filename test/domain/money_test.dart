import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/money.dart';

void main() {
  group('formatRs', () {
    test('zero, paisa and whole rupees', () {
      expect(formatRs(0), 'Rs 0');
      expect(formatRs(99), 'Rs 0.99');
      expect(formatRs(100), 'Rs 1');
      expect(formatRs(12345), 'Rs 123.45');
      expect(formatRs(150), 'Rs 1.50');
    });
    test('lakh and crore grouping', () {
      expect(formatRs(150000_00), 'Rs 1,50,000');
      expect(formatRs(123456789_00), 'Rs 12,34,56,789');
      expect(formatRs(99900), 'Rs 999');
      expect(formatRs(100000), 'Rs 1,000');
    });
    test('negative', () {
      expect(formatRs(-120000), '-Rs 1,200');
      expect(formatRs(-50), '-Rs 0.50');
    });
    test('compact axis labels have no currency prefix', () {
      expect(formatRs(0, compact: true), '0');
      expect(formatRs(150000_00, compact: true), '1.5L');
      expect(formatRs(25000_00, compact: true), '25K');
      expect(formatRs(999_00, compact: true), '999');
      expect(formatRs(100000, compact: true), '1K');
      expect(formatRs(1000000000, compact: true), '1Cr');
      expect(formatRs(-150000_00, compact: true), '-1.5L');
    });
  });
}
