import 'dart:io';

import 'package:flutter/material.dart';

import '../../domain/dates.dart';
import '../../domain/enums.dart';
import '../../domain/insights.dart' show shortDay;
import '../../domain/money.dart';
import '../../domain/reasons.dart' show Reason;
import '../../services/correction_service.dart';
import '../app_scope.dart';
import '../bills/category_screen.dart';
import '../bills/counterparty_screen.dart';
import '../chart_theme.dart';
import '../design/cards.dart';
import '../design/category_icons.dart';
import '../design/colors.dart';
import '../design/feedback.dart';
import '../design/format.dart' show sourceLabel;
import '../design/lists.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../review_controller.dart';
import 'doubt.dart';

String directionLabel(Direction d) => switch (d) {
  Direction.outgoing => 'You paid',
  Direction.incoming => 'You received',
  Direction.selfTransfer => 'Between your accounts',
  Direction.notMine => "Someone else's payment",
  Direction.unknown => 'Not sure',
};

enum _Field { amount, date, shop, category, type }

enum _Menu { example, deletePhoto, label }

/// One bill: the amount, why we ask (when we do), the photo, the facts, and the ways to answer.
/// Opened from Check it is the review card; from Bills it is the bill's detail.
class ReviewCard extends StatefulWidget {
  const ReviewCard({super.key, required this.txnId});
  final int txnId;

