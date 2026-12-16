import 'dart:math' as math;

import 'dates.dart';
import 'enums.dart';
import 'money.dart';
import 'report.dart';

/// Key of the pooled "everything else" slice or stack in charts.
const otherKey = '_other';

/// Plain words for a period kind: `this month` / `last month`.
class PeriodWords {
  const PeriodWords(this.now, this.before);
  final String now, before;
}

PeriodWords periodWords(PeriodKind kind) => switch (kind) {
  PeriodKind.week => const PeriodWords('this week', 'last week'),
  PeriodKind.month => const PeriodWords('this month', 'last month'),
  PeriodKind.quarter => const PeriodWords(
    'these 3 months',
    'the 3 months before',
  ),
  PeriodKind.year => const PeriodWords('this year', 'last year'),
  PeriodKind.custom => const PeriodWords('this period', 'the period before'),
};

/// A period together with "today": how many of its days have happened, and the earlier window
/// to compare with. A running period is compared with the same number of days before it, so a
/// half month is never set against a whole one.
class PeriodContext {
  PeriodContext(this.period, {required this.today});

  final Period period;

  /// Local date of today.
  final String today;

  late final bool running = period.contains(today);
  late final int elapsed = running
      ? NptDate.parseDay(today).difference(period.startLocal).inDays + 1
      : period.dayCount;
  late final Period previous = period.previous();
  late final Period compare = running
      ? Period(
          period.kind,
          previous.startLocal,
          _earlier(
            previous.startLocal.add(Duration(days: elapsed)),
            previous.endLocalExclusive,
          ),
        )
      : previous;

  /// The day after the last day that has happened (the period's end once it is over).
  late final DateTime windowEnd = period.startLocal.add(
    Duration(days: elapsed),
  );

  PeriodWords get words => periodWords(period.kind);
}

DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `Thu 11 Dec`.
String shortDay(DateTime d) =>
    '${_weekdays[d.weekday % 7]} ${d.day} ${_monthShort[d.month - 1]}';

/// Counted rows of [p] as (row, signed amount): spending is positive and a refund subtracts;
/// money received is not spending.
Iterable<(ReportRow, int)> _spend(List<ReportRow> rows, Period p) sync* {
  for (final r in rows) {
    if (!p.contains(r.localDate)) continue;
    if (r.direction == Direction.incoming && !r.isRefund) continue;
    if (r.direction != Direction.outgoing &&
        r.direction != Direction.incoming) {
      continue;
    }
    yield (r, r.isRefund ? -r.amountPaisa : r.amountPaisa);
  }
}

/// Refund-netted spending of [p] by [key]; sums at or below zero are left out, as in
/// [buildReport].
Map<String, int> _net(
  List<ReportRow> rows,
  Period p,
  String Function(ReportRow) key,
) {
  final out = <String, int>{};
  for (final (r, v) in _spend(rows, p)) {
    out.update(key(r), (x) => x + v, ifAbsent: () => v);
  }
  out.removeWhere((_, v) => v <= 0);
  return out;
}

int _records(List<ReportRow> rows, Period p) => rows
    .where(
      (r) =>
          p.contains(r.localDate) &&
          (r.direction == Direction.outgoing ||
              r.direction == Direction.incoming),
    )
    .length;

int _sum(Iterable<int> v) => v.fold(0, (a, b) => a + b);

int _median(List<int> v) => ([...v]..sort())[(v.length - 1) ~/ 2];

String _day(DateTime d) => NptDate.formatDay(d);

DateTime _after(DateTime d, int days) => d.add(Duration(days: days));

// ---- V1 pace -----------------------------------------------------------------------------

class Pace {
  const Pace(this.current, this.previous, this.insight);

  /// Cumulative spend per day so far; [previous] is the whole earlier period (null when it has
  /// fewer than 5 counted records).
  final List<int> current;
  final List<int>? previous;
  final String? insight;
}

List<int> _cumulative(Map<String, int> byDay, DateTime start, int days) {
  var run = 0;
  return [
    for (var i = 0; i < days; i++) run += byDay[_day(_after(start, i))] ?? 0,
  ];
}

Pace? pace(List<ReportRow> rows, PeriodContext c) {
  final byDay = _net(rows, c.period, (r) => r.localDate);
  if (byDay.isEmpty) return null;
  final current = _cumulative(byDay, c.period.startLocal, c.elapsed);
  List<int>? before;
  String? line;
  if (_records(rows, c.compare) >= 5) {
    before = _cumulative(
      _net(rows, c.previous, (r) => r.localDate),
      c.previous.startLocal,
      c.previous.dayCount,
    );
    final then = before[math.min(c.elapsed, before.length) - 1];
    final diff = current.last - then;
    final same = diff.abs() < 50000 || diff.abs() * 100 < 5 * then;
    final tail = c.running ? ' by this day' : '';
    line = same
        ? 'About the same as ${c.words.before}$tail.'
        : '${formatRupees(diff.abs())} ${diff < 0 ? 'less' : 'more'} than ${c.words.before}$tail.';
  }
  return Pace(current, before, line);
}

