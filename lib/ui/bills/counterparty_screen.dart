import 'package:flutter/material.dart';

import '../../data/counterparty_repo.dart';
import '../../data/txn_repo.dart';
import '../../domain/breakdowns.dart';
import '../../domain/dates.dart';
import '../../domain/enums.dart';
import '../../domain/insights.dart' show otherKey;
import '../../domain/models.dart';
import '../app_scope.dart';
import '../bills_controller.dart';
import '../design/bars.dart';
import '../design/cards.dart';
import '../design/chart_colors.dart';
import '../design/colors.dart';
import '../design/feedback.dart';
import '../design/format.dart';
import '../design/lists.dart';
import '../design/tokens.dart';
import 'bill_rows.dart';

String _name(Counterparty c) =>
    (c.userLabel ?? '').isEmpty ? c.displayName : c.userLabel!;

String kindLabel(CounterpartyKind k) => switch (k) {
  CounterpartyKind.merchant => 'Shop',
  CounterpartyKind.person => 'Person',
  CounterpartyKind.biller => 'Bill company',
  CounterpartyKind.wallet => 'Wallet',
  CounterpartyKind.bank => 'Bank',
};

IconData _kindIcon(CounterpartyKind k) => switch (k) {
  CounterpartyKind.merchant => Icons.storefront_rounded,
  CounterpartyKind.person => Icons.person_rounded,
  CounterpartyKind.biller => Icons.receipt_long_rounded,
  CounterpartyKind.wallet => Icons.account_balance_wallet_rounded,
  CounterpartyKind.bank => Icons.account_balance_rounded,
};

String _aliasLabel(AliasKind k) => switch (k) {
  AliasKind.merchantName => 'Name on bills',
  AliasKind.personName => 'Person name',
  AliasKind.phone => 'Phone',
  AliasKind.walletId => 'Wallet id',
  AliasKind.accountTail => 'Account ending',
  AliasKind.billerId => 'Customer number',
};

enum _Sort {
  spent('Most spent'),
  bills('Most bills'),
  name('A–Z');

  const _Sort(this.label);
  final String label;
}

/// Every shop and person the bills named; sorted by spending, bill count or name.
class CounterpartyListScreen extends StatefulWidget {
  const CounterpartyListScreen({super.key});

  @override
  State<CounterpartyListScreen> createState() => _CounterpartyListScreenState();
}