  @override
  State<ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends State<ReviewCard> {
  ReviewDetail? _detail;

  ReviewController get _review => AppScope.of(context).review;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_detail == null) {
      _reload();
    }
  }

  Future<void> _reload() async {
    final d = await _review.detail(widget.txnId);
    if (mounted) {
      setState(() => _detail = d);
    }
  }

  /// Runs [change], then shows the record again.
  Future<void> _edit(Future<void> Function() change) async {
    await change();
    await _reload();
  }

  /// Answers the bill, says how many are left and moves to the next one (or back when none is).
  Future<void> _answer(Future<void> action, String done) async {
    final navigator = Navigator.of(context);
    await action;
    if (!mounted) {
      return;
    }
    final others = _review.queue.where((i) => i.txn.id != widget.txnId);
    showRasidSnackBar(
      context,
      others.isEmpty ? '$done. All checked.' : '$done. ${others.length} left.',
    );
    if (others.isEmpty) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ReviewCard(txnId: others.first.txn.id),
        ),
      );
    }
  }

  Future<void> _onMenu(_Menu item, ReviewDetail d) async {
    final id = d.txn.id;
    switch (item) {
      case _Menu.example:
        await _answer(_review.confirm(id, label: true), 'Counted');
      case _Menu.deletePhoto:
        await _edit(() async {
          await _review.deletePhoto(id);
        });
      case _Menu.label:
        await _edit(() => _review.label(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    // The answer buttons stay pinned to the bottom so they never fall below the fold.
    final pinned = d != null && d.txn.status == Status.needsReview;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(pinned || d == null ? 'Check this bill' : 'Bill'),
        actions: [
          if (pinned) _Step(id: d.txn.id),
          if (d != null) _menu(d, pinned),
        ],
      ),
      bottomNavigationBar: pinned
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(s4),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              _answer(_review.reject(d.txn.id), 'Not counted'),
                          child: Text(
                            d.original == null
                                ? 'Not a payment'
                                : 'Same bill, skip it',
                          ),
                        ),
                      ),
                      const SizedBox(width: s3),
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              _answer(_review.confirm(d.txn.id), 'Counted'),
                          child: const Text('Looks right'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : _body(context, d, pinned),
    );
  }

  Widget _menu(ReviewDetail d, bool pinned) {
    final items = [
      if (pinned)
        const PopupMenuItem(
          value: _Menu.example,
          child: Text('Looks right · save as example'),
        ),
      if (d.photo != null)
        const PopupMenuItem(
          value: _Menu.deletePhoto,
          child: Text('Delete photo, keep the record'),
        ),
      if (!pinned && d.txn.status == Status.confirmed && !d.labelled)
        const PopupMenuItem(
          value: _Menu.label,
          child: Text('Use as a labelled example'),
        ),
    ];
    return items.isEmpty
        ? const SizedBox.shrink()
        : PopupMenuButton<_Menu>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (m) => _onMenu(m, d),
            itemBuilder: (_) => items,
          );
  }

  Widget _body(BuildContext context, ReviewDetail d, bool pinned) {
    final t = d.txn;
    final theme = Theme.of(context);
    final c = context.rasid;
    final category = AppScope.of(context).report.categories[d.categoryKey];
    final doubts = pinned ? {for (final r in t.reasons) doubtOf(r)} : <Doubt>{};
    // The side-by-side header already says "may be the same bill", so the reason is not repeated.
    final notes = [
      for (final r in t.reasons)
        if (d.original == null || r != Reason.possibleDuplicate) r.sentence,
    ];
    final day = NptDate.parseDay(t.localDate);
    final bs = BsDisplay.longFromAd(day);
    final counted =
        (t.status == Status.autoAccepted || t.status == Status.confirmed) &&
        (t.direction == Direction.outgoing ||
            t.direction == Direction.incoming);
    final (statusIcon, statusText, statusColor) = pinned
        ? (Icons.warning_rounded, 'Waiting for a check', c.warning)
        : counted
        ? (
            Icons.check_circle_rounded,
            'Counted in your report',
            theme.colorScheme.primary,
          )
        : t.status == Status.failedPayment
        ? (
            Icons.error_rounded,
            'The payment failed, so it is not counted',
            theme.colorScheme.error,
          )
        : (
            Icons.remove_circle_rounded,
            'Not counted in your report',
            theme.colorScheme.onSurfaceVariant,
          );
    return ListView(
      padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, s8),
      children: [
        if (d.original != null) ...[
          _SideBySide(current: d, earlier: d.original!),
          const SizedBox(height: sectionGap - cardGap),
        ],
        Column(
          children: [
            IconCircle(
              icon: categoryIcon(category?.icon ?? ''),
              color: categoryColor(context, category?.colorIndex ?? 11),
              size: 56,
            ),
            const SizedBox(height: s3),
            InkWell(
              onTap: t.counterpartyId == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            CounterpartyScreen(id: t.counterpartyId!),
                      ),
                    ),
              borderRadius: BorderRadius.circular(chipRadius),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: s2,
                  vertical: s1,
                ),
                child: Text(
                  d.counterpartyName ?? 'Unknown',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ),
            InkWell(
              onTap: () => _editAmount(d),
              borderRadius: BorderRadius.circular(chipRadius),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: s3,
                  vertical: s1,
                ),
                child: Text(
                  t.amountPaisa == null
                      ? 'Not found'
                      : formatRs(t.amountPaisa!),
                  style: theme.textTheme.displaySmall,
                ),
              ),
            ),
            if (doubts.contains(Doubt.amount))
              Text(
                'Check this amount',
                style: theme.textTheme.labelMedium?.copyWith(color: c.warning),
              ),
            const SizedBox(height: s2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(statusIcon, size: 20, color: statusColor),
                const SizedBox(width: s2),
                Flexible(
                  child: Text(
                    statusText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (d.labelled)
              Text(
                'Saved as a labelled example.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: s5),
        if (pinned && notes.isNotEmpty) ...[
          Notice(lines: notes, icon: doubtIcon(t.reasons.first)),
          const SizedBox(height: cardGap),
        ],
        if (d.photo != null && d.original == null) ...[
          _Photo(file: d.photo!, height: 200),
          const SizedBox(height: cardGap),
        ],
        RasidCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(s5, s2, s2, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Details',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _chooseField(d),
                      child: const Text('Edit'),
                    ),
                  ],
                ),
              ),
              FactRow(
                label: 'Date',
                value: bs == null
                    ? '${shortDay(day)} ${day.year}'
                    : '${shortDay(day)} ${day.year} · $bs',
                flag: doubts.contains(Doubt.date),
                onTap: () => _editDate(d),
              ),
              const _Rule(),
              FactRow(
                label: 'Paid to',
                value: d.counterpartyName ?? 'Not found',
                flag: doubts.contains(Doubt.shop),
                onTap: () => _editMerchant(d),
              ),
              const _Rule(),
              FactRow(
                label: 'Category',
                value: d.categoryName,
                leading: Icon(
                  categoryIcon(category?.icon ?? ''),
                  size: 20,
                  color: categoryColor(context, category?.colorIndex ?? 11),
                ),
                onTap: () => _editCategory(d),
              ),
              const _Rule(),
              FactRow(
                label: 'Type',
                value: directionLabel(t.direction),
                flag: doubts.contains(Doubt.type),
                onTap: () => _editDirection(d),
              ),
              const _Rule(),
              FactRow(
                label: 'Source',
                value: sourceLabel(t.sourceType),
                leading: Icon(
                  sourceIcon(t.sourceType.key),
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (t.vatPaisa != null) ...[
                const _Rule(),
                FactRow(label: 'VAT', value: formatRs(t.vatPaisa!)),
              ],
              if (t.feePaisa != null) ...[
                const _Rule(),
                FactRow(label: 'Fee', value: formatRs(t.feePaisa!)),
              ],
            ],
          ),
        ),
        if (t.lineItems.isNotEmpty) ...[
          const SizedBox(height: cardGap),
          RasidCard(
            title: 'Items',
            child: Column(
              children: [
                for (final i in t.lineItems)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: s1),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            i.qtyMilli == null || i.qtyMilli == 1000
                                ? i.name
                                : '${i.name} · ${i.qtyMilli! / 1000 % 1 == 0 ? (i.qtyMilli! ~/ 1000) : i.qtyMilli! / 1000} ×',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          formatRs(i.amountPaisa),
                          style: RasidText.amountSmall,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: s4),
        Center(
          child: TextButton(
            onPressed: () => _showText(d),
            child: const Text('Show text we read'),
          ),
        ),
        if (t.counterpartyId != null)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CounterpartyScreen(id: t.counterpartyId!),
              ),
            ),
            icon: const Icon(Icons.storefront_rounded),
            label: Text(
              'All bills from ${d.counterpartyName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (category != null &&
            !const {
              'uncategorised',
              'other_expense',
            }.contains(category.key)) ...[
          const SizedBox(height: s2),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CategoryScreen(
                  category: category,
                  period: Period.containing(PeriodKind.month, t.localDate),
                ),
              ),
            ),
            icon: Icon(categoryIcon(category.icon)),
            label: Text(
              'More in ${category.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }

  /// The single "Edit" button: pick what to change.
  Future<void> _chooseField(ReviewDetail d) async {
    final field = await showModalBottomSheet<_Field>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                pagePadding,
                0,
                pagePadding,
                s2,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'What do you want to change?',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            for (final (f, label) in const [
              (_Field.amount, 'Amount'),
              (_Field.date, 'Date'),
              (_Field.shop, 'Paid to'),
              (_Field.category, 'Category'),
              (_Field.type, 'Type'),
            ])
              ListTile(
                title: Text(label),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).pop(f),
              ),
          ],
        ),
      ),
    );
    if (field == null || !mounted) {
      return;
    }
    switch (field) {
      case _Field.amount:
        await _editAmount(d);
      case _Field.date:
        await _editDate(d);
      case _Field.shop:
        await _editMerchant(d);
      case _Field.category:
        await _editCategory(d);
      case _Field.type:
        await _editDirection(d);
    }
  }

  Future<void> _editAmount(ReviewDetail d) async {
    final p = d.txn.amountPaisa;
    final text = await _ask(
      title: 'Amount',
      initial: p == null
          ? ''
          : '${p ~/ 100}${p % 100 == 0 ? '' : '.${(p % 100).toString().padLeft(2, '0')}'}',
      keyboard: const TextInputType.numberWithOptions(decimal: true),
      validate: (t) =>
          parseRupees(t) == null ? 'Type an amount like 1,250 or 99.50' : null,
    );
    if (text != null) {
      await _edit(() => _review.fixAmount(d.txn.id, parseRupees(text)!));
    }
  }

  Future<void> _editMerchant(ReviewDetail d) async {
    final name = await _ask(
      title: 'Who was paid',
      initial: d.counterpartyName ?? '',
      validate: (t) => t.trim().isEmpty ? 'Type a name' : null,
    );
    if (name == null) {
      return;
    }
    final proposal = await _review.fixMerchant(d.txn.id, name);
    if (proposal != null && mounted) {
      await _askRule(
        proposal,
        'Is "${proposal.counterpartyName}" always "${name.trim()}"?',
        'Just this bill',
        'Yes, change them all',
      );
    }
    await _reload();
  }

  Future<void> _editDate(ReviewDetail d) async {
    final current = NptDate.parseDay(d.txn.localDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      await _edit(
        () => _review.fixDate(
          d.txn.id,
          NptDate.toUtc(picked.year, picked.month, picked.day, 12),
        ),
      );
    }
  }

  Future<void> _editCategory(ReviewDetail d) async {
    final categories = await _review.categories();
    if (!mounted) {
      return;
    }
    final key = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => ListView(
        children: [
          for (final c in categories)
            ListTile(
              leading: Icon(
                categoryIcon(c.icon),
                color: categoryColor(context, c.colorIndex),
              ),
              title: Text(c.name),
              onTap: () => Navigator.of(context).pop(c.key),
            ),
        ],
      ),
    );
    if (key == null) {
      return;
    }
    final proposal = await _review.fixCategory(d.txn.id, key);
    if (proposal != null && mounted) {
      final name = categories.firstWhere((c) => c.key == key).name;
      final more = proposal.affected == 0
          ? ''
          : ' (also changes ${proposal.affected} earlier ${proposal.affected == 1 ? 'bill' : 'bills'})';
      await _askRule(
        proposal,
        'Always put ${proposal.counterpartyName} in $name?$more',
        'Just this bill',
        'Always',
      );
    }
    await _reload();
  }

  Future<void> _askRule(
    RuleProposal proposal,
    String question,
    String no,
    String yes,
  ) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(no),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(yes),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await _review.acceptRule(proposal);
    }
  }

  Future<void> _editDirection(ReviewDetail d) async {
    final picked = await showDialog<Direction>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('What was this?'),
        children: [
          for (final dir in Direction.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(dir),
              child: Text(directionLabel(dir)),
            ),
        ],
      ),
    );
    if (picked != null) {
      await _edit(() => _review.fixDirection(d.txn.id, picked));
    }
  }

  Future<String?> _ask({
    required String title,
    required String initial,
    required String? Function(String) validate,
    TextInputType? keyboard,
  }) {
    final controller = TextEditingController(text: initial);
    String? error;
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: keyboard,
            decoration: InputDecoration(errorText: error),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final problem = validate(controller.text);
                if (problem != null) {
                  setLocal(() => error = problem);
                } else {
                  Navigator.of(context).pop(controller.text);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _showText(ReviewDetail d) {
    final text = d.text;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ListView(
        padding: const EdgeInsets.all(pagePadding),
        children: text == null
            ? const [Text('There is no stored text for this bill.')]
            : [
                const Text('Text we read (Latin)'),
                SelectableText(
                  (text.latinRows ?? text.latin).isEmpty
                      ? '(nothing)'
                      : (text.latinRows ?? text.latin),
                ),
                const SizedBox(height: pagePadding),
                const Text('Text we read (Devanagari)'),
                SelectableText(
                  (text.devanagari ?? '').isEmpty
                      ? '(nothing)'
                      : text.devanagari!,
                ),
                if (text.latinRows != null) ...[
                  const SizedBox(height: pagePadding),
                  const Text('Text as the phone returned it (Latin)'),
                  SelectableText(text.latin),
                ],
              ],
      ),
    );
  }
}

