import 'dart:io';

import 'package:rasid/data/store.dart';
import 'package:rasid/domain/categoriser.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/platform/ocr.dart';
import 'package:rasid/services/correction_service.dart';
import 'package:rasid/services/import_service.dart';
import 'package:rasid/services/label_service.dart';
import 'package:rasid/services/record_processor.dart';
import 'package:rasid/services/reparse_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../tool/eval_core.dart' show syntheticOwner;
import 'db.dart';

/// Reads an image file as if its bytes were the OCR text (one OCR line per text line).
class FakeOcr implements OcrEngine {
  bool fail = false;
  final reads = <OcrScript>[];

  @override
  Future<OcrResult> read(String imagePath, OcrScript script) async {
    reads.add(script);
    if (fail) {
      throw StateError('engine down');
    }
    if (script == OcrScript.devanagari) {
      return const OcrResult([], engine: 'fake');
    }
    final lines = [
      for (final l in File(imagePath).readAsLinesSync())
        if (l.trim().isNotEmpty && !l.startsWith('#')) l,
    ];
    return OcrResult([
      for (var i = 0; i < lines.length; i++)
        OcrLine(lines[i], Box(0, i * 30.0, 600, i * 30.0 + 20)),
    ], engine: 'fake');
  }

  @override
  Future<void> close() async {}
}

final importedAt = DateTime.utc(2026, 12, 13, 6);

String fixture(String name) =>
    File('test/fixtures/synthetic/$name.txt').readAsStringSync();

/// A wallet receipt for the invented owner; [day] and [ref] keep bills apart.
String walletBill({
  String merchant = 'Demo Shop Pokhara',
  String ref = '0VDEMO1',
  int day = 10,
  String amount = '1000.00',
}) =>
    '''Fonepay Payment
PAYMENT RECEIPT
Reference Code : $ref
Date : 2026-12-${day.toString().padLeft(2, '0')} 06:17 PM NPT
Amount : $amount
Channel : App
Status : COMPLETE
Merchant Name : $merchant
Initiator : 9801234567
Description : Fonepay QR payment
Remarks : thanks
Payment Method : eSewa Wallet
Paid By : 9801234567
Total Calculated Amount : $amount
''';

class Harness {
  Harness._(this.store, this.dir, this.ocr, this.processor, this.dbPath);

  final Store store;
  final Directory dir;
  final FakeOcr ocr;
  final RecordProcessor processor;

  /// The database file when created with `onDisk` (backup and restore need one); else null.
  final String? dbPath;

  late final importer = ImportService(
    store: store,
    ocr: ocr,
    processor: processor,
    imagesDir: Directory('${dir.path}/images'),
  );
  late final reparse = ReparseService(store, processor);
  late final corrections = CorrectionService(store);
  late final labels = LabelService(store);

  /// [inline] opens the database without a worker isolate (see [memoryStore]).
  static Future<Harness> create({
    bool onDisk = false,
    bool inline = false,
  }) async {
    final dir = Directory.systemTemp.createTempSync('rasid_svc');
    final dbPath = onDisk ? '${dir.path}/rasid.db' : null;
    final factory = inline ? databaseFactoryFfiNoIsolate : null;
    final store = onDisk
        ? await fileStore(dbPath!, clock: () => importedAt, factory: factory)
        : await memoryStore(clock: () => importedAt, factory: factory);
    await store.repos.owner.save(syntheticOwner);
    return Harness._(
      store,
      dir,
      FakeOcr(),
      RecordProcessor(
        parseSeed(File('assets/merchant_seed.json').readAsStringSync()),
      ),
      dbPath,
    );
  }

  Future<void> dispose() async {
    await store.db.close();
    dir.deleteSync(recursive: true);
  }

  var _n = 0;

  /// Writes [text] as an image file; equal text gives equal bytes.
  String write(String text) {
    final f = File('${dir.path}/in/img${_n++}.png')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    return f.path;
  }

  Future<List<ImportProgress>> run(List<String> texts) => importer.importImages(
    [for (final t in texts) write(t)],
    ImageSource.share,
  ).toList();

  /// Imports one bill and returns its transaction id.
  Future<int> add(String text) async {
    final events = await run([text]);
    return (events.last as Done).txnId;
  }
}
