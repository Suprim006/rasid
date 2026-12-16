import 'package:sqflite/sqflite.dart';

import '../domain/dates.dart';
import '../domain/enums.dart';
import '../domain/report.dart';

/// BUILD_SPEC section 5: the SQL only selects and joins; all grouping is [buildReport]. A record
/// the user confirmed counts even when no payment word was read (confirming says it was paid).
class ReportQueries {
  const ReportQueries(this._db);
  final DatabaseExecutor _db;

  static List<String> _range(Period p) => [
    NptDate.formatDay(p.startLocal),
    NptDate.formatDay(p.endLocalExclusive),
  ];

  Future<List<ReportRow>> rows(Period p) {
    final [from, to] = _range(p);
    return history(from, to);
  }

  /// The same rows over any run of local days (`from` included, `to` excluded): the look-backs
  /// for weekday patterns, regular payments and the month strip.
  Future<List<ReportRow>> history(
    String fromDay,
    String toDayExclusive,
  ) async => [
    for (final r in await _db.rawQuery(
      '''SELECT t.id, t.local_date, t.amount_paisa, t.direction, c.key AS category_key,
                t.counterparty_id, t.is_refund, t.source_type, t.occurred_at, t.date_source,
                COALESCE(NULLIF(cp.user_label, ''), cp.display_name, 'Unknown') AS cp_name
         FROM transactions t
         JOIN categories c ON c.id = t.category_id
         LEFT JOIN counterparties cp ON cp.id = t.counterparty_id
         WHERE t.status IN ('auto_accepted', 'confirmed') AND t.currency = 'NPR'
           AND (t.payment_status = 'success' OR (t.status = 'confirmed' AND t.payment_status = 'unknown'))
           AND t.direction IN ('out', 'in')
           AND t.amount_paisa IS NOT NULL AND t.local_date >= ? AND t.local_date < ?
         ORDER BY t.id''',
      [fromDay, toDayExclusive],
    ))
      ReportRow(
        id: r['id'] as int,
        localDate: r['local_date'] as String,
        amountPaisa: r['amount_paisa'] as int,
        direction: enumFromKey(Direction.values, r['direction'] as String)!,
        categoryKey: r['category_key'] as String,
        counterpartyId: r['counterparty_id'] as int?,
        counterpartyName: r['cp_name'] as String,
        isRefund: r['is_refund'] == 1,
        sourceType: r['source_type'] as String,
        occurredAtMs: r['occurred_at'] as int?,
        dateSource: r['date_source'] as String,
      ),
  ];

  /// Local date of the oldest stored bill, or null when there is none.
  Future<String?> firstDay() async =>
      (await _db.rawQuery('SELECT MIN(local_date) AS d FROM transactions'))
              .single['d']
          as String?;

  /// Records waiting for review in [p]; the sum covers only NPR amounts.
  Future<({int count, int paisa})> pending(Period p) async {
    final r = (await _db.rawQuery(
      '''SELECT COUNT(*) AS n,
                COALESCE(SUM(CASE WHEN currency = 'NPR' THEN amount_paisa END), 0) AS paisa
         FROM transactions
         WHERE status = 'needs_review' AND local_date >= ? AND local_date < ?''',
      _range(p),
    )).single;
    return (count: r['n'] as int, paisa: r['paisa'] as int);
  }

  Future<ReportModel> model(Period p) async {
    final pending = await this.pending(p);
    return buildReport(
      await rows(p),
      p,
      pendingCount: pending.count,
      pendingPaisa: pending.paisa,
    );
  }
}
