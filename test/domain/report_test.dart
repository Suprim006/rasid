import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/report.dart';

ReportRow row(
  int id,
  String date,
  int amount, {
  Direction dir = Direction.outgoing,
  String cat = 'groceries',
  int? cp,
  String name = 'Shop',
  bool refund = false,
}) => ReportRow(
  id: id,
  localDate: date,
  amountPaisa: amount,
  direction: dir,
  categoryKey: cat,
  counterpartyId: cp,
  counterpartyName: name,
  isRefund: refund,
);

final dec = Period.containing(PeriodKind.month, '2026-12-10');

ReportModel build(List<ReportRow> rows, [Period? p]) =>
    buildReport(rows, p ?? dec, pendingCount: 0, pendingPaisa: 0);

void main() {
  test('empty period is all zeros', () {
    final m = build([]);
    expect([m.expensePaisa, m.incomePaisa, m.countedRecords], [0, 0, 0]);
    expect(m.byCategory, isEmpty);
    expect(m.topCounterparties, isEmpty);
    expect(m.biggest, isEmpty);
  });

  test('only rows inside the period count, bounds inclusive-exclusive', () {
    final m = build([
      row(1, '2026-11-30', 100),
      row(2, '2026-12-01', 200),
      row(3, '2026-12-31', 400),
      row(4, '2027-01-01', 800),
    ]);
    expect(m.expensePaisa, 600);
    expect(m.countedRecords, 2);
  });

  test('expense, income, category and day totals', () {
    final m = build([
      row(1, '2026-12-02', 50000, cat: 'groceries'),
      row(2, '2026-12-02', 30000, cat: 'dining'),
      row(3, '2026-12-03', 20000, cat: 'groceries'),
      row(4, '2026-12-05', 900000, dir: Direction.incoming, cat: 'salary'),
    ]);
    expect(m.expensePaisa, 100000);
    expect(m.incomePaisa, 900000);
    expect(m.byCategory, {'groceries': 70000, 'dining': 30000});
    expect(m.byDay, {'2026-12-02': 80000, '2026-12-03': 20000});
    expect(m.countedRecords, 4);
  });

  test('a refund subtracts from its category and day, and is not income', () {
    final m = build([
      row(1, '2026-12-02', 50000, cat: 'dining'),
      row(
        2,
        '2026-12-04',
        15000,
        dir: Direction.incoming,
        cat: 'dining',
        refund: true,
      ),
      row(3, '2026-12-05', 5000, cat: 'groceries', refund: true),
    ]);
    expect(m.incomePaisa, 0);
    expect(m.byCategory, {'dining': 35000});
    expect(m.byDay, {'2026-12-02': 50000});
    expect(m.expensePaisa, 35000);
    expect(m.countedRecords, 3);
  });

  test('self transfers, someone else\'s payments and unknown never count', () {
    final m = build([
      row(1, '2026-12-02', 50000),
      row(2, '2026-12-02', 70000, dir: Direction.selfTransfer),
      row(3, '2026-12-02', 80000, dir: Direction.notMine),
      row(4, '2026-12-02', 90000, dir: Direction.unknown),
    ]);
    expect([m.expensePaisa, m.countedRecords], [50000, 1]);
  });

  test('top counterparties group by id, else by name, newest names do not split an id', () {
    final m = build([
      row(1, '2026-12-02', 30000, cp: 1, name: 'Bhatbhateni'),
      row(2, '2026-12-03', 20000, cp: 1, name: 'Bhat-Bhateni Supermarket'),
      row(3, '2026-12-03', 40000, name: 'Corner Pasal'),
      row(4, '2026-12-04', 5000, name: 'Corner Pasal'),
      row(5, '2026-12-05', 1000, cp: 1, name: 'Bhatbhateni', refund: true),
    ]);
    expect(m.topCounterparties, [
      ('Bhatbhateni', 2, 49000),
      ('Corner Pasal', 2, 45000),
    ]);
  });

  test('top counterparties and biggest are capped at 5, biggest sorted with id as tie-break', () {
    final rows = [
      for (var i = 1; i <= 7; i++)
        row(
          i,
          '2026-12-02',
          i == 3 || i == 4 ? 7000 : (i == 7 ? 8000 : i * 1000),
          cp: i,
          name: 'S$i',
        ),
    ];
    final m = build(rows);
    expect(m.topCounterparties.length, 5);
    expect(m.biggest.map((r) => r.id), [7, 3, 4, 6, 5]);
    expect(m.topCounterparties.first.$1, 'S7');
  });

  test('a refund larger than the spending cannot make a category or the total negative', () {
    final m = build([
      row(1, '2026-12-02', 10000, cat: 'dining'),
      row(
        2,
        '2026-12-03',
        25000,
        dir: Direction.incoming,
        cat: 'dining',
        refund: true,
      ),
    ]);
    expect(m.byCategory, isEmpty);
    expect(m.expensePaisa, 0);
  });

  test('pending review is passed through untouched', () {
    final m = buildReport([], dec, pendingCount: 3, pendingPaisa: 425000);
    expect([m.pendingReviewCount, m.pendingReviewPaisa], [3, 425000]);
  });

  test('week periods use the same maths', () {
    final week = Period.containing(PeriodKind.week, '2026-12-13');
    final m = build([
      row(1, '2026-12-12', 100),
      row(2, '2026-12-13', 200),
      row(3, '2026-12-19', 400),
      row(4, '2026-12-20', 800),
    ], week);
    expect(m.expensePaisa, 600);
  });
}
