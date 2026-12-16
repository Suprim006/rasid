import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:rasid/data/db.dart';
import 'package:rasid/data/migrations.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/categoriser.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/platform/ml_kit_ocr.dart';
import 'package:rasid/services/import_service.dart';
import 'package:rasid/services/record_processor.dart';
import 'package:sqflite/sqflite.dart';

import 'support/render_png.dart';

/// Step 13: ML Kit on rendered invented bills, then the whole import on the phone's own sqflite.
/// Only counts and timings are printed, never the text that was read.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final images = <String, List<String>>{
    'retail': retailLines,
    'wallet': walletLines,
    'utility': utilityLines,
  };

  testWidgets('both scripts read every image; per-image ms', (tester) async {
    final engine = MlKitOcrEngine();
    for (final entry in images.entries) {
      final path = (await tester.runAsync(
        () => renderPng(entry.value, entry.key),
      ))!;
      for (final script in OcrScript.values) {
        final watch = Stopwatch()..start();
        final result = (await tester.runAsync(
          () => engine.read(path, script),
        ))!;
        watch.stop();
        final chars = result.lines.fold<int>(0, (n, l) => n + l.text.length);
        final confident = result.lines
            .where((l) => l.confidence != null)
            .length;
        debugPrint(
          'OCR ${entry.key} ${script.name} ms=${watch.elapsedMilliseconds} '
          'lines=${result.lines.length} chars=$chars withConfidence=$confident',
        );
        final text = result.lines.map((l) => l.text).join(' ');
        if (script == OcrScript.latin) {
          expect(result.lines, isNotEmpty);
          expect(RegExp(r'Total|Amount|Reference').hasMatch(text), isTrue);
        } else if (entry.key == 'utility') {
          expect(text, contains('नेपाल'));
        }
        for (final l in result.lines) {
          expect(l.script, script);
          expect(l.box.width, greaterThan(0));
        }
      }
    }
    await tester.runAsync(engine.close);
  });

  testWidgets('import on the phone: real sqflite, both scripts stored', (
    tester,
  ) async {
    final dir = await getTemporaryDirectory();
    final dbPath = p.join(dir.path, 'import_it.db');
    await deleteDatabase(dbPath);
    final categories = await rootBundle.loadString('assets/categories.json');
    final seed = await rootBundle.loadString('assets/merchant_seed.json');
    final db = (await tester.runAsync(
      () => openRasidDb(
        dbPath,
        databaseFactory,
        migrations: rasidMigrations(categories),
      ),
    ))!;
    final store = Store(db);
    final ocr = MlKitOcrEngine();
    final importer = ImportService(
      store: store,
      ocr: ocr,
      processor: RecordProcessor(parseSeed(seed)),
      imagesDir: Directory(p.join(dir.path, 'it_images')),
    );
    for (final name in ['wallet', 'utility']) {
      final path = (await tester.runAsync(
        () => renderPng(images[name]!, 'imp_$name'),
      ))!;
      final watch = Stopwatch()..start();
      final events = (await tester.runAsync(
        () => importer.importImages([path], ImageSource.gallery).toList(),
      ))!;
      watch.stop();
      debugPrint(
        'IMPORT $name ms=${watch.elapsedMilliseconds} events=${events.map((e) => e.runtimeType).join(',')}',
      );
      expect(
        events.last,
        isA<Done>(),
        reason: events.last is Failed
            ? (events.last as Failed).error.toString()
            : '',
      );
    }
    final counts = (await tester.runAsync(
      () async => {
        'runs': Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM ocr_runs'),
        ),
        'txns': Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM transactions'),
        ),
        'badJson': (await db.query('ocr_runs', columns: ['lines_json']))
            .where(
              (r) => (jsonDecode(r['lines_json'] as String) as List).any(
                (l) => (l as Map)['script'] == null,
              ),
            )
            .length,
      },
    ))!;
    debugPrint('IMPORT counts $counts');
    expect(counts['runs'], 4);
    expect(counts['txns'], 2);
    expect(counts['badJson'], 0);
    await tester.runAsync(() async {
      await ocr.close();
      await db.close();
    });
  });
}
