import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../domain/dates.dart';
import '../../domain/insights.dart';
import '../bills/counterparty_screen.dart';
import '../chart_theme.dart';
import '../design/category_icons.dart';
import '../design/colors.dart';
import '../design/format.dart';
import '../design/lists.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../review/review_card.dart';
import 'report_card.dart';

/// V6: how much each category moved against the earlier period; rises go right, falls go left.
class MoversCard extends StatelessWidget {
  const MoversCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final m = env.view.insights.movers!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final biggest = m.items.map((x) => x.deltaPaisa.abs()).reduce(math.max);
    final c = context.rasid;
    return ReportCard(
      key: const Key('report.movers'),
      title: 'Biggest changes',
      subtitle: 'Against ${env.view.comparedWith}',
      values: m.items
          .take(3)
          .map(
            (x) =>
                '${x.name} ${x.deltaPaisa > 0 ? 'up' : 'down'} ${Money.format(x.deltaPaisa.abs())}',
          )
          .join(', '),
      insight: m.insight,
      child: Column(
        children: [
          for (final x in m.items)
            ExcludeSemantics(
              child: InkWell(
                onTap: () =>
                    openBills(context, env.filter(x.name, categoryKey: x.key)),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: s2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                x.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            Text(
                              '${x.deltaPaisa > 0 ? '+' : '−'} ${Money.format(x.deltaPaisa.abs())}',
                              style: RasidText.amountSmall.copyWith(
                                color: x.deltaPaisa > 0
                                    ? scheme.onSurface
                                    : c.income,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: s2),
                        _Diverging(
                          fraction: x.deltaPaisa.abs() / biggest,
                          up: x.deltaPaisa > 0,
                          rise: scheme.onSurface,
                          fall: c.income,
                          axis: scheme.outline,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A centre line with the bar growing right (rise) or left (fall). The longest change fills its
/// half; a small one never gets shorter than [_minBar] so it can still be seen.
class _Diverging extends StatelessWidget {
  const _Diverging({
    required this.fraction,
    required this.up,
    required this.rise,
    required this.fall,
    required this.axis,
  });

  static const _minBar = 28.0;

  final double fraction;
  final bool up;
  final Color rise, fall, axis;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 16,
    child: LayoutBuilder(
      builder: (context, box) {
        final half = box.maxWidth / 2;
        final w = math.max(_minBar, half * fraction);
        return Stack(
          children: [
            Positioned(
              left: up ? half : half - w,
              width: w,
              top: 1,
              bottom: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: up ? rise : fall,
                  borderRadius: BorderRadius.circular(barRadius),
                ),
              ),
            ),
            Positioned(
              left: half - 0.5,
              width: 1,
              top: 0,
              bottom: 0,
              child: ColoredBox(color: axis),
            ),
          ],
        );
      },
    ),
  );
}

/// V7: money in against money spent, and what was kept.
class InOutCard extends StatelessWidget {
  const InOutCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final io = env.view.insights.inOut!;
    final theme = Theme.of(context);
    final c = context.rasid;
    final big = math.max(io.incomePaisa, io.expensePaisa);
    return ReportCard(
      key: const Key('report.inout'),
      title: 'Money in and out',
      values:
          'Money in ${Money.format(io.incomePaisa)}, spent ${Money.format(io.expensePaisa)}${io.headline == null ? '' : '. ${io.headline}'}',
      // The big line under the bars already says it, so the card does not say it twice.
      insight: io.headline == null ? io.insight : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (io.months.isNotEmpty)
            ChartScale(child: _PairedMonths(months: io.months))
          else
            ExcludeSemantics(
              child: Column(
                children: [
                  if (io.incomePaisa > 0)
                    RankBar(
                      label: 'Money in',
                      amount: '+ ${Money.format(io.incomePaisa)}',
                      fraction: io.incomePaisa / big,
                      color: c.income,
                      delta: Icon(
                        Icons.arrow_upward_rounded,
                        size: 16,
                        color: c.income,
                      ),
                    ),
                  RankBar(
                    label: 'Spent',
                    amount: Money.format(io.expensePaisa),
                    fraction: big == 0 ? 0 : io.expensePaisa / big,
                    color: theme.colorScheme.onSurface,
                  ),
                ],
              ),
            ),
          if (io.headline != null)
            Padding(
              padding: const EdgeInsets.only(top: s3),
              child: ExcludeSemantics(
                child: Text(
                  io.headline!,
                  style: rs(20, 800, height: 1.3, numbers: true),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PairedMonths extends StatelessWidget {
  const _PairedMonths({required this.months});

  final List<MonthInOut> months;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final income = context.rasid.income;
    final style = axisStyle(context);
    final highest = months.fold<int>(
      0,
      (m, x) => math.max(m, math.max(x.income, x.expense)),
    );
    final width = months.length > 6 ? 7.0 : 14.0;
    const top = BorderRadius.vertical(top: Radius.circular(4));
    return SizedBox(
      height: 168,
      child: BarChart(
        BarChartData(
          maxY: math.max(1, highest / 100) * 1.1,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(
            border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
          ),
          titlesData: FlTitlesData(
            leftTitles: noTitles,
            topTitles: noTitles,
            rightTitles: noTitles,
            bottomTitles: bottomAxis(context, (i) {
              if (i < 0 || i >= months.length) return null;
              final net = months[i].income - months[i].expense;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(months[i].label, style: style),
                  Text(
                    '${net >= 0 ? '+' : '-'}${Money.compact(net.abs())}',
                    style: style.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              );
            }, reserved: 40),
          ),
          barGroups: [
            for (var i = 0; i < months.length; i++)
              BarChartGroupData(
                x: i,
                barsSpace: 2,
                barRods: [
                  BarChartRodData(
                    toY: months[i].income / 100,
                    width: width,
                    color: income,
                    borderRadius: top,
                  ),
                  BarChartRodData(
                    toY: months[i].expense / 100,
                    width: width,
                    color: scheme.primary,
                    borderRadius: top,
                  ),
                ],
              ),
          ],
          barTouchData: BarTouchData(enabled: false),
        ),
        duration: chartAnimation,
      ),
    );
  }
}

/// V11: the five biggest payees with an 8-week sparkline each.
class PayeesCard extends StatelessWidget {
  const PayeesCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final p = env.view.insights.payees!;
    final theme = Theme.of(context);
    return ReportCard(
      key: const Key('report.payees'),
      title: 'Top shops and people',
      values: p.rows
          .take(3)
          .map((x) => '${x.name} ${Money.format(x.paisa)}')
          .join(', '),
      insight: p.insight,
      trailing: TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const CounterpartyListScreen(),
          ),
        ),
        child: const Text('See all'),
      ),
      child: Column(
        children: [
          for (final x in p.rows)
            Semantics(
              button: x.id != null,
              excludeSemantics: true,
              label:
                  '${x.name}, ${plural(x.count, 'bill')}, ${Money.format(x.paisa)}.',
              child: InkWell(
                onTap: x.id == null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CounterpartyScreen(id: x.id!),
                        ),
                      ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: s2),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          child: Text(
                            x.name.characters.first,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: s3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                x.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                              Text(
                                '${plural(x.count, 'bill')} · avg ${Money.format(x.averagePaisa)}'
                                    .replaceAll('Rs ', 'Rs '),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: s3),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              Money.format(x.paisa),
                              style: RasidText.amountRow,
                            ),
                            const SizedBox(height: s1),
                            _Spark(
                              values: x.weekly,
                              color: theme.colorScheme.primary,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Spark extends StatelessWidget {
  const _Spark({required this.values, required this.color});

  final List<int> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final top = math.max(1, values.reduce(math.max)) / 100;
    return SizedBox(
      width: 64,
      height: 24,
      child: ExcludeSemantics(
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: values.length - 1,
            minY: 0,
            maxY: top * 1.1,
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: const FlTitlesData(show: false),
            lineTouchData: const LineTouchData(enabled: false),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (var i = 0; i < values.length; i++)
                    FlSpot(i.toDouble(), values[i] / 100),
                ],
                color: color,
                barWidth: 1.5,
                dotData: const FlDotData(show: false),
              ),
            ],
          ),
          duration: Duration.zero,
        ),
      ),
    );
  }
}

/// V12: payments that come round on a schedule, and whether this cycle's has arrived.
class RegularsCard extends StatelessWidget {
  const RegularsCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final reg = env.view.insights.regulars!;
    final theme = Theme.of(context);
    String every(Cadence c) =>
        c == Cadence.monthly ? 'Every month' : 'Every week';
    return ReportCard(
      key: const Key('report.regular'),
      title: 'Regular payments',
      values: reg.payments
          .take(3)
          .map(
            (p) =>
                '${p.name} ${Money.format(p.usualPaisa)} ${every(p.cadence).toLowerCase()}',
          )
          .join(', '),
      insight: reg.insight,
      child: Column(
        children: [
          for (final p in reg.payments)
            ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: s2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        '${every(p.cadence)} · usually ${Money.format(p.usualPaisa)} · next around ${p.nextAround.day} ${monthName(p.nextAround.month).substring(0, 3)}'
                            .replaceAll('Rs ', 'Rs '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: s2),
                      _StatusChip(
                        text: p.paidThisCycle
                            ? (p.cadence == Cadence.monthly
                                  ? 'Paid this month'
                                  : 'Paid this week')
                            : 'Not seen yet',
                        paid: p.paidThisCycle,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.text, required this.paid});

  final String text;
  final bool paid;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: s3, vertical: s1),
      decoration: BoxDecoration(
        color: paid ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(chipRadius),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: paid ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// V14: the five biggest bills; the usual outliers carry an "Unusual" tag.
class BiggestCard extends StatelessWidget {
  const BiggestCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final view = env.view;
    final rows = view.model.biggest;
    final line = view.summary
        .where((l) => l.startsWith('Biggest:'))
        .firstOrNull;
    return ReportCard(
      key: const Key('report.biggest'),
      title: 'Biggest bills',
      values: rows
          .take(3)
          .map((r) => '${r.counterpartyName} ${Money.format(r.amountPaisa)}')
          .join(', '),
      insight: line,
      child: Column(
        children: [
          for (final r in rows)
            BillRow(
              horizontalPadding: 0,
              icon: categoryIcon(env.categories[r.categoryKey]?.icon ?? ''),
              color: categoryColor(
                context,
                env.categories[r.categoryKey]?.colorIndex ?? 11,
              ),
              title: r.counterpartyName,
              subtitle:
                  '${shortDay(NptDate.parseDay(r.localDate))} · ${env.categoryName(r.categoryKey)}',
              amount: Money.format(r.amountPaisa),
              tag: view.unusualIds.contains(r.id) ? 'Unusual' : null,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReviewCard(txnId: r.id),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
