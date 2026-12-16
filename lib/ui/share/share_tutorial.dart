import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../design/colors.dart';
import '../design/tokens.dart';

/// "Put Rasid first when you share": a sketch of the share list, three steps and an honest note.
/// Used on the last onboarding page and, with its own buttons, from Add and Settings.
class ShareTutorial extends StatelessWidget {
  const ShareTutorial({super.key});

  static const steps = [
    'In eSewa, Khalti or your bank app, open a payment and tap Share.',
    'Find Rasid in the list. Press and hold it.',
    'Tap Pin. Rasid now stays at the front of the list.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 200,
            width: double.infinity,
            child: CustomPaint(painter: _ShareSheet(context.rasid, theme)),
          ),
        ),
        const SizedBox(height: s5),
        Text(
          'Put Rasid first when you share',
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: s4),
        for (final (i, s) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: s3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: s3),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(s, style: theme.textTheme.bodyLarge),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: s1),
        Text(
          "On Samsung: tap Edit at the top of the share list and add Rasid to Favourites. Some phones don't offer pinning; Rasid will still move up as you use it.",
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The tutorial on its own screen: "Got it" remembers it was read, "Show me again later" does not.
class ShareTutorialScreen extends StatelessWidget {
  const ShareTutorialScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    Future<void> close(bool seen) async {
      final navigator = Navigator.of(context);
      await settings.setShareTipSeen(seen);
      navigator.pop();
    }

    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, s6),
        children: const [ShareTutorial()],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(s4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => close(true),
                  child: const Text('Got it'),
                ),
              ),
              TextButton(
                onPressed: () => close(false),
                child: const Text('Show me again later'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The share row in one line: three grey app circles and Rasid with a marigold ring.
class ShareRowSketch extends StatelessWidget {
  const ShareRowSketch({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = context.rasid;
    Widget grey() => Container(
      width: 40,
      height: 40,
      margin: const EdgeInsets.only(left: s3),
      decoration: BoxDecoration(
        color: scheme.outline.withValues(alpha: 0.45),
        shape: BoxShape.circle,
      ),
    );
    return ExcludeSemantics(
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: c.hero,
              shape: BoxShape.circle,
              border: Border.all(color: c.accent, width: 3),
            ),
            child: Icon(Icons.receipt_long_rounded, size: 22, color: c.onHero),
          ),
          grey(),
          grey(),
          grey(),
        ],
      ),
    );
  }
}

/// A mock share sheet: handle, a top row of four app circles (Rasid first, ringed and pinned),
/// then a row of grey ones with name bars.
class _ShareSheet extends CustomPainter {
  _ShareSheet(this.c, this.theme);

  final RasidColors c;
  final ThemeData theme;

  @override
  void paint(Canvas canvas, Size size) {
    final scheme = theme.colorScheme;
    final sheet = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, size.width, size.height),
      topLeft: const Radius.circular(28),
      topRight: const Radius.circular(28),
    );
    canvas.drawRRect(sheet, Paint()..color = scheme.surfaceContainerHighest);
    canvas.drawRRect(
      sheet,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = scheme.outlineVariant,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width / 2, 14), width: 36, height: 4),
        const Radius.circular(2),
      ),
      Paint()..color = scheme.outline,
    );
    final gap = size.width / 4;
    final grey = Paint()..color = scheme.outline.withValues(alpha: 0.45);
    for (var i = 0; i < 4; i++) {
      final centre = Offset(gap * i + gap / 2, 66);
      if (i == 0) {
        canvas.drawCircle(
          centre,
          31,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = c.accent,
        );
        canvas.drawCircle(centre, 26, Paint()..color = c.hero);
        final receipt = Path()
          ..moveTo(centre.dx - 9, centre.dy - 12)
          ..lineTo(centre.dx + 9, centre.dy - 12)
          ..lineTo(centre.dx + 9, centre.dy + 12)
          ..lineTo(centre.dx + 4.5, centre.dy + 8)
          ..lineTo(centre.dx, centre.dy + 12)
          ..lineTo(centre.dx - 4.5, centre.dy + 8)
          ..lineTo(centre.dx - 9, centre.dy + 12)
          ..close();
        canvas.drawPath(receipt, Paint()..color = c.onHero);
        final pin = centre + const Offset(22, -24);
        canvas.drawCircle(pin, 11, Paint()..color = c.accent);
        canvas.drawCircle(pin + const Offset(0, -2), 3.2, Paint()..color = scheme.onSurface);
        canvas.drawLine(
          pin + const Offset(0, 1),
          pin + const Offset(0, 6),
          Paint()
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..color = scheme.onSurface,
        );
      } else {
        canvas.drawCircle(centre, 26, grey);
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(centre.dx, 112), width: 40, height: 6),
          const Radius.circular(3),
        ),
        grey,
      );
    }
    for (var i = 0; i < 4; i++) {
      final centre = Offset(gap * i + gap / 2, 158);
      canvas.drawCircle(centre, 20, grey);
    }
  }

  @override
  bool shouldRepaint(_ShareSheet old) => old.theme != theme;
}
