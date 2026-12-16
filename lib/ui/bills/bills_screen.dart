import 'package:flutter/material.dart';

import '../../domain/enums.dart';
import '../../domain/models.dart';
import '../app_scope.dart';
import '../bills_controller.dart';
import '../design/cards.dart';
import '../design/feedback.dart';
import '../design/format.dart';
import '../design/tokens.dart';
import '../review/review_card.dart' show directionLabel;
import 'bill_rows.dart';
import 'counterparty_screen.dart';

/// Every bill, newest first, grouped by day, with filters by period, category, source, type
/// and a search box.
class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key, required this.onAdd});

  /// Opens the Add tab (the empty state's button).
  final VoidCallback onAdd;

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  BillsController get _bills => AppScope.of(context).bills;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bills.load());
  }

  /// A bottom sheet of [options]; the first row, [any], clears the filter.
  Future<void> _choose<T>({
    required String title,
    required String any,
    required List<(T, String)> options,
    required T? current,
    required Future<void> Function(T?) apply,
  }) async {
    final picked = await showModalBottomSheet<(T?,)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: s4),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, s2),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          RadioGroup<T?>(
            groupValue: current,
            onChanged: (v) => Navigator.of(context).pop((v,)),
            child: Column(
              children: [
                RadioListTile<T?>(value: null, title: Text(any)),
                for (final (value, label) in options)
                  RadioListTile<T?>(value: value, title: Text(label)),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked != null) {
      await apply(picked.$1);
    }
  }

  void _clear(BillsController bills) {
    _search.clear();
    bills.clearFilters();
  }

  @override
  Widget build(BuildContext context) {
    final bills = _bills;
    final theme = Theme.of(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: bills,
        builder: (context, _) {
          final categories = {for (final c in bills.categories) c.key: c};
          return CustomScrollView(
            slivers: [
              SliverAppBar.medium(
                title: const Text('Bills'),
                pinned: true,
                actions: [
                  IconButton(
                    tooltip: 'Shops and people',
                    icon: const Icon(Icons.storefront_rounded),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CounterpartyListScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  pagePadding,
                  s1,
                  pagePadding,
                  s3,
                ),
                sliver: SliverToBoxAdapter(
                  child: SearchBar(
                    controller: _search,
                    hintText: 'Search a shop, person or amount',
                    leading: const Icon(Icons.search_rounded),
                    elevation: const WidgetStatePropertyAll(0),
                    backgroundColor: WidgetStatePropertyAll(
                      theme.colorScheme.surfaceContainerHighest,
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(chipRadius),
                      ),
                    ),
                    constraints: const BoxConstraints(minHeight: 52),
                    onChanged: bills.setSearch,
                    trailing: [
                      if (_search.text.isNotEmpty)
                        IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _search.clear();
                            bills.setSearch('');
                          },
                        ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _chips(bills)),
              ..._body(context, bills, categories),
              const SliverToBoxAdapter(child: SizedBox(height: s8)),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    BillsController bills,
    Map<String, Category> categories,
  ) {
    if (bills.failed) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(pagePadding),
          sliver: SliverToBoxAdapter(
            child: RasidCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Couldn't load your bills."),
                  TextButton(
                    onPressed: bills.load,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }
    if (!bills.loaded) {
      return [
        const SliverPadding(
          padding: EdgeInsets.all(pagePadding),
          sliver: SliverToBoxAdapter(child: _RowsSkeleton()),
        ),
      ];
    }
    if (bills.items.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: bills.filtering
                ? EmptyState(
                    title: 'No bills match these filters.',
                    body: 'Try another period or a shorter search.',
                    actionLabel: 'Clear filters',
                    onAction: () => _clear(bills),
                  )
                : EmptyState(
                    title: 'No bills yet',
                    body:
                        'Share a payment screenshot or take a photo of a bill.',
                    actionLabel: 'Add a bill',
                    onAction: widget.onAdd,
                  ),
          ),
        ),
      ];
    }
    final theme = Theme.of(context);
    final toCheck = bills.items
        .where((i) => i.txn.status == Status.needsReview)
        .length;
    final n = bills.items.length;
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(pagePadding, s1, s2, s2),
        sliver: SliverToBoxAdapter(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  [
                    bills.hasMore ? '$n+ bills' : plural(n, 'bill'),
                    '${Money.format(spendTotal(bills.items))} spent',
                    if (toCheck > 0) '$toCheck to check',
                  ].join(' · '),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (bills.filtering)
                TextButton(
                  onPressed: () => _clear(bills),
                  child: const Text('Clear filters'),
                ),
            ],
          ),
        ),
      ),
      ...daySlivers(bills.items, categories),
      if (bills.hasMore)
        SliverToBoxAdapter(
          child: Center(
            child: TextButton(
              onPressed: bills.showMore,
              child: const Text('Show more'),
            ),
          ),
        ),
    ];
  }

  Widget _chips(BillsController bills) {
    return SizedBox(
      height: 48,
      // The last 20 dp fade out, so a row that does not fit shows it can scroll.
      child: ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          colors: [Colors.black, Colors.black, Colors.transparent],
          stops: [0, 0.94, 1],
        ).createShader(r),
        blendMode: BlendMode.dstIn,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: pagePadding),
          children: [
            _chip(
              'Period',
              bills.period == BillPeriod.all ? null : bills.period.label,
              () => bills.setPeriod(BillPeriod.all),
              () => _choose<BillPeriod>(
                title: 'Period',
                any: BillPeriod.all.label,
                options: [
                  for (final p in BillPeriod.values.skip(1)) (p, p.label),
                ],
                current: bills.period == BillPeriod.all ? null : bills.period,
                apply: (v) => bills.setPeriod(v ?? BillPeriod.all),
              ),
            ),
            _chip(
              'Category',
              bills.categories
                  .where((c) => c.key == bills.categoryKey)
                  .map((c) => c.name)
                  .firstOrNull,
              () => bills.setCategory(null),
              () => _choose<String>(
                title: 'Category',
                any: 'All categories',
                options: [for (final c in bills.categories) (c.key, c.name)],
                current: bills.categoryKey,
                apply: bills.setCategory,
              ),
            ),
            _chip(
              'Source',
              bills.source == null ? null : sourceLabel(bills.source!),
              () => bills.setSource(null),
              () => _choose<SourceType>(
                title: 'Source',
                any: 'All sources',
                options: [
                  for (final s in SourceType.values) (s, sourceLabel(s)),
                ],
                current: bills.source,
                apply: bills.setSource,
              ),
            ),
            _chip(
              'Type',
              bills.direction == null ? null : directionLabel(bills.direction!),
              () => bills.setDirection(null),
              () => _choose<Direction>(
                title: 'Type',
                any: 'All types',
                options: [
                  for (final d in Direction.values) (d, directionLabel(d)),
                ],
                current: bills.direction,
                apply: bills.setDirection,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A chip that names its filter, or the chosen value with a × that clears it.
  Widget _chip(
    String label,
    String? value,
    VoidCallback clear,
    VoidCallback open,
  ) => Padding(
    padding: const EdgeInsets.only(right: s2),
    child: FilterChip(
      label: Text(value ?? label),
      selected: value != null,
      showCheckmark: false,
      deleteIcon: const Icon(Icons.close_rounded, size: 18),
      deleteButtonTooltipMessage: 'Clear $label',
      onDeleted: value == null ? null : clear,
      onSelected: (_) => open(),
    ),
  );
}

/// Six placeholder rows while the list loads.
class _RowsSkeleton extends StatelessWidget {
  const _RowsSkeleton();

  @override
  Widget build(BuildContext context) => RasidCard(
    padding: const EdgeInsets.all(s4),
    child: Column(
      children: [
        for (var i = 0; i < 6; i++)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: s2),
            child: Row(
              children: [
                Skeleton(width: 40, height: 40, radius: 20),
                SizedBox(width: s3),
                Expanded(child: Skeleton(height: 36)),
              ],
            ),
          ),
      ],
    ),
  );
}
