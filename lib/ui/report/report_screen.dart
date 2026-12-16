import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../domain/dates.dart';
import '../../domain/report_view.dart';
import '../app_scope.dart';
import '../design/cards.dart';
import '../design/colors.dart';
import '../design/feedback.dart';
import '../design/format.dart';
import '../design/tokens.dart';
import '../report_controller.dart';
import 'people_cards.dart';
import 'report_card.dart';
import 'time_cards.dart';
import 'where_cards.dart';

const _kinds = [
  PeriodKind.week,
  PeriodKind.month,
  PeriodKind.quarter,
  PeriodKind.year,
  PeriodKind.custom,
];
const _kindLabels = ['Week', 'Month', '3 months', 'Year', 'Custom…'];

/// The home screen: where the money went, as a scrolling dashboard for a week, month,
/// 3 months, year or any run of days.
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, required this.onCheck, required this.onAdd});

  /// Open the review queue / the Add tab.
  final VoidCallback onCheck, onAdd;

  @override
  Widget build(BuildContext context) {
    final report = AppScope.of(context).report;
    return Scaffold(
      body: ListenableBuilder(
        listenable: report,
        builder: (context, _) {
          final view = report.view;
          final scale = MediaQuery.textScalerOf(context);
          return RefreshIndicator(
            onRefresh: report.load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                const SliverAppBar.medium(title: Text('Report'), pinned: true),
                if (view != null && report.hasBills)
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _PeriodHeader(
                      extent: 52 + scale.scale(46).clamp(48, 80) + 4,
                      child: _Period(report: report, view: view),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    pagePadding,
                    s3,
                    pagePadding,
                    s8,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      ..._body(context, report, view),
                    ]),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    ReportController report,
    ReportView? view,
  ) {
    const gap = SizedBox(height: cardGap);
    if (view == null) {
      return [
        if (report.failed)
          const RasidCard(
            child: Text('Couldn\'t build the report. Pull down to try again.'),
          )
        else
          const _ReportSkeleton(),
      ];
    }
    if (!report.hasBills) {
      return [_FirstBill(onAdd: onAdd)];
    }
    final env = ReportEnv(view, report.categories, today: report.today);
    final ins = view.insights;
    final m = view.model;
    final thin = m.countedRecords < 5;
    final cards = <Widget>[
      _ReviewStrip(onCheck: onCheck),
      _Hero(env: env, report: report),
      if (view.isEmpty)
        const RasidCard(child: Text('No counted bills in this period.'))
      else ...[
        if (!thin &&
            view.summary.where((l) => !l.startsWith('Biggest:')).isNotEmpty)
          _InsightPager(
            lines: [
              for (final l in view.summary)
                if (!l.startsWith('Biggest:')) l,
            ],
          ),
        if (ins.category != null)
          WhereCard(key: ValueKey(view.period.startLocal), env: env),
        if (!thin) ...[
          if (ins.stacked != null || ins.pace != null) DayByDayCard(env: env),
          if (ins.heatmap != null) CalendarCard(env: env),
          if (ins.movers != null) MoversCard(env: env),
          if (ins.inOut != null) InOutCard(env: env),
          if (ins.source != null) SourcesCard(env: env),
          if (ins.weekday != null) WeekdayCard(env: env),
          if (ins.dayParts != null) DayPartsCard(env: env),
          if (ins.payees != null) PayeesCard(env: env),
          if (ins.regulars != null) RegularsCard(env: env),
        ],
        if (m.biggest.isNotEmpty) BiggestCard(env: env),
        if (thin)
          RasidCard(
            key: const Key('report.more'),
            child: Text(
              'Add ${plural(5 - m.countedRecords, 'more bill')} to see patterns.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          )
        else if (ins.months != null)
          MonthsCard(env: env),
      ],
      _Footer(counted: m.countedRecords),
    ];
    return [
      for (final c in cards) ...[c, gap],
    ];
  }
}

class _PeriodHeader extends SliverPersistentHeaderDelegate {
  _PeriodHeader({required this.extent, required this.child});

  final double extent;
  final Widget child;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: overlaps ? scheme.outlineVariant : Colors.transparent,
          ),
        ),
      ),
      child: child,
    );
  }

  @override
  bool shouldRebuild(_PeriodHeader old) =>
      old.extent != extent || old.child != child;
}

