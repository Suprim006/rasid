import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

/// Diagnosis aid: prints ML Kit's blocks, lines and boxes for one image the owner pushed into
/// the app's external files folder as `dump.png`. The output holds real text, so redirect it
/// into the gitignored `private/` folder and never commit it.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dump ML Kit blocks for dump.png', (tester) async {
    final dir = (await tester.runAsync(getExternalStorageDirectory))!;
    final path = '${dir.path}/dump.png';
    if (!File(path).existsSync()) {
      debugPrint('DUMP no file at $path');
      return;
    }
    for (final script in TextRecognitionScript.values) {
      if (script != TextRecognitionScript.latin &&
          script != TextRecognitionScript.devanagiri) {
        continue;
      }
      debugPrint('DUMP script ${script.name}');
      final recognizer = TextRecognizer(script: script);
      final result = (await tester.runAsync(
        () => recognizer.processImage(InputImage.fromFilePath(path)),
      ))!;
      await tester.runAsync(recognizer.close);
      var b = 0;
      for (final block in result.blocks) {
        final r = block.boundingBox;
        debugPrint(
          'DUMP block $b box=${r.left.round()},${r.top.round()},${r.right.round()},${r.bottom.round()}',
        );
        for (final line in block.lines) {
          final l = line.boundingBox;
          debugPrint(
            'DUMP   line ${l.left.round()},${l.top.round()},${l.right.round()},${l.bottom.round()} | ${line.text}',
          );
        }
        b++;
      }
      expect(result.blocks, isNotEmpty);
    }
  });
}
