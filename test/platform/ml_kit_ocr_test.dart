import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/platform/ml_kit_ocr.dart';

TextLine _line(String text, Rect box, {double? confidence}) => TextLine(
  text: text,
  elements: const [],
  boundingBox: box,
  recognizedLanguages: const [],
  cornerPoints: const <Point<int>>[],
  confidence: confidence,
  angle: null,
);

RecognizedText _recognized(List<List<TextLine>> blocks) => RecognizedText(
  text: blocks.expand((b) => b).map((l) => l.text).join('\n'),
  blocks: [
    for (final lines in blocks)
      TextBlock(
        text: lines.map((l) => l.text).join('\n'),
        lines: lines,
        boundingBox: Rect.zero,
        recognizedLanguages: const [],
        cornerPoints: const <Point<int>>[],
      ),
  ],
);

void main() {
  test('every line of every block keeps text, box, confidence and script', () {
    final result = mapRecognizedText(
      _recognized([
        [
          _line(
            'Grand Total',
            const Rect.fromLTRB(10, 20, 210, 60),
            confidence: 0.9,
          ),
          _line('Rs 1,234.00', const Rect.fromLTRB(400, 22, 600, 62)),
        ],
        [
          _line(
            'Thank you',
            const Rect.fromLTRB(10, 100, 200, 140),
            confidence: 0.7,
          ),
        ],
      ]),
      OcrScript.latin,
    );
    expect(result.lines.map((l) => l.text), [
      'Grand Total',
      'Rs 1,234.00',
      'Thank you',
    ]);
    final first = result.lines.first;
    expect(
      [first.box.left, first.box.top, first.box.right, first.box.bottom],
      [10, 20, 210, 60],
    );
    expect(first.confidence, 0.9);
    expect(result.lines[1].confidence, isNull);
    expect(result.lines.every((l) => l.script == OcrScript.latin), isTrue);
  });

  test('the script and engine id follow the recogniser that was used', () {
    final result = mapRecognizedText(
      _recognized([
        [_line('२०८३/०८/२८', const Rect.fromLTRB(0, 0, 100, 30))],
      ]),
      OcrScript.devanagari,
    );
    expect(result.engine, 'mlkit-devanagari');
    expect(result.lines.single.script, OcrScript.devanagari);
    expect(
      mapRecognizedText(_recognized(const []), OcrScript.latin).engine,
      'mlkit-latin',
    );
  });

  test('an image with no text maps to no lines', () {
    expect(
      mapRecognizedText(_recognized(const []), OcrScript.latin).lines,
      isEmpty,
    );
  });
}
