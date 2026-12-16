import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('in-memory DB: VACUUM INTO a file, then reopen it', () async {
    final tmp = await Directory.systemTemp.createTemp('rasid_spike');
    addTearDown(() => tmp.delete(recursive: true));
    final out = p.join(tmp.path, 'backup.db');

    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, v) async {
          await db.execute(
            'CREATE TABLE t (id INTEGER PRIMARY KEY, amount_paisa INTEGER NOT NULL)',
          );
        },
      ),
    );
    await db.insert('t', {'amount_paisa': 123400});
    await db.execute('VACUUM INTO ?', [out]);
    await db.close();

    expect(File(out).existsSync(), isTrue);
    final copy = await databaseFactoryFfi.openDatabase(out);
    final rows = await copy.rawQuery('SELECT amount_paisa FROM t');
    expect(rows.single['amount_paisa'], 123400);
    await copy.close();
  });
}
