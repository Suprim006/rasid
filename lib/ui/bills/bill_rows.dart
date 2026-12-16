import 'package:flutter/material.dart';

import '../../data/txn_repo.dart';
import '../../domain/dates.dart';
import '../../domain/enums.dart';
import '../../domain/insights.dart' show shortDay;
import '../../domain/models.dart';
import '../chart_theme.dart';
import '../design/category_icons.dart';
import '../design/format.dart';
import '../design/lists.dart';
import '../design/cards.dart';
import '../design/tokens.dart';
import '../review/review_card.dart';

/// Spending the bills add up to: refunds subtract, money received and bills that are not counted
/// (waiting for a check, failed) are left out.
int spendTotal(Iterable<TxnListItem> items) {
  var sum = 0;
  for (final i in items) {
    final t = i.txn;
    if (t.status != Status.autoAccepted && t.status != Status.confirmed) {
      continue;
    }
    if (t.direction == Direction.incoming && !t.isRefund) continue;
    sum += t.isRefund ? -(t.amountPaisa ?? 0) : (t.amountPaisa ?? 0);
  }
  return sum;
}

/// Newest first, split into runs of the same local day.
List<(String, List<TxnListItem>)> byDay(List<TxnListItem> items) {
  final out = <(String, List<TxnListItem>)>[];
  for (final i in items) {
    if (out.isNotEmpty && out.last.$1 == i.txn.localDate) {
      out.last.$2.add(i);
    } else {
      out.add((i.txn.localDate, [i]));
    }
  }
  return out;
}

void openBill(BuildContext context, int id) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ReviewCard(txnId: id)));

/// Bill rows with inset dividers; each opens the bill. [dateBlock] puts the date where the
/// category circle would be and drops the date from the subtitle (a list of one shop's bills).
class BillRows extends StatelessWidget {
  const BillRows({
    super.key,
    required this.items,
    required this.categories,
    this.dateBlock = false,
  });

  final List<TxnListItem> items;
  final Map<String, Category> categories;
  final bool dateBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              indent: dateBlock ? 76 : 72,
              color: theme.colorScheme.outlineVariant,
            ),
          _row(context, items[i]),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, TxnListItem item) {
    final t = item.txn;
    final category = categories[item.categoryKey];
    final incoming = t.direction == Direction.incoming && !t.isRefund;
    final sign = incoming ? '+ ' : (t.isRefund ? '- ' : '');
    final day = NptDate.parseDay(t.localDate);
    return BillRow(
      icon: categoryIcon(category?.icon ?? ''),
      color: categoryColor(context, category?.colorIndex ?? 11),
      leading: dateBlock
          ? DateBlock(
              day: '${day.day}',
              month: monthName(day.month).substring(0, 3),
            )
          : null,
      title: dateBlock ? item.categoryName : item.counterpartyName ?? 'Unknown',
      subtitle: dateBlock
          ? sourceLabel(t.sourceType)
          : '${item.categoryName} · ${sourceLabel(t.sourceType)}',
      amount: t.amountPaisa == null
          ? '?'
          : '$sign${Money.format(t.amountPaisa!)}',
      needsCheck: t.status == Status.needsReview,
      failed: t.status == Status.failedPayment,
      received: incoming,
      onTap: () => openBill(context, t.id),
    );
  }
}

/// One card per day under a sticky day header, as slivers for a [CustomScrollView].
List<Widget> daySlivers(
  List<TxnListItem> items,
  Map<String, Category> categories,
) => [
  for (final (day, group) in byDay(items)) ...[
    DayHeader(
      label: shortDay(NptDate.parseDay(day)),
      total: Money.format(spendTotal(group)),
    ),
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, cardGap),
      sliver: SliverToBoxAdapter(
        child: RasidCard(
          padding: EdgeInsets.zero,
          child: BillRows(items: group, categories: categories),
        ),
      ),
    ),
  ],
];