// ---- V2 / V3 / V8 groups ----------------------------------------------------------------

enum GroupBy { category, shop, source }

const _sourceNames = {
  'retail_receipt': ('Shop bills', 'shop bills'),
  'wallet_payment': ('Wallet payments', 'wallet payments'),
  'bank_transfer': ('Bank transfers', 'bank transfers'),
  'utility_bill': ('Utility bills', 'utility bills'),
  'manual': ('Typed in', 'bills you typed in'),
  'generic': ('Other', 'other bills'),
};

class GroupSlice {
  const GroupSlice({
    required this.key,
    required this.name,
    required this.paisa,
    required this.percent,
    this.deltaPercent,
    this.counterpartyId,
    this.isOther = false,
  });

  /// Category key, `id:<counterparty>` / `name:<label>` for shops, source key for sources;
  /// [otherKey] for the pooled slice.
  final String key, name;
  final int paisa, percent;

  /// Change against the earlier window; only when both sides are at least Rs 1,000 and the
  /// move is 15% or more.
  final int? deltaPercent;
  final int? counterpartyId;
  final bool isOther;
}

class Groups {
  const Groups(this.slices, this.totalPaisa, this.insight);
  final List<GroupSlice> slices;
  final int totalPaisa;
  final String? insight;
}

Groups? groupBy(
  List<ReportRow> rows,
  PeriodContext c,
  GroupBy by, {
  required String Function(String categoryKey) categoryName,
}) {
  String keyOf(ReportRow r) => switch (by) {
    GroupBy.category => r.categoryKey,
    GroupBy.shop =>
      r.counterpartyId != null
          ? 'id:${r.counterpartyId}'
          : 'name:${r.counterpartyName}',
    GroupBy.source => r.sourceType,
  };
  final now = _net(rows, c.period, keyOf);
  if (now.isEmpty) return null;
  final before = _net(rows, c.compare, keyOf);
  final names = <String, String>{};
  final ids = <String, int?>{};
  for (final r in rows) {
    if (!c.period.contains(r.localDate)) continue;
    names.putIfAbsent(keyOf(r), () => r.counterpartyName);
    ids.putIfAbsent(keyOf(r), () => r.counterpartyId);
  }
  String nameOf(String key) => switch (by) {
    GroupBy.category => categoryName(key),
    GroupBy.shop => names[key]!,
    GroupBy.source => _sourceNames[key]?.$1 ?? key,
  };
  final total = _sum(now.values);
  final sorted = now.entries.toList()
    ..sort(
      (a, b) => b.value != a.value
          ? b.value.compareTo(a.value)
          : a.key.compareTo(b.key),
    );
  int pct(int v) => (v * 100 / total).round();
  final slices = [
    for (final e in sorted.take(7))
      GroupSlice(
        key: e.key,
        name: nameOf(e.key),
        paisa: e.value,
        percent: pct(e.value),
        deltaPercent: _delta(e.value, before[e.key]),
        counterpartyId: by == GroupBy.shop ? ids[e.key] : null,
      ),
  ];
  final rest = _sum(sorted.skip(7).map((e) => e.value));
  if (rest > 0) {
    slices.add(
      GroupSlice(
        key: otherKey,
        name: 'Other',
        paisa: rest,
        percent: pct(rest),
        isOther: true,
      ),
    );
  }
  return Groups(
    slices,
    total,
    _groupLine(by, slices, total, nameOf(sorted.first.key)),
  );
}

int? _delta(int now, int? before) {
  if (before == null || before < 100000 || now < 100000) return null;
  final diff = now - before;
  return diff.abs() * 100 >= 15 * before ? (diff * 100 / before).round() : null;
}

String _groupLine(
  GroupBy by,
  List<GroupSlice> slices,
  int total,
  String topName,
) {
  final top = slices.first;
  if (by == GroupBy.source) {
    final phrase = _sourceNames[top.key]?.$2 ?? top.name;
    if (slices.length == 1) return 'All from $phrase.';
    return top.percent >= 50
        ? 'Most of it went through $phrase (${top.percent}%).'
        : '${top.name} led with ${top.percent}%.';
  }
  if (slices.length == 1) return 'All of it was $topName.';
  if (top.paisa * 100 < 25 * total) {
    return 'Spread out: no ${by == GroupBy.category ? 'category' : 'shop'} above 25%.';
  }
  return '$topName was ${top.percent}% of your spending.';
}

// ---- V4 stacked buckets -----------------------------------------------------------------

