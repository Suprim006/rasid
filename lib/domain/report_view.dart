import 'dates.dart';
import 'insights.dart';
import 'outliers.dart';
import 'report.dart';
import 'summary.dart';

export 'dates.dart' show monthName;
export 'insights.dart' show MonthTotal;

/// Everything the report screen draws for one period, computed from plain rows.
class ReportView {
  const ReportView({
    required this.period,
    required this.previousPeriod,
    required this.model,
    required this.previous,
    required this.summary,
    required this.comparedWith,
    required this.changePercent,
    required this.unusualIds,
    required this.spikeDays,
    required this.current,
    required this.before,
    required this.months,
    required this.insights,
  });

  final Period period, previousPeriod;

  /// [previous] covers the same number of days as [period] has had when it is still running, so
  /// a half month is never compared with a whole one.
  final ReportModel model, previous;
  final List<String> summary;

  /// What the chip compares with: `November`, `1-13 Nov` while the month runs, `the week
  /// before`, `same days last week`.
  final String comparedWith;

  /// Spending change against the previous period; null when that period has < 5 counted records.
  final int? changePercent;

  /// Biggest-transaction ids flagged "Unusual", and local days flagged as spikes.
  final Set<int> unusualIds;
  final Set<String> spikeDays;

  /// Week: spend per day (Sunday first). Month: cumulative spend per day, up to today when the
  /// month is still running. [before] has the same shape for the previous period.
  final List<int> current, before;

  /// The last six months ending at this one (twelve for a year); empty in the week view.
  final List<MonthTotal> months;

  /// Every chart's data and one-line takeaway, each null when its data is too thin.
  final ReportInsights insights;

  /// Local date of day [index] (0-based) of [period].
  String dayOf(int index) =>
      NptDate.formatDay(period.startLocal.add(Duration(days: index)));

  bool get isEmpty => model.countedRecords == 0 && previous.countedRecords == 0;
}

/// `December 2026`, `Oct - Dec 2026`, `2026`, or `13 Dec - 19 Dec 2026` for a run of days.
String periodLabel(Period p) {
  final last = p.endLocalExclusive.subtract(const Duration(days: 1));
  String month(DateTime d) => monthName(d.month).substring(0, 3);
  String short(DateTime d) => '${d.day} ${month(d)}';
  switch (p.kind) {
    case PeriodKind.month:
      return '${monthName(p.startLocal.month)} ${p.startLocal.year}';
    case PeriodKind.year:
      return '${p.startLocal.year}';
    case PeriodKind.quarter:
      final from = p.startLocal.year == last.year
          ? month(p.startLocal)
          : '${month(p.startLocal)} ${p.startLocal.year}';
      return '$from - ${month(last)} ${last.year}';
    case PeriodKind.week:
    case PeriodKind.custom:
      final from = p.startLocal.year == last.year
          ? short(p.startLocal)
          : '${short(p.startLocal)} ${p.startLocal.year}';
      return '$from - ${short(last)} ${last.year}';
  }
}

/// [rows] must reach back at least six months before [period] (counted rows only).
/// [today] is a local date; a period that has not ended stops its lines there.
ReportView buildReportView(
  List<ReportRow> rows,
  Period period, {
  required String today,
  required Map<String, String> categoryNames,
}) {
  final c = PeriodContext(period, today: today);
  final prevPeriod = c.previous;
  final model = buildReport(rows, period, pendingCount: 0, pendingPaisa: 0);
  final prevFull = buildReport(
    rows,
    prevPeriod,
    pendingCount: 0,
    pendingPaisa: 0,
  );
  final running = c.running;
  final prev = running
      ? buildReport(rows, c.compare, pendingCount: 0, pendingPaisa: 0)
      : prevFull;
  final month = period.kind == PeriodKind.month;
  final week = period.kind == PeriodKind.week;
  final last = c.compare.endLocalExclusive.subtract(const Duration(days: 1));

  final change = prev.countedRecords >= 5 && prev.expensePaisa > 0
      ? ((model.expensePaisa - prev.expensePaisa) * 100 / prev.expensePaisa)
            .round()
      : null;

  final everything = Period(
    PeriodKind.month,
    DateTime.utc(2000),
    period.endLocalExclusive,
  );
  final dailyTotals = buildReport(
    rows,
    everything,
    pendingCount: 0,
    pendingPaisa: 0,
  ).byDay;
  final spikes = spikeDays(
    dailyTotals,
    candidates: [
      for (final d in dailyTotals.keys)
        if (period.contains(d)) d,
    ],
  );
  final history = Period(
    period.kind,
    period.startLocal.subtract(const Duration(days: 90)),
    period.startLocal,
  );
  final unusual = unusualTxns(
    [
      for (final r in rows)
        if (period.contains(r.localDate)) r,
    ],
    [
      for (final r in rows)
        if (history.contains(r.localDate)) r,
    ],
  );

  final before = c.words.before;
  final lines = SummaryWriter(categoryNames: categoryNames).lines(
    model,
    prev,
    prevLabel: month || week
        ? (running
              ? 'the same days last ${month ? 'month' : 'week'}'
              : 'the ${month ? 'month' : 'week'} before')
        : before,
  );
  return ReportView(
    period: period,
    previousPeriod: prevPeriod,
    model: model,
    previous: prev,
    summary: lines,
    comparedWith: month
        ? (running
              ? '${prevPeriod.startLocal.day}-${last.day} ${monthName(last.month).substring(0, 3)}'
              : monthName(prevPeriod.startLocal.month))
        : week
        ? (running ? 'same days last week' : 'the week before')
        : before,
    changePercent: change,
    unusualIds: unusual,
    spikeDays: spikes,
    current: _series(model.byDay, period, today),
    before: _series(prevFull.byDay, prevPeriod, null),
    months: monthTotals(rows, c),
    insights: buildInsights(
      rows,
      c,
      categoryName: (k) => categoryNames[k] ?? k,
      spikeDays: spikes,
      unusualIds: unusual,
    ),
  );
}

List<int> _series(Map<String, int> byDay, Period p, String? today) {
  final days = [
    for (var i = 0; i < p.dayCount; i++)
      byDay[NptDate.formatDay(p.startLocal.add(Duration(days: i)))] ?? 0,
  ];
  if (p.kind == PeriodKind.week) {
    return days;
  }
  var shown = days.length;
  if (today != null && p.contains(today)) {
    shown = NptDate.parseDay(today).difference(p.startLocal).inDays + 1;
  }
  var run = 0;
  return [for (var i = 0; i < shown; i++) run += days[i]];
}
