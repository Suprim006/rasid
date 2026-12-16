import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../domain/dates.dart';
import '../domain/errors.dart';
import 'migrations.dart';

Future<void> _vacuumInto(Database db, String path) =>
    db.execute('VACUUM INTO ?', [path]);

/// Writes the whole database to `<tmp>/rasid-backup-YYYYMMDD-UNENCRYPTED.db` (the day is the
/// Nepal local day). `VACUUM INTO` needs SQLite 3.27; where the phone's SQLite is older the file
/// is copied after a checkpoint instead, which is safe because nothing writes during an export.
Future<File> exportDb(
  Database db,
  Directory tmp,
  DateTime now, {
  Future<void> Function(Database db, String path) snapshot = _vacuumInto,
}) async {
  final day = NptDate.localDateOf(now).replaceAll('-', '');
  final target = File(p.join(tmp.path, 'rasid-backup-$day-UNENCRYPTED.db'));
  try {
    await tmp.create(recursive: true);
    if (await target.exists()) {
      await target.delete();
    }
    try {
      await snapshot(db, target.path);
    } catch (_) {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      await File(db.path).copy(target.path);
    }
    return target;
  } catch (e) {
    throw ExportFailed(e);
  }
}

const _sqliteHeader = 'SQLite format 3\u0000';

/// Throws [ImportRejected] unless [path] is an intact Rasid database this app can open
/// (its `user_version` is at most [supportedVersion]).
Future<void> validateImport(
  String path,
  DatabaseFactory factory, {
  required int supportedVersion,
}) async {
  final file = File(path);
  if (!await file.exists() || await file.length() < _sqliteHeader.length) {
    throw const ImportRejected('it is not a database file');
  }
  final head = await file.openRead(0, _sqliteHeader.length).first;
  if (String.fromCharCodes(head) != _sqliteHeader) {
    throw const ImportRejected('it is not a database file');
  }
  Database? db;
  try {
    db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    final check = await db.rawQuery('PRAGMA integrity_check');
    if (check.length != 1 || check.single.values.single != 'ok') {
      throw const ImportRejected('it is damaged');
    }
    final version = Sqflite.firstIntValue(
      await db.rawQuery('PRAGMA user_version'),
    );
    if (version != null && version > supportedVersion) {
      throw const ImportRejected(
        'it was made by a newer version of Rasid, update the app first',
      );
    }
    final tables = {
      for (final r in await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        r['name'],
    };
    if (version == 0 || !tables.containsAll(rasidTables)) {
      throw const ImportRejected('it is not a Rasid database');
    }
    if ((await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
      throw const ImportRejected('it has broken links between its records');
    }
  } on DatabaseException {
    throw const ImportRejected('it is damaged');
  } finally {
    await db?.close();
  }
}
