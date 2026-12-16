import 'rows.dart';

class NormalisedText {
  const NormalisedText(this.text, this.fixes);
  final String text;
  final int fixes;
}

/// Devanagari digits, currency tokens and OCR digit confusions (PLAN 9.1).
/// Dart has no built-in Unicode NFC and no package is allowed for it, so
/// composition is left to ML Kit's output.
class Normaliser {
  static final _currency = RegExp(
    r'(?<![A-Za-z])(?:Rs\.?|RS|NPR|\u20A8|\u0930\u0941\.?|\u0930\u0942)(?![A-Za-z\u0900-\u0963])',
  );
  static final _numericToken = RegExp(
    r'(?<![A-Za-z0-9_])[0-9OolIS|B,.]{2,}(?![A-Za-z0-9_])',
  );
  static final _idLabel = RegExp(
    r'(ref\w*|txn|\bid|code|\bno\.?|number|control|phone|mobile|\btel|subscriber|consumer|\bsc|user\w*)[^A-Za-z0-9]*$',
    caseSensitive: false,
  );
  static const _confusions = {
    'O': '0',
    'o': '0',
    'l': '1',
    'I': '1',
    '|': '1',
    'S': '5',
    'B': '8',
  };

  static NormalisedText normalise(String input) {
    final ascii = StringBuffer();
    for (final c in input.runes) {
      ascii.writeCharCode(c >= 0x0966 && c <= 0x096F ? c - 0x0966 + 0x30 : c);
    }
    var t = ascii.toString().replaceAll(_currency, 'Rs');
    t = t.replaceAllMapped(RegExp(r'Rs[ \t]*(?=\d)'), (_) => 'Rs ');
    var fixes = 0;
    t = t.replaceAllMapped(_numericToken, (m) {
      final tok = m.group(0)!;
      if (RegExp(r'[0-9]').allMatches(tok).length < 2) return tok;
      final fixed = tok.split('').map((c) => _confusions[c] ?? c).join();
      if (fixed == tok) return tok;
      final before = t.substring(m.start < 30 ? 0 : m.start - 30, m.start);
      if (_idLabel.hasMatch(before)) return tok;
      fixes++;
      return fixed;
    });
    return NormalisedText(t, fixes);
  }

  static List<Row> rows(List<Row> raw) => [
    for (final r in raw)
      () {
        final n = normalise(r.text);
        return Row(
          r.index,
          n.text,
          fixes: n.fixes,
          label: r.label,
          value: r.value,
        );
      }(),
  ];
}