enum BucketUnit { day, week, month }

class SpendBucket {
  const SpendBucket({
    required this.start,
    required this.endExclusive,
    required this.byCategory,
    required this.total,
    required this.previousTotal,
    required this.spike,
  });
  final DateTime start, endExclusive;

  /// Spend per chart category ([Stacked.categories], with the rest under [otherKey]).
  final Map<String, int> byCategory;
  final int total;

  /// The same bucket of the earlier period; null when that has < 5 counted records.
  final int? previousTotal;
  final bool spike;
}

class Stacked {
  const Stacked(this.unit, this.categories, this.buckets, this.insight);
  final BucketUnit unit;
  final List<String> categories;
  final List<SpendBucket> buckets;
  final String? insight;
}

BucketUnit _unitFor(Period p) => switch (p.kind) {
  PeriodKind.week || PeriodKind.month => BucketUnit.day,
  PeriodKind.quarter => BucketUnit.week,
  PeriodKind.year => BucketUnit.month,
  PeriodKind.custom =>
    p.dayCount <= 62
        ? BucketUnit.day
        : p.dayCount <= 190
        ? BucketUnit.week
        : BucketUnit.month,
};

List<(DateTime, DateTime)> _bounds(Period p, BucketUnit unit) {
  final out = <(DateTime, DateTime)>[];
  var s = p.startLocal;
  while (s.isBefore(p.endLocalExclusive)) {
    final next = switch (unit) {
      BucketUnit.day => _after(s, 1),
      BucketUnit.week => _after(s, 7 - s.weekday % 7),
      BucketUnit.month => DateTime.utc(s.year, s.month + 1),
    };
    final e = _earlier(next, p.endLocalExclusive);
    out.add((s, e));
    s = e;
  }
  return out;
}

/// Per bucket, spend by category (positive sums only).
List<Map<String, int>> _bucketed(
  List<ReportRow> rows,
  Period p,
  List<(DateTime, DateTime)> bounds,
) {
  final at = <String, int>{};
  for (var i = 0; i < bounds.length; i++) {
    for (var d = bounds[i].$1; d.isBefore(bounds[i].$2); d = _after(d, 1)) {
      at[_day(d)] = i;
    }
  }
  final out = [for (final _ in bounds) <String, int>{}];
  for (final (r, v) in _spend(rows, p)) {
    out[at[r.localDate]!].update(
      r.categoryKey,
      (x) => x + v,
      ifAbsent: () => v,
    );
  }
  for (final m in out) {
    m.removeWhere((_, v) => v <= 0);
  }
  return out;
}

