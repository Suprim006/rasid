import 'dart:io';

import '../data/db.dart';
import '../data/export_import.dart';
import '../data/migrations.dart';
import '../data/store.dart';

import 'package:sqflite/sqflite.dart';

/// Export and restore of the whole database as one file. Photos are not part of it.
class BackupService {
  BackupService({
    required this.store,
    required this.dbPath,
    required this.factory,
    required this.migrations,
    required this.tmpDir,
  });

  final Store store;
  final String dbPath;
  final DatabaseFactory factory;
  final List<Migration> migrations;

  /// Where the export file is written before the user saves it.
  final Directory tmpDir;

  Future<File> export() => exportDb(store.db, tmpDir, store.clock());

  /// Replaces the current database by the backup at [pickedPath]. The backup is validated first;
  /// the current file is kept aside until the new one has opened (older backups are upgraded by
  /// the normal migrations), and put back if it does not.
  Future<void> importFrom(String pickedPath) async {
    await validateImport(
      pickedPath,
      factory,
      supportedVersion: migrations.last.to,
    );
    await store.db.close();
    final aside = File('$dbPath.before-import');
    try {
      await _removeIfThere(aside);
      await File(dbPath).rename(aside.path);
      await File(pickedPath).copy(dbPath);
      store.replaceDb(
        await openRasidDb(dbPath, factory, migrations: migrations),
      );
    } catch (_) {
      await _removeIfThere(File(dbPath));
      await aside.rename(dbPath);
      store.replaceDb(
        await openRasidDb(dbPath, factory, migrations: migrations),
      );
      rethrow;
    }
    await aside.delete();
  }

  Future<void> _removeIfThere(File f) async {
    if (await f.exists()) {
      await f.delete();
    }
  }
}
