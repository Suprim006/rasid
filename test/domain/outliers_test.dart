import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/outliers.dart';
import 'package:rasid/domain/report.dart';

ReportRow r(
  int id,
  int amount, {
  String cat = 'groceries',
  Direction dir = Direction.outgoing,
  bool refund = false,
}) => ReportRow(
  id: id,
  localDate: '2026-12-01',
  amountPaisa: amount,
  direction: dir,
  categoryKey: cat,
  counterpartyId: null,
  counterpartyName: 'x',
  isRefund: refund,
);

List<ReportRow> hist(List<int> amounts, {String cat = 'groceries'}) => [
  for (var i = 0; i < amounts.length; i++) r(100 + i, amounts[i], cat: cat),
];

void main() {
  test('median and MAD', () {
    expect(median([5]), 5);
    expect(median([1, 2, 3, 4]), 2.5);
    expect(median([4, 1, 3]), 3);
    expect(median([]), 0);
    expect(mad([1, 2, 3, 4, 100]), 1);
    expect(mad([7, 7, 7]), 0);
  });

  group('unusualTxns', () {
    final steady = hist([100000, 100000, 100000, 100000, 100000]);
    test('3 x median is the bar when spread is zero; the bar itself is not unusual', () {
      expect(unusualTxns([r(1, 300001)], steady), {1});
      expect(unusualTxns([r(1, 300000)], steady), isEmpty);
    });
    test('Rs 2,000 floor protects small categories', () {
      final small = hist([20000, 20000, 20000, 20000, 20000]);
      expect(unusualTxns([r(1, 200001)], small), {1});
      expect(unusualTxns([r(1, 200000)], small), isEmpty);
      expect(unusualTxns([r(1, 100000)], small), isEmpty);
    });
    test('median + 3 x MAD wins when the history is spread out', () {
      final spread = hist([10000, 20000, 200000, 500000, 900000]);
      expect(unusualTxns([r(1, 770001)], spread), {1});
      expect(unusualTxns([r(1, 770000)], spread), isEmpty);
    });
    test('needs 5 counted records of the same category in history', () {
      expect(
        unusualTxns([r(1, 900000)], hist([100000, 100000, 100000, 100000])),
        isEmpty,
      );
      expect(unusualTxns([r(1, 900000, cat: 'dining')], steady), isEmpty);
    });
    test('refunds and income in history or period are ignored', () {
      final noisy = [
        ...hist([100000, 100000, 100000, 100000]),
        r(200, 1, refund: true),
        r(201, 5, dir: Direction.incoming),
      ];
      expect(unusualTxns([r(1, 900000)], noisy), isEmpty);
      expect(
        unusualTxns([
          r(1, 900000, refund: true),
          r(2, 900000, dir: Direction.incoming),
        ], steady),
        isEmpty,
      );
    });
  });

  group('spikeDays', () {
    Map<String, int> days(int n, {int base = 100000}) => {
      for (var i = 0; i < n; i++)
        '2026-11-${(i + 1).toString().padLeft(2, '0')}': i.isEven
            ? base - 10000
            : base + 10000,
    };

    test('a day above median + 3 x MAD of the previous 60 days is a spike', () {
      final m = days(20)
        ..['2026-11-21'] = 130001
        ..['2026-11-22'] = 130000;
      expect(spikeDays(m, candidates: ['2026-11-21', '2026-11-22']), {
        '2026-11-21',
      });
    });
    test('fewer than 14 days of history, no flag', () {
      final m = days(13)..['2026-11-14'] = 900000;
      expect(spikeDays(m, candidates: ['2026-11-14']), isEmpty);
      final m2 = days(14)..['2026-11-15'] = 900000;
      expect(spikeDays(m2, candidates: ['2026-11-15']), {'2026-11-15'});
    });
    test('zero MAD never flags', () {
      final m = {
        for (var i = 1; i <= 20; i++)
          '2026-11-${i.toString().padLeft(2, '0')}': 100000,
        '2026-11-21': 900000,
      };
      expect(spikeDays(m, candidates: ['2026-11-21']), isEmpty);
    });
    test('days with no spending inside the window count as zero spend', () {
      final base = {
        for (var i = 1; i <= 13; i += 2)
          '2026-11-${i.toString().padLeft(2, '0')}': 100000,
      };
      expect(
        spikeDays({...base, '2026-11-15': 200001}, candidates: ['2026-11-15']),
        {'2026-11-15'},
      );
      expect(
        spikeDays({...base, '2026-11-15': 200000}, candidates: ['2026-11-15']),
        isEmpty,
      );
    });
    test('only the last 60 days are history', () {
      final m = {
        for (var i = 0; i < 14; i++)
          '2026-08-${(i + 1).toString().padLeft(2, '0')}': i.isEven
              ? 1000000
              : 3000000,
        '2026-11-20': 5000000,
      };
      expect(spikeDays(m, candidates: ['2026-11-20']), isEmpty);
    });
  });
}
