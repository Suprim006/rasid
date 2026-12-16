import 'package:sqflite/sqflite.dart';

import '../domain/errors.dart';
import 'migrations.dart';

/// Opens (creating or upgrading) the database through an injectable [factory]: the sqflite
/// default on the phone, sqflite_common_ffi in tests. Foreign keys are on for every connection.
Future<Database> openRasidDb(
  String path,
  DatabaseFactory factory, {
  required List<Migration> migrations,
}) {
  Future<void> run(Database db, int from, int to) async {
    for (final m in migrations.where((m) => m.to > from && m.to <= to)) {
      try {
        await m.up(db);
      } catch (e) {
        throw MigrationFailed(from, m.to, e);
      }
    }
  }

  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: migrations.last.to,
      singleInstance: path != inMemoryDatabasePath,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) => run(db, 0, version),
      onUpgrade: run,
      onDowngrade: (db, from, to) =>
          throw MigrationFailed(from, to, 'database is newer than this app'),
    ),
  );
}
