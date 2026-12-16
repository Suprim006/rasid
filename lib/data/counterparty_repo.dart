import 'package:sqflite/sqflite.dart';

import '../domain/counterparty.dart';
import '../domain/enums.dart';
import '../domain/models.dart';
import 'codec.dart';

class CounterpartyRepo implements CounterpartyLookup {
  const CounterpartyRepo(this._db, this._clock);
  final DatabaseExecutor _db;
  final DateTime Function() _clock;

  @override
  Future<int?> findByAlias(AliasKind kind, String valueNorm) async {
    final rows = await _db.query(
      'counterparty_aliases',
      columns: ['counterparty_id'],
      where: 'kind = ? AND value_norm = ?',
      whereArgs: [kind.key, valueNorm],
    );
    return rows.isEmpty ? null : rows.single['counterparty_id'] as int;
  }

  @override
  Future<int> create(CounterpartyKind kind, String displayName) =>
      _db.insert('counterparties', {
        'kind': kind.key,
        'display_name': displayName,
        'created_at': toMs(_clock()),
      });

  /// A taken alias stays with its first owner.
  @override
  Future<void> addAlias(int id, AliasKind kind, String valueNorm) => _db.insert(
    'counterparty_aliases',
    {'counterparty_id': id, 'kind': kind.key, 'value_norm': valueNorm},
    conflictAlgorithm: ConflictAlgorithm.ignore,
  );

  /// Re-points every merchant-name alias of [from] to [to].
  Future<void> moveMerchantAliases(int from, int to) => _db.update(
    'counterparty_aliases',
    {'counterparty_id': to},
    where: 'counterparty_id = ? AND kind = ?',
    whereArgs: [from, AliasKind.merchantName.key],
  );

  Future<Counterparty?> get(int id) async {
    final rows = await _db.query(
      'counterparties',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) {
      return null;
    }
    final r = rows.single;
    return Counterparty(
      id,
      enumFromKey(CounterpartyKind.values, r['kind'] as String)!,
      r['display_name'] as String,
      userLabel: r['user_label'] as String?,
    );
  }

  Future<void> setUserLabel(int id, String? label) => _db.update(
    'counterparties',
    {'user_label': label},
    where: 'id = ?',
    whereArgs: [id],
  );

  /// How a counterparty appears on bills: (kind, normalised value).
  Future<List<(AliasKind, String)>> aliases(int id) async => [
    for (final r in await _db.query(
      'counterparty_aliases',
      where: 'counterparty_id = ?',
      whereArgs: [id],
      orderBy: 'id',
    ))
      (
        enumFromKey(AliasKind.values, r['kind'] as String)!,
        r['value_norm'] as String,
      ),
  ];

  /// Every counterparty with the counted spending on it, biggest first.
  Future<List<CounterpartySummary>> summaries() async => [
    for (final r in await _db.rawQuery(
      '''SELECT cp.id, cp.kind, cp.display_name, cp.user_label,
                COUNT(t.id) AS n, COALESCE(SUM(t.amount_paisa), 0) AS paisa
         FROM counterparties cp
         LEFT JOIN transactions t ON t.counterparty_id = cp.id
           AND t.status IN ('auto_accepted', 'confirmed') AND t.direction = 'out'
           AND t.currency = 'NPR' AND t.is_refund = 0 AND t.amount_paisa IS NOT NULL
         GROUP BY cp.id
         ORDER BY paisa DESC, COALESCE(NULLIF(cp.user_label, ''), cp.display_name)''',
    ))
      CounterpartySummary(
        Counterparty(
          r['id'] as int,
          enumFromKey(CounterpartyKind.values, r['kind'] as String)!,
          r['display_name'] as String,
          userLabel: r['user_label'] as String?,
        ),
        r['n'] as int,
        r['paisa'] as int,
      ),
  ];

  /// Folds [from] into [into]: its aliases, bills and category rule move, the user's label
  /// carries over when [into] has none, and [from] is deleted.
  Future<void> merge(int from, int into) async {
    await _db.update(
      'counterparty_aliases',
      {'counterparty_id': into},
      where: 'counterparty_id = ?',
      whereArgs: [from],
    );
    await _db.update(
      'transactions',
      {'counterparty_id': into, 'updated_at': toMs(_clock())},
      where: 'counterparty_id = ?',
      whereArgs: [from],
    );
    // A rule already on [into] wins; the one on [from] is dropped.
    await _db.rawUpdate(
      '''UPDATE OR IGNORE rules SET match_value = ?
         WHERE match_kind = 'counterparty' AND match_value = ?''',
      ['$into', '$from'],
    );
    await _db.delete(
      'rules',
      where: "match_kind = 'counterparty' AND match_value = ?",
      whereArgs: ['$from'],
    );
    await _db.rawUpdate(
      '''UPDATE counterparties
         SET user_label = (SELECT user_label FROM counterparties WHERE id = ?)
         WHERE id = ? AND COALESCE(user_label, '') = ''
           AND COALESCE((SELECT user_label FROM counterparties WHERE id = ?), '') <> ''
        ''',
      [from, into, from],
    );
    await _db.delete('counterparties', where: 'id = ?', whereArgs: [from]);
  }
}

/// A counterparty with its counted spending (bills you paid, refunds left out).
class CounterpartySummary {
  const CounterpartySummary(this.counterparty, this.bills, this.paisa);
  final Counterparty counterparty;
  final int bills, paisa;
}
