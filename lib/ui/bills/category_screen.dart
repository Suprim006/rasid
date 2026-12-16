import 'package:flutter/material.dart';

import '../../data/txn_repo.dart';
import '../../domain/breakdowns.dart';
import '../../domain/dates.dart';
import '../../domain/models.dart';
import '../../domain/report_view.dart';
import '../app_scope.dart';
import '../chart_theme.dart';
import '../design/bars.dart';
import '../design/category_icons.dart';
import '../design/cards.dart';
import '../design/format.dart';
import '../design/lists.dart';
import '../design/tokens.dart';
import 'bill_rows.dart';
import 'counterparty_screen.dart';

/// One category for one period: the total, the last six months, the shops it went to and the
/// bills day by day.
class CategoryScreen extends StatefulWidget {
  const CategoryScreen({
    super.key,
    required this.category,
    required this.period,
  });

  final Category category;
  final Period period;

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  List<TxnListItem>? _items;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_items == null) {
      _load();
    }
  }

  Future<void> _load() async {
    final items = await AppScope.of(context).bills
        .categoryHistory(widget.category.key);
    if (mounted) {
      setState(() => _items = items);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _items;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final category = widget.category;
    final color = categoryColor(context, category.colorIndex);
    final categories = {category.key: category};
    final from = NptDate.formatDay(widget.period.startLocal);
    final to = NptDate.formatDay(widget.period.endLocalExclusive);
    final inPeriod = [
      for (final i in all ?? const <TxnListItem>[])
        if (i.txn.localDate.compareTo(from) >= 0 &&
            i.txn.localDate.compareTo(to) < 0)
          i,
    ];
    final today = AppScope.of(context).report.today;
    final months = monthlySpend([
      for (final i in all ?? const <TxnListItem>[])
        (i.txn.localDate, spendTotal([i])),
    ], today);
    final shops = rankedSums([
      for (final i in inPeriod)
        if (i.txn.counterpartyId != null)
          ('${i.txn.counterpartyId}', spendTotal([i])),
    ]).take(5).toList();
    final names = {
      for (final i in inPeriod)
        if (i.txn.counterpartyId != null)
          '${i.txn.counterpartyId}': i.counterpartyName ?? 'Unknown',
    };
    final total = spendTotal(inPeriod);
    return Scaffold(
      appBar: AppBar(),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    pagePadding,
                    0,
                    pagePadding,
                    sectionGap,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      children: [
                        IconCircle(
                          icon: categoryIcon(category.icon),
                          color: color,
                          size: 56,
                        ),
                        const SizedBox(height: s3),
                        Text(
                          category.name,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge,
                        ),
                        Text(
                          periodLabel(widget.period),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: s2),
                        Text(
                          Money.format(total),
                          style: theme.textTheme.displaySmall,
                        ),
                        Text(
                          '${plural(inPeriod.length, 'counted bill')} in this period',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    pagePadding,
                    0,
                    pagePadding,
                    cardGap,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: RasidCard(
                      key: const Key('category.months'),
                      title: 'Last 6 months',
                      child: MiniBars(
                        values: [for (final m in months) m.paisa],
                        labels: [for (final m in months) m.label],
                        valueLabels: [
                          for (final m in months)
                            m.paisa == 0 ? '' : Money.compact(m.paisa),
                        ],
                      ),
                    ),
                  ),
                ),
                if (shops.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      pagePadding,
                      0,
                      pagePadding,
                      cardGap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: RasidCard(
                        title: 'Where it went',
                        child: Column(
                          children: [
                            for (final (id, paisa) in shops)
                              RankBar(
                                label: names[id]!,
                                amount: Money.format(paisa),
                                fraction: paisa / shops.first.$2,
                                color: color,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        CounterpartyScreen(id: int.parse(id)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ...daySlivers(inPeriod, categories),
                const SliverToBoxAdapter(child: SizedBox(height: s8)),
              ],
            ),
    );
  }
}
