import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/db.dart';
import 'package:rasid/data/export_import.dart';
import 'package:rasid/data/migrations.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/errors.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/services/backup_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/db.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  late Directory dir;
  late List<Migration> migrations;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('rasid_backup');
    migrations = rasidMigrations(categoriesJson());
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Store> open(String name, {int amount = 100000}) async {
    final store = Store(
      await openRasidDb('${dir.path}/$name', factory, migrations: migrations),
    );
    await store.repos.txns.insert(txnRow(amount: amount, ref: name));
    return store;
  }

  final noon = DateTime.utc(2026, 12, 13, 6);

  test(
    'the export is one file named UNENCRYPTED with the date, holding every row',
    () async {
      final store = await open('a.db', amount: 424200);
      await store.repos.owner.save(
        OwnerProfile.fromRaw(names: ['Demo Owner'], phones: ['9801234567']),
      );
      final file = await exportDb(store.db, Directory('${dir.path}/out'), noon);
      expect(
        file.path.endsWith('rasid-backup-20261213-UNENCRYPTED.db'),
        isTrue,
      );

      await validateImport(
        file.path,
        factory,
        supportedVersion: migrations.last.to,
      );
      final copy = await factory.openDatabase(file.path);
      expect((await copy.query('transactions')).single['amount_paisa'], 424200);
      expect(await copy.rawQuery('PRAGMA user_version'), [
        {'user_version': 2},
      ]);
      expect((await copy.query('owner_aliases')), isNotEmpty);
      await copy.close();
      await store.db.close();
    },
  );

  test('a second export on the same day replaces the first', () async {
    final store = await open('a.db');
    final out = Directory('${dir.path}/out');
    await exportDb(store.db, out, noon);
    await store.repos.txns.insert(txnRow(amount: 5, ref: 'later'));
    final file = await exportDb(store.db, out, noon);
    final copy = await factory.openDatabase(file.path);
    expect((await copy.query('transactions')).length, 2);
    await copy.close();
    await store.db.close();
  });

  test(
    'when VACUUM INTO is not available the file is copied after a checkpoint',
    () async {
      final store = await open('a.db', amount: 777);
      final file = await exportDb(
        store.db,
        Directory('${dir.path}/out'),
        noon,
        snapshot: (db, path) async => throw StateError('no VACUUM INTO here'),
      );
      final copy = await factory.openDatabase(file.path);
      expect((await copy.query('transactions')).single['amount_paisa'], 777);
      await copy.close();
      await store.db.close();
    },
  );

  group('validateImport refuses', () {
    Future<void> expectRejected(String path, Pattern why) async {
      await expectLater(
        validateImport(path, factory, supportedVersion: 2),
        throwsA(
          isA<ImportRejected>().having((e) => e.why, 'why', matches(why)),
        ),
      );
    }

    test('a file from a newer version of the app', () async {
      final store = await open('new.db');
      await store.db.execute('PRAGMA user_version = 3');
      await store.db.close();
      await expectRejected('${dir.path}/new.db', 'newer');
    });

    test('a file that is not SQLite', () async {
      final f = File('${dir.path}/notes.db')
        ..writeAsStringSync('hello, not a database at all');
      await expectRejected(f.path, 'not a database');
    });

    test('an empty file and a missing file', () async {
      final empty = File('${dir.path}/empty.db')..writeAsBytesSync([]);
      await expectRejected(empty.path, 'not a database');
      await expectRejected('${dir.path}/missing.db', 'not a database');
    });

    test('a database whose pages are damaged', () async {
      final store = await open('bad.db');
      for (var i = 0; i < 40; i++) {
        await store.repos.txns.insert(txnRow(amount: i + 1, ref: 'x$i'));
      }
      await store.db.close();
      final f = File('${dir.path}/bad.db');
      final bytes = f.readAsBytesSync();
      for (var i = 4096; i < bytes.length; i += 7) {
        bytes[i] = 0xAB;
      }
      f.writeAsBytesSync(bytes);
      await expectRejected(f.path, 'damaged|not a database|usable');
    });

    test('a database with only some of the Rasid tables', () async {
      final partial = await factory.openDatabase('${dir.path}/partial.db');
      await partial.execute('CREATE TABLE settings (id INTEGER)');
      await partial.execute('CREATE TABLE transactions (id INTEGER)');
      await partial.execute('PRAGMA user_version = 1');
      await partial.close();
      await expectRejected('${dir.path}/partial.db', 'not a Rasid');
    });

    test('a database whose records point at rows that are not there', () async {
      final store = await open('links.db');
      await store.db.execute('PRAGMA foreign_keys = OFF');
      await store.db.insert('line_items', {
        'transaction_id': 987654,
        'position': 0,
        'name': 'Rice',
        'amount_paisa': 100,
      });
      await store.db.close();
      await expectRejected('${dir.path}/links.db', 'broken links');
    });

    test('a SQLite file that is not a Rasid database', () async {
      final other = await factory.openDatabase('${dir.path}/other.db');
      await other.execute('CREATE TABLE notes (id INTEGER)');
      await other.execute('PRAGMA user_version = 1');
      await other.close();
      await expectRejected('${dir.path}/other.db', 'not a Rasid');
    });
  });

  group('BackupService.importFrom', () {
    late Store app;
    late BackupService service;

    setUp(() async {
      app = await open('rasid.db', amount: 111);
      service = BackupService(
        store: app,
        dbPath: '${dir.path}/rasid.db',
        factory: factory,
        migrations: migrations,
        tmpDir: Directory('${dir.path}/tmp'),
      );
    });
    tearDown(() => app.db.close());

    test('round trip: export from one phone, import on another, everything is back', () async {
      final other = await open('other.db', amount: 99900);
      await other.repos.settings.save(
        (await other.repos.settings.get()).copyWith(
          ownerDisplayName: 'Demo Owner',
        ),
      );
      final backup = await exportDb(other.db, Directory('${dir.path}/x'), noon);
      await other.db.close();

      await service.importFrom(backup.path);
      final rows = await app.repos.txns.list();
      expect(rows.single.txn.amountPaisa, 99900);
      expect((await app.repos.settings.get()).ownerDisplayName, 'Demo Owner');
      await app.repos.txns.insert(txnRow(amount: 1, ref: 'after'));
      expect(
        (await app.repos.txns.list()).length,
        2,
        reason: 'the store is usable after the swap',
      );
      expect(
        Directory(dir.path)
            .listSync()
            .whereType<File>()
            .map((f) => f.path.split(Platform.pathSeparator).last),
        isNot(contains(startsWith('rasid.db.before'))),
        reason: 'the safety copy is removed once the new file works',
      );
    });

    test(
      'a refused file leaves the current data and the open store alone',
      () async {
        final newer = await open('newer.db');
        await newer.db.execute('PRAGMA user_version = 9');
        await newer.db.close();
        await expectLater(
          service.importFrom('${dir.path}/newer.db'),
          throwsA(isA<ImportRejected>()),
        );
        expect((await app.repos.txns.list()).single.txn.amountPaisa, 111);
      },
    );

    test('export through the service writes into its temp folder', () async {
      final file = await service.export();
      expect(file.path.contains('tmp'), isTrue);
      expect(file.path.endsWith('-UNENCRYPTED.db'), isTrue);
    });
  });
}
