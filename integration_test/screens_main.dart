// Screenshot seed tool (step 19). Debug builds only; nothing here ships in the release app.
//
//   flutter run -t integration_test/screens_main.dart -d emulator-5554
//
// It rewrites the app's database with clearly synthetic bills, then starts the real app. The
// scenario is read from `<app files>/screens_mode.txt` (`months`, `week` or `empty`; missing means
// `months`), so a screenshot script can switch scenario with `adb shell run-as np.rasid.app`.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:rasid/data/db.dart';
import 'package:rasid/data/migrations.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/data/txn_repo.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';
import 'package:rasid/main.dart' as app;
import 'package:sqflite/sqflite.dart';

import 'support/render_png.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final mode = await _mode();
  final dbPath = p.join(await getDatabasesPath(), 'rasid.db');
  await deleteDatabase(dbPath);
  final store = Store(
    await openRasidDb(
      dbPath,
      databaseFactory,
      migrations: rasidMigrations(
        await rootBundle.loadString('assets/categories.json'),
      ),
    ),
  );
  final images = Directory(
    p.join((await getApplicationSupportDirectory()).path, 'images'),
  )..createSync(recursive: true);
  await _seed(store, mode, images);
  await store.db.close();
  await app.main();
}

Future<String> _mode() async {
  final file = File(
    p.join((await getApplicationSupportDirectory()).path, 'screens_mode.txt'),
  );
  return file.existsSync() ? file.readAsStringSync().trim() : 'months';
}

class _Plan {
  _Plan(this.today);
  final DateTime today; // Nepal local date, midnight, UTC-flagged
  final rows =
      <(String date, String who, String cat, int paisa, Direction dir)>[];

  String day(int back) =>
      NptDate.formatDay(today.subtract(Duration(days: back)));

  void out(int back, String who, String cat, int rupees) =>
      rows.add((day(back), who, cat, rupees * 100, Direction.outgoing));
}

/// Shops print receipts, landlords are paid by bank, bills come from utilities, the rest by wallet.
SourceType _sourceOf(String category) => switch (category) {
  'groceries' || 'shopping' || 'health' => SourceType.retailReceipt,
  'rent' => SourceType.bankTransfer,
  'electricity' || 'phone_internet' => SourceType.utilityBill,
  _ => SourceType.walletPayment,
};

/// A small deterministic generator so every run draws the same picture.
class _Lcg {
  _Lcg(this._s);
  int _s;
  int next(int lo, int hi) {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return lo + _s % (hi - lo + 1);
  }
}

