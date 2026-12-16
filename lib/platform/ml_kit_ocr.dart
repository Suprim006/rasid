import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/ocr_types.dart';
import 'ocr.dart';

/// ML Kit text recognition on the phone, one bundled recogniser per script (no model download).
class MlKitOcrEngine implements OcrEngine {
  final _recognizers = <OcrScript, TextRecognizer>{};

  TextRecognizer _recognizer(OcrScript script) => _recognizers.putIfAbsent(
    script,
    () => TextRecognizer(
      // The plugin spells the Devanagari value "devanagiri".
      script: switch (script) {
        OcrScript.latin => TextRecognitionScript.latin,
        OcrScript.devanagari => TextRecognitionScript.devanagiri,
      },
    ),
  );

  @override
  Future<OcrResult> read(String imagePath, OcrScript script) async =>
      mapRecognizedText(
        await _recognizer(script)
            .processImage(InputImage.fromFilePath(imagePath)),
        script,
      );

  @override
  Future<void> close() async {
    for (final r in _recognizers.values) {
      await r.close();
    }
    _recognizers.clear();
  }
}

/// ML Kit blocks flattened to lines: row building works on lines and their boxes, not blocks.
OcrResult mapRecognizedText(RecognizedText text, OcrScript script) =>
    OcrResult([
      for (final block in text.blocks)
        for (final line in block.lines)
          OcrLine(
            line.text,
            Box(
              line.boundingBox.left,
              line.boundingBox.top,
              line.boundingBox.right,
              line.boundingBox.bottom,
            ),
            confidence: line.confidence,
            script: script,
          ),
    ], engine: 'mlkit-${script.name}');
