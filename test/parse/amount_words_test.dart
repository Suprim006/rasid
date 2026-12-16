import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/parse/amount_words.dart';

void main() {
  test('rupee amounts in English words, Nepali and western scales', () {
    const cases = {
      'One Hundred Thirty Rupees Only': 13000,
      'Two Hundred Forty Five Rupees Only': 24500,
      'Twenty-five Rupees Only': 2500,
      'Seven Rupees': 700,
      'One Thousand Rupees Only': 100000,
      'Twelve Thousand Three Hundred Rupees Only': 1230000,
      'One Lakh Twenty Thousand Rupees Only': 12000000,
      'Two Crore Rupees Only': 2000000000,
      'One Hundred and Five Rupees and Fifty Paisa Only': 10550,
      'Zero Rupees Only': 0,
      'one hundred thirty rupees only': 13000,
    };
    for (final e in cases.entries) {
      expect(parseAmountWords(e.key), e.value, reason: e.key);
    }
  });

  test('anything unreadable is null, never a guess', () {
    for (final s in [
      '',
      'Rupees Only',
      'One Hundrad Thirty Rupees Only',
      'F0rty F1ve Rupees',
      'Thirty Hundred',
      'Rupees',
      '130.00',
    ]) {
      expect(parseAmountWords(s), isNull, reason: s);
    }
  });
}
