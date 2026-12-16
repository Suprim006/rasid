import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/enums.dart';
import '../domain/models.dart';
import '../domain/reasons.dart';
import 'codec.dart';

/// A transaction row as stored. [id] is 0 until inserted.
class StoredTxn {
  const StoredTxn({
    this.id = 0,
    this.imageId,
    required this.sourceType,
    required this.parserId,
    required this.parserVersion,
    required this.status,
    required this.direction,
    this.amountPaisa,
    this.currency = 'NPR',
    this.occurredAt,
    required this.localDate,
    required this.dateSource,
    this.bsDateText,
    this.txnRef,
    this.counterpartyId,
    required this.categoryId,
    this.vatPaisa,
    this.subtotalPaisa,
    this.feePaisa,
    required this.paymentStatus,
    this.isRefund = false,
    required this.confidence,
    this.reasons = const [],
    this.duplicateOf,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.lineItems = const [],
  });

  final int id;
  final int? imageId;
  final SourceType sourceType;
  final String parserId;
  final int parserVersion;
  final Status status;
  final Direction direction;
  final int? amountPaisa;
  final String currency;
  final DateTime? occurredAt;
  final String localDate;
  final DateSource dateSource;
  final String? bsDateText, txnRef, note;
  final int? counterpartyId, vatPaisa, subtotalPaisa, feePaisa, duplicateOf;
  final int categoryId;
  final PaymentStatus paymentStatus;
  final bool isRefund;
  final double confidence;
  final List<Reason> reasons;
  final DateTime createdAt, updatedAt;
  final List<LineItem> lineItems;

  /// Same row with the given fields replaced; a null argument keeps the current value.
  StoredTxn copyWith({
    int? id,
    Status? status,
    Direction? direction,
    int? amountPaisa,
    DateTime? occurredAt,
    String? localDate,
    DateSource? dateSource,
    int? counterpartyId,
    int? categoryId,
    bool? isRefund,
  }) => StoredTxn(
    id: id ?? this.id,
    imageId: imageId,
    sourceType: sourceType,
    parserId: parserId,
    parserVersion: parserVersion,
    status: status ?? this.status,
    direction: direction ?? this.direction,
    amountPaisa: amountPaisa ?? this.amountPaisa,
    currency: currency,
    occurredAt: occurredAt ?? this.occurredAt,
    localDate: localDate ?? this.localDate,
    dateSource: dateSource ?? this.dateSource,
    bsDateText: bsDateText,
    txnRef: txnRef,
    counterpartyId: counterpartyId ?? this.counterpartyId,
    categoryId: categoryId ?? this.categoryId,
    vatPaisa: vatPaisa,
    subtotalPaisa: subtotalPaisa,
    feePaisa: feePaisa,
    paymentStatus: paymentStatus,
    isRefund: isRefund ?? this.isRefund,
    confidence: confidence,
    reasons: reasons,
    duplicateOf: duplicateOf,
    note: note,
    createdAt: createdAt,
    updatedAt: updatedAt,
    lineItems: lineItems,
  );

  Map<String, Object?> toRow() => {
    'image_id': imageId,
    'source_type': sourceType.key,
    'parser_id': parserId,
    'parser_version': parserVersion,
    'status': status.key,
    'direction': direction.key,
    'amount_paisa': amountPaisa,
    'currency': currency,
    'occurred_at': toMs(occurredAt),
    'local_date': localDate,
    'date_source': dateSource.key,
    'bs_date_text': bsDateText,
    'txn_ref': txnRef,
    'counterparty_id': counterpartyId,
    'category_id': categoryId,
    'vat_paisa': vatPaisa,
    'subtotal_paisa': subtotalPaisa,
    'fee_paisa': feePaisa,
    'payment_status': paymentStatus.key,
    'is_refund': isRefund ? 1 : 0,
    'confidence': confidence,
    'reasons_json': jsonEncode([for (final r in reasons) r.code]),
    'duplicate_of': duplicateOf,
    'note': note,
    'created_at': toMs(createdAt),
    'updated_at': toMs(updatedAt),
  };

