import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/image_repo.dart';
import '../data/store.dart';

/// Removes stored photos. The record and its OCR text stay, so re-reading still works.
class PhotoService {
  PhotoService(this._store, this._imagesDir);
  final Store _store;
  final Directory _imagesDir;

  /// False when the record has no photo left to delete.
  Future<bool> deleteForTxn(int txnId) async {
    final r = _store.repos;
    final imageId = (await r.txns.get(txnId))?.imageId;
    final image = imageId == null ? null : await r.images.byId(imageId);
    if (image == null || image.deletedAt != null) {
      return false;
    }
    await _remove(image);
    return true;
  }

  /// Number of photos deleted that were imported more than [age] ago.
  Future<int> deleteOlderThan(Duration age) async {
    final old = await _store.repos.images.olderThan(
      _store.clock().subtract(age),
    );
    for (final image in old) {
      await _remove(image);
    }
    return old.length;
  }

  Future<void> _remove(StoredImage image) async {
    final file = File(p.join(_imagesDir.path, image.relPath));
    if (await file.exists()) {
      await file.delete();
    }
    await _store.repos.images.markDeleted(image.id, _store.clock());
  }
}
