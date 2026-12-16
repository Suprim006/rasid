import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/enums.dart';
import '../../domain/insights.dart';
import '../design/category_icons.dart';
import '../design/cards.dart';
import '../design/chart_colors.dart';
import '../design/colors.dart';
import '../design/format.dart';
import '../design/lists.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import 'report_card.dart';

const _other = {otherKey, 'uncategorised', 'other_expense'};

/// Palette colours for [slices], collision free (DESIGN_SPEC b4).
List<Color> sliceColors(
  BuildContext context,
  List<GroupSlice> slices,
  ReportEnv env,
  GroupBy by,
) {
  final slots = chartColors(
    [for (final s in slices) s.key],
    {
      if (by == GroupBy.category)
        for (final s in slices)
          if (env.categories[s.key] != null)
            s.key: env.categories[s.key]!.colorIndex,
    },
    otherKeys: _other,
  );
  final palette = context.rasid.chart;
  return [for (final s in slices) palette[slots[s.key]!]];
}

String _top3(Groups g) => g.slices
    .take(3)
    .map((s) => '${s.name} ${Money.format(s.paisa)}')
    .join(', ');

/// V2 + V3: the donut with its group-by switch, and the ranked bars that act as its legend.
class WhereCard extends StatefulWidget {
  const WhereCard({super.key, required this.env});

  final ReportEnv env;

  @override
  State<WhereCard> createState() => _WhereCardState();
}

class _WhereCardState extends State<WhereCard> {
  var _by = GroupBy.category;
  int? _selected;

  Groups? get _groups {
    final i = widget.env.view.insights;
    return switch (_by) {
      GroupBy.category => i.category,
      GroupBy.shop => i.shop,
      GroupBy.source => i.source,
    };
  }

