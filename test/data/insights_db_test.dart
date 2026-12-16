import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/insights.dart';
import 'package:rasid/domain/report.dart';

import '../support/db.dart';

/// 120 days (15 Aug to 13 Dec 2026) in a real in-memory database: rent by bank transfer on the
/// 3rd, groceries every Friday from a shop, a cafe every 4th day paid by wallet (the latest 20
/// with a real evening time), and two one-off bank transfers.
Future<Store> seed() async {
  final store = await memoryStore();
  final r = store.repos;
  final landlord = await r.counterparties.create(
    CounterpartyKind.person,
    'Landlord Demo',
  );
  final mart = await r.counterparties.create(
    CounterpartyKind.merchant,
    'Demo Mart',
  );
  final cafe = await r.counterparties.create(
    CounterpartyKind.merchant,
    'Demo Cafe',
  );
  final friend = await r.counterparties.create(
    CounterpartyKind.person,
    'Friend Demo',
  );
  final rent = (await r.categories.idByKey('rent'))!;
  final groceries = (await r.categories.idByKey('groceries'))!;
  final dining = (await r.categories.idByKey('dining'))!;

  Future<void> add(
    String date,
    int rupees,
    int cp,
    int category,
    SourceType source, {
    int? hour,
  }) {
    final d = NptDate.parseDay(date);
    return r.txns.insert(
      txnRow(
        localDate: date,
        at: NptDate.toUtc(
          d.year,
          d.month,
          d.day,
          hour ?? 0,
          hour == null ? 0 : 15,
        ),
        amount: rupees * 100,
        counterpartyId: cp,
        categoryId: category,
        source: source,
      ),
    );
  }

  final start = DateTime.utc(2026, 8, 15);
  String day(int n) => NptDate.formatDay(start.add(Duration(days: n)));
  for (var n = 0; n <= 120; n++) {
    final d = start.add(Duration(days: n));
    if (d.day == 3 && d.month >= 9) {
      await add(day(n), 15000, landlord, rent, SourceType.bankTransfer);
    }
    if (d.weekday == DateTime.friday) {
      await add(day(n), 1800, mart, groceries, SourceType.retailReceipt);
    }
    if (n % 4 == 0) {
      await add(
        day(n),
        300,
        cafe,
        dining,
        SourceType.walletPayment,
        hour: n >= 44 ? 19 : null,
      );
    }
  }
  await add('2026-10-21', 2000, friend, dining, SourceType.bankTransfer);
  await add('2026-11-25', 2000, friend, dining, SourceType.bankTransfer);
  return store;
}

void main() {
  late PeriodContext c;
  late List<ReportRow> rows;

  setUpAll(() async {
    final store = await seed();
    c = PeriodContext(
      Period.containing(PeriodKind.month, '2026-12-13'),
      today: '2026-12-13',
    );
    rows = await store.repos.reports.history('2026-08-01', '2026-12-14');
  });

  test('V8 how you paid: the December mix by source type', () {
    final g = groupBy(rows, c, GroupBy.source, categoryName: (k) => k)!;
    expect(g.slices.map((s) => (s.name, s.paisa)), [
      ('Bank transfers', 1500000),
      ('Shop bills', 360000),
      ('Wallet payments', 120000),
    ]);
    expect(g.insight, 'Most of it went through bank transfers (76%).');
  });

  test('V9 weekday pattern: Fridays carry the groceries', () {
    final w = weekdayPattern(rows, c)!;
    expect(w.top, 5);
    expect(w.insight, startsWith('You spend most on Fridays: about Rs 1,'));
  });

  test('V10 time of day: only the 20 cafe bills with a real time count', () {
    final d = dayParts(rows, c)!;
    expect(d.basis, 20);
    expect(d.sharePercent, [0, 0, 100, 0]);
    expect(d.insight, 'Most spending happens in the evening (5-9 pm).');
  });

  test('V12 regular payments: rent monthly, groceries weekly', () {
    final reg = recurring(rows, c)!;
    expect(reg.payments.map((p) => (p.name, p.cadence)), [
      ('Landlord Demo', Cadence.monthly),
      ('Demo Mart', Cadence.weekly),
    ]);
    final rent = reg.payments.first;
    expect(rent.usualPaisa, 1500000);
    expect(NptDate.formatDay(rent.nextAround), '2027-01-02');
    expect(rent.paidThisCycle, isTrue);
    expect(
      reg.insight,
      '2 regular payments, about Rs 22,800 a month together.',
    );
  });

  test('the 120 days give a month-end projection rounded to Rs 1,000', () {
    final reg = recurring(rows, c);
    final p = projection(rows, c, unusualIds: const {}, regulars: reg)!;
    expect(p.projectedPaisa, isNotNull);
    expect(p.projectedPaisa! % 100000, 0);
  });
}
