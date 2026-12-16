import 'package:sqflite/sqflite.dart';

import '../domain/enums.dart';
import '../domain/models.dart';
import 'codec.dart';

class CategoryRepo {
  const CategoryRepo(this._db);
  final DatabaseExecutor _db;

  /// Categories the user can pick, in display order.
  Future<List<Category>> all() async => [
    for (final r in await _db.query(
      'categories',
      where: 'archived = 0',
      orderBy: 'sort_order',
    ))
      Category(
        key: r['key'] as String,
        name: r['name'] as String,
        kind: enumFromKey(CategoryKind.values, r['kind'] as String)!,
        colorIndex: r['color_index'] as int,
        icon: r['icon'] as String,
        sortOrder: r['sort_order'] as int,
      ),
  ];

  Future<int?> idByKey(String key) async {
    final rows = await _db.query(
      'categories',
      columns: ['id'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.single['id'] as int;
  }

  Future<String?> keyById(int id) async {
    final rows = await _db.query(
      'categories',
      columns: ['key'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : rows.single['key'] as String;
  }
}

class RuleRepo {
  const RuleRepo(this._db, this._clock);
  final DatabaseExecutor _db;
  final DateTime Function() _clock;

  Future<List<Rule>> all() async => [
    for (final r in await _db.rawQuery(
      '''SELECT r.match_kind, r.match_value, c.key FROM rules r
         JOIN categories c ON c.id = r.category_id ORDER BY r.id''',
    ))
      Rule(
        RuleKind.values.byName(r['match_kind'] as String),
        r['match_value'] as String,
        r['key'] as String,
      ),
  ];

  Future<void> upsert(
    RuleKind kind,
    String value,
    int categoryId,
    int? correctionId,
  ) => _db.rawInsert(
    '''INSERT INTO rules (match_kind, match_value, category_id, correction_id, created_at)
       VALUES (?, ?, ?, ?, ?)
       ON CONFLICT (match_kind, match_value)
       DO UPDATE SET category_id = excluded.category_id, correction_id = excluded.correction_id''',
    [kind.name, value, categoryId, correctionId, toMs(_clock())],
  );
}