Stacked? stackedBuckets(
  List<ReportRow> rows,
  PeriodContext c, {
  required Set<String> spikeDays,
  required String Function(String categoryKey) categoryName,
}) {
  final unit = _unitFor(c.period);
  final bounds = _bounds(c.period, unit);
  final raw = _bucketed(rows, c.period, bounds);
  final totals = [for (final m in raw) _sum(m.values)];
  final active = totals.where((t) => t > 0).length;
  if (active == 0) return null;
  final overall = <String, int>{};
  for (final m in raw) {
    m.forEach((k, v) => overall.update(k, (x) => x + v, ifAbsent: () => v));
  }
  final ranked = overall.keys.toList()
    ..sort(
      (a, b) => overall[b]! != overall[a]!
          ? overall[b]!.compareTo(overall[a]!)
          : a.compareTo(b),
    );
  final top = ranked.take(4).toList();
  final hasOther = ranked.length > 4;
  List<int>? before;
  if (_records(rows, c.compare) >= 5) {
    before = [
      for (final m in _bucketed(rows, c.previous, _bounds(c.previous, unit)))
        _sum(m.values),
    ];
  }
  bool spiky((DateTime, DateTime) b) {
    for (var d = b.$1; d.isBefore(b.$2); d = _after(d, 1)) {
      if (spikeDays.contains(_day(d))) return true;
    }
    return false;
  }

  final buckets = [
    for (var i = 0; i < bounds.length; i++)
      SpendBucket(
        start: bounds[i].$1,
        endExclusive: bounds[i].$2,
        byCategory: {
          for (final k in top)
            if (raw[i].containsKey(k)) k: raw[i][k]!,
          if (hasOther)
            otherKey: _sum([
              for (final e in raw[i].entries)
                if (!top.contains(e.key)) e.value,
            ]),
        }..removeWhere((_, v) => v == 0),
        total: totals[i],
        previousTotal: before != null && i < before.length ? before[i] : null,
        spike: spiky(bounds[i]),
      ),
  ];
  String? line;
  if (active < 3) {
    line = 'Not much yet ${c.words.now}.';
  } else {
    final best = totals.indexOf(totals.reduce(math.max));
    final main =
        (raw[best].entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .first
            .key;
    final when = switch (unit) {
      BucketUnit.day => 'day was ${shortDay(bounds[best].$1)}',
      BucketUnit.week => 'week started ${shortDay(bounds[best].$1)}',
      BucketUnit.month => 'month was ${monthName(bounds[best].$1.month)}',
    };
    line =
        'Your biggest $when: ${formatRupees(totals[best])} (mostly ${categoryName(main)}).';
  }
  return Stacked(unit, [...top, if (hasOther) otherKey], buckets, line);
}

// ---- V5 heatmap -------------------------------------------------------------------------

class Heatmap {
  const Heatmap(
    this.period,
    this.byDay,
    this.levels,
    this.quietDays,
    this.insight,
  );
  final Period period;
  final Map<String, int> byDay;

  /// 1 (lightest) to 4 (darkest) per day with spending; days without spending are absent.
  final Map<String, int> levels;
  final int quietDays;
  final String? insight;
}

Heatmap? heatmap(List<ReportRow> rows, PeriodContext c) {
  final p = c.period;
  final fits =
      p.kind == PeriodKind.month ||
      p.kind == PeriodKind.quarter ||
      (p.kind == PeriodKind.custom && p.dayCount <= 62);
  if (!fits || c.elapsed < 7) return null;
  final byDay = _net(rows, p, (r) => r.localDate);
  if (byDay.isEmpty) return null;
  final sorted = byDay.values.toList()..sort();
  final cuts = [
    for (var k = 1; k <= 3; k++) sorted[(sorted.length * k / 4).ceil() - 1],
  ];
  final levels = {
    for (final e in byDay.entries)
      e.key: 1 + cuts.where((t) => e.value > t).length,
  };
  var quiet = 0;
  for (var i = 0; i < c.elapsed; i++) {
    if (!byDay.containsKey(_day(_after(p.startLocal, i)))) quiet++;
  }
  final heavy =
      (byDay.entries.toList()..sort(
            (a, b) => b.value != a.value
                ? b.value.compareTo(a.value)
                : a.key.compareTo(b.key),
          ))
          .first;
  final soFar = c.running ? ' so far' : '';
  final first = quiet == 0
      ? 'You spent something every day$soFar.'
      : '${plural(quiet, 'day')} with no spending$soFar.';
  return Heatmap(
    p,
    byDay,
    levels,
    quiet,
    '$first Heaviest: ${shortDay(NptDate.parseDay(heavy.key))} (${formatRupees(heavy.value)}).',
  );
}

// ---- V6 movers --------------------------------------------------------------------------

class Mover {
  const Mover(this.key, this.name, this.paisa, this.previousPaisa);
  final String key, name;
  final int paisa, previousPaisa;
  int get deltaPaisa => paisa - previousPaisa;
}

class Movers {
  const Movers(this.items, this.insight);
  final List<Mover> items;
  final String? insight;
}

Movers? movers(
  List<ReportRow> rows,
  PeriodContext c, {
  required String Function(String categoryKey) categoryName,
}) {
  if (_records(rows, c.compare) < 5) return null;
  final now = _net(rows, c.period, (r) => r.categoryKey);
  final before = _net(rows, c.compare, (r) => r.categoryKey);
  final items =
      [
        for (final k in {...now.keys, ...before.keys})
          if ((before[k] ?? 0) >= 50000 || (now[k] ?? 0) >= 100000)
            if ((now[k] ?? 0) != (before[k] ?? 0))
              Mover(k, categoryName(k), now[k] ?? 0, before[k] ?? 0),
      ]..sort((a, b) {
        final d = b.deltaPaisa.abs().compareTo(a.deltaPaisa.abs());
        return d != 0 ? d : a.key.compareTo(b.key);
      });
  if (items.isEmpty) return null;
  final top = items.first;
  final up = top.deltaPaisa > 0;
  return Movers(
    items.take(5).toList(),
    '${top.name} went ${up ? 'up' : 'down'} most: ${formatRupees(top.deltaPaisa.abs())} '
    '${up ? 'more' : 'less'} than ${c.words.before}.',
  );
}

// ---- V7 money in and out ----------------------------------------------------------------

class MonthInOut {
  const MonthInOut(this.label, this.income, this.expense);
  final String label;
  final int income, expense;
}

class InOut {
  const InOut({
    required this.incomePaisa,
    required this.expensePaisa,
    required this.keptPercent,
    required this.headline,
    required this.insight,
    required this.months,
  });
  final int incomePaisa, expensePaisa;

  /// Share of income kept; null without income or when more went out than came in.
  final int? keptPercent;
  final String? headline, insight;

  /// Per month for a quarter or a year; empty otherwise.
  final List<MonthInOut> months;
}

InOut? inOut(List<ReportRow> rows, PeriodContext c) {
  ReportModel model(Period p) =>
      buildReport(rows, p, pendingCount: 0, pendingPaisa: 0);
  final m = model(c.period);
  if (m.incomePaisa == 0 && m.expensePaisa == 0) return null;
  final months = <MonthInOut>[];
  if (c.period.kind == PeriodKind.quarter || c.period.kind == PeriodKind.year) {
    var p = Period.containing(PeriodKind.month, _day(c.period.startLocal));
    while (p.startLocal.isBefore(c.windowEnd)) {
      final x = model(p);
      months.add(
        MonthInOut(
          _monthShort[p.startLocal.month - 1],
          x.incomePaisa,
          x.expensePaisa,
        ),
      );
      p = p.next();
    }
  }
  final net = m.incomePaisa - m.expensePaisa;
  int? kept;
  String? headline, line;
  if (m.incomePaisa == 0) {
    line =
        'No money-in recorded for ${c.words.now}. Salary screenshots count once you share them.';
  } else if (net >= 0) {
    kept = (net * 100 / m.incomePaisa).round();
    headline = 'You kept ${formatRupees(net)} ($kept% of income).';
    line = 'You kept $kept% of what came in.';
  } else {
    line = 'You spent ${formatRupees(-net)} more than came in.';
  }
  return InOut(
    incomePaisa: m.incomePaisa,
    expensePaisa: m.expensePaisa,
    keptPercent: kept,
    headline: headline,
    insight: line,
    months: months,
  );
}

// ---- V9 weekday pattern -----------------------------------------------------------------

const weekdayPlurals = [
  'Sundays',
  'Mondays',
  'Tuesdays',
  'Wednesdays',
  'Thursdays',
  'Fridays',
  'Saturdays',
];

class WeekdayPattern {
  const WeekdayPattern(this.averagePaisa, this.top, this.insight);

  /// Average spend per weekday, Sunday first, over the 13 weeks before the period's end.
  final List<int> averagePaisa;
  final int top;
  final String? insight;
}

WeekdayPattern? weekdayPattern(List<ReportRow> rows, PeriodContext c) {
  if (rows.isEmpty) return null;
  final end = c.windowEnd;
  final first = NptDate.parseDay(
    rows.map((r) => r.localDate).reduce((a, b) => a.compareTo(b) < 0 ? a : b),
  );
  if (end.difference(first).inDays < 21) return null;
  final windowStart = _after(end, -91);
  final start = windowStart.isAfter(first) ? windowStart : first;
  final window = Period(PeriodKind.custom, start, end);
  final sums = List.filled(7, 0), days = List.filled(7, 0);
  for (var d = start; d.isBefore(end); d = _after(d, 1)) {
    days[d.weekday % 7]++;
  }
  for (final (r, v) in _spend(rows, window)) {
    sums[NptDate.parseDay(r.localDate).weekday % 7] += v;
  }
  final avg = [
    for (var i = 0; i < 7; i++) days[i] == 0 ? 0 : (sums[i] / days[i]).round(),
  ];
  final order = [for (var i = 0; i < 7; i++) i]
    ..sort((a, b) => avg[b].compareTo(avg[a]));
  final top = order.first;
  if (avg[top] <= 0) return null;
  final even = avg[top] * 100 < 115 * avg[order[1]];
  final about = (avg[top] / 10000).round() * 10000;
  return WeekdayPattern(
    avg,
    top,
    even
        ? 'Your spending is even across the week.'
        : 'You spend most on ${weekdayPlurals[top]}: about ${formatRupees(about)}.',
  );
}

// ---- V10 time of day --------------------------------------------------------------------

const dayPartNames = ['Morning', 'Afternoon', 'Evening', 'Night'];
const dayPartRanges = ['5 am-12 pm', '12-5 pm', '5-9 pm', '9 pm-5 am'];
const _dayPartPhrases = [
  'in the morning',
  'in the afternoon',
  'in the evening',
  'at night',
];

class DayParts {
  const DayParts(this.sharePercent, this.basis, this.top, this.insight);

  /// Morning, afternoon, evening, night.
  final List<int> sharePercent;

  /// How many bills carried a real time.
  final int basis;
  final int top;
  final String? insight;
}

DayParts? dayParts(List<ReportRow> rows, PeriodContext c) {
  final end = c.windowEnd;
  final start = _earlier(c.period.startLocal, _after(end, -90));
  final window = Period(PeriodKind.custom, start, end);
  var counted = 0, basis = 0;
  final paisa = List.filled(4, 0);
  for (final (r, v) in _spend(rows, window)) {
    if (r.isRefund) continue;
    counted++;
    final ms = r.occurredAtMs;
    if (ms == null ||
        (r.dateSource != 'parsed_ad' && r.dateSource != 'parsed_bs')) {
      continue;
    }
    final t = NptDate.toLocal(
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    );
    if (t.hour == 0 && t.minute == 0 && t.second == 0) continue;
    basis++;
    paisa[t.hour >= 5 && t.hour < 12
            ? 0
            : t.hour >= 12 && t.hour < 17
            ? 1
            : t.hour >= 17 && t.hour < 21
            ? 2
            : 3] +=
        v;
  }
  if (basis < 15 || basis * 100 < 40 * counted) return null;
  final total = _sum(paisa);
  if (total <= 0) return null;
  final share = [for (final v in paisa) (v * 100 / total).round()];
  final top = share.indexOf(share.reduce(math.max));
  return DayParts(
    share,
    basis,
    top,
    share[top] < 40
        ? 'Spending is spread through the day.'
        : 'Most spending happens ${_dayPartPhrases[top]} (${dayPartRanges[top]}).',
  );
}

// ---- V11 top payees with sparklines -----------------------------------------------------

class Payee {
  const Payee({
    required this.id,
    required this.name,
    required this.count,
    required this.paisa,
    required this.averagePaisa,
    required this.weekly,
  });
  final int? id;
  final String name;
  final int count, paisa, averagePaisa;

  /// Spend in each of the last 8 weeks, oldest first.
  final List<int> weekly;
}

class Payees {
  const Payees(this.rows, this.insight);
  final List<Payee> rows;
  final String? insight;
}

Payees? counterpartySparks(List<ReportRow> rows, PeriodContext c) {
  String keyOf(ReportRow r) => r.counterpartyId != null
      ? 'id:${r.counterpartyId}'
      : 'name:${r.counterpartyName}';
  final now = _net(rows, c.period, keyOf);
  if (now.isEmpty) return null;
  final top =
      (now.entries.toList()..sort(
            (a, b) => b.value != a.value
                ? b.value.compareTo(a.value)
                : a.key.compareTo(b.key),
          ))
          .take(5);
  final from = _after(c.windowEnd, -56);
  final window = Period(PeriodKind.custom, from, c.windowEnd);
  final weekly = <String, List<int>>{};
  final counts = <String, int>{};
  final names = <String, String>{};
  final ids = <String, int?>{};
  for (final (r, _) in _spend(rows, c.period)) {
    final k = keyOf(r);
    names.putIfAbsent(k, () => r.counterpartyName);
    ids.putIfAbsent(k, () => r.counterpartyId);
    if (!r.isRefund) counts.update(k, (x) => x + 1, ifAbsent: () => 1);
  }
  for (final (r, v) in _spend(rows, window)) {
    final w = NptDate.parseDay(r.localDate).difference(from).inDays ~/ 7;
    weekly.putIfAbsent(keyOf(r), () => List.filled(8, 0))[w] += v;
  }
  final out = [
    for (final e in top)
      Payee(
        id: ids[e.key],
        name: names[e.key]!,
        count: counts[e.key] ?? 0,
        paisa: e.value,
        averagePaisa: (e.value / math.max(1, counts[e.key] ?? 1)).round(),
        weekly: [
          for (final v in weekly[e.key] ?? List.filled(8, 0)) math.max(0, v),
        ],
      ),
  ];
  return Payees(out, '${out.first.name} is your biggest payee ${c.words.now}.');
}

// ---- V12 regular payments ---------------------------------------------------------------

enum Cadence { weekly, monthly }

class RegularPayment {
  const RegularPayment({
    required this.counterpartyId,
    required this.name,
    required this.cadence,
    required this.usualPaisa,
    required this.lastSeen,
    required this.nextAround,
    required this.paidThisCycle,
  });
  final int counterpartyId;
  final String name;
  final Cadence cadence;
  final int usualPaisa;
  final DateTime lastSeen, nextAround;

  /// Seen this calendar month (monthly) or in the last 7 days (weekly).
  final bool paidThisCycle;
}

class Regulars {
  const Regulars(this.payments, this.monthlyPaisa, this.insight);
  final List<RegularPayment> payments;
  final int monthlyPaisa;
  final String? insight;
}

Regulars? recurring(List<ReportRow> rows, PeriodContext c) {
  final last = _earlier(
    NptDate.parseDay(c.today),
    _after(c.period.endLocalExclusive, -1),
  );
  final upTo = _day(last);
  final seen = rows.where((r) => r.localDate.compareTo(upTo) <= 0).toList();
  if (seen.isEmpty) return null;
  final first = NptDate.parseDay(
    seen.map((r) => r.localDate).reduce((a, b) => a.compareTo(b) < 0 ? a : b),
  );
  if (last.difference(first).inDays < 60) return null;
  final since = _day(_after(last, -183));
  final groups = <int, List<ReportRow>>{};
  for (final r in seen) {
    if (r.direction == Direction.outgoing &&
        !r.isRefund &&
        r.counterpartyId != null &&
        r.localDate.compareTo(since) >= 0) {
      groups.putIfAbsent(r.counterpartyId!, () => []).add(r);
    }
  }
  final found = <RegularPayment>[];
  for (final g in groups.values) {
    g.sort((a, b) => a.localDate.compareTo(b.localDate));
    final dates = [for (final r in g) NptDate.parseDay(r.localDate)];
    final amounts = [for (final r in g) r.amountPaisa];
    final gaps = [
      for (var i = 1; i < dates.length; i++)
        dates[i].difference(dates[i - 1]).inDays,
    ];
    final usual = _median(amounts);
    final stable =
        amounts.every((a) => (a - usual).abs() * 100 <= 15 * usual) ||
        amounts.where((a) => a == usual).length >= 2;
    final months = {for (final d in dates) d.year * 12 + d.month}.length;
    final monthly = gaps.where((x) => x >= 25 && x <= 35).toList();
    final weekly = gaps.where((x) => x >= 6 && x <= 8).toList();
    final Cadence cadence;
    final List<int> own;
    if (months >= 3 && monthly.length >= 2) {
      cadence = Cadence.monthly;
      own = monthly;
    } else if (dates.length >= 4 && weekly.length >= 3) {
      cadence = Cadence.weekly;
      own = weekly;
    } else {
      continue;
    }
    if (!stable) continue;
    final lastSeen = dates.last;
    found.add(
      RegularPayment(
        counterpartyId: g.first.counterpartyId!,
        name: g.last.counterpartyName,
        cadence: cadence,
        usualPaisa: usual,
        lastSeen: lastSeen,
        nextAround: _after(lastSeen, _median(own)),
        paidThisCycle: cadence == Cadence.monthly
            ? lastSeen.year == last.year && lastSeen.month == last.month
            : last.difference(lastSeen).inDays < 7,
      ),
    );
  }
  if (found.isEmpty) return null;
  found.sort(
    (a, b) => b.usualPaisa != a.usualPaisa
        ? b.usualPaisa.compareTo(a.usualPaisa)
        : a.name.compareTo(b.name),
  );
  final monthlyTotal = _sum([
    for (final p in found)
      p.cadence == Cadence.monthly ? p.usualPaisa : p.usualPaisa * 52 ~/ 12,
  ]);
  final rounded = (monthlyTotal + 5000) ~/ 10000 * 10000;
  return Regulars(
    found,
    rounded,
    '${plural(found.length, 'regular payment')}, about ${formatRupees(rounded)} a month together.',
  );
}

// ---- V13 daily average and projection ---------------------------------------------------

class Projection {
  const Projection(this.averagePerDayPaisa, this.projectedPaisa, this.insight);
  final int averagePerDayPaisa;

  /// Month, quarter, year or custom still running after 7 days; otherwise null.
  final int? projectedPaisa;
  final String? insight;
}

Projection? projection(
  List<ReportRow> rows,
  PeriodContext c, {
  required Set<int> unusualIds,
  Regulars? regulars,
}) {
  final sofar = _sum(_net(rows, c.period, (r) => r.categoryKey).values);
  if (sofar <= 0) return null;
  final average = (sofar / c.elapsed).round();
  if (!c.running || c.period.kind == PeriodKind.week || c.elapsed < 7) {
    return Projection(average, null, null);
  }
  final regularIds = {
    for (final p in regulars?.payments ?? const <RegularPayment>[])
      p.counterpartyId,
  };
  final usual = _sum([
    for (final (r, v) in _spend(rows, c.period))
      if (!unusualIds.contains(r.id) && !regularIds.contains(r.counterpartyId))
        v,
  ]);
  final due = _sum([
    for (final p in regulars?.payments ?? const <RegularPayment>[])
      if (p.cadence == Cadence.monthly &&
          !p.paidThisCycle &&
          p.nextAround.isBefore(c.period.endLocalExclusive))
        p.usualPaisa,
  ]);
  final remaining = c.period.dayCount - c.elapsed;
  final total = sofar + usual * remaining ~/ c.elapsed + due;
  final rounded = (total + 50000) ~/ 100000 * 100000;
  return Projection(
    average,
    rounded,
    'On track for about ${formatRupees(rounded)}.',
  );
}

// ---- V15 month by month -----------------------------------------------------------------

/// One bar of the month strip.
class MonthTotal {
  const MonthTotal(
    this.label,
    this.paisa, {
    required this.isCurrent,
    required this.isPartial,
  });
  final String label;
  final int paisa;
  final bool isCurrent;

  /// The month is still running, so its bar holds only the days so far.
  final bool isPartial;
}

/// The last six months (twelve for a year) ending with the month of the period's last day so
/// far, without empty months before the first bill. Empty for a week.
List<MonthTotal> monthTotals(List<ReportRow> rows, PeriodContext c) {
  if (c.period.kind == PeriodKind.week) return const [];
  final lastDay = _earlier(
    NptDate.parseDay(c.today),
    _after(c.period.endLocalExclusive, -1),
  );
  var p = Period.containing(PeriodKind.month, _day(lastDay));
  final out = <MonthTotal>[];
  for (var i = 0; i < (c.period.kind == PeriodKind.year ? 12 : 6); i++) {
    out.insert(
      0,
      MonthTotal(
        _monthShort[p.startLocal.month - 1],
        buildReport(rows, p, pendingCount: 0, pendingPaisa: 0).expensePaisa,
        isCurrent: i == 0,
        isPartial: i == 0 && p.contains(c.today),
      ),
    );
    p = p.previous();
  }
  while (out.length > 1 && out.first.paisa == 0) {
    out.removeAt(0);
  }
  return out;
}

class MonthSeries {
  const MonthSeries(this.months, this.projectedCurrentPaisa, this.insight);
  final List<MonthTotal> months;

  /// Where the running month is expected to end (drawn as a dashed top); null when unknown.
  final int? projectedCurrentPaisa;
  final String? insight;
}

MonthSeries? monthByMonth(
  List<ReportRow> rows,
  PeriodContext c, {
  int? projectedMonthEnd,
}) {
  final months = monthTotals(rows, c);
  if (months.where((m) => m.paisa > 0).length < 2) return null;
  final cur = months.last;
  final projected = cur.isPartial ? projectedMonthEnd : null;
  final earlier = [
    for (final m in months.take(months.length - 1))
      if (m.paisa > 0) m.paisa,
  ];
  String? line;
  final value = cur.isPartial ? projected : cur.paisa;
  if (earlier.isNotEmpty && value != null) {
    final avg = (_sum(earlier) / earlier.length).round();
    final cmp = value * 10 < avg * 9
        ? 'lower than'
        : value * 10 > avg * 11
        ? 'higher than'
        : 'about the same as';
    final lastDay = _earlier(
      NptDate.parseDay(c.today),
      _after(c.period.endLocalExclusive, -1),
    );
    final month = monthName(lastDay.month);
    final basis = earlier.length == 1
        ? 'the month before'
        : 'your ${earlier.length}-month average';
    line =
        '$month ${cur.isPartial ? 'is on track to be' : 'was'} $cmp $basis (${formatRupees(avg)}).';
  }
  return MonthSeries(months, projected, line);
}

// ---- everything for one report ----------------------------------------------------------

class ReportInsights {
  const ReportInsights({
    this.pace,
    this.category,
    this.shop,
    this.source,
    this.stacked,
    this.heatmap,
    this.movers,
    this.inOut,
    this.weekday,
    this.dayParts,
    this.payees,
    this.regulars,
    this.projection,
    this.months,
  });
  final Pace? pace;
  final Groups? category, shop, source;
  final Stacked? stacked;
  final Heatmap? heatmap;
  final Movers? movers;
  final InOut? inOut;
  final WeekdayPattern? weekday;
  final DayParts? dayParts;
  final Payees? payees;
  final Regulars? regulars;
  final Projection? projection;
  final MonthSeries? months;
}

/// [rows] must reach back far enough for the earlier period and 13 weeks (see
/// `ReportController`); [spikeDays] and [unusualIds] come from the outlier checks.
ReportInsights buildInsights(
  List<ReportRow> rows,
  PeriodContext c, {
  required String Function(String categoryKey) categoryName,
  required Set<String> spikeDays,
  required Set<int> unusualIds,
}) {
  final regulars = recurring(rows, c);
  final proj = projection(rows, c, unusualIds: unusualIds, regulars: regulars);
  Groups? group(GroupBy by) => groupBy(rows, c, by, categoryName: categoryName);
  return ReportInsights(
    pace: pace(rows, c),
    category: group(GroupBy.category),
    shop: group(GroupBy.shop),
    source: group(GroupBy.source),
    stacked: stackedBuckets(
      rows,
      c,
      spikeDays: spikeDays,
      categoryName: categoryName,
    ),
    heatmap: heatmap(rows, c),
    movers: movers(rows, c, categoryName: categoryName),
    inOut: inOut(rows, c),
    weekday: weekdayPattern(rows, c),
    dayParts: dayParts(rows, c),
    payees: counterpartySparks(rows, c),
    regulars: regulars,
    projection: proj,
    months: monthByMonth(
      rows,
      c,
      projectedMonthEnd: c.period.kind == PeriodKind.month
          ? proj?.projectedPaisa
          : null,
    ),
  );
}
