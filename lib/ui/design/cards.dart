import 'package:flutter/material.dart';

import 'colors.dart';
import 'format.dart';
import 'tokens.dart';
import 'type.dart';

/// White card with an optional title, one-line subtitle and trailing "See all" style action.
class RasidCard extends StatelessWidget {
  const RasidCard({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(cardPadding),
    required this.child,
  });

  final String? title, subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      child: Card(
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(title!, style: theme.textTheme.titleMedium),
                    ),
                    ?trailing,
                  ],
                ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: s1),
                  child: Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (title != null || subtitle != null) const SizedBox(height: s3),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// The ▲ / ▼ chip. On the hero it is a translucent white pill; elsewhere a sunken chip in ink.
/// Spending more or less is never coloured good or bad.
class DeltaPill extends StatelessWidget {
  const DeltaPill({
    super.key,
    required this.text,
    required this.up,
    this.onHero = false,
    this.small = false,
  });

  final String text;
  final bool up;
  final bool onHero, small;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = onHero ? context.rasid.onHero : scheme.onSurface;
    final bg = onHero
        ? context.rasid.onHero.withValues(alpha: 0.16)
        : scheme.surfaceContainerHighest;
    final h = small ? 22.0 : 28.0;
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: h),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(h / 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: small ? 14 : 16,
              color: fg,
            ),
            const SizedBox(width: s1),
            Flexible(
              child: Text(
                text,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The solid teal focal card of the Report: label, big amount that counts up, delta, optional
/// pace sparkline and a few small stats.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.label,
    required this.amountPaisa,
    this.semanticsLabel,
    this.countKey,
    this.delta,
    this.current,
    this.previous,
    this.projected,
    this.spanDays,
    this.stats = const [],
    this.onTap,
  });

  final String label;

  /// Shown in whole rupees with lakh grouping.
  final int amountPaisa;

  /// What a screen reader says instead of "label amount" (carries the comparison).
  final String? semanticsLabel;

  /// The amount counts up from zero when this is set, and again when it changes (a new
  /// period), not on every reload. Null shows the amount at once.
  final Object? countKey;
  final DeltaPill? delta;

  /// Cumulative spend per day for this period and the previous one (sparkline); null hides it.
  /// [projected] is where the period is expected to end; [spanDays] the days the line spans.
  final List<double>? current, previous;
  final double? projected;
  final int? spanDays;
  final List<String> stats;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rasid;
    final theme = Theme.of(context);
    final shown = Money.format(amountPaisa);
    final instant = MediaQuery.disableAnimationsOf(context);
    final amountStyle = theme.textTheme.displayLarge?.copyWith(color: c.onHero);
    return Semantics(
      container: true,
      label: semanticsLabel ?? '$label $shown',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: c.hero,
        borderRadius: BorderRadius.circular(heroRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(heroRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(s6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: c.onHeroMuted,
                  ),
                ),
                const SizedBox(height: s2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        'Rs ',
                        style: RasidText.heroPrefix.copyWith(
                          color: c.onHero.withValues(alpha: 0.7),
                        ),
                      ),
                      if (countKey == null || instant)
                        Text(shown.substring(3), style: amountStyle)
                      else
                        TweenAnimationBuilder<int>(
                          key: ValueKey(countKey),
                          tween: IntTween(
                            begin: 0,
                            end: (amountPaisa + 50) ~/ 100,
                          ),
                          duration: const Duration(milliseconds: 600),
                          curve: Curves.easeOutExpo,
                          builder: (context, rupees, _) => Text(
                            Money.format(rupees * 100).substring(3),
                            style: amountStyle,
                          ),
                        ),
                    ],
                  ),
                ),
                if (delta != null) ...[const SizedBox(height: s3), delta!],
                if (current != null && current!.length > 1) ...[
                  const SizedBox(height: s4),
                  SizedBox(
                    height: 64,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _Sparkline(
                        current!,
                        previous,
                        projected,
                        spanDays,
                        c.onHero,
                        c.accent,
                      ),
                    ),
                  ),
                ],
                if (stats.isNotEmpty) ...[
                  const SizedBox(height: s3),
                  Wrap(
                    spacing: s4,
                    runSpacing: s1,
                    children: [
                      for (final s in stats)
                        Text(
                          s,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: c.onHeroMuted,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Sparkline extends CustomPainter {
  _Sparkline(
    this.current,
    this.previous,
    this.projected,
    this.spanDays,
    this.color,
    this.accent,
  );

  final List<double> current;
  final List<double>? previous;
  final double? projected;
  final int? spanDays;
  final Color color, accent;

  static const _dot = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final days = [
      current.length,
      previous?.length ?? 0,
      spanDays ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    final top = [
      ...current,
      ...?previous,
      ?projected,
    ].fold<double>(1, (m, v) => v > m ? v : m);
    final w = size.width - 2 * _dot, h = size.height - 2 * _dot;
    Offset at(int i, double v) =>
        Offset(_dot + w * i / (days - 1), _dot + h - h * v / top);
    Path line(List<double> v) {
      final p = Path();
      for (var i = 0; i < v.length; i++) {
        final o = at(i, v[i]);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (previous != null && previous!.length > 1) {
      canvas.drawPath(
        _dashed(line(previous!)),
        stroke
          ..strokeWidth = 1.5
          ..color = color.withValues(alpha: 0.3),
      );
    }
    final end = at(current.length - 1, current.last);
    if (projected != null && current.length < days) {
      canvas.drawPath(
        _dashed(
          Path()
            ..moveTo(end.dx, end.dy)
            ..lineTo(at(days - 1, projected!).dx, at(days - 1, projected!).dy),
        ),
        stroke
          ..strokeWidth = 2
          ..color = accent,
      );
    }
    canvas.drawPath(
      line(current),
      stroke
        ..strokeWidth = 2
        ..color = color,
    );
    canvas.drawCircle(end, _dot, Paint()..color = accent);
  }

  static Path _dashed(Path source) {
    final out = Path();
    for (final m in source.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        out.addPath(m.extractPath(d, (d + 5).clamp(0, m.length)), Offset.zero);
      }
    }
    return out;
  }

  @override
  bool shouldRepaint(_Sparkline old) =>
      old.current != current ||
      old.previous != previous ||
      old.projected != projected ||
      old.spanDays != spanDays ||
      old.color != color;
}

/// A chart's one-line takeaway: icon in a tinted circle, then a sentence.
class InsightLine extends StatelessWidget {
  const InsightLine({
    super.key,
    required this.text,
    this.icon = Icons.lightbulb_outline_rounded,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
        ),
        const SizedBox(width: s3),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            // A non-breaking space keeps "Rs" on the line of its amount.
            child: Text(
              text.replaceAll('Rs ', 'Rs\u00a0'),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      ],
    );
  }
}

/// A short message on the warning tint: why a bill is waiting, what was guessed.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.lines,
    this.icon = Icons.help_outline_rounded,
  });

  final List<String> lines;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.rasid;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(s4),
      decoration: BoxDecoration(
        color: c.warningContainer,
        borderRadius: BorderRadius.circular(chipRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c.warning),
          const SizedBox(width: s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, l) in lines.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 2 : s2),
                    child: Text(l, style: theme.textTheme.bodyLarge),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small muted heading above a card or a group of cards (Settings, Add).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(s2, sectionGap - cardGap, s2, s2),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
