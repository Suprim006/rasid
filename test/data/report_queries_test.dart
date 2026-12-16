import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';

import '../support/db.dart';

void main() {
  late Store store;
  setUp(() async => store = await memoryStore());

  final december = Period.containing(PeriodKind.month, '2026-12-10');

  test(
    'only counted rows reach the report, with names and category keys',
    () async {
      final r = store.repos;
      final shop = await r.counterparties.create(
        CounterpartyKind.merchant,
        'Demo Shop',
      );
      final friend = await r.counterparties.create(
        CounterpartyKind.person,
        'Ram T',
      );
      await r.counterparties.setUserLabel(friend, 'Ram - flatmate');
      final fuel = (await r.categories.idByKey('fuel'))!;

      final counted = await r.txns.insert(
        txnRow(counterpartyId: shop, categoryId: fuel, amount: 5000, ref: 'a'),
      );
      final income = await r.txns.insert(
        txnRow(
          status: Status.confirmed,
          direction: Direction.incoming,
          counterpartyId: friend,
          amount: 9000,
        ),
      );
      final noCp = await r.txns.insert(txnRow(amount: 300, refund: true));
      // none of these may count
      for (final bad in [
        txnRow(status: Status.needsReview),
        txnRow(status: Status.duplicate),
        txnRow(status: Status.failedPayment),
        txnRow(status: Status.rejected),
        txnRow(currency: 'USD'),
        txnRow(payment: PaymentStatus.pending),
        txnRow(direction: Direction.selfTransfer),
        txnRow(direction: Direction.notMine),
        txnRow(direction: Direction.unknown),
        txnRow(amount: null),
        txnRow(localDate: '2026-11-30'),
        txnRow(localDate: '2027-01-01'),
      ]) {
        await r.txns.insert(bad);
      }

      final rows = await r.reports.rows(december);
      expect(rows.map((x) => x.id), [counted, income, noCp]);
      final a = rows.first;
      expect(
        [a.localDate, a.amountPaisa, a.direction, a.categoryKey],
        ['2026-12-10', 5000, Direction.outgoing, 'fuel'],
      );
      expect([a.counterpartyId, a.counterpartyName], [shop, 'Demo Shop']);
      expect(rows[1].counterpartyName, 'Ram - flatmate');
      expect(rows[2].counterpartyId, isNull);
      expect(rows[2].isRefund, isTrue);
    },
  );

  test(
    'a bill the user confirmed counts even when no payment word was read',
    () async {
      final r = store.repos;
      final confirmed = await r.txns.insert(
        txnRow(status: Status.confirmed, payment: PaymentStatus.unknown),
      );
      await r.txns.insert(
        txnRow(status: Status.autoAccepted, payment: PaymentStatus.unknown),
      );
      await r.txns.insert(
        txnRow(status: Status.confirmed, payment: PaymentStatus.pending),
      );
      await r.txns.insert(
        txnRow(status: Status.confirmed, payment: PaymentStatus.failed),
      );
      expect((await r.reports.rows(december)).map((x) => x.id), [confirmed]);
    },
  );

  test('pending review counts the period only', () async {
    final r = store.repos;
    await r.txns.insert(txnRow(status: Status.needsReview, amount: 4000));
    await r.txns.insert(txnRow(status: Status.needsReview, amount: null));
    await r.txns.insert(
      txnRow(status: Status.needsReview, localDate: '2026-11-30', amount: 1),
    );
    await r.txns.insert(
      txnRow(status: Status.needsReview, currency: 'USD', amount: 99),
    );
    final p = await r.reports.pending(december);
    expect(p.count, 3);
    expect(p.paisa, 4000);
  });

  test('model() feeds buildReport', () async {
    final r = store.repos;
    await r.txns.insert(txnRow(amount: 5000));
    await r.txns.insert(txnRow(amount: 2500, direction: Direction.incoming));
    await r.txns.insert(txnRow(status: Status.needsReview, amount: 700));
    final m = await r.reports.model(december);
    expect([m.expensePaisa, m.incomePaisa, m.countedRecords], [5000, 2500, 2]);
    expect([m.pendingReviewCount, m.pendingReviewPaisa], [1, 700]);
    expect(m.byDay, {'2026-12-10': 5000});
  });

  test(
    'rows carry the source type, the instant and where the date came from',
    () async {
      final r = store.repos;
      final at = DateTime.utc(2026, 12, 10, 12, 30);
      await r.txns.insert(
        txnRow(source: SourceType.retailReceipt, at: at, ref: 'a'),
      );
      await r.txns.insert(txnRow(source: SourceType.bankTransfer, ref: 'b'));
      await r.txns.insert(txnRow(source: SourceType.utilityBill, ref: 'c'));
      final rows = await r.reports.rows(december);
      expect(rows.map((x) => x.sourceType), [
        'retail_receipt',
        'bank_transfer',
        'utility_bill',
      ]);
      expect(rows.first.occurredAtMs, at.millisecondsSinceEpoch);
      expect(rows.every((x) => x.dateSource == 'parsed_ad'), isTrue);
    },
  );

  test('history reads any range, from included and to excluded', () async {
    final r = store.repos;
    await r.txns.insert(txnRow(localDate: '2026-09-30', ref: 'a'));
    await r.txns.insert(txnRow(localDate: '2026-10-01', ref: 'b'));
    await r.txns.insert(txnRow(localDate: '2026-12-31', ref: 'c'));
    await r.txns.insert(txnRow(localDate: '2027-01-01', ref: 'd'));
    final rows = await r.reports.history('2026-10-01', '2027-01-01');
    expect(rows.map((x) => x.localDate), ['2026-10-01', '2026-12-31']);
    expect(await r.reports.history('2030-01-01', '2030-02-01'), isEmpty);
  });

  test(
    'firstDay is the oldest bill of any status, null with no bills',
    () async {
      final r = store.repos;
      expect(await r.reports.firstDay(), isNull);
      await r.txns.insert(txnRow(localDate: '2026-12-02', ref: 'a'));
      await r.txns.insert(
        txnRow(localDate: '2026-08-19', status: Status.needsReview, ref: 'b'),
      );
      expect(await r.reports.firstDay(), '2026-08-19');
    },
  );
}
