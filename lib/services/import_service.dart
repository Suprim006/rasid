import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../data/image_repo.dart';
import '../data/store.dart';
import '../domain/enums.dart';
import '../domain/errors.dart';
import '../domain/ocr_types.dart';
import '../parse/parser.dart';
import '../platform/ocr.dart';
import 'record_processor.dart';

sealed class ImportProgress {
  const ImportProgress();
}

class Queued extends ImportProgress {
  const Queued(this.count);
  final int count;
}

class Done extends ImportProgress {
  const Done(this.txnId, this.status);
  final int txnId;
  final Status status;
}

class SkippedDuplicateImage extends ImportProgress {
  const SkippedDuplicateImage(this.sha256, this.existingTxnId);
  final String sha256;
  final int? existingTxnId;
}

class Failed extends ImportProgress {
  const Failed(this.path, this.error);
  final String path;
  final RasidError error;
}

/// Image files in, stored transactions out, one image at a time (BUILD_SPEC section 3).
class ImportService {
  ImportService({
    required this.store,
    required this.ocr,
    required this.processor,
    required this.imagesDir,
  });

  final Store store;
  final OcrEngine ocr;
  final RecordProcessor processor;

  /// App-private folder holding `<sha256>.<ext>` copies.
  final Directory imagesDir;

  Stream<ImportProgress> importImages(
    List<String> paths,
    ImageSource source,
  ) async* {
    yield Queued(paths.length);
    for (final path in paths) {
      yield await _importOne(path, source);
    }
  }

  Future<OcrResult> _read(String path, OcrScript script) async {
    try {
      return await ocr.read(path, script);
    } catch (e) {
      throw OcrFailed(path, e.runtimeType.toString());
    }
  }

  Future<ImportProgress> _importOne(String path, ImageSource source) async {
    final List<int> bytes;
    final DateTime modified;
    try {
      final file = File(path);
      bytes = await file.readAsBytes();
      modified = (await file.lastModified()).toUtc();
    } on FileSystemException {
      return Failed(path, ImageUnreadable(path));
    }
    if (bytes.isEmpty) {
      return Failed(path, ImageUnreadable(path));
    }
    final sha = sha256.convert(bytes).toString();
    final known = await store.repos.images.findBySha(sha);
    if (known != null) {
      return SkippedDuplicateImage(
        sha,
        await store.repos.txns.idForImage(known.id),
      );
    }

    final ext = p.extension(path).toLowerCase();
    final relPath = '$sha${ext.isEmpty ? '.jpg' : ext}';
    final copy = File(p.join(imagesDir.path, relPath));
    try {
      await imagesDir.create(recursive: true);
      await copy.writeAsBytes(bytes);
      final latin = await _read(copy.path, OcrScript.latin);
      final deva = await _read(copy.path, OcrScript.devanagari);
      final now = store.clock();
      final (txnId, status) = await store.atomic((r) async {
        final imageId = await r.images.insert(
          sha256: sha,
          relPath: relPath,
          source: source,
          importedAt: now,
          fileModifiedAt: modified,
        );
        await r.images.addRun(
          imageId,
          latin.engine,
          latin,
          OcrScript.latin,
          now,
        );
        await r.images.addRun(
          imageId,
          deva.engine,
          deva,
          OcrScript.devanagari,
          now,
        );
        final txn = await processor.process(
          r,
          imageId: imageId,
          runs: StoredRuns(latin, deva),
          ctx: ParseContext(importedAtUtc: now, fileModifiedUtc: modified),
          now: now,
        );
        return (await r.txns.insert(txn), txn.status);
      });
      return Done(txnId, status);
    } on RasidError catch (e) {
      await _discard(copy);
      return Failed(path, e);
    } catch (e) {
      await _discard(copy);
      return Failed(path, StorageFailed('import', e));
    }
  }

  Future<void> _discard(File copy) async {
    if (await copy.exists()) {
      await copy.delete();
    }
  }
}