  void _open(GroupSlice s) {
    final env = widget.env;
    switch (_by) {
      case GroupBy.category:
        openBills(context, env.filter(s.name, categoryKey: s.key));
      case GroupBy.shop:
        if (s.counterpartyId != null) {
          openBills(
            context,
            env.filter(s.name, counterpartyId: s.counterpartyId),
          );
        }
      case GroupBy.source:
        openBills(
          context,
          env.filter(s.name, source: enumFromKey(SourceType.values, s.key)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final g = _groups!;
    final colors = sliceColors(context, g.slices, widget.env, _by);
    final top = g.slices.first.paisa;
    return ReportCard(
      key: const Key('report.where'),
      title: 'Where it went',
      values: _top3(g),
      insight: g.insight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: s2,
            children: [
              for (final (by, label) in const [
                (GroupBy.category, 'Category'),
                (GroupBy.shop, 'Shop'),
                (GroupBy.source, 'Source'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _by == by,
                  onSelected: (_) => setState(() {
                    _by = by;
                    _selected = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: s3),
          ChartScale(
            child: _Donut(
              key: ValueKey(_by),
              slices: g.slices,
              colors: colors,
              total: g.totalPaisa,
              selected: _selected,
              onSlice: (i) {
                HapticFeedback.selectionClick();
                if (_selected == i) {
                  _open(g.slices[i]);
                } else {
                  setState(() => _selected = i);
                }
              },
            ),
          ),
          const SizedBox(height: s2),
          for (var i = 0; i < g.slices.length; i++)
            Semantics(
              button: !g.slices[i].isOther,
              excludeSemantics: true,
              label:
                  '${g.slices[i].name}, ${Money.format(g.slices[i].paisa)}, ${g.slices[i].percent} percent.'
                  '${g.slices[i].isOther ? '' : ' Double tap to see bills.'}',
              child: RankBar(
                label: g.slices[i].name,
                amount: Money.format(g.slices[i].paisa),
                note: '${g.slices[i].percent}%',
                fraction: g.slices[i].paisa / top,
                color: colors[i],
                delta: g.slices[i].deltaPercent == null
                    ? null
                    : DeltaPill(
                        small: true,
                        up: g.slices[i].deltaPercent! > 0,
                        text: '${g.slices[i].deltaPercent!.abs()}%',
                      ),
                onTap: g.slices[i].isOther ? null : () => _open(g.slices[i]),
              ),
            ),
          if (_by == GroupBy.source)
            Padding(
              padding: const EdgeInsets.only(top: s2),
              child: Text(
                'Wallet payments include eSewa, Khalti and Fonepay screenshots.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    super.key,
    required this.slices,
    required this.colors,
    required this.total,
    required this.selected,
    required this.onSlice,
  });

  final List<GroupSlice> slices;
  final List<Color> colors;
  final int total;
  final int? selected;
  final ValueChanged<int> onSlice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final instant = MediaQuery.disableAnimationsOf(context);
    final sel = selected == null ? null : slices[selected!];
    return SizedBox(
      height: 184,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: instant ? 1 : 0, end: 1),
        duration: instant ? Duration.zero : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => Stack(
          alignment: Alignment.center,
          children: [
            PieChart(
              PieChartData(
                startDegreeOffset: -90,
                sectionsSpace: 2,
                centerSpaceRadius: 58,
                sections: [
                  for (var i = 0; i < slices.length; i++)
                    PieChartSectionData(
                      value: slices[i].paisa.toDouble(),
                      color: selected == null || selected == i
                          ? colors[i]
                          : colors[i].withValues(alpha: 0.4),
                      radius: selected == i ? 28 : 22,
                      showTitle: false,
                    ),
                  if (t < 1)
                    PieChartSectionData(
                      value: total * (1 - t) / math.max(t, 0.001),
                      color: Colors.transparent,
                      radius: 22,
                      showTitle: false,
                    ),
                ],
                pieTouchData: PieTouchData(
                  touchCallback: (event, response) {
                    final i = response?.touchedSection?.touchedSectionIndex;
                    if (event is FlTapUpEvent &&
                        i != null &&
                        i >= 0 &&
                        i < slices.length) {
                      onSlice(i);
                    }
                  },
                ),
              ),
              duration: const Duration(milliseconds: 180),
            ),
            IgnorePointer(
              child: SizedBox(
                width: 104,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (sel != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          sel.name,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Money.format(sel?.paisa ?? total),
                        style: rs(20, 800, height: 1.2, numbers: true),
                      ),
                    ),
                    Text(
                      sel == null ? 'spent' : '${sel.percent}%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// V8: one 100% bar split by how the bills came in, then a legend with amounts.
class SourcesCard extends StatelessWidget {
  const SourcesCard({super.key, required this.env});

  final ReportEnv env;

  @override
  Widget build(BuildContext context) {
    final g = env.view.insights.source!;
    final theme = Theme.of(context);
    final colors = sliceColors(context, g.slices, env, GroupBy.source);
    return ReportCard(
      key: const Key('report.sources'),
      title: 'How you paid',
      values: _top3(g),
      insight: g.insight,
      child: Column(
        children: [
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 20,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < g.slices.length; i++) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(
                        flex: math.max(1, g.slices[i].paisa),
                        child: ColoredBox(color: colors[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: s2),
          for (var i = 0; i < g.slices.length; i++)
            Semantics(
              button: true,
              excludeSemantics: true,
              label:
                  '${g.slices[i].name}, ${Money.format(g.slices[i].paisa)}, ${g.slices[i].percent} percent. Double tap to see bills.',
              child: InkWell(
                onTap: () => openBills(
                  context,
                  env.filter(
                    g.slices[i].name,
                    source: enumFromKey(SourceType.values, g.slices[i].key),
                  ),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: colors[i].withValues(alpha: 0.14),
                        child: Icon(
                          sourceIcon(g.slices[i].key),
                          size: 18,
                          color: colors[i],
                        ),
                      ),
                      const SizedBox(width: s3),
                      Expanded(
                        child: Text(
                          g.slices[i].name,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        Money.format(g.slices[i].paisa),
                        style: RasidText.amountSmall,
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${g.slices[i].percent}%',
                          textAlign: TextAlign.end,
                          style: RasidText.amountSmall.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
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
