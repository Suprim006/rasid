import 'package:flutter/material.dart';

import 'colors.dart';

/// The launcher icon, drawn: a teal disc, a white receipt with a torn edge and a marigold check.
/// Shown big on the welcome page and on the lock screen.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _Mark(context.rasid)),
    ),
  );
}

class _Mark extends CustomPainter {
  _Mark(this.c);

  final RasidColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 108;
    canvas.drawCircle(
      Offset(54 * u, 54 * u),
      54 * u,
      Paint()..color = const Color(0xFF0B5F52),
    );
    final receipt = Path()
      ..moveTo(36 * u, 24 * u)
      ..lineTo(72 * u, 24 * u)
      ..lineTo(72 * u, 80 * u);
    for (var i = 0; i < 4; i++) {
      receipt.lineTo((72 - 4.5 - 9 * i) * u, 86 * u);
      receipt.lineTo((72 - 9 - 9 * i) * u, 80 * u);
    }
    receipt.close();
    canvas.drawPath(receipt, Paint()..color = Colors.white);
    final line = Paint()
      ..strokeWidth = 3 * u
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF0B5F52);
    canvas.drawLine(Offset(43 * u, 36 * u), Offset(65 * u, 36 * u), line);
    canvas.drawLine(Offset(43 * u, 45 * u), Offset(57 * u, 45 * u), line);
    canvas.drawCircle(
      Offset(68 * u, 72 * u),
      14 * u,
      Paint()..color = c.accent,
    );
    canvas.drawPath(
      Path()
        ..moveTo(61 * u, 72 * u)
        ..lineTo(66 * u, 77 * u)
        ..lineTo(75 * u, 67 * u),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * u
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF16201C),
    );
  }

  @override
  bool shouldRepaint(_Mark old) => old.c != c;
}
