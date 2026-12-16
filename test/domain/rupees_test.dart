import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/money.dart';

void main() {
  test('typed amounts become paisa', () {
    expect(parseRupees('1250'), 125000);
    expect(parseRupees('1,250'), 125000);
    expect(parseRupees('1,50,000.00'), 15000000);
    expect(parseRupees('Rs 99.5'), 9950);
    expect(parseRupees('rs.0.50'), 50);
    expect(parseRupees('  75.25 '), 7525);
    expect(parseRupees('\u0930\u0942 300'), 30000);
    expect(parseRupees('0'), 0);
  });

  test('anything else is refused', () {
    for (final bad in [
      '',
      'abc',
      '-5',
      '12.345',
      '1.2.3',
      'Rs',
      '12 000',
      '1e5',
      '.5',
    ]) {
      expect(parseRupees(bad), isNull, reason: bad);
    }
  });
}
