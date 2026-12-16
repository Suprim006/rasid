import 'package:nepali_utils/nepali_utils.dart';

/// Nepal time is fixed +05:45 with no daylight saving.
class NptDate {
  static const offset = Duration(hours: 5, minutes: 45);

  /// UTC instant -> wall clock in Nepal (returned as a UTC-flagged DateTime).
  static DateTime toLocal(DateTime utc) => utc.toUtc().add(offset);

  static String localDateOf(DateTime utc) => formatDay(toLocal(utc));

  /// Nepal wall-clock fields -> UTC instant.
  static DateTime toUtc(
    int y,
    int m,
    int d, [
    int h = 0,
    int min = 0,
    int s = 0,
  ]) => DateTime.utc(y, m, d, h, min, s).subtract(offset);

  static String formatDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime parseDay(String ymd) {
    final p = ymd.split('-');
    return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String monthName(int month) => _monthNames[month - 1];

enum PeriodKind { week, month, quarter, year, custom }

/// A run of local days: weeks run Sunday to Saturday, months are calendar months, a quarter is
/// three calendar months ending with the chosen one, a year is a calendar year, and a custom
/// period is any run of days the user picked.
class Period {
  const Period(this.kind, this.startLocal, this.endLocalExclusive);

  factory Period.containing(PeriodKind kind, String localDate) {
    final d = NptDate.parseDay(localDate);
    switch (kind) {
      case PeriodKind.month:
        return Period(
          kind,
          DateTime.utc(d.year, d.month),
          DateTime.utc(d.year, d.month + 1),
        );
      case PeriodKind.quarter:
        return Period(
          kind,
          DateTime.utc(d.year, d.month - 2),
          DateTime.utc(d.year, d.month + 1),
        );
      case PeriodKind.year:
        return Period(kind, DateTime.utc(d.year), DateTime.utc(d.year + 1));
      case PeriodKind.week:
        final start = d.subtract(Duration(days: d.weekday % 7));
        return Period(kind, start, start.add(const Duration(days: 7)));
      case PeriodKind.custom:
        throw ArgumentError('A custom period needs a first and a last day');
    }
  }

  /// [first] to [last], both included.
  factory Period.custom(DateTime first, DateTime last) =>
      Period(PeriodKind.custom, first, last.add(const Duration(days: 1)));

  final PeriodKind kind;
  final DateTime startLocal, endLocalExclusive;

  int get dayCount => endLocalExclusive.difference(startLocal).inDays;

  bool contains(String localDate) =>
      localDate.compareTo(NptDate.formatDay(startLocal)) >= 0 &&
      localDate.compareTo(NptDate.formatDay(endLocalExclusive)) < 0;

  /// The window of the same size right before this one (a custom period keeps its day count).
  Period previous() => _shifted(-1);

  /// The window of the same size right after this one.
  Period next() => _shifted(1);

  Period _shifted(int n) {
    final y = startLocal.year, m = startLocal.month;
    switch (kind) {
      case PeriodKind.month:
        return Period(kind, DateTime.utc(y, m + n), DateTime.utc(y, m + n + 1));
      case PeriodKind.quarter:
        return Period(
          kind,
          DateTime.utc(y, m + 3 * n),
          DateTime.utc(y, m + 3 * n + 3),
        );
      case PeriodKind.year:
        return Period(kind, DateTime.utc(y + n), DateTime.utc(y + n + 1));
      case PeriodKind.week:
      case PeriodKind.custom:
        final by = Duration(days: dayCount * n);
        return Period(kind, startLocal.add(by), endLocalExclusive.add(by));
    }
  }
}

/// Bikram Sambat conversion limited to the years we trust (PLAN D7).
class BsDisplay {
  static const minYear = 2070, maxYear = 2083;

  /// `YYYY-MM-DD` in BS for a local AD day, or null outside the trusted range.
  static String? fromAd(DateTime localDay) {
    final bs = DateTime(
      localDay.year,
      localDay.month,
      localDay.day,
    ).toNepaliDateTime();
    if (bs.year < minYear || bs.year > maxYear) return null;
    return '${bs.year}-${bs.month.toString().padLeft(2, '0')}-${bs.day.toString().padLeft(2, '0')}';
  }

  static const _bsMonths = [
    'Baisakh',
    'Jestha',
    'Ashadh',
    'Shrawan',
    'Bhadra',
    'Ashwin',
    'Kartik',
    'Mangsir',
    'Poush',
    'Magh',
    'Falgun',
    'Chaitra',
  ];

  /// `29 Mangsir 2083`, or null outside the trusted years.
  static String? longFromAd(DateTime localDay) {
    final p = fromAd(localDay)?.split('-');
    if (p == null) return null;
    return '${int.parse(p[2])} ${_bsMonths[int.parse(p[1]) - 1]} ${p[0]}';
  }

  /// `Poush 2083`, or `Mangsir - Poush 2083` when the days span two BS months; null when either
  /// end is outside the trusted years.
  static String? monthsLabel(DateTime firstLocalDay, DateTime lastLocalDay) {
    final a = fromAd(firstLocalDay)?.split('-');
    final b = fromAd(lastLocalDay)?.split('-');
    if (a == null || b == null) return null;
    String month(List<String> x) => _bsMonths[int.parse(x[1]) - 1];
    final tail = b[0];
    if (a[0] == b[0] && a[1] == b[1]) return '${month(b)} $tail';
    final head = a[0] == b[0] ? month(a) : '${month(a)} ${a[0]}';
    return '$head - ${month(b)} $tail';
  }

  /// AD day (UTC-flagged, midnight) for a BS date, or null when out of range or not a real day.
  static DateTime? toAd(int y, int m, int d) {
    if (y < minYear || y > maxYear) return null;
    final bs = NepaliDateTime(y, m, d);
    if (bs.year != y || bs.month != m || bs.day != d) return null;
    final ad = bs.toDateTime();
    return DateTime.utc(ad.year, ad.month, ad.day);
  }
}
