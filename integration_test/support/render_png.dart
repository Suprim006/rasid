import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

/// Draws invented [lines] as black text on white and returns the PNG path (cache folder).
Future<String> renderPng(List<String> lines, String name) async {
  const width = 1080.0;
  final height = 40.0 + lines.length * 80;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, width, height));
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width, height),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  for (var i = 0; i < lines.length; i++) {
    TextPainter(
        text: TextSpan(
          text: lines[i],
          style: const TextStyle(color: ui.Color(0xFF000000), fontSize: 48),
        ),
        textDirection: TextDirection.ltr,
      )
      ..layout(maxWidth: width - 40)
      ..paint(canvas, ui.Offset(20, 20 + i * 80));
  }
  final image = await recorder.endRecording().toImage(
    width.toInt(),
    height.toInt(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

/// Invented bills: nothing here is a real name, number or id.
const retailLines = [
  'Demo Mart Pokhara',
  'PAN 123456789',
  'Tax Invoice',
  'Bill No 000123',
  'Date 2026-12-10',
  'Milk 2 x 120.00 240.00',
  'Rice 1 x 1,000.00 1,000.00',
  'Sub Total 1,240.00',
  'VAT 13% 161.20',
  'Grand Total 1,401.20',
];

const walletLines = [
  'Fonepay Payment',
  'PAYMENT RECEIPT',
  'Reference Code : 0VDEMO1',
  'Date : 2026-12-10 06:17 PM NPT',
  'Amount : 1000.00',
  'Status : COMPLETE',
  'Merchant Name : Demo Cafe Pokhara',
  'Paid By : 9801234567',
];

const utilityLines = [
  'नेपाल विद्युत प्राधिकरण',
  'SC No 123.45.678',
  'मिति २०८३/०८/२८',
  'जम्मा रू १,२३४.००',
  'Total Paid Amount 1234.00',
];
