import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/export_import.dart';
import 'package:rasid/data/migrations.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/services/backup_service.dart';
import 'package:rasid/services/photo_service.dart';
import 'package:rasid/ui/import_controller.dart';
import 'package:rasid/ui/settings_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/db.dart';
import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  test('a restore waits for the import that is still running', () async {
    final h = await Harness.create(onDisk: true);
    addTearDown(h.dispose);
    final gate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    final importer = ImportController((paths, source) async* {
      await gate.future;
    });
    final files = FakeBackupFiles();
    final settings = SettingsController(
      h.store,
      backup: BackupService(
        store: h.store,
        dbPath: h.dbPath!,
        factory: databaseFactoryFfi,
        migrations: rasidMigrations(categoriesJson()),
        tmpDir: Directory('${h.dir.path}/backup'),
      ),
      files: files,
      reparse: h.reparse,
      photos: PhotoService(h.store, h.importer.imagesDir),
      labels: h.labels,
      lock: FakeAppLock(),
      secure: FakeSecureScreen(),
      importsIdle: () => importer.idle,
      onDataChanged: () {},
    );
    final other = await fileStore('${h.dir.path}/elsewhere.db');
    await other.repos.txns.insert(txnRow(amount: 777700, ref: 'else'));
    final backup = await exportDb(
      other.db,
      Directory('${h.dir.path}/picked'),
      DateTime.utc(2026, 12, 1),
    );
    await other.db.close();
    files.picks = backup.path;

    importer.enqueue(['${h.dir.path}/shared.jpg'], ImageSource.share);
    String? result;
    final restore = settings.importBackup().then((s) => result = s);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(result, isNull, reason: 'the import still holds the database');

    gate.complete();
    await restore;
    expect(result, contains('Backup restored'));
  });
}
