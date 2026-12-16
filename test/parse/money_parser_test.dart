import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/parse/money_parser.dart';
import 'package:rasid/parse/normalise.dart';
import 'package:rasid/parse/rows.dart';

List<MoneyHit> hits(String raw) =>
    MoneyParser.parseAll(Normaliser.rows([Row(0, raw)]).first);

List<int> paisa(String raw) => hits(raw).map((h) => h.paisa).toList();

void main() {
  test('amount forms', () {
    expect(paisa('1,50,000.00'), [15000000]);
    expect(paisa('150,000'), [15000000]);
    expect(paisa('150000'), [15000000]);
    expect(paisa('Rs1500/-'), [150000]);
    expect(paisa('1500.5'), [150050]);
    expect(paisa('(1,200.00)'), [-120000]);
    expect(paisa('-1,200'), [-120000]);
    expect(paisa('Total: 1,250.00'), [125000]);
    expect(paisa('Rs. 1,2O5.00'), [120500]);
    expect(paisa('Amount : l500.00'), [150000]);
    expect(paisa('रु १,२५०.००'), [125000]);
    expect(paisa('12,34,567'), [123456700]);
    expect(paisa('1,000,000'), [100000000]);
    expect(paisa('ADVANCE -0.3500'), [-35]);
    expect(paisa('797.0000'), [79700]);
    expect(paisa('2025-04-11 06:17 PM'), []);
    expect(paisa('9812345678'), []);
    expect(paisa('VAT 13% 143.81'), [14381]);
    expect(paisa('Rs 0'), [0]);
    expect(paisa('16/05/2016 10:22:37 AM'), []);
    expect(paisa('NPR 40,000.00 Charge Amount: NPR 9.04'), [4000000, 904]);
    expect(paisa('Rs 100.0'), [10000]);
    expect(paisa('1,234.567'), [123457]);
    expect(paisa('Total 1,250.'), [125000]);
    expect(paisa('USD 12.99'), [1299]);
    expect(paisa('Sub Total (200.00) discount'), [-20000]);
    expect(paisa('Milk 2 x 120.00 240.00'), [200, 12000, 24000]);
  });

  test('flags', () {
    expect(hits('Rs1500/-').single.hasCurrency, isTrue);
    expect(hits('Total 1500').single.hasCurrency, isFalse);
    expect(hits('Total 1500.00').single.hasDecimal, isTrue);
    expect(hits('Rs. 1,2O5.00').single.fixed, isTrue);
    expect(hits('Rs 1,205.00').single.fixed, isFalse);
  });

  test('lakh and western grouping are fine, anything else is odd', () {
    for (final ok in [
      '1,50,000.00',
      '150,000.00',
      '12,34,567',
      '1,500',
      '12,500',
      '1,000,000',
      '1,00,00,000.00',
    ]) {
      expect(hits(ok).single.oddGrouping, isFalse, reason: ok);
    }
    for (final bad in [
      '15,00,00.00',
      '1,0000',
      '12,34,56',
      '1,50,00',
      '100,00,000.00',
      '100,00,000',
    ]) {
      expect(hits(bad).single.oddGrouping, isTrue, reason: bad);
    }
    expect(paisa('15,00,00.00'), [15000000]);
  });

  test('foreign currency codes', () {
    String? fc(String s) =>
        MoneyParser.foreignCurrency(Normaliser.rows([Row(0, s)]).first);
    expect(fc('USD 12.99'), 'USD');
    expect(fc('Total INR 500'), 'INR');
    expect(fc('\$9.99'), 'USD');
    expect(fc('Rs 5'), isNull);
    expect(fc('Inrush 5'), isNull);
  });
}
