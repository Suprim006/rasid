import 'package:sqflite/sqflite.dart';

import '../domain/enums.dart';
import '../domain/ocr_types.dart';
import '../parse/rows.dart';
import 'codec.dart';

class StoredImage {
  const StoredImage(this.id, this.sha256, this.relPath, this.deletedAt);
  final int id;
  final String sha256, relPath;
  final DateTime? deletedAt;
}

class StoredRuns {
  const StoredRuns(this.latin, this.devanagari);
  final OcrResult latin;
  final OcrResult? devanagari;
}

/// What the "Show text we read" screen shows.
class ReadText {
  const ReadText(this.latin, this.devanagari, {this.latinRows});

  /// The text as the phone returned it (block order).
  final String latin;
  final String? devanagari;

  /// The Latin lines put back in reading order, a table's `Label: value` on one line.
  final String? latinRows;
}

class ImageRepo {
  const ImageRepo(this._db);
  final DatabaseExecutor _db;

  Future<int> insert({
    required String sha256,
    required String relPath,
    required ImageSource source,
    required DateTime importedAt,
    DateTime? fileModifiedAt,
  }) => _db.insert('images', {
    'sha256': sha256,
    'rel_path': relPath,
    'source': source.key,
    'file_modified_at': toMs(fileModifiedAt),
    'imported_at': toMs(importedAt),
  });

  Future<StoredImage?> findBySha(String sha256) async {
    final rows = await _db.query(
      'images',
      where: 'sha256 = ?',
      whereArgs: [sha256],
    );
    if (rows.isEmpty) {
      return null;
    }
    return _stored(rows.single);
  }

  StoredImage _stored(Map<String, Object?> r) => StoredImage(
    r['id'] as int,
    r['sha256'] as String,
    r['rel_path'] as String,
    fromMsOrNull(r['deleted_at']),
  );

  Future<StoredImage?> byId(int id) async {
    final rows = await _db.query('images', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _stored(rows.single);
  }

  /// Records that the photo file is gone; the OCR text and the transaction stay.
  Future<void> markDeleted(int id, DateTime at) => _db.update(
    'images',
    {'deleted_at': toMs(at)},
    where: 'id = ?',
    whereArgs: [id],
  );

  /// Photos still on disk that were imported before [cutoff].
  Future<List<StoredImage>> olderThan(DateTime cutoff) async => [
    for (final r in await _db.query(
      'images',
      where: 'deleted_at IS NULL AND imported_at < ?',
      whereArgs: [toMs(cutoff)],
      orderBy: 'id',
    ))
      _stored(r),
  ];

  Future<DateTime?> fileModifiedAt(int imageId) async {
    final rows = await _db.query(
      'images',
      columns: ['file_modified_at'],
      where: 'id = ?',
      whereArgs: [imageId],
    );
    return rows.isEmpty ? null : fromMsOrNull(rows.single['file_modified_at']);
  }

  Future<void> addRun(
    int imageId,
    String engine,
    OcrResult result,
    OcrScript script,
    DateTime at,
  ) => _db.insert('ocr_runs', {
    'image_id': imageId,
    'engine': engine,
    'script': script.name,
    'text': textOf(result),
    'lines_json': linesToJson(result.lines),
    'created_at': toMs(at),
  });

  Future<Map<OcrScript, Map<String, Object?>>> _runs(int imageId) async => {
    for (final r in await _db.query(
      'ocr_runs',
      where: 'image_id = ?',
      whereArgs: [imageId],
      orderBy: 'id',
    ))
      OcrScript.values.byName(r['script'] as String): r,
  };

  /// The stored OCR of an image, for re-parsing; null when no Latin run exists.
  Future<StoredRuns?> runsFor(int imageId) async {
    final runs = await _runs(imageId);
    OcrResult read(Map<String, Object?> r) =>
        linesFromJson(r['lines_json'] as String, r['engine'] as String);
    final latin = runs[OcrScript.latin];
    if (latin == null) {
      return null;
    }
    final deva = runs[OcrScript.devanagari];
    return StoredRuns(read(latin), deva == null ? null : read(deva));
  }

  /// The OCR text behind transaction [txnId]; works after the photo itself was deleted.
  Future<ReadText?> textFor(int txnId) async {
    final t = await _db.query(
      'transactions',
      columns: ['image_id'],
      where: 'id = ?',
      whereArgs: [txnId],
    );
    final imageId = t.isEmpty ? null : t.single['image_id'] as int?;
    if (imageId == null) {
      return null;
    }
    final runs = await _runs(imageId);
    final latin = runs[OcrScript.latin];
    return latin == null
        ? null
        : ReadText(
            latin['text'] as String,
            runs[OcrScript.devanagari]?['text'] as String?,
            latinRows: readableText(
              RowBuilder.build(
                linesFromJson(
                  latin['lines_json'] as String,
                  latin['engine'] as String,
                ).lines,
              ),
            ),
          );
  }
}
