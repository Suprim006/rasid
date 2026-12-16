import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/enums.dart';
import '../domain/models.dart';
import 'codec.dart';

class CorrectionRepo {
  const CorrectionRepo(this._db);
  final DatabaseExecutor _db;

  Future<int> add(
    int txnId,
    CorrectionField field,
    String? oldValue,
    String newValue,
    DateTime at,
  ) => _db.insert('corrections', {
    'transaction_id': txnId,
    'field': field.key,
    'old_value': oldValue,
    'new_value': newValue,
    'created_at': toMs(at),
  });

  /// The newest correction of each field of [txnId].
  Future<Map<CorrectionField, Correction>> latestByField(int txnId) async => {
    for (final r in await _db.query(
      'corrections',
      where: 'transaction_id = ?',
      whereArgs: [txnId],
      orderBy: 'id',
    ))
      enumFromKey(CorrectionField.values, r['field'] as String)!: Correction(
        id: r['id'] as int,
        transactionId: txnId,
        field: enumFromKey(CorrectionField.values, r['field'] as String)!,
        oldValue: r['old_value'] as String?,
        newValue: r['new_value'] as String,
        createdAt: fromMs(r['created_at'] as int),
      ),
  };

  Future<bool> has(int txnId, CorrectionField field) async => (await _db.query(
    'corrections',
    columns: ['id'],
    where: 'transaction_id = ? AND field = ?',
    whereArgs: [txnId, field.key],
    limit: 1,
  )).isNotEmpty;
}

class LabelRepo {
  const LabelRepo(this._db);
  final DatabaseExecutor _db;

  Future<void> upsert(int txnId, Map<String, Object?> gold, DateTime at) =>
      _db.insert('labels', {
        'transaction_id': txnId,
        'gold_json': jsonEncode(gold),
        'labelled_at': toMs(at),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  Label _label(Map<String, Object?> r) => Label(
    id: r['id'] as int,
    transactionId: r['transaction_id'] as int,
    gold: jsonDecode(r['gold_json'] as String) as Map<String, Object?>,
    labelledAt: fromMs(r['labelled_at'] as int),
  );

  Future<List<Label>> all() async => [
    for (final r in await _db.query('labels', orderBy: 'id')) _label(r),
  ];

  Future<Label?> forTxn(int txnId) async {
    final rows = await _db.query(
      'labels',
      where: 'transaction_id = ?',
      whereArgs: [txnId],
    );
    return rows.isEmpty ? null : _label(rows.single);
  }
}
