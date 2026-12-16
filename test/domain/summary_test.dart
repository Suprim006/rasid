import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/report.dart';
import 'package:rasid/domain/summary.dart';

ReportModel model({
  Map<String, int> cats = const {},
  int income = 0,
  int records = 10,
  List<ReportRow> biggest = const [],
}) => ReportModel(
  expensePaisa: cats.values.fold(0, (a, b) => a + b),
  incomePaisa: income,
  byCategory: cats,
  byDay: const {},
  topCounterparties: const [],
  biggest: biggest,
  countedRecords: records,
  pendingReviewPaisa: 0,
  pendingReviewCount: 0,
);

ReportRow big(int amount, String date, String name) => ReportRow(
  id: 1,
  localDate: date,
  amountPaisa: amount,
  direction: Direction.outgoing,
  categoryKey: 'x',
  counterpartyId: 1,
  counterpartyName: name,
  isRefund: false,
);

final writer = SummaryWriter(
  categoryNames: {
    'groceries': 'Groceries',
    'dining': 'Dining & snacks',
    'transport': 'Transport',
  },
);
List<String> lines(ReportModel c, ReportModel p) =>
    writer.lines(c, p, prevLabel: 'last month');

void main() {
  test('fewer than 5 counted records: only the not-enough line', () {
    expect(
      lines(
        model(records: 4, cats: {'groceries': 900000}, income: 5000000),
        model(),
      ),
      ['Not enough bills yet for a summary. Add a few more.'],
    );
    expect(
      lines(model(records: 5, income: 100000), model()),
      isNot(contains(startsWith('Not enough'))),
    );
  });

  test('category change sentence, exact format', () {
    final l = lines(
      model(cats: {'groceries': 940000}),
      model(cats: {'groceries': 795000}),
    );
    expect(l, ['Groceries up 18% on last month (Rs 9,400 vs Rs 7,950).']);
  });

  test('down is worded down, names fall back to the key', () {
    final l = lines(
      model(cats: {'dining': 300000, 'zzz_other': 200000}),
      model(cats: {'dining': 400000, 'zzz_other': 300000}),
    );
    expect(l, [
      'Dining & snacks down 25% on last month (Rs 3,000 vs Rs 4,000).',
      'Zzz other down 33% on last month (Rs 2,000 vs Rs 3,000).',
    ]);
  });

  group('thresholds', () {
    List<String> one(int cur, int prev) => lines(
      model(cats: {'groceries': cur}),
      model(cats: {'groceries': prev}),
    );

    test('both periods need at least Rs 1,000', () {
      expect(one(400000, 100000), hasLength(1));
      expect(one(400000, 99999), isEmpty);
      expect(one(99999, 400000), isEmpty);
    });
    test('change must be at least 15%', () {
      expect(one(460000, 400000), hasLength(1));
      expect(one(459999, 400000), isEmpty);
    });
    test('and at least Rs 500', () {
      expect(one(250000, 200000), hasLength(1));
      expect(one(249999, 200000), isEmpty);
    });
    test('a category missing in either period is skipped', () {
      expect(lines(model(cats: {'groceries': 500000}), model()), isEmpty);
    });
  });

  test('at most 2 category lines, largest rupee change first', () {
    final cur = model(
      cats: {'groceries': 500000, 'dining': 900000, 'transport': 300000},
    );
    final prev = model(
      cats: {'groceries': 300000, 'dining': 500000, 'transport': 150000},
    );
    final l = lines(cur, prev);
    expect(l.length, 2);
    expect(l.first, startsWith('Dining & snacks up 80%'));
    expect(l.last, startsWith('Groceries up 67%'));
  });

  test('net line only when there was income; over-spending says over', () {
    final noIncome = lines(model(cats: {'groceries': 100000}), model());
    expect(noIncome.where((s) => s.startsWith('Income')), isEmpty);
    expect(
      lines(model(cats: {'groceries': 4825000}, income: 8500000), model()),
      [
        'Income Rs 85,000, spent Rs 48,250: Rs 36,750 more came in than went out.',
      ],
    );
    expect(
      lines(model(cats: {'groceries': 1200000}, income: 1000000), model()),
      [
        'Income Rs 10,000, spent Rs 12,000: Rs 2,000 more went out than came in.',
      ],
    );
  });

  test('biggest line names the counterparty and the day', () {
    expect(
      lines(
        model(biggest: [big(1200000, '2026-12-03', 'Ram - flatmate')]),
        model(),
      ),
      ['Biggest: Rs 12,000 to Ram - flatmate on 3 Dec.'],
    );
    expect(lines(model(biggest: [big(50000, '2026-01-31', '')]), model()), [
      'Biggest: Rs 500 on 31 Jan.',
    ]);
  });

  test('priority is category, net, biggest; never more than 3 lines', () {
    final cur = model(
      cats: {'groceries': 500000, 'dining': 900000},
      income: 2000000,
      biggest: [big(900000, '2026-12-03', 'X')],
    );
    final prev = model(cats: {'groceries': 300000, 'dining': 500000});
    final l = lines(cur, prev);
    expect(l.length, 3);
    expect(l[0], startsWith('Dining'));
    expect(l[1], startsWith('Groceries'));
    expect(l[2], startsWith('Income'));
  });
}
