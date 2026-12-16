import 'package:flutter/material.dart';

import 'colors.dart';
import 'tokens.dart';
import 'type.dart';

/// A 40 dp circle (or [size]) tinted with [color] and the glyph in the full colour; a warning
/// triangle can sit on its corner.
class IconCircle extends StatelessWidget {
  const IconCircle({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
    this.warn = false,
  });

  final IconData icon;
  final Color color;
  final double size;
  final bool warn;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: size / 2,
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(icon, color: color, size: size * 0.55),
        ),
        if (warn)
          Positioned(
            right: -4,
            bottom: -4,
            child: Icon(
              Icons.warning_rounded,
              size: 20,
              color: context.rasid.warning,
            ),
          ),
      ],
    ),
  );
}

/// Row of a bill: category icon circle, shop, "category · source", amount on the right.
/// A bill waiting for a check gets a warning triangle and says so in words.
class BillRow extends StatelessWidget {
  const BillRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.amount,
    this.needsCheck = false,
    this.failed = false,
    this.received = false,
    this.tag,
    this.leading,
    this.horizontalPadding = s4,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title, subtitle, amount;
  final bool needsCheck;

  /// Replaces the category circle (a [DateBlock] in one shop's list).
  final Widget? leading;

  /// The payment failed: it says so and the amount is struck through.
  final bool failed;

  /// Money that came in: the amount takes the income colour.
  final bool received;

  /// A small warning chip under the amount ("Unusual").
  final String? tag;

  /// Left and right inset; 0 inside a card that already has its own padding.
  final double horizontalPadding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.rasid;
    final note = needsCheck
        ? 'Needs a check'
        : failed
        ? 'Payment failed'
        : null;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: s2,
          ),
          child: Row(
            children: [
              leading ?? IconCircle(icon: icon, color: color, warn: needsCheck),
              const SizedBox(width: s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      note ?? subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: needsCheck
                            ? c.warning
                            : failed
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: s3),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amount,
                    style: RasidText.amountRow.copyWith(
                      color: received ? c.income : null,
                      decoration: failed ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (tag != null)
                    Container(
                      margin: const EdgeInsets.only(top: s1),
                      padding: const EdgeInsets.symmetric(
                        horizontal: s2,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.warningContainer,
                        borderRadius: BorderRadius.circular(chipRadius),
                      ),
                      child: Text(
                        tag!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: c.warning,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "13" over "Dec" on a sunken square: the leading mark of a bill in one shop's list.
class DateBlock extends StatelessWidget {
  const DateBlock({super.key, required this.day, required this.month});

  final String day, month;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(chipRadius - 4),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(day, style: theme.textTheme.titleSmall?.copyWith(height: 1.1)),
            Text(
              month,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A shop or person: first letter on a sunken circle, with a small badge for the kind.
class PartyAvatar extends StatelessWidget {
  const PartyAvatar({
    super.key,
    required this.name,
    required this.badge,
    this.size = 40,
  });

  final String name;
  final IconData badge;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: size / 2,
            backgroundColor: scheme.surfaceContainerHighest,
            child: Text(
              name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: size > 48
                  ? Theme.of(context).textTheme.titleLarge
                  : Theme.of(context).textTheme.titleSmall,
            ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                shape: BoxShape.circle,
              ),
              child: Icon(badge, size: 14, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// One line of a facts card: label muted on the left, value on the right, 56 dp tall at least.
/// [flag] marks the field a bill is waiting on (a warning bar on the left and "Check this").
class FactRow extends StatelessWidget {
  const FactRow({
    super.key,
    required this.label,
    required this.value,
    this.leading,
    this.onTap,
    this.flag = false,
  });

  final String label, value;
  final Widget? leading;
  final VoidCallback? onTap;
  final bool flag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.rasid;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: flag
            ? BoxDecoration(
                border: Border(left: BorderSide(color: c.warning, width: 2)),
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: s4, vertical: s2),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 72),
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (leading != null) ...[
                        leading!,
                        const SizedBox(width: s2),
                      ],
                      Flexible(
                        child: Text(
                          value,
                          textAlign: TextAlign.end,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  if (flag)
                    Text(
                      'Check this',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: c.warning,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One 100% bar cut into coloured parts, then a [Legend] naming them.
class ShareBar extends StatelessWidget {
  const ShareBar({super.key, required this.items, required this.weights});

  final List<LegendItem> items;

  /// Relative size of each part, same order as [items].
  final List<int> weights;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 20,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: weights[i] < 1 ? 1 : weights[i],
                    child: ColoredBox(color: items[i].color),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: s2),
      Legend(items: items),
    ],
  );
}

/// Sticky "Sat 13 Dec" header with the day's total on the right. Use as a sliver.
class DayHeader extends StatelessWidget {
  const DayHeader({super.key, required this.label, required this.total});

  final String label, total;

  @override
  Widget build(BuildContext context) => SliverPersistentHeader(
    pinned: true,
    delegate: _DayHeaderDelegate(label, total),
  );
}

class _DayHeaderDelegate extends SliverPersistentHeaderDelegate {
  _DayHeaderDelegate(this.label, this.total);

  final String label, total;

  @override
  double get minExtent => 40;
  @override
  double get maxExtent => 40;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: pagePadding),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
          Text(
            total,
            style: RasidText.amountSmall.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(_DayHeaderDelegate old) =>
      old.label != label || old.total != total;
}

/// Name and amount above an 8 dp proportional bar.
class RankBar extends StatelessWidget {
  const RankBar({
    super.key,
    required this.label,
    required this.amount,
    required this.fraction,
    required this.color,
    this.delta,
    this.note,
    this.onTap,
  });

  final String label, amount;

  /// Muted text after the amount (the share, `14%`).
  final String? note;

  /// 0..1 of the bar track.
  final double fraction;
  final Color color;
  final Widget? delta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: s1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  if (delta != null) ...[delta!, const SizedBox(width: s2)],
                  Text(amount, style: RasidText.amountSmall),
                  if (note != null) ...[
                    const SizedBox(width: s2),
                    SizedBox(
                      width: 40,
                      child: Text(
                        note!,
                        textAlign: TextAlign.end,
                        style: RasidText.amountSmall.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: s1),
              ClipRRect(
                borderRadius: BorderRadius.circular(trackRadius),
                child: Stack(
                  children: [
                    Container(
                      height: 8,
                      color: theme.colorScheme.surfaceContainerHighest,
                    ),
                    FractionallySizedBox(
                      widthFactor: fraction.clamp(0.0, 1.0),
                      child: Container(height: 8, color: color),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LegendItem {
  const LegendItem(this.name, this.percent, this.color);
  final String name;
  final int percent;
  final Color color;
}

/// Two-column wrap of `● Name  12%`; tapping a row selects that series.
class Legend extends StatelessWidget {
  const Legend({super.key, required this.items, this.selected, this.onTap});

  final List<LegendItem> items;
  final int? selected;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - s2) / 2;
        return Wrap(
          spacing: s2,
          children: [
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: w,
                child: Semantics(
                  button: onTap != null,
                  label: '${items[i].name}, ${items[i].percent} percent',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: onTap == null ? null : () => onTap!(i),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 40),
                      child: Opacity(
                        opacity: selected == null || selected == i ? 1 : 0.4,
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: items[i].color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: s2),
                            Expanded(
                              child: Text(
                                items[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(width: s1),
                            Text(
                              '${items[i].percent}%',
                              style: RasidText.amountSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
