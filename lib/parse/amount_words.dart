const _units = {
  'zero': 0,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
};
const _tens = {
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'seventy': 70,
  'eighty': 80,
  'ninety': 90,
};
const _scales = {
  'thousand': 1000,
  'lakh': 100000,
  'lakhs': 100000,
  'million': 1000000,
  'crore': 10000000,
  'crores': 10000000,
};
const _ignored = {'and', 'only', 'npr', 'rs'};
const _paisaWords = {'paisa', 'paise', 'paisas'};

/// Paisa for a bank's "Amount In Words" line (`One Hundred Thirty Rupees Only`), or null when
/// any word is not a number word: a misread word must never become a different amount.
int? parseAmountWords(String text) {
  final words = text
      .toLowerCase()
      .replaceAll('-', ' ')
      .split(RegExp(r'[^a-z]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  var rupees = 0;
  var paisa = 0;
  var chunk = 0;
  var current = 0;
  var lastScale = 1 << 40;
  var sawNumber = false;
  var inPaisa = false;

  int flush() {
    final v = chunk + current;
    chunk = 0;
    current = 0;
    lastScale = 1 << 40;
    return v;
  }

  for (final w in words) {
    final unit = _units[w];
    final ten = _tens[w];
    final scale = _scales[w];
    if (_paisaWords.contains(w)) {
      paisa += flush();
      inPaisa = true;
    } else if (w.startsWith('rupee')) {
      rupees += flush();
    } else if (_ignored.contains(w)) {
      continue;
    } else if (unit != null) {
      final r = current % 100;
      if (r != 0 && !(r >= 20 && r % 10 == 0 && unit < 10)) return null;
      current += unit;
      sawNumber = true;
    } else if (ten != null) {
      if (current % 100 != 0) return null;
      current += ten;
      sawNumber = true;
    } else if (w == 'hundred') {
      if (current < 1 || current > 9) return null;
      current *= 100;
    } else if (scale != null) {
      if (current == 0 || scale >= lastScale) return null;
      chunk += current * scale;
      current = 0;
      lastScale = scale;
    } else {
      return null;
    }
  }
  if (!sawNumber) return null;
  final rest = flush();
  return inPaisa ? rupees * 100 + paisa + rest : (rupees + rest) * 100 + paisa;
}
