import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../domain/report_view.dart';
import '../../domain/dates.dart';
import '../../domain/enums.dart';
import '../bills_controller.dart';
import '../chart_theme.dart';
import '../design/format.dart';
import '../design/cards.dart';
import '../design/tokens.dart';
import 'drill.dart';

/// A chart card: title, the chart, then its one-line takeaway. A screen reader gets one
/// summary (`<title>. <insight>. <top values in words>.`) for the whole card; wrap the chart
/// itself in [ExcludeSemantics] and leave interactive rows (legend, ranked bars) outside it.
class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.title,
    required this.values,
    required this.child,
    this.insight,
    this.subtitle,
    this.trailing,
  });

  final String title;

  /// The top three values in words: `Rent Rs 15,000, Transport Rs 6,337, Groceries Rs 5,505`.
  final String values;
  final String? insight, subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = [title, ?insight, values]
        .where((s) => s.isNotEmpty)
        .map((s) => s.replaceFirst(RegExp(r'\.$'), ''))
        .join('. ');
    return Semantics(
      container: true,
      label: '$label.',
      child: RasidCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: ExcludeSemantics(
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (subtitle != null)
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: s1),
                  child: Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: s3),
            child,
            if (insight != null) ...[
              const SizedBox(height: s4),
              ExcludeSemantics(child: InsightLine(text: insight!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Axis labels and tooltips do not grow past 115%: fl_chart reserves fixed side widths.
class ChartScale extends StatelessWidget {
  const ChartScale({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: child,
    ),
  );
}

/// The next 1-2-5 step at or above [v]: a chart axis that ends on a round number.
double niceCeil(double v) {
  if (v <= 0) return 1;
  final pow10 = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  final m = v / pow10;
  return (m <= 1
          ? 1
          : m <= 2
          ? 2
          : m <= 5
          ? 5
          : 10) *
      pow10;
}

/// The axis top just above [v]: a multiple of a tenth of the next 1-2-5 step, so a chart whose
/// tallest bar is Rs 16,000 ends at 16K instead of 20K and keeps its height for the data.
double tightCeil(double v) {
  if (v <= 0) return 1;
  final unit = niceCeil(v) / 10;
  return (v / unit).ceil() * unit;
}

void openBills(BuildContext context, BillsFilter filter) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FilteredBillsScreen(filter: filter),
    ),
  );
}

/// What every card of one report needs: the numbers and the category names.
class ReportEnv {
  const ReportEnv(this.view, this.categories, {required this.today});

  final ReportView view;

  /// Local date of today.
  final String today;
  final Map<String, Category> categories;

  String categoryName(String key) => categories[key]?.name ?? key;

  /// A drill-down over [from]..[toExclusive] (default: the whole period).
  BillsFilter filter(
    String title, {
    String? categoryKey,
    int? counterpartyId,
    SourceType? source,
    String? from,
    String? toExclusive,
  }) => BillsFilter(
    title: title,
    subtitle: periodLabel(view.period),
    from: from ?? NptDate.formatDay(view.period.startLocal),
    toExclusive:
        toExclusive ?? NptDate.formatDay(view.period.endLocalExclusive),
    categoryKey: categoryKey,
    counterpartyId: counterpartyId,
    source: source,
  );
}

/// Left axis with three ticks: 0, half and [top] (a round 1-2-5 number), in compact rupees.
AxisTitles leftAxis(BuildContext context, double top) => AxisTitles(
  sideTitles: SideTitles(
    showTitles: true,
    reservedSize: 40,
    interval: top / 2,
    getTitlesWidget: (v, meta) => SideTitleWidget(
      meta: meta,
      child: Text(Money.compact((v * 100).round()), style: axisStyle(context)),
    ),
  ),
);

/// Bottom axis built from [label] (null hides a tick).
AxisTitles bottomAxis(
  BuildContext context,
  Widget? Function(int index) label, {
  double reserved = 28,
}) => AxisTitles(
  sideTitles: SideTitles(
    showTitles: true,
    reservedSize: reserved,
    interval: 1,
    getTitlesWidget: (v, meta) {
      final w = label(v.round());
      return w == null
          ? const SizedBox.shrink()
          : SideTitleWidget(meta: meta, child: w);
    },
  ),
);

FlGridData hairlineGrid(BuildContext context, double top) => FlGridData(
  drawVerticalLine: false,
  horizontalInterval: top / 2,
  getDrawingHorizontalLine: (_) => FlLine(
    color: Theme.of(context).colorScheme.outlineVariant,
    strokeWidth: 1,
  ),
);

const noTitles = AxisTitles();
