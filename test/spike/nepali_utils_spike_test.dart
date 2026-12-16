import 'package:flutter_test/flutter_test.dart';
import 'package:nepali_utils/nepali_utils.dart';

void main() {
  test('BS to AD: 2081-01-01 is 2024-04-13', () {
    final ad = NepaliDateTime(2081, 1, 1).toDateTime();
    expect((ad.year, ad.month, ad.day), (2024, 4, 13));
  });

  test('AD to BS: 2019-05-14 is 2076-01-31', () {
    final bs = DateTime(2019, 5, 14).toNepaliDateTime();
    expect((bs.year, bs.month, bs.day), (2076, 1, 31));
  });

  test('lakh grouping of 15000000 paisa', () {
    final text = NepaliNumberFormat.decimalPatternDigits(
      language: Language.english,
      decimalDigits: 0,
    ).format(15000000 ~/ 100);
    expect(text, '1,50,000');
  });
}