class _Period extends StatelessWidget {
  const _Period({required this.report, required this.view});

  final ReportController report;
  final ReportView view;

  Future<void> _pickRange(BuildContext context) async {
    final today = NptDate.parseDay(report.today);
    final first = report.firstDay == null
        ? DateTime(today.year - 1, today.month, today.day)
        : DateTime.parse(report.firstDay!);
    final current = report.kind == PeriodKind.custom ? view.period : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: DateTime(today.year, today.month, today.day),
      initialDateRange: current == null
          ? null
          : DateTimeRange(
              start: DateTime(
                current.startLocal.year,
                current.startLocal.month,
                current.startLocal.day,
              ),
              end: DateTime(
                current.endLocalExclusive.year,
                current.endLocalExclusive.month,
                current.endLocalExclusive.day - 1,
              ),
            ),
    );
    if (picked != null) {
      report.setCustom(
        DateTime.utc(picked.start.year, picked.start.month, picked.start.day),
        DateTime.utc(picked.end.year, picked.end.month, picked.end.day),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = view.period;
    return PeriodBar(
      labels: _kindLabels,
      selected: _kinds.indexOf(report.kind),
      onSelected: (i) => _kinds[i] == PeriodKind.custom
          ? _pickRange(context)
          : report.setKind(_kinds[i]),
      title: periodLabel(p),
      subtitle: BsDisplay.monthsLabel(
        p.startLocal,
        p.endLocalExclusive.subtract(const Duration(days: 1)),
      ),
      onPrevious: report.goPrevious,
      onNext: report.canGoNext ? report.goNext : null,
    );
  }
}

/// Bills waiting for a check stay out of the numbers until confirmed, so say so on top.
class _ReviewStrip extends StatelessWidget {
  const _ReviewStrip({required this.onCheck});

  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final review = AppScope.of(context).review;
    return ListenableBuilder(
      listenable: review,
      builder: (context, _) {
        final queue = review.queue;
        if (queue.isEmpty) {
          return const SizedBox.shrink();
        }
        final paisa = queue
            .where((i) => i.txn.currency == 'NPR')
            .fold(0, (sum, i) => sum + (i.txn.amountPaisa ?? 0));
        final c = context.rasid;
        return Padding(
          padding: const EdgeInsets.only(bottom: 0),
          child: Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(cardRadius),
              side: BorderSide(color: c.warning),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(s4, s1, s2, s1),
                child: Row(
                  children: [
                    Icon(Icons.warning_rounded, color: c.warning),
                    const SizedBox(width: s3),
                    Expanded(
                      child: Text(
                        '${plural(queue.length, 'bill')} to check · ${Money.format(paisa)} not counted yet',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    TextButton(onPressed: onCheck, child: const Text('Check')),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.env, required this.report});

  final ReportEnv env;
  final ReportController report;

  @override
  Widget build(BuildContext context) {
    final view = env.view;
    final ins = view.insights;
    final p = view.period;
    final change = view.changePercent;
    final against = view.comparedWith.startsWith('same')
        ? 'the ${view.comparedWith}'
        : view.comparedWith;
    final deltaText = change == null || change == 0
        ? null
        : '${change.abs()}% ${change > 0 ? 'more' : 'less'} than $against';
    final proj = ins.projection;
    final stats = [
      if (proj != null) '${Money.format(proj.averagePerDayPaisa)} a day',
      if (proj?.insight != null)
        proj!.insight!.replaceFirst(RegExp(r'\.$'), ''),
    ];
    final label = p.kind == PeriodKind.week ? 'Spent this week' : 'Spent';
    return HeroCard(
      label: label,
      amountPaisa: view.model.expensePaisa,
      countKey: '${p.kind.name}-${NptDate.formatDay(p.startLocal)}',
      semanticsLabel:
          '$label ${Money.format(view.model.expensePaisa)}${deltaText == null ? '' : ', $deltaText'}.'
          '${stats.isEmpty ? '' : ' ${stats.join('. ')}.'}',
      delta: deltaText == null
          ? null
          : DeltaPill(onHero: true, up: change! > 0, text: deltaText),
      current: ins.pace?.current.map((v) => v.toDouble()).toList(),
      previous: ins.pace?.previous?.map((v) => v.toDouble()).toList(),
      projected: ins.projection?.projectedPaisa?.toDouble(),
      spanDays: p.dayCount,
      stats: stats,
      onTap: () => openBills(context, env.filter('All bills')),
    );
  }
}

/// Up to three plain-language sentences, one card at a time.
class _InsightPager extends StatefulWidget {
  const _InsightPager({required this.lines});

  final List<String> lines;

  @override
  State<_InsightPager> createState() => _InsightPagerState();
}

class _InsightPagerState extends State<_InsightPager> {
  var _page = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge!;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final textWidth = box.maxWidth - 2 * s4 - 32 - s3;
        var tallest = 0.0;
        for (final l in widget.lines) {
          final painter = TextPainter(
            text: TextSpan(text: l, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout(maxWidth: textWidth);
          if (painter.height > tallest) tallest = painter.height;
        }
        final height = (tallest + 2 * s4 + 6).clamp(88.0, double.infinity);
        return Column(
          children: [
            SizedBox(
              height: height,
              child: PageView(
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final l in widget.lines)
                    RasidCard(
                      padding: const EdgeInsets.all(s4),
                      child: InsightLine(text: l),
                    ),
                ],
              ),
            ),
            if (widget.lines.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: s2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < widget.lines.length; i++)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == _page
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outline,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.counted});

  final int counted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final review = AppScope.of(context).review;
    return ListenableBuilder(
      listenable: review,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: s2),
        child: Text(
          'Counted: ${plural(counted, 'bill')}.'
          '${review.queue.isEmpty ? '' : ' Not counted: ${review.queue.length} waiting for a check.'}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _ReportSkeleton extends StatelessWidget {
  const _ReportSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Skeleton(height: 210, radius: heroRadius),
      SizedBox(height: cardGap),
      Skeleton(height: 300, radius: cardRadius),
      SizedBox(height: cardGap),
      Skeleton(height: 240, radius: cardRadius),
    ],
  );
}

/// First run: one next step, and a faded sketch of what the report will look like.
class _FirstBill extends StatelessWidget {
  const _FirstBill({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.rasid;
    return Column(
      children: [
        EmptyState(
          title: 'Your report starts with one bill',
          body: 'Rasid reads a bill photo or payment screenshot and adds it here.',
          actionLabel: 'Add a bill',
          onAction: onAdd,
        ),
        const SizedBox(height: s4),
        ExcludeSemantics(
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.3,
              child: Column(
                children: [
                  HeroCard(
                    label: 'Spent',
                    amountPaisa: 3882800,
                    delta: const DeltaPill(
                      onHero: true,
                      up: false,
                      text: '24% less than last month',
                    ),
                    current: const [0, 3, 5, 9, 12, 14, 20, 24, 27, 33, 38],
                    stats: const ['Rs 2,773 a day'],
                  ),
                  const SizedBox(height: cardGap),
                  RasidCard(
                    title: 'Where it went',
                    child: SizedBox(
                      height: 150,
                      child: PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 44,
                          pieTouchData: PieTouchData(enabled: false),
                          sections: [
                            for (final (i, v) in const [
                              40.0,
                              25.0,
                              20.0,
                              15.0,
                            ].indexed)
                              PieChartSectionData(
                                value: v,
                                color: c.chart[const [0, 1, 2, 10][i]],
                                radius: 22,
                                showTitle: false,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
