/// Money is int paisa everywhere. These helpers only format.
String _group(int rupees) {
  final s = rupees.toString();
  if (s.length <= 3) return s;
  final head = s.substring(0, s.length - 3);
  final tail = s.substring(s.length - 3);
  final parts = <String>[];
  for (var i = head.length; i > 0; i -= 2) {
    parts.insert(0, head.substring(i - 2 < 0 ? 0 : i - 2, i));
  }
  return '${parts.join(',')},$tail';
}

/// `Rs 1,50,000` (lakh grouping), paisa shown only when non-zero.
/// With [compact]: axis label without prefix (`1.5L`, `25K`, `1Cr`).
String formatRs(int paisa, {bool compact = false}) {
  final neg = paisa < 0;
  final abs = paisa.abs();
  final sign = neg ? '-' : '';
  if (compact) return sign + _compact(abs / 100);
  final rupees = abs ~/ 100;
  final p = abs % 100;
  final frac = p == 0 ? '' : '.${p.toString().padLeft(2, '0')}';
  return '${sign}Rs ${_group(rupees)}$frac';
}

/// [formatRs] in whole rupees (rounded): the form every screen except a bill's own amount uses.
String formatRupees(int paisa) {
  final whole = (paisa.abs() + 50) ~/ 100 * 100;
  return formatRs(paisa < 0 ? -whole : whole);
}

/// `1 bill`, `3 bills`. Pass [many] for irregular plurals.
String plural(int n, String one, {String? many}) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

String _compact(double rupees) {
  String one(double v, String unit) {
    final s = v.toStringAsFixed(1);
    return (s.endsWith('.0') ? s.substring(0, s.length - 2) : s) + unit;
  }

  if (rupees >= 1e7) return one(rupees / 1e7, 'Cr');
  if (rupees >= 1e5) return one(rupees / 1e5, 'L');
  if (rupees >= 1e3) return one(rupees / 1e3, 'K');
  return rupees.round().toString();
}

/// An amount typed by the user (`1,250`, `Rs 99.5`, `0.50`) as paisa; null when it is not a plain
/// non-negative amount with at most two decimals. Integer arithmetic only.
int? parseRupees(String input) {
  final m = RegExp(
    r'^(?:rs\.?|\u0930\u0942|\u0930\u0941)?\s*(\d[\d,]*)(?:\.(\d{1,2}))?$',
    caseSensitive: false,
  ).firstMatch(input.trim());
  final rupees = m == null ? null : int.tryParse(m[1]!.replaceAll(',', ''));
  if (m == null || rupees == null) {
    return null;
  }
  return rupees * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
}
