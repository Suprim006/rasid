import 'dates.dart';
import 'enums.dart';
import 'report.dart';

double median(List<num> xs) {
  if (xs.isEmpty) {
    return 0;
  }
  final s = [...xs]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m].toDouble() : (s[m - 1] + s[m]) / 2;
}

/// Median absolute deviation (unscaled).
double mad(List<num> xs) {
  final m = median(xs);
  return median([for (final x in xs) (x - m).abs()]);
}

bool _expense(ReportRow r) => r.direction == Direction.outgoing && !r.isRefund;

/// Ids of period expenses above max(median + 3 x MAD, 3 x median, Rs 2,000) of the same
/// category's [history] (the previous 90 days); needs 5 history records in that category.
Set<int> unusualTxns(List<ReportRow> period, List<ReportRow> history) {
  final byCat = <String, List<int>>{};
  for (final r in history.where(_expense)) {
    byCat.putIfAbsent(r.categoryKey, () => []).add(r.amountPaisa);
  }
  final flagged = <int>{};
  for (final r in period.where(_expense)) {
    final h = byCat[r.categoryKey];
    if (h == null || h.length < 5) {
      continue;
    }
    final med = median(h);
    final bar = [
      med + 3 * mad(h),
      3 * med,
      200000.0,
    ].reduce((a, b) => a > b ? a : b);
    if (r.amountPaisa > bar) {
      flagged.add(r.id);
    }
  }
  return flagged;
}

/// Days in [candidates] whose total is above median + 3 x MAD of the previous 60 days
/// (days without spending count as 0), when at least 14 days of history exist and MAD > 0.
Set<String> spikeDays(
  Map<String, int> dailyTotals, {
  required Iterable<String> candidates,
}) {
  if (dailyTotals.isEmpty) {
    return {};
  }
  final first = NptDate.parseDay(
    dailyTotals.keys.reduce((a, b) => a.compareTo(b) <= 0 ? a : b),
  );
  final spikes = <String>{};
  for (final day in candidates) {
    final d = NptDate.parseDay(day);
    final span = d.difference(first).inDays;
    final length = span < 60 ? span : 60;
    if (length < 14) {
      continue;
    }
    final values = [
      for (var i = 1; i <= length; i++)
        dailyTotals[NptDate.formatDay(d.subtract(Duration(days: i)))] ?? 0,
    ];
    final spread = mad(values);
    if (spread == 0) {
      continue;
    }
    if ((dailyTotals[day] ?? 0) > median(values) + 3 * spread) {
      spikes.add(day);
    }
  }
  return spikes;
}
