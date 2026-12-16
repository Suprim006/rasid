import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rasid/data/db.dart';
import 'package:rasid/data/migrations.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/categoriser.dart';
import 'package:rasid/domain/errors.dart';
import 'package:rasid/services/backup_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/db.dart';

void main() {
  sqfliteFfiInit();

  test('a fresh database is v2 with foreign keys on and seeded', () async {
    final db = (await memoryStore()).db;
    expect(
      (await db.rawQuery('PRAGMA user_version')).single['user_version'],
      2,
    );
    expect(
      (await db.rawQuery('PRAGMA foreign_keys')).single['foreign_keys'],
      1,
    );
    final cats = await db.rawQuery('SELECT key FROM categories');
    expect(cats.length, parseCategories(categoriesJson()).length);
    final s = (await db.query('settings')).single;
    expect([s['id'], s['review_threshold'], s['lock_enabled']], [1, 0.85, 0]);
    expect([s['report_period'], s['share_tip_seen']], ['month', 0]);
  });

  test('sha256 is unique on images', () async {
    final db = (await memoryStore()).db;
    Future<void> add() => db.insert('images', {
      'sha256': 'abc',
      'rel_path': 'abc.jpg',
      'source': 'share',
      'imported_at': 1,
    });
    await add();
    await expectLater(add(), throwsA(anything));
  });

  test('foreign keys cascade and reject orphans', () async {
    final db = (await memoryStore()).db;
    final image = await db.insert('images', {
      'sha256': 'a',
      'rel_path': 'a.jpg',
      'source': 'gallery',
      'imported_at': 1,
    });
    await db.insert('ocr_runs', {
      'image_id': image,
      'engine': 'fake',
      'script': 'latin',
      'text': 't',
      'lines_json': '[]',
      'created_at': 1,
    });
    Future<int> txn(int category) => db.insert('transactions', {
      'image_id': image,
      'source_type': 'generic',
      'parser_id': 'g',
      'parser_version': 1,
      'status': 'needs_review',
      'direction': 'out',
      'local_date': '2026-12-10',
      'date_source': 'parsed_ad',
      'category_id': category,
      'payment_status': 'unknown',
      'confidence': 0.5,
      'reasons_json': '[]',
      'created_at': 1,
      'updated_at': 1,
    });
    await expectLater(txn(9999), throwsA(anything));
    final id = await txn(1);
    await db.insert('line_items', {
      'transaction_id': id,
      'position': 0,
      'name': 'x',
      'amount_paisa': 5,
    });
    await db.insert('corrections', {
      'transaction_id': id,
      'field': 'amount',
      'new_value': '5',
      'created_at': 1,
    });
    await db.insert('labels', {
      'transaction_id': id,
      'gold_json': '{}',
      'labelled_at': 1,
    });

    await db.delete('images', where: 'id = ?', whereArgs: [image]);
    expect(await db.query('ocr_runs'), isEmpty);
    expect((await db.query('transactions')).single['image_id'], isNull);

    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
    for (final t in ['line_items', 'corrections', 'labels']) {
      expect(await db.query(t), isEmpty, reason: t);
    }
  });

  group('migrations', () {
    late Directory dir;
    late String path;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('rasid_mig');
      path = p.join(dir.path, 'r.db');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    final v3 = Migration(
      3,
      (db) => db.execute('CREATE TABLE extra (x INTEGER)'),
    );

    test('opening an older file runs only the missing migrations', () async {
      final v2 = rasidMigrations(categoriesJson());
      var db = await openRasidDb(path, databaseFactoryFfi, migrations: v2);
      await db.update('settings', {'owner_display_name': 'Keep Me'});
      await db.close();

      db = await openRasidDb(path, databaseFactoryFfi, migrations: [...v2, v3]);
      expect(
        (await db.rawQuery('PRAGMA user_version')).single['user_version'],
        3,
      );
      expect(await db.query('extra'), isEmpty);
      expect(
        (await db.query('settings')).single['owner_display_name'],
        'Keep Me',
      );
      expect((await db.query('categories')), isNotEmpty);
      await db.close();
    });

    test('a file newer than this app is refused', () async {
      final v2 = rasidMigrations(categoriesJson());
      await (await openRasidDb(
        path,
        databaseFactoryFfi,
        migrations: [...v2, v3],
      )).close();
      await expectLater(
        openRasidDb(path, databaseFactoryFfi, migrations: v2),
        throwsA(isA<MigrationFailed>()),
      );
    });

    test('a v1 file is upgraded to v2 and keeps its rows', () async {
      final all = rasidMigrations(categoriesJson());
      var db = await openRasidDb(
        path,
        databaseFactoryFfi,
        migrations: [all[0]],
      );
      await db.update('settings', {'owner_display_name': 'Keep Me'});
      await expectLater(
        db.query('settings', columns: ['report_period']),
        throwsA(anything),
      );
      await db.close();

      db = await openRasidDb(path, databaseFactoryFfi, migrations: all);
      final s = (await db.query('settings')).single;
      expect(
        [s['owner_display_name'], s['report_period'], s['share_tip_seen']],
        ['Keep Me', 'month', 0],
      );
      expect(
        (await db.rawQuery('PRAGMA user_version')).single['user_version'],
        2,
      );
      await db.close();
    });

    test('restoring a v1 backup upgrades it to v2', () async {
      final all = rasidMigrations(categoriesJson());
      final backup = p.join(dir.path, 'v1.db');
      final old = await openRasidDb(
        backup,
        databaseFactoryFfi,
        migrations: [all[0]],
      );
      await old.update('settings', {'owner_display_name': 'From V1'});
      await old.close();

      final live = p.join(dir.path, 'rasid.db');
      final app = Store(
        await openRasidDb(live, databaseFactoryFfi, migrations: all),
      );
      final service = BackupService(
        store: app,
        dbPath: live,
        factory: databaseFactoryFfi,
        migrations: all,
        tmpDir: Directory(p.join(dir.path, 'tmp')),
      );
      await service.importFrom(backup);
      final s = (await app.db.query('settings')).single;
      expect(
        [s['owner_display_name'], s['report_period']],
        ['From V1', 'month'],
      );
      expect(
        (await app.db.rawQuery('PRAGMA user_version')).single['user_version'],
        2,
      );
      expect(await app.repos.settings.reportPeriod(), 'month');
      await app.repos.settings.setReportPeriod('quarter');
      expect(await app.repos.settings.reportPeriod(), 'quarter');
      await app.db.close();
    });
  });
}