class _CounterpartyListScreenState extends State<CounterpartyListScreen> {
  List<CounterpartySummary>? _rows;
  var _sort = _Sort.spent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rows == null) {
      _load();
    }
  }

  Future<void> _load() async {
    final rows = await AppScope.of(context).bills.counterparties();
    if (mounted) {
      setState(() => _rows = rows);
    }
  }

  List<CounterpartySummary> _sorted(List<CounterpartySummary> rows) {
    final out = [...rows];
    out.sort(
      (a, b) => switch (_sort) {
        _Sort.spent => b.paisa.compareTo(a.paisa),
        _Sort.bills => b.bills.compareTo(a.bills),
        _Sort.name => _name(
          a.counterparty,
        ).toLowerCase().compareTo(_name(b.counterparty).toLowerCase()),
      },
    );
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Shops and people')),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : rows.isEmpty
          ? const Center(
              child: EmptyState(
                title: 'Nobody yet',
                body: 'Shops and people show up here once you add a bill.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                pagePadding,
                0,
                pagePadding,
                s8,
              ),
              children: [
                Wrap(
                  spacing: s2,
                  children: [
                    for (final s in _Sort.values)
                      ChoiceChip(
                        label: Text(s.label),
                        selected: _sort == s,
                        onSelected: (_) => setState(() => _sort = s),
                      ),
                  ],
                ),
                const SizedBox(height: s3),
                RasidCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, s) in _sorted(rows).indexed) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 72,
                            color: theme.colorScheme.outlineVariant,
                          ),
                        _PartyRow(
                          summary: s,
                          share: rows.fold<int>(
                            1,
                            (m, x) => x.paisa > m ? x.paisa : m,
                          ),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    CounterpartyScreen(id: s.counterparty.id),
                              ),
                            );
                            await _load();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _PartyRow extends StatelessWidget {
  const _PartyRow({
    required this.summary,
    required this.share,
    required this.onTap,
  });

  final CounterpartySummary summary;

  /// The biggest spending of any shop: the bar of this row is its part of that.
  final int share;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = summary.counterparty;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: s4, vertical: s2),
          child: Row(
            children: [
              PartyAvatar(name: _name(c), badge: _kindIcon(c.kind)),
              const SizedBox(width: s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name(c),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      '${kindLabel(c.kind)} · ${plural(summary.bills, 'bill')}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: s1),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: Stack(
                        children: [
                          Container(
                            height: 4,
                            color: scheme.surfaceContainerHighest,
                          ),
                          FractionallySizedBox(
                            widthFactor: (summary.paisa / share).clamp(
                              0.0,
                              1.0,
                            ),
                            child: Container(height: 4, color: scheme.primary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: s3),
              Text(
                Money.format(summary.paisa),
                style: theme.textTheme.titleSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One shop or person: what you spent, how often you go, what you buy, every bill, and the
/// user's own name for them.
class CounterpartyScreen extends StatefulWidget {
  const CounterpartyScreen({super.key, required this.id});
  final int id;

  @override
  State<CounterpartyScreen> createState() => _CounterpartyScreenState();
}

class _CounterpartyScreenState extends State<CounterpartyScreen> {
  CounterpartyDetail? _detail;

  BillsController get _bills => AppScope.of(context).bills;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_detail == null) {
      _load();
    }
  }

  Future<void> _load() async {
    final d = await _bills.counterparty(widget.id);
    if (mounted) {
      setState(() => _detail = d);
    }
  }

  Future<void> _rename(Counterparty c) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(counterparty: c),
    );
    if (name != null) {
      await _bills.rename(c.id, name);
      await _load();
    }
  }

  Future<void> _merge(CounterpartyDetail d) async {
    final c = d.summary.counterparty;
    final others = [
      for (final s in await _bills.counterparties())
        if (s.counterparty.id != c.id) s,
    ];
    if (!mounted) {
      return;
    }
    final target = await showModalBottomSheet<CounterpartySummary>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: pagePadding),
              child: Text(
                'Same as which one?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (others.isEmpty)
              const ListTile(title: Text('There is nobody else to join with.')),
            for (final s in others)
              ListTile(
                title: Text(_name(s.counterparty)),
                subtitle: Text(kindLabel(s.counterparty.kind)),
                onTap: () => Navigator.of(context).pop(s),
              ),
          ],
        ),
      ),
    );
    if (target == null || !mounted) {
      return;
    }
    final into = target.counterparty;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(
          'Move ${plural(d.bills.length, 'bill')} and every name of '
          '"${_name(c)}" to "${_name(into)}"? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Join them'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await _bills.merge(c.id, into.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final c = d.summary.counterparty;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final counted = [
      for (final i in d.bills)
        if (i.txn.status == Status.autoAccepted ||
            i.txn.status == Status.confirmed)
          i,
    ];
    final today = AppScope.of(context).report.today;
    final habit = visits([for (final i in counted) i.txn.localDate], today);
    final categories = {for (final k in _bills.categories) k.key: k};
    final since = d.bills.isEmpty
        ? null
        : NptDate.parseDay(d.bills.last.txn.localDate);
    final bills = d.summary.bills;
    return Scaffold(
      appBar: AppBar(),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            sliver: SliverList.list(
              children: [
                Center(
                  child: PartyAvatar(
                    name: _name(c),
                    badge: _kindIcon(c.kind),
                    size: 56,
                  ),
                ),
                const SizedBox(height: s3),
                Text(
                  _name(c),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: s2),
                Center(child: Chip(label: Text(kindLabel(c.kind)))),
                if ((c.userLabel ?? '').isNotEmpty)
                  Text(
                    'Bills say ${c.displayName}',
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                const SizedBox(height: s3),
                Text(
                  Money.format(d.summary.paisa),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall,
                ),
                Text(
                  since == null || bills == 0
                      ? 'No counted bills yet'
                      : '${plural(bills, 'bill')} since ${since.day} ${monthName(since.month).substring(0, 3)} · avg ${Money.format(d.summary.paisa ~/ bills)}',
                  textAlign: TextAlign.center,
                  style: muted,
                ),
                const SizedBox(height: s4),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: s3,
                  runSpacing: s2,
                  children: [
                    FilledButton.tonal(
                      onPressed: () => _rename(c),
                      child: const Text('Rename'),
                    ),
                    OutlinedButton(
                      onPressed: () => _merge(d),
                      child: const Text('Merge with…'),
                    ),
                  ],
                ),
                const SizedBox(height: sectionGap - cardGap),
                if (habit != null) ...[
                  const SizedBox(height: cardGap),
                  RasidCard(
                    key: const Key('party.visits'),
                    title: 'Visits',
                    subtitle: 'Bills per week, last 12 weeks',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MiniBars(values: habit.weekly, barWidth: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '12 weeks ago',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              'This week',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: s4),
                        InsightLine(text: habit.insight),
                      ],
                    ),
                  ),
                ],
                ..._mix(context, counted, categories),
                if (d.aliases.isNotEmpty) ...[
                  const SizedBox(height: cardGap),
                  RasidCard(
                    padding: EdgeInsets.zero,
                    child: ExpansionTile(
                      title: const Text('How bills name them'),
                      shape: const Border(),
                      collapsedShape: const Border(),
                      children: [
                        for (final (kind, value) in d.aliases)
                          ListTile(
                            dense: true,
                            title: Text(value),
                            subtitle: Text(_aliasLabel(kind)),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          for (final (month, items) in _byMonth(d.bills)) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: pagePadding),
              sliver: SliverToBoxAdapter(child: SectionLabel(month)),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                pagePadding,
                0,
                pagePadding,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: RasidCard(
                  padding: EdgeInsets.zero,
                  child: BillRows(
                    items: items,
                    categories: categories,
                    dateBlock: true,
                  ),
                ),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: s8)),
        ],
      ),
    );
  }

  /// "What was bought": one stacked bar by category, only when there is more than one.
  List<Widget> _mix(
    BuildContext context,
    List<TxnListItem> counted,
    Map<String, Category> categories,
  ) {
    final sums = rankedSums([
      for (final i in counted)
        if (i.txn.direction != Direction.incoming || i.txn.isRefund)
          (i.categoryKey, spendTotal([i])),
    ]).where((e) => e.$2 > 0).toList();
    if (sums.length < 2) return const [];
    final total = sums.fold<int>(0, (a, e) => a + e.$2);
    final shown = sums.take(5).toList();
    final rest = total - shown.fold<int>(0, (a, e) => a + e.$2);
    final keys = [for (final e in shown) e.$1, if (rest > 0) otherKey];
    final slots = chartColors(
      keys,
      {
        for (final e in shown)
          if (categories[e.$1] != null) e.$1: categories[e.$1]!.colorIndex,
      },
      otherKeys: const {otherKey, 'uncategorised', 'other_expense'},
    );
    final palette = context.rasid.chart;
    String name(String k) => k == otherKey ? 'Other' : categories[k]?.name ?? k;
    final paisa = [for (final e in shown) e.$2, if (rest > 0) rest];
    return [
      const SizedBox(height: cardGap),
      RasidCard(
        key: const Key('party.mix'),
        title: 'What you buy here',
        child: ShareBar(
          items: [
            for (var i = 0; i < keys.length; i++)
              LegendItem(
                name(keys[i]),
                (paisa[i] * 100 / total).round(),
                palette[slots[keys[i]]!],
              ),
          ],
          weights: paisa,
        ),
      ),
    ];
  }

  /// Newest first, split into runs of one calendar month ("December 2026").
  List<(String, List<TxnListItem>)> _byMonth(List<TxnListItem> items) {
    final out = <(String, List<TxnListItem>)>[];
    for (final i in items) {
      final d = NptDate.parseDay(i.txn.localDate);
      final label = '${monthName(d.month)} ${d.year}';
      if (out.isNotEmpty && out.last.$1 == label) {
        out.last.$2.add(i);
      } else {
        out.add((label, [i]));
      }
    }
    return out;
  }
}

/// Owns its text controller so it is disposed only after the dialog has left the screen.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.counterparty});
  final Counterparty counterparty;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(
    text: widget.counterparty.userLabel ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Your name for this one'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(
        hintText: 'For example: Ram - flatmate',
        helperText: 'Bills still say ${widget.counterparty.displayName}.',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Save'),
      ),
    ],
  );
}
