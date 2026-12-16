import 'package:flutter/material.dart';

import '../../data/txn_repo.dart';
import '../../domain/dates.dart';
import '../../domain/insights.dart' show shortDay;
import '../app_scope.dart';
import '../bills/bill_rows.dart' show openBill;
import '../design/cards.dart';
import '../design/colors.dart';
import '../design/feedback.dart';
import '../design/format.dart';
import '../design/lists.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../review_controller.dart';
import 'doubt.dart';

/// The queue of records the app is not sure about; they stay out of reports until confirmed.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key, required this.onOpenProfile});

  /// Opens the owner-profile form (the banner's button).
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final review = AppScope.of(context).review;
    return Scaffold(
      body: ListenableBuilder(
        listenable: review,
        builder: (context, _) => CustomScrollView(
          slivers: [
            const SliverAppBar.medium(title: Text('Check bills'), pinned: true),
            if (!review.loaded)
              const SliverPadding(
                padding: EdgeInsets.all(pagePadding),
                sliver: SliverToBoxAdapter(
                  child: Skeleton(height: 220, radius: cardRadius),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  pagePadding,
                  s1,
                  pagePadding,
                  s8,
                ),
                sliver: SliverList.list(children: _content(context, review)),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, ReviewController review) {
    final theme = Theme.of(context);
    final queue = review.queue;
    final paisa = queue
        .where((i) => i.txn.currency == 'NPR')
        .fold(0, (sum, i) => sum + (i.txn.amountPaisa ?? 0));
    return [
      if (review.profileMissing) ...[
        RasidCard(
          padding: const EdgeInsets.fromLTRB(s5, s3, s3, s3),
          child: Row(
            children: [
              const Icon(Icons.person_add_alt_1_rounded),
              const SizedBox(width: s3),
              Expanded(
                child: Text(
                  'Add your name and phone so we can tell what you paid from what you received.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              TextButton(onPressed: onOpenProfile, child: const Text('Set up')),
            ],
          ),
        ),
        const SizedBox(height: cardGap),
      ],
      if (queue.isEmpty)
        const EmptyState(
          done: true,
          title: 'All checked',
          body: 'New bills that need a look will show up here.',
        )
      else ...[
        RasidCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${plural(queue.length, 'bill')} · ${Money.format(paisa)} not counted yet',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: s1),
              Text(
                "Each takes a few seconds. Fix what's wrong, then tap Looks right.",
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: cardGap),
        RasidCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, item) in queue.indexed) ...[
                if (i > 0) const Divider(indent: 72),
                _QueueRow(item: item),
              ],
            ],
          ),
        ),
      ],
    ];
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({required this.item});
  final TxnListItem item;

  @override
  Widget build(BuildContext context) {
    final t = item.txn;
    final theme = Theme.of(context);
    final first = t.reasons.firstOrNull;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: s4, vertical: s1),
      leading: IconCircle(
        icon: first == null ? Icons.help_outline_rounded : doubtIcon(first),
        color: context.rasid.warning,
      ),
      title: Text(
        item.counterpartyName ?? 'Unknown',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall,
      ),
      subtitle: Text(
        first?.sentence ?? 'Needs a look',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            t.amountPaisa == null ? '?' : Money.format(t.amountPaisa!),
            style: RasidText.amountRow,
          ),
          Text(
            shortDay(NptDate.parseDay(t.localDate)),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      onTap: () => openBill(context, t.id),
    );
  }
}
