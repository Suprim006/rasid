import 'package:rasid/data/store.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';

import 'db.dart';

/// One invented bill for a seeded database: `2026-12-07`, shop name, category key, rupees.
class Bill {
  const Bill(
    this.date,
    this.who,
    this.category,
    this.rupees, {
    this.direction = Direction.outgoing,
    this.status = Status.autoAccepted,
    this.refund = false,
    this.source = SourceType.walletPayment,
  });

  final String date, who, category;
  final int rupees;
  final Direction direction;
  final Status status;
  final bool refund;
  final SourceType source;
}

/// Inserts [bills] directly (no OCR); one counterparty per distinct name. Returns the ids in order.
Future<List<int>> seedBills(Store store, List<Bill> bills) {
  return store.atomic((r) async {
    final parties = <String, int>{};
    final ids = <int>[];
    for (final b in bills) {
      final cp = parties[b.who] ??= await r.counterparties.create(
        CounterpartyKind.merchant,
        b.who,
      );
      final d = NptDate.parseDay(b.date);
      ids.add(
        await r.txns.insert(
          txnRow(
            at: NptDate.toUtc(d.year, d.month, d.day, 12),
            localDate: b.date,
            counterpartyId: cp,
            categoryId: (await r.categories.idByKey(b.category))!,
            amount: b.rupees * 100,
            direction: b.direction,
            status: b.status,
            refund: b.refund,
            source: b.source,
          ),
        ),
      );
    }
    return ids;
  });
}

/// December 2026 so far and November (the clock in tests says 2026-12-13).
const decemberAndNovember = [
  Bill('2026-11-02', 'Demo Mart', 'groceries', 2000),
  Bill('2026-11-04', 'Demo Mart', 'groceries', 2000),
  Bill('2026-11-06', 'Demo Cafe', 'dining', 500),
  Bill('2026-11-09', 'Demo Cafe', 'dining', 500),
  Bill('2026-11-11', 'Demo Ride', 'transport', 500),
  // After the 13th: left out while December is still running.
  Bill('2026-11-20', 'Demo Cafe', 'dining', 9999),
  Bill('2026-12-02', 'Demo Mart', 'groceries', 3200),
  Bill(
    '2026-12-05',
    'Employer Demo',
    'salary',
    50000,
    direction: Direction.incoming,
  ),
  Bill('2026-12-07', 'Demo Cafe', 'dining', 500),
  Bill('2026-12-09', 'Demo Mart', 'groceries', 2800),
  Bill('2026-12-10', 'Demo Cafe', 'dining', 500),
  Bill('2026-12-11', 'Demo Ride', 'transport', 700),
];

/// 150 days of everything: rent by bank on the 3rd, groceries on Fridays (a Devanagari shop),
/// cafe and rides, a salary, a few big bills. Every card of the report has data.
List<Bill> richYear() {
  final out = <Bill>[];
  final end = DateTime.utc(2026, 12, 13);
  for (var n = 0; n < 150; n++) {
    final d = end.subtract(Duration(days: n));
    final s = NptDate.formatDay(d);
    if (d.day == 3) {
      out.add(
        Bill(
          s,
          'Landlord Demo',
          'rent',
          15000,
          source: SourceType.bankTransfer,
        ),
      );
    }
    if (d.weekday == DateTime.friday) {
      out.add(
        Bill(
          s,
          'डेमो किराना पसल',
          'groceries',
          1800 + n % 5 * 200,
          source: SourceType.retailReceipt,
        ),
      );
    }
    if (n % 3 == 0) {
      out.add(Bill(s, 'Demo Cafe', 'dining', 300 + n % 7 * 40));
    }
    if (n % 5 == 0) {
      out.add(Bill(s, 'Demo Ride', 'transport', 120 + n % 4 * 60));
    }
    if (d.day == 12) {
      out.add(
        Bill(
          s,
          'Demo Power Board',
          'electricity',
          2100,
          source: SourceType.utilityBill,
        ),
      );
    }
    if (d.day == 1) {
      out.add(
        Bill(
          s,
          'Employer Demo',
          'salary',
          85000,
          direction: Direction.incoming,
        ),
      );
    }
  }
  out.add(const Bill('2026-12-09', 'Demo Shoes', 'shopping', 9000));
  return out;
}
