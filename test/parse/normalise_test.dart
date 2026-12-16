import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/parse/normalise.dart';
import 'package:rasid/parse/rows.dart';

void main() {
  String n(String s) => Normaliser.normalise(s).text;

  test('Devanagari digits become ASCII', () {
    expect(n('१,२५०.००'), '1,250.00');
    expect(n('२०८३/०८/२८'), '2083/08/28');
  });

  test('currency tokens collapse to Rs', () {
    expect(n('रु. 1500'), 'Rs 1500');
    expect(n('रू१२'), 'Rs 12');
    expect(n('NPR 40,000.00'), 'Rs 40,000.00');
    expect(n('Rs.1500/-'), 'Rs 1500/-');
    expect(n('₨ 20'), 'Rs 20');
    expect(n('Amount (NPR) 4,000.00'), 'Amount (Rs) 4,000.00');
  });

  test('currency words inside other words are untouched', () {
    expect(n('Parsley Rsvp'), 'Parsley Rsvp');
    expect(n('रुपैयाँ'), 'रुपैयाँ');
  });

  test('digit confusions only inside numeric tokens with 2+ digits', () {
    final r = Normaliser.normalise('Grand Total Rs 1,2O5.00');
    expect(r.text, 'Grand Total Rs 1,205.00');
    expect(r.fixes, 1);
    expect(n('Amount : l500.00'), 'Amount : 1500.00');
    expect(n('Total 12O'), 'Total 120');
    expect(n('Total Sl,B00.00'), 'Total 51,800.00');
    expect(n('S0'), 'S0');
    expect(n('SOB IS BOSS'), 'SOB IS BOSS');
    expect(Normaliser.normalise('Total 120.00').fixes, 0);
  });

  test('ids after a label are never "fixed"', () {
    expect(n('Reference Code : 5B0S1'), 'Reference Code : 5B0S1');
    expect(n('Invoice No 12O5'), 'Invoice No 12O5');
  });

  test('rows carry the fix count', () {
    final rows = Normaliser.rows([
      const Row(0, 'Total l500.00'),
      const Row(1, 'Cash 2000.00'),
    ]);
    expect(rows[0].fixes, 1);
    expect(rows[0].text, 'Total 1500.00');
    expect(rows[1].fixes, 0);
    expect(rows[1].index, 1);
  });
}
