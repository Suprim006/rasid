import 'dart:io';

import 'package:rasid/data/db.dart';
import 'package:rasid/data/migrations.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/data/txn_repo.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/reasons.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String categoriesJson() => File('assets/categories.json').readAsStringSync();

/// [factory] defaults to the isolate-backed ffi factory; widget tests pass
/// [databaseFactoryFfiNoIsolate] so a query completes in the test's own microtasks and needs
/// no real time.
Future<Store> memoryStore({
  DateTime Function()? clock,
  DatabaseFactory? factory,
}) async {
  sqfliteFfiInit();
  return Store(
    await openRasidDb(
      inMemoryDatabasePath,
      factory ?? databaseFactoryFfi,
      migrations: rasidMigrations(categoriesJson()),
    ),
    clock: clock,
  );
}

/// A database file (restore swaps the file, so it cannot be in memory).
Future<Store> fileStore(
  String path, {
  DateTime Function()? clock,
  DatabaseFactory? factory,
}) async {
  sqfliteFfiInit();
  return Store(
    await openRasidDb(
      path,
      factory ?? databaseFactoryFfi,
      migrations: rasidMigrations(categoriesJson()),
    ),
    clock: clock,
  );
}

final t0 = DateTime.utc(2026, 12, 10, 12);

/// A counted-looking stored transaction; override what the test cares about.
StoredTxn txnRow({
  int? imageId,
  SourceType source = SourceType.walletPayment,
  Status status = Status.autoAccepted,
  Direction direction = Direction.outgoing,
  int? amount = 100000,
  String currency = 'NPR',
  DateTime? at,
  String? localDate,
  String? ref,
  int? counterpartyId,
  int categoryId = 1,
  PaymentStatus payment = PaymentStatus.success,
  bool refund = false,
  List<Reason> reasons = const [],
  List<LineItem> items = const [],
}) => StoredTxn(
  imageId: imageId,
  sourceType: source,
  parserId: 'wallet',
  parserVersion: 1,
  status: status,
  direction: direction,
  amountPaisa: amount,
  currency: currency,
  occurredAt: at ?? t0,
  localDate: localDate ?? '2026-12-10',
  dateSource: DateSource.parsedAd,
  txnRef: ref,
  counterpartyId: counterpartyId,
  categoryId: categoryId,
  paymentStatus: payment,
  isRefund: refund,
  reasons: reasons,
  lineItems: items,
  confidence: 0.9,
  createdAt: t0,
  updatedAt: t0,
);