  factory StoredTxn.fromRow(Map<String, Object?> r, List<LineItem> items) =>
      StoredTxn(
        id: r['id'] as int,
        imageId: r['image_id'] as int?,
        sourceType: enumFromKey(SourceType.values, r['source_type'] as String)!,
        parserId: r['parser_id'] as String,
        parserVersion: r['parser_version'] as int,
        status: enumFromKey(Status.values, r['status'] as String)!,
        direction: enumFromKey(Direction.values, r['direction'] as String)!,
        amountPaisa: r['amount_paisa'] as int?,
        currency: r['currency'] as String,
        occurredAt: fromMsOrNull(r['occurred_at']),
        localDate: r['local_date'] as String,
        dateSource: enumFromKey(DateSource.values, r['date_source'] as String)!,
        bsDateText: r['bs_date_text'] as String?,
        txnRef: r['txn_ref'] as String?,
        counterpartyId: r['counterparty_id'] as int?,
        categoryId: r['category_id'] as int,
        vatPaisa: r['vat_paisa'] as int?,
        subtotalPaisa: r['subtotal_paisa'] as int?,
        feePaisa: r['fee_paisa'] as int?,
        paymentStatus: enumFromKey(
          PaymentStatus.values,
          r['payment_status'] as String,
        )!,
        isRefund: r['is_refund'] == 1,
        confidence: (r['confidence'] as num).toDouble(),
        reasons: [
          for (final c in jsonDecode(r['reasons_json'] as String) as List)
            ?Reason.fromCode(c as String),
        ],
        duplicateOf: r['duplicate_of'] as int?,
        note: r['note'] as String?,
        createdAt: fromMs(r['created_at'] as int),
        updatedAt: fromMs(r['updated_at'] as int),
        lineItems: items,
      );
}

/// One row of a list screen: the record plus the names its list shows.
class TxnListItem {
  const TxnListItem(
    this.txn,
    this.counterpartyName,
    this.categoryKey,
    this.categoryName,
  );

  /// Without line items (open the record for those).
  final StoredTxn txn;

  /// The user's label when there is one, else the name read from the bill.
  final String? counterpartyName;
  final String categoryKey, categoryName;
}

class TxnRepo {
  const TxnRepo(this._db);
  final DatabaseExecutor _db;

  Future<int> insert(StoredTxn t) async {
    final id = await _db.insert('transactions', t.toRow());
    await _insertItems(id, t.lineItems);
    return id;
  }

  Future<void> _insertItems(int id, List<LineItem> items) async {
    final batch = _db.batch();
    for (var i = 0; i < items.length; i++) {
      batch.insert('line_items', {
        'transaction_id': id,
        'position': i,
        'name': items[i].name,
        'qty_milli': items[i].qtyMilli,
        'amount_paisa': items[i].amountPaisa,
      });
    }
    await batch.commit(noResult: true);
  }

  /// Rewrites every parsed column and the line items of [t.id]; [t.createdAt] is kept.
  Future<void> replace(StoredTxn t) async {
    final row = t.toRow()..remove('created_at');
    await _db.update('transactions', row, where: 'id = ?', whereArgs: [t.id]);
    await _db.delete(
      'line_items',
      where: 'transaction_id = ?',
      whereArgs: [t.id],
    );
    await _insertItems(t.id, t.lineItems);
  }

