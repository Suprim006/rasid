import 'package:sqflite/sqflite.dart';

import '../domain/categoriser.dart';

class Migration {
  const Migration(this.to, this.up);

  /// The schema version this migration produces.
  final int to;
  final Future<void> Function(DatabaseExecutor db) up;
}

const _v1Ddl = [
  '''CREATE TABLE settings (id INTEGER PRIMARY KEY CHECK (id = 1), owner_display_name TEXT, lock_enabled INTEGER NOT NULL DEFAULT 0,
  secure_screen INTEGER NOT NULL DEFAULT 0, review_threshold REAL NOT NULL DEFAULT 0.85, onboarded INTEGER NOT NULL DEFAULT 0)''',
  '''CREATE TABLE owner_aliases (id INTEGER PRIMARY KEY, kind TEXT NOT NULL CHECK (kind IN ('name','phone','wallet_id','account_tail')),
  value_norm TEXT NOT NULL, UNIQUE (kind, value_norm))''',
  '''CREATE TABLE images (id INTEGER PRIMARY KEY, sha256 TEXT NOT NULL UNIQUE, rel_path TEXT NOT NULL,
  source TEXT NOT NULL CHECK (source IN ('camera','gallery','share')), file_modified_at INTEGER, imported_at INTEGER NOT NULL, deleted_at INTEGER)''',
  '''CREATE TABLE ocr_runs (id INTEGER PRIMARY KEY, image_id INTEGER NOT NULL REFERENCES images(id) ON DELETE CASCADE,
  engine TEXT NOT NULL, script TEXT NOT NULL CHECK (script IN ('latin','devanagari')), text TEXT NOT NULL, lines_json TEXT NOT NULL, created_at INTEGER NOT NULL)''',
  '''CREATE TABLE categories (id INTEGER PRIMARY KEY, key TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('expense','income','transfer','none')), color_index INTEGER NOT NULL, icon TEXT NOT NULL,
  sort_order INTEGER NOT NULL, archived INTEGER NOT NULL DEFAULT 0)''',
  '''CREATE TABLE counterparties (id INTEGER PRIMARY KEY, kind TEXT NOT NULL CHECK (kind IN ('merchant','person','biller','wallet','bank')),
  display_name TEXT NOT NULL, user_label TEXT, created_at INTEGER NOT NULL)''',
  '''CREATE TABLE counterparty_aliases (id INTEGER PRIMARY KEY, counterparty_id INTEGER NOT NULL REFERENCES counterparties(id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('merchant_name','person_name','phone','wallet_id','account_tail','biller_id')),
  value_norm TEXT NOT NULL, UNIQUE (kind, value_norm))''',
  '''CREATE TABLE transactions (id INTEGER PRIMARY KEY, image_id INTEGER REFERENCES images(id) ON DELETE SET NULL,
  source_type TEXT NOT NULL, parser_id TEXT NOT NULL, parser_version INTEGER NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('auto_accepted','needs_review','confirmed','failed_payment','duplicate','rejected')),
  direction TEXT NOT NULL CHECK (direction IN ('out','in','self_transfer','not_mine','unknown')),
  amount_paisa INTEGER, currency TEXT NOT NULL DEFAULT 'NPR', occurred_at INTEGER, local_date TEXT NOT NULL,
  date_source TEXT NOT NULL, bs_date_text TEXT, txn_ref TEXT, counterparty_id INTEGER REFERENCES counterparties(id) ON DELETE SET NULL,
  category_id INTEGER NOT NULL REFERENCES categories(id), vat_paisa INTEGER, subtotal_paisa INTEGER, fee_paisa INTEGER,
  payment_status TEXT NOT NULL, is_refund INTEGER NOT NULL DEFAULT 0, confidence REAL NOT NULL, reasons_json TEXT NOT NULL,
  duplicate_of INTEGER REFERENCES transactions(id), note TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''',
  'CREATE INDEX tx_local_date ON transactions(local_date)',
  'CREATE INDEX tx_status ON transactions(status)',
  'CREATE INDEX tx_ref ON transactions(source_type, txn_ref)',
  '''CREATE TABLE line_items (id INTEGER PRIMARY KEY, transaction_id INTEGER NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
  position INTEGER NOT NULL, name TEXT NOT NULL, qty_milli INTEGER, amount_paisa INTEGER NOT NULL)''',
  '''CREATE TABLE rules (id INTEGER PRIMARY KEY, match_kind TEXT NOT NULL CHECK (match_kind IN ('counterparty','keyword')),
  match_value TEXT NOT NULL, category_id INTEGER NOT NULL REFERENCES categories(id), correction_id INTEGER, created_at INTEGER NOT NULL,
  UNIQUE (match_kind, match_value))''',
  '''CREATE TABLE corrections (id INTEGER PRIMARY KEY, transaction_id INTEGER NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
  field TEXT NOT NULL, old_value TEXT, new_value TEXT, created_at INTEGER NOT NULL)''',
  '''CREATE TABLE labels (id INTEGER PRIMARY KEY, transaction_id INTEGER NOT NULL UNIQUE REFERENCES transactions(id) ON DELETE CASCADE,
  gold_json TEXT NOT NULL, labelled_at INTEGER NOT NULL)''',
];

/// Every table a schema-v1 database holds; a restored file must have all of them.
const rasidTables = [
  'settings',
  'owner_aliases',
  'images',
  'ocr_runs',
  'categories',
  'counterparties',
  'counterparty_aliases',
  'transactions',
  'line_items',
  'rules',
  'corrections',
  'labels',
];

/// The app's schema history. [categoriesJson] is the text of assets/categories.json (seeded in v1).
List<Migration> rasidMigrations(String categoriesJson) => [
  Migration(1, (db) async {
    for (final ddl in _v1Ddl) {
      await db.execute(ddl);
    }
    await db.insert('settings', {'id': 1});
    final batch = db.batch();
    for (final c in parseCategories(categoriesJson)) {
      batch.insert('categories', {
        'key': c.key,
        'name': c.name,
        'kind': c.kind.key,
        'color_index': c.colorIndex,
        'icon': c.icon,
        'sort_order': c.sortOrder,
      });
    }
    await batch.commit(noResult: true);
  }),
  Migration(2, (db) async {
    await db.execute(
      "ALTER TABLE settings ADD COLUMN report_period TEXT NOT NULL DEFAULT 'month'",
    );
    await db.execute(
      'ALTER TABLE settings ADD COLUMN share_tip_seen INTEGER NOT NULL DEFAULT 0',
    );
  }),
];