/// "1 of 3": where this bill is in the queue.
class _Step extends StatelessWidget {
  const _Step({required this.id});
  final int id;

  @override
  Widget build(BuildContext context) {
    final review = AppScope.of(context).review;
    return ListenableBuilder(
      listenable: review,
      builder: (context, _) {
        final at = review.queue.indexWhere((i) => i.txn.id == id);
        if (at < 0) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Text(
          '${at + 1} of ${review.queue.length}',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        );
      },
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) =>
      const Divider(indent: s4, endIndent: s4);
}

/// The photo at a fixed height; a tap opens it full screen, where it can be pinched.
class _Photo extends StatelessWidget {
  const _Photo({required this.file, required this.height});
  final File file;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Photo of the bill. Double tap to enlarge.',
    child: GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => Scaffold(
            appBar: AppBar(),
            body: InteractiveViewer(
              maxScale: 6,
              child: Center(child: Image.file(file)),
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(chipRadius),
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Image.file(
              file,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.current, required this.earlier});
  final ReviewDetail current, earlier;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'This may be the same bill added twice.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: s2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Mini(title: 'This bill', d: current),
            ),
            const SizedBox(width: s3),
            Expanded(
              child: _Mini(title: 'Earlier bill', d: earlier),
            ),
          ],
        ),
      ],
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.title, required this.d});
  final String title;
  final ReviewDetail d;

  @override
  Widget build(BuildContext context) {
    final t = d.txn;
    final theme = Theme.of(context);
    return RasidCard(
      padding: const EdgeInsets.all(s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.labelMedium),
          if (d.photo != null) ...[
            const SizedBox(height: s2),
            _Photo(file: d.photo!, height: 140),
          ],
          const SizedBox(height: s2),
          Text(
            d.counterpartyName ?? 'Unknown',
            style: theme.textTheme.titleSmall,
          ),
          Text(
            t.amountPaisa == null ? '?' : formatRs(t.amountPaisa!),
            style: RasidText.amountSmall,
          ),
          Text(
            shortDay(NptDate.parseDay(t.localDate)),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
