import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/report.dart';
import 'package:rasid/domain/report_view.dart';

ReportRow row(int id, String date, int rupees, {String cat = 'groceries'}) =>
    ReportRow(
      id: id,
      localDate: date,
      amountPaisa: rupees * 100,
      direction: Direction.outgoing,
      categoryKey: cat,
      counterpartyId: 1,
      counterpartyName: 'Demo Mart',
      isRefund: false,
    );

ReportView view(
  List<ReportRow> rows,
  Period p, {
  String today = '2026-12-13',
}) => buildReportView(rows, p, today: today, categoryNames: const {});

void main() {
  final december = Period.containing(PeriodKind.month, '2026-12-13');

  test('period labels: a month, a week across two months', () {
    expect(periodLabel(december), 'December 2026');
    expect(
      periodLabel(Period.containing(PeriodKind.week, '2026-12-01')),
      '29 Nov - 5 Dec 2026',
    );
  });

  test('change percent needs five counted records in the earlier period', () {
    final four = [for (var i = 1; i <= 4; i++) row(i, '2026-11-0$i', 100)];
    final five = [...four, row(5, '2026-11-05', 100)];
    final now = row(9, '2026-12-02', 600);
    expect(view([...four, now], december).changePercent, isNull);
    expect(view([...five, now], december).changePercent, 20);
  });

  test('month lines are cumulative and stop at today; last month is whole', () {
    final v = view([
      row(1, '2026-11-02', 100),
      row(2, '2026-12-01', 200),
      row(3, '2026-12-03', 300),
    ], december);
    expect(v.current.length, 13);
    expect(v.current.first, 20000);
    expect(v.current[1], 20000);
    expect(v.current.last, 50000);
    expect(v.before.length, 30);
    expect(v.before.last, 10000);
  });

  test('a finished month shows every day', () {
    final v = view([row(1, '2026-11-02', 100)], december.previous());
    expect(v.current.length, 30);
  });

  test('week series is seven daily amounts, Sunday first', () {
    final v = view([
      row(1, '2026-12-13', 100),
      row(2, '2026-12-19', 50),
      row(3, '2026-12-08', 70),
    ], Period.containing(PeriodKind.week, '2026-12-13'));
    expect(v.current, [10000, 0, 0, 0, 0, 0, 5000]);
    expect(v.before[2], 7000);
    expect(v.dayOf(6), '2026-12-19');
    expect(v.months, isEmpty);
  });

  test('the month strip has six months ending at this one', () {
    final v = view([
      row(1, '2026-07-10', 100),
      row(2, '2026-12-10', 300),
    ], december);
    expect(
      [for (final m in v.months) m.label],
      ['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
    );
    expect(v.months.first.paisa, 10000);
    expect(v.months.last.isCurrent, isTrue);
    expect(v.months.last.paisa, 30000);
  });

  test('the running month is marked partial, a finished month is not', () {
    final running = view([row(1, '2026-12-10', 300)], december);
    expect(running.months.last.isPartial, isTrue);
    final done = view([
      row(1, '2026-11-10', 300),
    ], Period.containing(PeriodKind.month, '2026-11-10'));
    expect(done.months.last.isPartial, isFalse);
    expect(running.months.where((m) => m.isPartial), hasLength(1));
  });

  test('BS month label: one month, two months, outside the trusted years', () {
    // BS 2083 Poush 1 is AD 2026-12-16 [nepali_utils table].
    expect(
      BsDisplay.monthsLabel(
        DateTime.utc(2026, 12, 20),
        DateTime.utc(2026, 12, 25),
      ),
      'Poush 2083',
    );
    expect(
      BsDisplay.monthsLabel(
        DateTime.utc(2026, 12, 1),
        DateTime.utc(2026, 12, 31),
      ),
      'Mangsir - Poush 2083',
    );
    expect(
      BsDisplay.monthsLabel(
        DateTime.utc(2040, 1, 1),
        DateTime.utc(2040, 1, 31),
      ),
      isNull,
    );
  });

  test(
    'a running month is compared with the same days of the month before',
    () {
      final v = view([
        for (var i = 1; i <= 5; i++) row(i, '2026-11-0$i', 100),
        row(6, '2026-11-25', 10000),
        row(7, '2026-12-02', 600),
      ], december);
      expect(v.comparedWith, '1-13 Nov');
      expect(v.changePercent, 20);
      expect(
        v.before.last,
        1050000,
        reason: 'the dashed line is the whole month',
      );
    },
  );

  test('a finished month or week is compared as a whole', () {
    final rows = [
      for (var i = 1; i <= 5; i++) row(i, '2026-11-0$i', 100),
      row(6, '2026-12-02', 600),
    ];
    expect(
      view(rows, december.previous().previous()).comparedWith,
      'September',
    );
    expect(
      view(rows, december.previous(), today: '2026-12-13').comparedWith,
      'October',
    );
    final week = Period.containing(PeriodKind.week, '2026-12-13');
    expect(view(rows, week).comparedWith, 'same days last week');
    expect(view(rows, week.previous()).comparedWith, 'the week before');
  });

  test('a day far above the usual daily spending is marked as a spike', () {
    final rows = [
      for (var i = 0; i < 40; i++)
        row(
          i + 1,
          NptDate.formatDay(DateTime.utc(2026, 11, 1).add(Duration(days: i))),
          100 + 50 * (i % 3),
        ),
      row(100, '2026-12-10', 5000),
    ];
    final v = view(rows, Period.containing(PeriodKind.week, '2026-12-08'));
    expect(v.spikeDays, {'2026-12-10'});
  });

  test('the month strip starts at the first month that has spending', () {
    final v = view([row(1, '2026-10-10', 100)], december);
    expect([for (final m in v.months) m.label], ['Oct', 'Nov', 'Dec']);
  });
}
