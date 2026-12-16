import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../domain/dates.dart';
import '../../domain/insights.dart';
import '../chart_theme.dart';
import '../design/chart_colors.dart';
import '../design/colors.dart';
import '../design/format.dart';
import '../design/lists.dart';
import '../design/tokens.dart';
import 'drill.dart';
import 'report_card.dart';

const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _fullWeekdays = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

String _dayMonth(DateTime d) =>
    '${d.day} ${monthName(d.month).substring(0, 3)}';

/// V4 and V1: spend per day (week, month) / week / month as stacked bars by category, or the
/// running total against the earlier period.
class DayByDayCard extends StatefulWidget {
  const DayByDayCard({super.key, required this.env});

  final ReportEnv env;

  @override
  State<DayByDayCard> createState() => _DayByDayCardState();
}

class _DayByDayCardState extends State<DayByDayCard> {
  var _running = false;

  @override
  Widget build(BuildContext context) {
    final env = widget.env;
    final ins = env.view.insights;
    final stacked = ins.stacked, pace = ins.pace;
    final showPace = pace != null && (_running || stacked == null);
    final title = switch (stacked?.unit) {
      BucketUnit.week => 'Week by week',
      BucketUnit.month => 'Spending by month',
      _ => 'Day by day',
    };
    final String values;
    if (showPace) {
      values =
          'Spent ${Money.format(pace.current.last)} so far'
          '${pace.previous == null ? '' : ', ${Money.format(pace.previous![math.min(pace.current.length, pace.previous!.length) - 1])} ${env.view.comparedWith} by this day'}';
    } else {
      final best = [...stacked!.buckets]
        ..sort((a, b) => b.total.compareTo(a.total));
      values = best
          .take(3)
          .where((b) => b.total > 0)
          .map((b) => '${shortDay(b.start)} ${Money.format(b.total)}')
          .join(', ');
    }
    return ReportCard(
      key: const Key('report.days'),
      title: title,
      values: values,
      insight: showPace ? pace.insight : stacked!.insight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pace != null && stacked != null) ...[
            Wrap(
              spacing: s2,
              children: [
                ChoiceChip(
                  label: const Text('By category'),
                  selected: !_running,
                  onSelected: (_) => setState(() => _running = false),
                ),
                ChoiceChip(
                  label: const Text('Running total'),
                  selected: _running,
                  onSelected: (_) => setState(() => _running = true),
                ),
              ],
            ),
            const SizedBox(height: s3),
          ],
          ChartScale(
            child: showPace
                ? _PaceChart(
                    key: const Key('report.pace'),
                    env: env,
                    pace: pace,
                  )
                : _StackedBars(env: env, stacked: stacked!),
          ),
        ],
      ),
    );
  }
}

class _StackedBars extends StatelessWidget {
  const _StackedBars({required this.env, required this.stacked});

  final ReportEnv env;
  final Stacked stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = context.rasid;
    final s = stacked;
    final slots = chartColors(
      s.categories,
      {
        for (final k in s.categories)
          if (env.categories[k] != null) k: env.categories[k]!.colorIndex,
      },
      otherKeys: const {otherKey, 'uncategorised', 'other_expense'},
    );
    Color color(String k) => c.chart[slots[k]!];
    final highest = s.buckets.fold<int>(
      0,
      (m, b) => math.max(m, math.max(b.total, b.previousTotal ?? 0)),
    );
    final top = tightCeil(highest / 100 * 1.05);
    final cap = top * 0.035;
    final n = s.buckets.length;
    final style = axisStyle(context);
    const height = 176.0, leftWidth = 40.0, bottomHeight = 28.0;

    Widget? label(int i) {
      if (i < 0 || i >= n) return null;
      final b = s.buckets[i];
      final text = switch (s.unit) {
        BucketUnit.day when n <= 7 => _weekdays[b.start.weekday % 7],
        BucketUnit.day => i % 7 == 0 ? _dayMonth(b.start) : null,
        BucketUnit.week => i % 3 == 0 ? _dayMonth(b.start) : null,
        BucketUnit.month =>
          i % 2 == 0 ? monthName(b.start.month).substring(0, 3) : null,
      };
      return text == null ? null : Text(text, style: style);
    }

    VoidCallback opener(int i) => () {
      final b = s.buckets[i];
      if (s.unit == BucketUnit.day) {
        showDaySheet(context, b.start);
      } else {
        openBills(
          context,
          env.filter(
            _dayMonth(b.start),
            from: NptDate.formatDay(b.start),
            toExclusive: NptDate.formatDay(b.endExclusive),
          ),
        );
      }
    };

