import 'package:sqflite/sqflite.dart';

import 'category_repo.dart';
import 'correction_repo.dart';
import 'counterparty_repo.dart';
import 'image_repo.dart';
import 'owner_repo.dart';
import 'report_queries.dart';
import 'txn_repo.dart';

/// Every repository over one executor (the database, or one open transaction).
class Repos {
  Repos(DatabaseExecutor db, DateTime Function() clock)
    : txns = TxnRepo(db),
      images = ImageRepo(db),
      counterparties = CounterpartyRepo(db, clock),
      categories = CategoryRepo(db),
      rules = RuleRepo(db, clock),
      corrections = CorrectionRepo(db),
      labels = LabelRepo(db),
      settings = SettingsRepo(db),
      owner = OwnerRepo(db),
      reports = ReportQueries(db);

  final TxnRepo txns;
  final ImageRepo images;
  final CounterpartyRepo counterparties;
  final CategoryRepo categories;
  final RuleRepo rules;
  final CorrectionRepo corrections;
  final LabelRepo labels;
  final SettingsRepo settings;
  final OwnerRepo owner;
  final ReportQueries reports;
}

/// The one handle services use. Reads go through [repos]; any change that touches more than one
/// row goes through [atomic] so it lands completely or not at all.
class Store {
  Store(this.db, {DateTime Function()? clock})
    : clock = clock ?? (() => DateTime.now().toUtc());

  /// Replaced only by a backup import ([replaceDb]); services read it afresh for every operation.
  Database db;
  final DateTime Function() clock;

  void replaceDb(Database fresh) => db = fresh;

  Repos get repos => Repos(db, clock);

  Future<T> atomic<T>(Future<T> Function(Repos repos) body) =>
      db.transaction((t) => body(Repos(t, clock)));
}