Future<void> _seed(Store store, String mode, Directory images) async {
  final today = NptDate.parseDay(NptDate.localDateOf(DateTime.now().toUtc()));
  final plan = _Plan(today);
  final rnd = _Lcg(7);
  if (mode == 'week') {
    plan
      ..out(0, 'Demo Cafe', 'dining', 320)
      ..out(1, 'Demo Mart Pokhara', 'groceries', 1840)
      ..out(2, 'Demo Ride', 'transport', 180)
      ..out(2, 'Demo Cafe', 'dining', 450)
      ..out(4, 'डेमो किराना पसल', 'groceries', 960)
      ..out(5, 'Demo Ride', 'transport', 220)
      ..out(6, 'Demo Momo House', 'dining', 380);
  } else if (mode == 'months') {
    for (var back = 0; back < 200; back++) {
      final d = today.subtract(Duration(days: back));
      if (back % 3 == 0) {
        plan.out(
          back,
          back % 2 == 0 ? 'Demo Mart Pokhara' : 'डेमो किराना पसल',
          'groceries',
          rnd.next(600, 3200),
        );
      }
      if (back % 2 == 0) {
        plan.out(
          back,
          back % 4 == 0 ? 'Demo Cafe' : 'Demo Momo House',
          'dining',
          rnd.next(150, 900),
        );
      }
      if (d.weekday != DateTime.saturday) {
        plan.out(back, 'Demo Ride', 'transport', rnd.next(80, 300));
      }
      if (d.day == 3) plan.out(back, 'Landlord Demo', 'rent', 15000);
      if (d.day == 5) plan.out(back, 'Demo Telecom', 'phone_internet', 999);
      if (d.day == 12) {
        plan.out(back, 'Demo Power Board', 'electricity', rnd.next(1800, 2400));
      }
      if (d.day == 18) plan.out(back, 'Demo Stream', 'entertainment', 499);
      if (d.day == 1) {
        plan.rows.add((
          plan.day(back),
          'Employer Demo Pvt',
          'salary',
          8500000,
          Direction.incoming,
        ));
      }
      if (back % 10 == 4) plan.out(back, 'Demo Petrol Pump', 'fuel', 1500);
    }
    plan
      ..out(40, 'Demo Pharmacy', 'health', 9500)
      ..out(33, 'Demo Shoes', 'shopping', 5800)
      ..out(1, 'Demo Ride', 'transport', 4200);
    plan.rows.add((
      plan.day(30),
      'Demo Shoes',
      'shopping',
      60000,
      Direction.incoming,
    ));
  }

  await store.atomic((r) async {
    final owner = OwnerProfile.fromRaw(
      names: ['Demo Owner'],
      phones: ['9800000000'],
    );
    await r.owner.save(owner);
    await r.settings.save(
      (await r.settings.get()).copyWith(
        onboarded: true,
        ownerDisplayName: 'Demo Owner',
      ),
    );
    final parties = <String, int>{};
    Future<int> party(String name) async => parties[name] ??= await r
        .counterparties
        .create(CounterpartyKind.merchant, name);
    final now = DateTime.now().toUtc();
    Future<int> add(
      String date,
      String who,
      String cat,
      int paisa,
      Direction dir, {
      Status status = Status.autoAccepted,
      PaymentStatus payment = PaymentStatus.success,
      SourceType? source,
      List<Reason> reasons = const [],
      int? imageId,
      bool refund = false,
    }) async {
      final d = NptDate.parseDay(date);
      // A spread of times of day, so the time-of-day card has something to show.
      final hour = 7 + (paisa ~/ 100 + d.day) % 15;
      return r.txns.insert(
        StoredTxn(
          imageId: imageId,
          sourceType: source ?? _sourceOf(cat),
          parserId: 'demo',
          parserVersion: 1,
          status: status,
          direction: dir,
          amountPaisa: paisa,
          occurredAt: NptDate.toUtc(d.year, d.month, d.day, hour),
          localDate: date,
          dateSource: DateSource.parsedAd,
          counterpartyId: await party(who),
          categoryId: (await r.categories.idByKey(cat))!,
          paymentStatus: payment,
          isRefund: refund,
          confidence: status == Status.needsReview ? 0.6 : 0.95,
          reasons: reasons,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    for (final (date, who, cat, paisa, dir) in plan.rows) {
      await add(
        date,
        who,
        cat,
        paisa,
        dir,
        refund: dir == Direction.incoming && cat == 'shopping',
      );
    }
    if (mode == 'empty') {
      return;
    }
    final photo = await renderPng(const [
      'Demo Mart Pokhara',
      'PAN 000000000',
      'Tax Invoice',
      'Milk 2 x 120.00 240.00',
      'Rice 1 x 1,000.00 1,000.00',
      'Sub Total 1,240.00',
      'VAT 13% 161.20',
      'Grand Total 1,401.20',
    ], 'screens_demo_bill');
    final stored = File(p.join(images.path, 'screens_demo_bill.png'))
      ..writeAsBytesSync(File(photo).readAsBytesSync());
    final imageId = await r.images.insert(
      sha256: 'screens-demo-bill',
      relPath: p.basename(stored.path),
      source: ImageSource.gallery,
      importedAt: now,
    );
    final t = plan.day(0);
    await add(
      t,
      'Demo Mart Pokhara',
      'uncategorised',
      140120,
      Direction.outgoing,
      status: Status.needsReview,
      source: SourceType.retailReceipt,
      reasons: [Reason.merchantGuessed],
      imageId: imageId,
    );
    await add(
      plan.day(1),
      'Someone Else Demo',
      'uncategorised',
      150000,
      Direction.notMine,
      status: Status.needsReview,
      reasons: [Reason.notMine],
    );
    await add(
      plan.day(2),
      'Demo Water Board',
      'uncategorised',
      275000,
      Direction.outgoing,
      status: Status.needsReview,
      source: SourceType.utilityBill,
      reasons: [Reason.billNotPayment],
    );
    await add(
      plan.day(3),
      'Demo Cafe',
      'dining',
      30000,
      Direction.outgoing,
      status: Status.failedPayment,
      payment: PaymentStatus.failed,
    );
  });
}
