import 'package:flutter/material.dart';

import '../../data/txn_repo.dart';
import '../../domain/dates.dart';
import '../../domain/insights.dart';
import '../app_scope.dart';
import '../bills/bill_rows.dart';
import '../bills_controller.dart';
import '../design/cards.dart';
import '../design/format.dart';
import '../design/tokens.dart';

/// The bills behind a report slice, row or bar: one screen, filtered by [filter].
class FilteredBillsScreen extends StatelessWidget {
  const FilteredBillsScreen({super.key, required this.filter});

  final BillsFilter filter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(filter.title)),
      body: _BillsLoader(
        filter: filter,
        builder: (context, items) => ListView(
          padding: const EdgeInsets.all(pagePadding),
          children: [
            Text(
              filter.subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: s1),
            Text(
              '${plural(items.length, 'counted bill')} · ${Money.format(spendTotal(items))}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: s4),
            if (items.isEmpty)
              Text('No bills here.', style: theme.textTheme.bodyLarge)
            else
              RasidCard(
                padding: EdgeInsets.zero,
                child: BillRows(
                  items: items,
                  categories: AppScope.of(context).report.categories,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BillsLoader extends StatefulWidget {
  const _BillsLoader({required this.filter, required this.builder});

  final BillsFilter filter;
  final Widget Function(BuildContext, List<TxnListItem>) builder;

  @override
  State<_BillsLoader> createState() => _BillsLoaderState();
}

class _BillsLoaderState extends State<_BillsLoader> {
  List<TxnListItem>? _items;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_items == null) {
      AppScope.of(context).bills.countedBills(widget.filter).then((items) {
        if (mounted) setState(() => _items = items);
      });
    }
  }

  @override
  Widget build(BuildContext context) => _items == null
      ? const Center(child: CircularProgressIndicator())
      : widget.builder(context, _items!);
}

/// A bottom sheet with one day's counted bills.
Future<void> showDaySheet(BuildContext context, DateTime day) {
  final next = day.add(const Duration(days: 1));
  final filter = BillsFilter(
    title: shortDay(day),
    subtitle: '',
    from: NptDate.formatDay(day),
    toExclusive: NptDate.formatDay(next),
  );
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: _BillsLoader(
        filter: filter,
        builder: (context, items) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, s6),
          children: [
            Text(filter.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: s1),
            Text(
              items.isEmpty
                  ? 'No spending this day.'
                  : '${plural(items.length, 'bill')} · ${Money.format(spendTotal(items))}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: s3),
            if (items.isNotEmpty)
              RasidCard(
                padding: EdgeInsets.zero,
                child: BillRows(
                  items: items,
                  categories: AppScope.of(context).report.categories,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
