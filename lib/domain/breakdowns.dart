import 'dates.dart';

/// How often one shop or person is visited: bills per week for the last weeks, and the usual gap.
class Visits {
  const Visits(this.weekly, this.everyDays);

  /// Oldest week first; the last one is the week of "today" (weeks run Sunday to Saturday).
  final List<int> weekly;

  /// Median number of days between two days with a bill.
  final int everyDays;

  String get insight =>
      everyDays <= 1 ? 'Usually every day' : 'Usually every $everyDays days';
}

/// Null below four bills: three gaps are the least that say anything about a habit.
Visits? visits(List<String> localDays, String today, {int weeks = 12}) {
  if (localDays.length < 4) return null;
  final now = NptDate.parseDay(today);
  final weekStart = now.subtract(Duration(days: now.weekday % 7));
  final first = weekStart.subtract(Duration(days: 7 * (weeks - 1)));
  final counts = List.filled(weeks, 0);
  for (final s in localDays) {
    final d = NptDate.parseDay(s);
    if (d.isBefore(first) ||
        !d.isBefore(weekStart.add(const Duration(days: 7)))) {
      continue;
    }
    counts[d.difference(first).inDays ~/ 7]++;
  }
  final days = {for (final s in localDays) NptDate.parseDay(s)}.toList()
    ..sort();
  if (days.length < 2) return Visits(counts, 1);
  final gaps = [
    for (var i = 1; i < days.length; i++)
      days[i].difference(days[i - 1]).inDays,
  ]..sort();
  final mid = gaps.length ~/ 2;
  final median = gaps.length.isOdd
      ? gaps[mid]
      : ((gaps[mid - 1] + gaps[mid]) / 2).round();
  return Visits(counts, median);
}

class MonthSpend {
  const MonthSpend(this.label, this.paisa, {required this.current});
  final String label;
  final int paisa;
  final bool current;
}

/// Spending per calendar month for the [months] months ending with the month of [today];
/// [bills] are (local date, paisa) with refunds already negative.
List<MonthSpend> monthlySpend(
  List<(String, int)> bills,
  String today, {
  int months = 6,
}) {
  final now = NptDate.parseDay(today);
  final totals = <int, int>{};
  for (final (day, paisa) in bills) {
    final d = NptDate.parseDay(day);
    final back = (now.year - d.year) * 12 + now.month - d.month;
    if (back >= 0 && back < months) {
      totals.update(back, (v) => v + paisa, ifAbsent: () => paisa);
    }
  }
  return [
    for (var back = months - 1; back >= 0; back--)
      MonthSpend(
        monthName(DateTime.utc(now.year, now.month - back).month)
            .substring(0, 3),
        totals[back] ?? 0,
        current: back == 0,
      ),
  ];
}

/// Sums [pairs] by key, biggest first (ties by key, so the order is stable).
List<(String, int)> rankedSums(Iterable<(String, int)> pairs) {
  final sums = <String, int>{};
  for (final (key, paisa) in pairs) {
    sums.update(key, (v) => v + paisa, ifAbsent: () => paisa);
  }
  return sums.entries.map((e) => (e.key, e.value)).toList()..sort(
    (a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1),
  );
}
