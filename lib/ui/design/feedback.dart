import 'package:flutter/material.dart';

import 'colors.dart';
import 'tokens.dart';

/// Period chooser: a scrollable row of chips, then `‹ December 2026 ›` with a muted subtitle.
/// Pass a null [onNext] when the next period is in the future.
class PeriodBar extends StatelessWidget {
  const PeriodBar({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    required this.title,
    this.subtitle,
    this.onPrevious,
    this.onNext,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final String title;
  final String? subtitle;
  final VoidCallback? onPrevious, onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        // The last 20 dp fade out, so a row that does not fit shows it can scroll.
        ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            colors: [Colors.black, Colors.black, Colors.transparent],
            stops: [0, 0.94, 1],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: s2),
                    child: ChoiceChip(
                      padding: const EdgeInsets.symmetric(horizontal: s1),
                      label: Text(labels[i]),
                      selected: i == selected,
                      onSelected: (_) => onSelected(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous',
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Next',
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

/// Illustration, headline, one sentence and one button.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
    this.done = false,
  });

  final String title, body;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// A single receipt with a big check instead of the stack: "all checked".
  final bool done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: 120,
              height: 120,
              child: CustomPaint(
                painter: done
                    ? _Checked(context.rasid, theme)
                    : _Receipts(context.rasid, theme),
              ),
            ),
          ),
          const SizedBox(height: s5),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: s2),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: s5),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Three stacked receipts with zig-zag bottoms and a marigold check.
class _Receipts extends CustomPainter {
  _Receipts(this.c, this.theme);

  final RasidColors c;
  final ThemeData theme;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 120;
    Path receipt(double dx, double dy) {
      final p = Path()..moveTo(dx, dy);
      p.lineTo(dx + 60 * u, dy);
      p.lineTo(dx + 60 * u, dy + 80 * u);
      for (var i = 0; i < 6; i++) {
        p.lineTo(dx + (60 - 5 - 10 * i) * u, dy + 86 * u);
        p.lineTo(dx + (60 - 10 - 10 * i) * u, dy + 80 * u);
      }
      return p..close();
    }

    final paper = Paint()..color = theme.colorScheme.surfaceContainerLow;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = theme.colorScheme.outline;
    for (final (dx, dy) in [(8.0, 10.0), (28.0, 4.0), (52.0, 14.0)]) {
      final path = receipt(dx * u, dy * u);
      canvas.drawPath(path, paper);
      canvas.drawPath(path, edge);
    }
    final line = Paint()
      ..strokeWidth = 3 * u
      ..strokeCap = StrokeCap.round
      ..color = theme.colorScheme.primary;
    canvas.drawLine(Offset(62 * u, 28 * u), Offset(98 * u, 28 * u), line);
    canvas.drawLine(Offset(62 * u, 38 * u), Offset(86 * u, 38 * u), line);
    canvas.drawCircle(
      Offset(88 * u, 80 * u),
      14 * u,
      Paint()..color = c.accent,
    );
    canvas.drawPath(
      Path()
        ..moveTo(81 * u, 80 * u)
        ..lineTo(86 * u, 85 * u)
        ..lineTo(95 * u, 75 * u),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * u
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = theme.colorScheme.onSurface,
    );
  }

  @override
  bool shouldRepaint(_Receipts old) => old.theme != theme;
}

/// One receipt with a zig-zag bottom and a big marigold check: nothing left to do.
class _Checked extends CustomPainter {
  _Checked(this.c, this.theme);

  final RasidColors c;
  final ThemeData theme;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 120;
    final p = Path()
      ..moveTo(30 * u, 8 * u)
      ..lineTo(90 * u, 8 * u)
      ..lineTo(90 * u, 100 * u);
    for (var i = 0; i < 6; i++) {
      p.lineTo((90 - 5 - 10 * i) * u, 108 * u);
      p.lineTo((90 - 10 - 10 * i) * u, 100 * u);
    }
    p.close();
    canvas.drawPath(p, Paint()..color = theme.colorScheme.surfaceContainerLow);
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = theme.colorScheme.outline,
    );
    final line = Paint()
      ..strokeWidth = 3 * u
      ..strokeCap = StrokeCap.round
      ..color = theme.colorScheme.primary;
    canvas.drawLine(Offset(42 * u, 24 * u), Offset(78 * u, 24 * u), line);
    canvas.drawLine(Offset(42 * u, 34 * u), Offset(66 * u, 34 * u), line);
    canvas.drawCircle(
      Offset(60 * u, 70 * u),
      22 * u,
      Paint()..color = c.accent,
    );
    canvas.drawPath(
      Path()
        ..moveTo(50 * u, 70 * u)
        ..lineTo(57 * u, 77 * u)
        ..lineTo(71 * u, 62 * u),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * u
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = theme.colorScheme.onSurface,
    );
  }

  @override
  bool shouldRepaint(_Checked old) => old.theme != theme;
}

/// A rounded placeholder block that pulses; same geometry as the real content.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 16, this.radius = 8});

  final double? width;
  final double height, radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FadeTransition(
      opacity: _pulse.drive(
        Tween(begin: 1.0, end: 0.5).chain(CurveTween(curve: Curves.easeInOut)),
      ),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    ),
  );
}

/// Floating, inverse-coloured snackbar, at most two lines, optional action.
void showRasidSnackBar(
  BuildContext context,
  String text, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
        action: actionLabel == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
      ),
    );
}