    final names = [
      for (final k in s.categories)
        k == otherKey ? 'Other' : env.categoryName(k),
    ];
    final totals = <String, int>{};
    for (final b in s.buckets) {
      b.byCategory.forEach(
        (k, v) => totals.update(k, (x) => x + v, ifAbsent: () => v),
      );
    }
    final grand = totals.values.fold(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, box) {
              final plotWidth = box.maxWidth - leftWidth;
              final slot = plotWidth / n;
              final barWidth = (slot * 0.62).clamp(3.0, 22.0);
              return Stack(
                children: [
                  BarChart(
                    BarChartData(
                      maxY: top,
                      alignment: BarChartAlignment.spaceAround,
                      gridData: hairlineGrid(context, top),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: leftAxis(context, top),
                        topTitles: noTitles,
                        rightTitles: noTitles,
                        bottomTitles: bottomAxis(context, label),
                      ),
                      barGroups: [
                        for (var i = 0; i < n; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY:
                                    s.buckets[i].total / 100 +
                                    (s.buckets[i].spike ? cap : 0),
                                width: barWidth,
                                color: Colors.transparent,
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(
                                    math.min(barRadius, barWidth / 2),
                                  ),
                                ),
                                rodStackItems: _stack(
                                  s.buckets[i],
                                  s.categories,
                                  color,
                                  c.accent,
                                  cap,
                                ),
                              ),
                            ],
                          ),
                      ],
                      barTouchData: BarTouchData(
                        touchCallback: (event, response) {
                          final i = response?.spot?.touchedBarGroupIndex;
                          if (event is FlLongPressStart && i != null) {
                            opener(i)();
                          }
                        },
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => scheme.inverseSurface,
                          getTooltipItem: (group, _, _, _) {
                            final b = s.buckets[group.x];
                            final main = b.byCategory.entries.isEmpty
                                ? null
                                : (b.byCategory.entries.toList()..sort(
                                        (x, y) => y.value.compareTo(x.value),
                                      ))
                                      .first
                                      .key;
                            return BarTooltipItem(
                              [
                                shortDay(b.start),
                                Money.format(b.total),
                                if (main != null)
                                  main == otherKey
                                      ? 'Other'
                                      : env.categoryName(main),
                                if (b.spike) 'Unusual',
                              ].join('\n'),
                              TextStyle(
                                color: scheme.onInverseSurface,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    duration: chartAnimation,
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _GhostTicks(
                        [
                          for (final b in s.buckets)
                            b.previousTotal == null
                                ? null
                                : b.previousTotal! / 100,
                        ],
                        top,
                        leftWidth,
                        bottomHeight,
                        barWidth,
                        scheme.outline,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: s3),
        Legend(
          items: [
            for (var i = 0; i < names.length; i++)
              LegendItem(
                names[i],
                grand == 0
                    ? 0
                    : (totals[s.categories[i]]! * 100 / grand).round(),
                color(s.categories[i]),
              ),
          ],
        ),
        if (s.buckets.any((b) => b.previousTotal != null) ||
            s.buckets.any((b) => b.spike))
          Padding(
            padding: const EdgeInsets.only(top: s1),
            child: Wrap(
              spacing: s4,
              children: [
                if (s.buckets.any((b) => b.previousTotal != null))
                  _KeyDot(
                    mark: Container(
                      width: 14,
                      height: 2,
                      color: scheme.outline,
                    ),
                    text: 'Earlier period',
                  ),
                if (s.buckets.any((b) => b.spike))
                  _KeyDot(
                    mark: Container(
                      width: 10,
                      height: 6,
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    text: 'Unusual',
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static List<BarChartRodStackItem> _stack(
    SpendBucket b,
    List<String> order,
    Color Function(String) color,
    Color warning,
    double cap,
  ) {
    var from = 0.0;
    final out = <BarChartRodStackItem>[];
    for (final k in order) {
      final v = (b.byCategory[k] ?? 0) / 100;
      if (v > 0) {
        out.add(BarChartRodStackItem(from, from + v, color(k)));
        from += v;
      }
    }
    if (b.spike) out.add(BarChartRodStackItem(from, from + cap, warning));
    return out;
  }
}

class _KeyDot extends StatelessWidget {
  const _KeyDot({required this.mark, required this.text});
  final Widget mark;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      mark,
      const SizedBox(width: s2),
      Text(text, style: axisStyle(context)),
    ],
  );
}

/// One 1.5 dp tick per bar at last period's total; the bars are laid out in equal slots
/// (`BarChartAlignment.spaceAround`), so the tick centres are the slot centres.
class _GhostTicks extends CustomPainter {
  _GhostTicks(
    this.values,
    this.top,
    this.left,
    this.bottom,
    this.barWidth,
    this.color,
  );

  final List<double?> values;
  final double top, left, bottom, barWidth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - left, plotH = size.height - bottom;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) continue;
      final x = left + plotW * (i + 0.5) / values.length;
      final y = plotH * (1 - (v / top).clamp(0, 1));
      canvas.drawLine(
        Offset(x - barWidth / 2 - 2, y),
        Offset(x + barWidth / 2 + 2, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GhostTicks old) =>
      old.values != values || old.top != top || old.barWidth != barWidth;
}

class _PaceChart extends StatelessWidget {
  const _PaceChart({super.key, required this.env, required this.pace});

  final ReportEnv env;
  final Pace pace;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = context.rasid;
    final view = env.view;
    final days = view.period.dayCount;
    final projected = view.insights.projection?.projectedPaisa;
    final before = pace.previous;
    final highest = [
      ...pace.current,
      ...?before,
      ?projected,
    ].fold<int>(0, math.max);
    final top = niceCeil(highest / 100 * 1.05);
    final style = axisStyle(context);
    final longRun = days > 62;
    final ticks = days <= 31
        ? {0, 7, 14, 21, days - 1}
        : {for (var k = 0; k <= 4; k++) ((days - 1) * k / 4).round()};
    List<FlSpot> spots(List<int> v) => [
      for (var i = 0; i < v.length; i++) FlSpot(i.toDouble(), v[i] / 100),
    ];
    final last = pace.current.length - 1;
    return SizedBox(
      height: 200,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (days - 1).toDouble(),
          minY: 0,
          maxY: top,
          gridData: hairlineGrid(context, top),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: leftAxis(context, top),
            topTitles: noTitles,
            rightTitles: noTitles,
            bottomTitles: bottomAxis(context, (i) {
              if (!ticks.contains(i)) return null;
              final d = view.period.startLocal.add(Duration(days: i));
              return Text(longRun ? _dayMonth(d) : '${d.day}', style: style);
            }),
          ),
          lineBarsData: [
            if (before != null)
              LineChartBarData(
                spots: spots(before),
                color: scheme.outline,
                barWidth: 2,
                dashArray: const [6, 4],
                dotData: const FlDotData(show: false),
              ),
            if (projected != null && last < days - 1)
              LineChartBarData(
                spots: [
                  FlSpot(last.toDouble(), pace.current.last / 100),
                  FlSpot((days - 1).toDouble(), projected / 100),
                ],
                color: c.accent,
                barWidth: 2,
                dashArray: const [5, 4],
                dotData: const FlDotData(show: false),
              ),
            LineChartBarData(
              spots: spots(pace.current),
              color: scheme.primary,
              barWidth: 3,
              dotData: FlDotData(
                checkToShowDot: (spot, _) => spot.x.toInt() == last,
                getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                  radius: 5,
                  color: c.accent,
                  strokeWidth: 2,
                  strokeColor: scheme.surface,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                color: scheme.primary.withValues(alpha: 0.10),
              ),
            ),
          ],
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => scheme.inverseSurface,
              getTooltipItems: (touched) => [
                for (final t in touched)
                  LineTooltipItem(
                    Money.format((t.y * 100).round()),
                    TextStyle(color: scheme.onInverseSurface, fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
        duration: chartAnimation,
      ),
    );
  }
}

/// V5: a month (or three) as a grid of days shaded by how much was spent.
class CalendarCard extends StatelessWidget {
  const CalendarCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final h = env.view.insights.heatmap!;
    final theme = Theme.of(context);
    final p = h.period;
    final last = p.endLocalExclusive.subtract(const Duration(days: 1));
    final months = <DateTime>[];
    for (
      var m = DateTime.utc(p.startLocal.year, p.startLocal.month);
      !m.isAfter(last);
      m = DateTime.utc(m.year, m.month + 1)
    ) {
      months.add(m);
    }
    final heaviest = h.byDay.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ReportCard(
      key: const Key('report.calendar'),
      title: 'Calendar',
      values: heaviest
          .take(3)
          .map(
            (e) =>
                '${shortDay(NptDate.parseDay(e.key))} ${Money.format(e.value)}',
          )
          .join(', '),
      insight: h.insight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final m in months) ...[
            if (months.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: s2, bottom: s2),
                child: ExcludeSemantics(
                  child: Text(
                    '${monthName(m.month)} ${m.year}',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ),
            _MonthGrid(
              month: m,
              heat: h,
              today: env.today,
              small: months.length > 1,
            ),
          ],
          const SizedBox(height: s3),
          const ExcludeSemantics(child: _HeatKey()),
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.heat,
    required this.today,
    required this.small,
  });

  final DateTime month;
  final Heatmap heat;
  final String today;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = context.rasid;
    final theme = Theme.of(context);
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    final lead = month.weekday % 7;
    final maxCell = small ? 28.0 : 40.0;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 7 * maxCell + 6 * 4),
        child: Column(
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  for (final d in _weekdays)
                    Expanded(
                      child: Center(
                        child: Text(
                          d.substring(0, 1),
                          style: axisStyle(context),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: s1),
            GridView.count(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [
                for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                for (var d = 1; d <= days; d++)
                  _cell(
                    context,
                    c,
                    theme,
                    DateTime.utc(month.year, month.month, d),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    RasidColors c,
    ThemeData theme,
    DateTime day,
  ) {
    final key = NptDate.formatDay(day);
    if (!heat.period.contains(key)) return const SizedBox.shrink();
    final level = heat.levels[key] ?? 0;
    final spent = heat.byDay[key];
    final future = key.compareTo(today) > 0;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label:
          '${_fullWeekdays[day.weekday % 7]} ${day.day} ${monthName(day.month)}, '
          '${spent == null ? 'no spending' : Money.format(spent)}',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => showDaySheet(context, day),
        child: Ink(
          decoration: BoxDecoration(
            color: c.heat[level],
            borderRadius: BorderRadius.circular(8),
            border: key == today ? Border.all(color: c.accent, width: 2) : null,
          ),
          child: Center(
            child: Text(
              '${day.day}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: level >= 3
                    ? (theme.brightness == Brightness.dark
                          ? const Color(0xFF00382F)
                          : Colors.white)
                    : theme.colorScheme.onSurface.withValues(
                        alpha: future ? 0.5 : 1,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeatKey extends StatelessWidget {
  const _HeatKey();

  @override
  Widget build(BuildContext context) {
    final c = context.rasid;
    final style = axisStyle(context);
    return Row(
      children: [
        Text('Less', style: style),
        const SizedBox(width: s2),
        for (final color in c.heat)
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        const SizedBox(width: s1),
        Text('More', style: style),
      ],
    );
  }
}

/// V9: average spend for each day of the week.
class WeekdayCard extends StatelessWidget {
  const WeekdayCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final w = env.view.insights.weekday!;
    final scheme = Theme.of(context).colorScheme;
    final style = axisStyle(context);
    final highest = w.averagePaisa.reduce(math.max);
    final order = [for (var i = 0; i < 7; i++) i]
      ..sort((a, b) => w.averagePaisa[b].compareTo(w.averagePaisa[a]));
    return ReportCard(
      key: const Key('report.weekday'),
      title: 'Your week',
      subtitle: 'Average spend on each day over the last 13 weeks',
      values: order
          .take(3)
          .map((i) => '${_fullWeekdays[i]} ${Money.format(w.averagePaisa[i])}')
          .join(', '),
      insight: w.insight,
      child: ChartScale(
        child: SizedBox(
          height: 168,
          child: BarChart(
            BarChartData(
              maxY: highest / 100 * 1.3,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              titlesData: FlTitlesData(
                leftTitles: noTitles,
                topTitles: noTitles,
                rightTitles: noTitles,
                bottomTitles: bottomAxis(
                  context,
                  (i) =>
                      i >= 0 && i < 7 ? Text(_weekdays[i], style: style) : null,
                ),
              ),
              barGroups: [
                for (var i = 0; i < 7; i++)
                  BarChartGroupData(
                    x: i,
                    showingTooltipIndicators: w.averagePaisa[i] > 0 ? [0] : [],
                    barRods: [
                      BarChartRodData(
                        toY: w.averagePaisa[i] / 100,
                        width: 24,
                        color: i == w.top
                            ? scheme.primary
                            : scheme.primary.withValues(alpha: 0.45),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(barRadius),
                        ),
                      ),
                    ],
                  ),
              ],
              barTouchData: _valueLabels(
                style,
                (g) => Money.compact(w.averagePaisa[g]),
              ),
            ),
            duration: chartAnimation,
          ),
        ),
      ),
    );
  }
}

/// Always-on value labels above bars (compact rupees), no touch handling.
BarTouchData _valueLabels(TextStyle style, String Function(int group) text) =>
    BarTouchData(
      enabled: false,
      touchTooltipData: BarTouchTooltipData(
        getTooltipColor: (_) => Colors.transparent,
        tooltipPadding: EdgeInsets.zero,
        getTooltipItem: (group, _, _, _) => BarTooltipItem(
          text(group.x),
          style.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );

/// V10: when in the day the money goes (only bills that carry a real time).
class DayPartsCard extends StatelessWidget {
  const DayPartsCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final d = env.view.insights.dayParts!;
    final scheme = Theme.of(context).colorScheme;
    return ReportCard(
      key: const Key('report.timeofday'),
      title: 'Time of day',
      subtitle: 'From ${plural(d.basis, 'bill')} that show a time.',
      values: [
        for (var i = 0; i < 4; i++)
          if (d.sharePercent[i] > 0)
            '${dayPartNames[i]} ${d.sharePercent[i]} percent',
      ].take(3).join(', '),
      insight: d.insight,
      child: Column(
        children: [
          for (var i = 0; i < 4; i++)
            ExcludeSemantics(
              child: RankBar(
                label: '${dayPartNames[i]} · ${dayPartRanges[i]}',
                amount: '${d.sharePercent[i]}%',
                fraction: d.sharePercent[i] / 100,
                color: i == d.top
                    ? scheme.primary
                    : scheme.primary.withValues(alpha: 0.45),
              ),
            ),
        ],
      ),
    );
  }
}

/// V15: the last months as bars; the running month carries a lighter "expected" top.
class MonthsCard extends StatelessWidget {
  const MonthsCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final series = env.view.insights.months!;
    final months = series.months;
    final scheme = Theme.of(context).colorScheme;
    final c = context.rasid;
    final style = axisStyle(context);
    final projected = series.projectedCurrentPaisa;
    final highest = months.fold<int>(
      projected ?? 0,
      (m, x) => math.max(m, x.paisa),
    );
    final byValue = [...months]..sort((a, b) => b.paisa.compareTo(a.paisa));
    return ReportCard(
      key: const Key('report.months'),
      title: 'Month by month',
      values: byValue
          .take(3)
          .map((m) => '${m.label} ${Money.format(m.paisa)}')
          .join(', '),
      insight: series.insight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChartScale(
            child: SizedBox(
              height: 160,
              child: BarChart(
                BarChartData(
                  maxY: highest / 100 * 1.3,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: noTitles,
                    topTitles: noTitles,
                    rightTitles: noTitles,
                    bottomTitles: bottomAxis(
                      context,
                      (i) => i >= 0 && i < months.length
                          ? Text(
                              months[i].isPartial
                                  ? '${months[i].label}\nso far'
                                  : months[i].label,
                              textAlign: TextAlign.center,
                              style: style,
                            )
                          : null,
                      reserved: 36,
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < months.length; i++)
                      BarChartGroupData(
                        x: i,
                        showingTooltipIndicators: months[i].paisa > 0
                            ? [0]
                            : [],
                        barRods: [
                          BarChartRodData(
                            toY:
                                math.max(
                                  months[i].paisa,
                                  months[i].isPartial ? projected ?? 0 : 0,
                                ) /
                                100,
                            width: months.length > 8 ? 14 : 20,
                            color: Colors.transparent,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(barRadius),
                            ),
                            rodStackItems: [
                              BarChartRodStackItem(
                                0,
                                months[i].paisa / 100,
                                months[i].isCurrent
                                    ? scheme.primary
                                    : scheme.primary.withValues(alpha: 0.35),
                              ),
                              if (months[i].isPartial &&
                                  projected != null &&
                                  projected > months[i].paisa)
                                BarChartRodStackItem(
                                  months[i].paisa / 100,
                                  projected / 100,
                                  c.accent.withValues(alpha: 0.5),
                                ),
                            ],
                          ),
                        ],
                      ),
                  ],
                  barTouchData: _valueLabels(
                    style,
                    (g) =>
                        months[g].isPartial &&
                            projected != null &&
                            projected > months[g].paisa
                        ? '~${Money.compact(projected)}'
                        : Money.compact(months[g].paisa),
                  ),
                ),
                duration: chartAnimation,
              ),
            ),
          ),
          if (projected != null)
            Padding(
              padding: const EdgeInsets.only(top: s2),
              child: ExcludeSemantics(
                child: _KeyDot(
                  mark: Container(
                    width: 14,
                    height: 8,
                    decoration: BoxDecoration(
                      color: c.accent.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  text: 'Expected by month end',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
