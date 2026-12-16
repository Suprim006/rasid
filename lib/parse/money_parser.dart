import 'rows.dart';

class MoneyHit {
  const MoneyHit({
    required this.paisa,
    required this.start,
    required this.end,
    required this.hasCurrency,
    required this.hasDecimal,
    required this.oddGrouping,
    required this.fixed,
  });
  final int paisa;
  final int start, end;
  final bool hasCurrency, hasDecimal, oddGrouping;

  /// The row had an OCR digit confusion repaired.
  final bool fixed;
}

/// Finds amounts in a normalised row. Dates, times, percentages, phone-length
/// numbers and ids glued to letters are not amounts.
class MoneyParser {
  static final _num = RegExp(r'\d[\d,]*(?:\.\d+)?');
  static final _digit = RegExp(r'\d');
  static final _alpha = RegExp(r'[A-Za-z]');
  static final _foreign = RegExp(
    r'(?<![A-Za-z])(USD|INR|EUR|GBP|AUD|CNY|AED)(?![A-Za-z])',
  );

  static bool _isDigit(String c) => c.isNotEmpty && _digit.hasMatch(c);

  static List<MoneyHit> parseAll(Row row) {
    final t = row.text;
    final hits = <MoneyHit>[];
    for (final m in _num.allMatches(t)) {
      var tok = m.group(0)!;
      final s = m.start;
      while (tok.endsWith(',')) {
        tok = tok.substring(0, tok.length - 1);
      }
      var e = s + tok.length;
      final prev = s > 0 ? t[s - 1] : '';
      final next = e < t.length ? t[e] : '';
      final next2 = e + 1 < t.length ? t[e + 1] : '';
      if (':/.-'.contains(prev) &&
          prev.isNotEmpty &&
          s >= 2 &&
          _isDigit(t[s - 2])) {
        continue;
      }
      if (_alpha.hasMatch(prev) || _alpha.hasMatch(next) || next == '%') {
        continue;
      }
      if (':/-.'.contains(next) && next.isNotEmpty && _isDigit(next2)) continue;
      final dot = tok.indexOf('.');
      final intPart = dot < 0 ? tok : tok.substring(0, dot);
      final frac = dot < 0 ? '' : tok.substring(dot + 1);
      final intDigits = intPart.replaceAll(',', '');
      if (intDigits.length > 9) continue;

      var j = s - 1;
      while (j >= 0 && t[j] == ' ') {
        j--;
      }
      var hasCurrency = false;
      var negative = false;
      var k = j;
      if (k >= 1 && t.substring(k - 1, k + 1) == 'Rs') {
        hasCurrency = true;
        k -= 2;
        while (k >= 0 && t[k] == ' ') {
          k--;
        }
      }
      if (k >= 0 &&
          t[k] == '-' &&
          (k == 0 || !RegExp(r'[A-Za-z0-9]').hasMatch(t[k - 1]))) {
        negative = true;
      }
      var rest = e;
      final tail = RegExp(r'^\s*/-').firstMatch(t.substring(e));
      if (tail != null) {
        hasCurrency = true;
        rest = e + tail.end;
      }
      if (j >= 0 && t[j] == '(' && !hasCurrency) {
        final close = RegExp(r'^\s*\)').hasMatch(t.substring(rest));
        if (close) negative = true;
      }
      e = rest;

      var paisa = int.parse(intDigits) * 100;
      if (frac.isNotEmpty) {
        final two = frac.padRight(2, '0').substring(0, 2);
        paisa += int.parse(two);
        if (frac.length > 2 && int.parse(frac[2]) >= 5) paisa += 1;
      }
      hits.add(
        MoneyHit(
          paisa: negative ? -paisa : paisa,
          start: s,
          end: e,
          hasCurrency: hasCurrency,
          hasDecimal: dot >= 0,
          oddGrouping: !_groupingOk(intPart),
          fixed: row.fixes > 0,
        ),
      );
    }
    return hits;
  }

  static bool _groupingOk(String intPart) {
    final g = intPart.split(',');
    if (g.length == 1) return true;
    final first = g.first.length;
    final rest = g.sublist(1);
    final western =
        first >= 1 && first <= 3 && rest.every((x) => x.length == 3);
    final lakh =
        first >= 1 &&
        first <= 2 &&
        rest.last.length == 3 &&
        rest.sublist(0, rest.length - 1).every((x) => x.length == 2);
    return western || lakh;
  }

  /// ISO code of a non-rupee currency written on the row, else null.
  static String? foreignCurrency(Row row) {
    final m = _foreign.firstMatch(row.text);
    if (m != null) return m.group(1);
    final t = row.text;
    if (t.contains(r'$')) return 'USD';
    if (t.contains('\u20AC')) return 'EUR';
    if (t.contains('\u20B9')) return 'INR';
    if (t.contains('\u00A3')) return 'GBP';
    return null;
  }
}