  Future<StoredTxn?> get(int id) async {
    final rows = await _db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) {
      return null;
    }
    final items = await _db.query(
      'line_items',
      where: 'transaction_id = ?',
      whereArgs: [id],
      orderBy: 'position',
    );
    return StoredTxn.fromRow(rows.single, [
      for (final i in items)
        LineItem(
          i['name'] as String,
          i['amount_paisa'] as int,
          qtyMilli: i['qty_milli'] as int?,
        ),
    ]);
  }

  Txn _txn(Map<String, Object?> r) => Txn(
    id: r['id'] as int,
    sourceType: enumFromKey(SourceType.values, r['source_type'] as String)!,
    status: enumFromKey(Status.values, r['status'] as String)!,
    txnRef: r['txn_ref'] as String?,
    amountPaisa: r['amount_paisa'] as int?,
    counterpartyId: r['counterparty_id'] as int?,
    occurredAt: fromMsOrNull(r['occurred_at']),
  );

  /// Candidates for [DuplicateCheck.exactRef]; [beforeId] limits them to earlier rows (re-parse).
  Future<List<Txn>> findByRef(
    SourceType source,
    String ref, {
    int? beforeId,
  }) async => [
    for (final r in await _db.query(
      'transactions',
      where:
          'source_type = ? AND txn_ref = ?${beforeId == null ? '' : ' AND id < ?'}',
      whereArgs: [source.key, ref, ?beforeId],
    ))
      _txn(r),
  ];

  /// Candidates for [DuplicateCheck.possible]: same amount and counterparty.
  Future<List<Txn>> findNear(
    int amountPaisa,
    int counterpartyId, {
    int? beforeId,
  }) async => [
    for (final r in await _db.query(
      'transactions',
      where:
          'amount_paisa = ? AND counterparty_id = ?${beforeId == null ? '' : ' AND id < ?'}',
      whereArgs: [amountPaisa, counterpartyId, ?beforeId],
    ))
      _txn(r),
  ];

  ({String where, List<Object?> args}) _filter({
    Set<Status>? statuses,
    String? fromLocalDate,
    String? toLocalDate,
    int? counterpartyId,
    int? categoryId,
    SourceType? sourceType,
    Direction? direction,
    String? search,
  }) {
    final where = <String>[];
    final args = <Object?>[];
    if (statuses != null) {
      where.add('t.status IN (${List.filled(statuses.length, '?').join(',')})');
      args.addAll(statuses.map((s) => s.key));
    }
    if (fromLocalDate != null) {
      where.add('t.local_date >= ?');
      args.add(fromLocalDate);
    }
    if (toLocalDate != null) {
      where.add('t.local_date < ?');
      args.add(toLocalDate);
    }
    if (counterpartyId != null) {
      where.add('t.counterparty_id = ?');
      args.add(counterpartyId);
    }
    if (categoryId != null) {
      where.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (sourceType != null) {
      where.add('t.source_type = ?');
      args.add(sourceType.key);
    }
    if (direction != null) {
      where.add('t.direction = ?');
      args.add(direction.key);
    }
    if (search != null && search.trim().isNotEmpty) {
      // Names, the note and the reference as typed; an amount as rupees (`1250` finds Rs 1,250).
      where.add('''(COALESCE(cp.user_label, '') LIKE ? OR COALESCE(cp.display_name, '') LIKE ?
           OR COALESCE(t.note, '') LIKE ? OR COALESCE(t.txn_ref, '') LIKE ?
           OR CAST(t.amount_paisa / 100 AS TEXT) = ?)''');
      final like = '%${search.trim()}%';
      args.addAll([like, like, like, like, search.trim().replaceAll(',', '')]);
    }
    return (
      where: where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}',
      args: args,
    );
  }

  /// Records for a list (review queue, bills), newest local date first. [toLocalDate] is exclusive.
  Future<List<TxnListItem>> list({
    Set<Status>? statuses,
    String? fromLocalDate,
    String? toLocalDate,
    int? counterpartyId,
    int? categoryId,
    SourceType? sourceType,
    Direction? direction,
    String? search,
    int? limit,
    int offset = 0,
  }) async {
    final f = _filter(
      statuses: statuses,
      fromLocalDate: fromLocalDate,
      toLocalDate: toLocalDate,
      counterpartyId: counterpartyId,
      categoryId: categoryId,
      sourceType: sourceType,
      direction: direction,
      search: search,
    );
    final rows = await _db.rawQuery(
      '''SELECT t.*, COALESCE(cp.user_label, cp.display_name) AS cp_name,
                c.key AS cat_key, c.name AS cat_name
         FROM transactions t
         LEFT JOIN counterparties cp ON cp.id = t.counterparty_id
         JOIN categories c ON c.id = t.category_id
         ${f.where}
         ORDER BY t.local_date DESC, t.id DESC
         ${limit == null ? '' : 'LIMIT ? OFFSET ?'}''',
      [...f.args, ?limit, if (limit != null) offset],
    );
    return [
      for (final r in rows)
        TxnListItem(
          StoredTxn.fromRow(r, const []),
          r['cp_name'] as String?,
          r['cat_key'] as String,
          r['cat_name'] as String,
        ),
    ];
  }

  Future<int> count({Set<Status>? statuses}) async {
    final f = _filter(statuses: statuses);
    return Sqflite.firstIntValue(
          await _db.rawQuery(
            'SELECT COUNT(*) FROM transactions t ${f.where}',
            f.args,
          ),
        ) ??
        0;
  }

  Future<int?> idForImage(int imageId) async {
    final rows = await _db.query(
      'transactions',
      columns: ['id'],
      where: 'image_id = ?',
      whereArgs: [imageId],
      orderBy: 'id',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['id'] as int;
  }

  /// Every transaction that still has an OCR source to re-read, oldest first.
  Future<List<int>> idsWithImage() async => [
    for (final r in await _db.query(
      'transactions',
      columns: ['id'],
      where: 'image_id IS NOT NULL',
      orderBy: 'id',
    ))
      r['id'] as int,
  ];

  /// Other transactions of [counterpartyId] whose [uncorrected] field the user never fixed;
  /// with [notInCategory] only those not already in that category.
  Future<List<int>> idsOnCounterparty(
    int counterpartyId, {
    required int except,
    required CorrectionField uncorrected,
    int? notInCategory,
  }) async => [
    for (final r in await _db.rawQuery(
      '''SELECT t.id FROM transactions t
         WHERE t.counterparty_id = ? AND t.id <> ?
           AND NOT EXISTS (SELECT 1 FROM corrections c WHERE c.transaction_id = t.id AND c.field = ?)
           ${notInCategory == null ? '' : 'AND t.category_id <> ?'}
         ORDER BY t.id''',
      [counterpartyId, except, uncorrected.key, ?notInCategory],
    ))
      r['id'] as int,
  ];

  Future<void> _set(
    Iterable<int> ids,
    Map<String, Object?> cols,
    DateTime now,
  ) async {
    if (ids.isEmpty) {
      return;
    }
    await _db.update(
      'transactions',
      {...cols, 'updated_at': toMs(now)},
      where: 'id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids.toList(),
    );
  }

  Future<void> setStatus(int id, Status s, DateTime now) =>
      _set([id], {'status': s.key}, now);

  Future<void> setAmount(int id, int paisa, DateTime now) =>
      _set([id], {'amount_paisa': paisa}, now);

  Future<void> setDirection(int id, Direction d, DateTime now) =>
      _set([id], {'direction': d.key}, now);

  Future<void> setDate(int id, DateTime at, String localDate, DateTime now) =>
      _set(
        [id],
        {
          'occurred_at': toMs(at),
          'local_date': localDate,
          'date_source': DateSource.user.key,
        },
        now,
      );

  Future<void> setCategory(Iterable<int> ids, int categoryId, DateTime now) =>
      _set(ids, {'category_id': categoryId}, now);

  Future<void> setCounterparty(Iterable<int> ids, int cpId, DateTime now) =>
      _set(ids, {'counterparty_id': cpId}, now);
}
