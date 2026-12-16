import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';

Future<String> _render(String text, String name) async {
  const size = ui.Size(1080, 240);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, ui.Offset.zero & size);
  canvas.drawRect(ui.Offset.zero & size, ui.Paint()..color = Colors.white);
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(color: Colors.black, fontSize: 64),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: size.width - 40);
  painter.paint(canvas, const ui.Offset(20, 70));
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> run(
    WidgetTester tester,
    TextRecognitionScript script,
    String text,
    String name,
  ) async {
    final path = await tester.runAsync(() => _render(text, name));
    final recognizer = TextRecognizer(script: script);
    final watch = Stopwatch()..start();
    final result = await tester.runAsync(
      () => recognizer.processImage(InputImage.fromFilePath(path!)),
    );
    watch.stop();
    await recognizer.close();
    // The spike's purpose is to see what ML Kit read, so the text is printed here only.
    debugPrint(
      'SPIKE $name ms=${watch.elapsedMilliseconds} lines=${result!.blocks.expand((b) => b.lines).length} text=${result.text.replaceAll('\n', ' | ')}',
    );
    expect(result.text.trim(), isNotEmpty);
  }

  testWidgets('OCR Latin', (tester) async {
    await run(
      tester,
      TextRecognitionScript.latin,
      'Grand Total Rs 1,234.00',
      'latin',
    );
  });

  testWidgets('OCR Devanagari', (tester) async {
    await run(
      tester,
      TextRecognitionScript.devanagiri,
      'नेपाल विद्युत प्राधिकरण २०८३/०८/२८',
      'devanagari',
    );
  });
}
