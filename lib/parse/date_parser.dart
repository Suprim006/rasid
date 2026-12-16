import '../domain/dates.dart';
import '../domain/enums.dart';
import 'rows.dart';

class DateHit {
  const DateHit({
    required this.source,
    required this.evidenceRow,
    this.utc,
    this.bsText,
    this.ambiguous = false,
    this.bsOutOfRange = false,
    this.hasTime = false,
  });

  /// Null when the date is BS outside 2070-2083 (never guessed).
  final DateTime? utc;
  final DateSource source;
  final String? bsText;
  final bool ambiguous, bsOutOfRange, hasTime;
  final int evidenceRow;
}

class _Cand {
  _Cand(this.start, this.end, this.y, this.m, this.d, {this.ambiguous = false});
  final int start, end, y, m, d;
  final bool ambiguous;
}

/// Reads AD and BS dates in every form listed in PLAN 9.1. Year >= 2070 is BS.
class DateParser {
  static final _ymd = RegExp(
    r'(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)',
  );
  static final _dmy = RegExp(
    r'(?<![\d.])(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})(?!\d)',
  );
  static final _dMonY = RegExp(
    r'(?<!\d)(\d{1,2})[-\s]+([A-Za-z]{3,9})\.?[-,\s]*(\d{4}|\d{2})(?!\d)',
  );
  static final _monDY = RegExp(
    r'([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})(?!\d)',
  );
  static final _time = RegExp(
    r'(?<![\d:])(\d{1,2}):(\d{2})(?::(\d{2}))?(?!\d)\s*([AaPp][Mm])?',
  );
  static final _timeNoColon = RegExp(
    r'(?<!\d)(\d{1,2})\s(\d{2})\s*([AaPp][Mm])',
  );
  static final _dateLabel = RegExp(
    r'(?<!due\s)(?<!bill\s)(?<!expiry\s)(?<!valid\s)\bdate\b|date/time|transfer time',
    caseSensitive: false,
  );
  static final _notPaymentDate = RegExp(
    r'due\s+date|expiry|valid\s+(till|until|upto)',
    caseSensitive: false,
  );
  static final _timeRow = RegExp(
    r'^\s*(?:transfer\s+)?time\b',
    caseSensitive: false,
  );
  static const _months = [
    'january',
    'february',
    'march',
    'april',
    'may',
    'june',
    'july',
    'august',
    'september',
    'october',
    'november',
    'december',
  ];

  static int? _month(String word) {
    final w = word.toLowerCase();
    if (w.length < 3) return null;
    for (var i = 0; i < 12; i++) {
      if (_months[i].startsWith(w) || (i == 8 && w == 'sept')) return i + 1;
    }
    return null;
  }

  static DateHit? parse(List<Row> rows) {
    for (final r in rows) {
      if (!_dateLabel.hasMatch(r.text) || _notPaymentDate.hasMatch(r.text)) {
        continue;
      }
      final h = _fromRow(r, rows);
      if (h != null) return h;
    }
    for (final r in rows) {
      if (_notPaymentDate.hasMatch(r.text)) continue;
      final h = _fromRow(r, rows);
      if (h != null) return h;
    }
    return null;
  }

  static _Cand? _candidate(String t) {
    final found = <_Cand>[];
    for (final m in _ymd.allMatches(t)) {
      found.add(
        _Cand(
          m.start,
          m.end,
          int.parse(m[1]!),
          int.parse(m[2]!),
          int.parse(m[3]!),
        ),
      );
    }
    for (final m in _dmy.allMatches(t)) {
      final a = int.parse(m[1]!), b = int.parse(m[2]!);
      final dayFirst = a > 12 || b <= 12;
      found.add(
        _Cand(
          m.start,
          m.end,
          int.parse(m[3]!),
          dayFirst ? b : a,
          dayFirst ? a : b,
          ambiguous: a <= 12 && b <= 12 && a != b,
        ),
      );
    }
    for (final m in _dMonY.allMatches(t)) {
      final mon = _month(m[2]!);
      if (mon == null) continue;
      final y = int.parse(m[3]!);
      found.add(
        _Cand(m.start, m.end, y < 100 ? 2000 + y : y, mon, int.parse(m[1]!)),
      );
    }
    for (final m in _monDY.allMatches(t)) {
      final mon = _month(m[1]!);
      if (mon == null) continue;
      found.add(_Cand(m.start, m.end, int.parse(m[3]!), mon, int.parse(m[2]!)));
    }
    if (found.isEmpty) return null;
    found.sort((a, b) => a.start.compareTo(b.start));
    return found.first;
  }

  static DateHit? _fromRow(Row row, List<Row> all) {
    final c = _candidate(row.text);
    if (c == null) return null;
    final time =
        _timeIn(row.text.replaceRange(c.start, c.end, ' ')) ??
        _timeFromTimeRow(all);

    if (c.y >= 2070) {
      final bsText =
          '${c.y}-${c.m.toString().padLeft(2, '0')}-${c.d.toString().padLeft(2, '0')}';
      final ad = BsDisplay.toAd(c.y, c.m, c.d);
      if (c.y > 2100) return null;
      if (ad == null) {
        return DateHit(
          source: DateSource.parsedBs,
          evidenceRow: row.index,
          bsText: bsText,
          bsOutOfRange: true,
        );
      }
      return _hit(
        ad.year,
        ad.month,
        ad.day,
        time,
        DateSource.parsedBs,
        row.index,
        bsText: bsText,
      );
    }
    if (c.y < 2000) return null;
    final probe = DateTime.utc(c.y, c.m, c.d);
    if (probe.year != c.y || probe.month != c.m || probe.day != c.d) {
      return null;
    }
    return _hit(
      c.y,
      c.m,
      c.d,
      time,
      DateSource.parsedAd,
      row.index,
      ambiguous: c.ambiguous,
    );
  }

  static DateHit _hit(
    int y,
    int m,
    int d,
    (int, int, int)? time,
    DateSource source,
    int row, {
    String? bsText,
    bool ambiguous = false,
  }) {
    final (h, mi, s) = time ?? (0, 0, 0);
    return DateHit(
      utc: NptDate.toUtc(y, m, d, h, mi, s),
      source: source,
      evidenceRow: row,
      bsText: bsText,
      ambiguous: ambiguous,
      hasTime: time != null,
    );
  }

  static (int, int, int)? _timeFromTimeRow(List<Row> rows) {
    for (final r in rows) {
      if (_timeRow.hasMatch(r.text)) {
        final t = _timeIn(r.text);
        if (t != null) return t;
      }
    }
    return null;
  }

  static (int, int, int)? _timeIn(String t) {
    int? h, mi, s;
    String? ap;
    final m = _time.firstMatch(t);
    if (m != null) {
      h = int.parse(m[1]!);
      mi = int.parse(m[2]!);
      s = m[3] == null ? 0 : int.parse(m[3]!);
      ap = m[4];
    } else {
      final n = _timeNoColon.firstMatch(t);
      if (n == null) return null;
      h = int.parse(n[1]!);
      mi = int.parse(n[2]!);
      s = 0;
      ap = n[3];
    }
    if (mi > 59 || s > 59) return null;
    if (ap != null) {
      if (h < 1 || h > 12) return null;
      final pm = ap.toLowerCase() == 'pm';
      h = (h % 12) + (pm ? 12 : 0);
    } else if (h > 23) {
      return null;
    }
    return (h, mi, s);
  }
}
