import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/insights.dart';
import 'package:rasid/domain/report.dart';

ReportRow row(
  int id,
  String date,
  int rupees, {
  String cat = 'groceries',
  int? cp = 1,
  String name = 'Demo Mart',
  Direction dir = Direction.outgoing,
  bool refund = false,
  String source = 'wallet_payment',
  int? at,
  String dateSource = 'parsed_ad',
}) => ReportRow(
  id: id,
  localDate: date,
  amountPaisa: rupees * 100,
  direction: dir,
  categoryKey: cat,
  counterpartyId: cp,
  counterpartyName: name,
  isRefund: refund,
  sourceType: source,
  occurredAtMs: at,
  dateSource: dateSource,
);

PeriodContext ctx(
  PeriodKind kind,
  String anyDay, {
  String today = '2026-12-13',
}) => PeriodContext(Period.containing(kind, anyDay), today: today);

String name(String key) => key[0].toUpperCase() + key.substring(1);

String day(int back, {String from = '2026-12-13'}) =>
    NptDate.formatDay(NptDate.parseDay(from).subtract(Duration(days: back)));

void main() {
  final december = ctx(PeriodKind.month, '2026-12-13');
  final novemberFive = [
    for (var i = 1; i <= 5; i++) row(100 + i, '2026-11-0$i', 1000),
  ];

  group('PeriodContext', () {
    test('a running period compares only the days it has had', () {
      expect(december.running, isTrue);
      expect(december.elapsed, 13);
      expect(
        NptDate.formatDay(december.compare.endLocalExclusive),
        '2026-11-14',
      );
      final done = ctx(PeriodKind.month, '2026-11-10');
      expect(done.running, isFalse);
      expect(done.elapsed, 30);
      expect(done.compare.dayCount, 31);
    });
  });

  group('pace (V1)', () {
    test('nothing spent: no chart', () {
      expect(pace(const [], december), isNull);
    });

    test('fewer than 5 earlier records: the line alone, no sentence', () {
      final p = pace([
        row(1, '2026-12-02', 200),
        row(2, '2026-11-02', 100),
      ], december)!;
      expect(p.current.length, 13);
      expect(p.current.last, 20000);
      expect(p.previous, isNull);
      expect(p.insight, isNull);
    });

    test('less than last month by this day', () {
      final p = pace([...novemberFive, row(1, '2026-12-02', 800)], december)!;
      expect(p.previous!.length, 30);
      expect(p.insight, 'Rs 4,200 less than last month by this day.');
      final far = pace([
        ...novemberFive,
        row(1, '2026-12-02', 4700),
      ], december)!;
      expect(far.insight, 'About the same as last month by this day.');
    });

    test('more than last month; a finished period has no "by this day"', () {
      final more = pace([
        ...novemberFive,
        row(1, '2026-12-02', 8500),
      ], december)!;
      expect(more.insight, 'Rs 3,500 more than last month by this day.');
      final done = pace([
        ...novemberFive,
        row(1, '2026-12-02', 8500),
      ], ctx(PeriodKind.month, '2026-12-13', today: '2027-01-05'))!;
      expect(done.insight, startsWith('Rs 3,500 more than last month'));
      expect(done.insight, isNot(contains('by this day')));
      expect(done.current.length, 31);
    });
  });

  group('groupBy (V2, V3, V8)', () {
    String? line(List<ReportRow> rows, GroupBy by, [PeriodContext? c]) =>
        groupBy(rows, c ?? december, by, categoryName: name)?.insight;

    test('empty: nothing to draw', () {
      expect(
        groupBy(const [], december, GroupBy.category, categoryName: name),
        isNull,
      );
    });

    test('one category fills the ring', () {
      final g = groupBy(
        [row(1, '2026-12-02', 500)],
        december,
        GroupBy.category,
        categoryName: name,
      )!;
      expect(g.slices.single.percent, 100);
      expect(g.insight, 'All of it was Groceries.');
    });

    test('the largest slice is named, or the spend is called spread out', () {
      expect(
        line([
          row(1, '2026-12-02', 3900, cat: 'rent'),
          row(2, '2026-12-03', 3000),
          row(3, '2026-12-04', 3100, cat: 'transport'),
        ], GroupBy.category),
        'Rent was 39% of your spending.',
      );
      expect(
        line([
          for (var i = 0; i < 5; i++)
            row(i, '2026-12-0${i + 1}', 2000, cat: 'c$i'),
        ], GroupBy.category),
        'Spread out: no category above 25%.',
      );
    });

    test('top 7 and one "Other" slice that sums the rest', () {
      final g = groupBy(
        [
          for (var i = 0; i < 9; i++)
            row(i, '2026-12-02', 1000 - i * 10, cat: 'c$i'),
        ],
        december,
        GroupBy.category,
        categoryName: name,
      )!;
      expect(g.slices.length, 8);
      expect(g.slices.last.isOther, isTrue);
      expect(g.slices.last.paisa, (1000 - 7 * 10 + 1000 - 8 * 10) * 100);
      expect(g.slices.fold(0, (a, s) => a + s.paisa), g.totalPaisa);
    });

    test('change shows only when both sides reach Rs 1,000 and move 15%', () {
      final g = groupBy(
        [
          row(1, '2026-11-02', 2000),
          row(2, '2026-12-02', 3000),
          row(3, '2026-11-03', 100, cat: 'dining'),
          row(4, '2026-12-03', 900, cat: 'dining'),
          row(5, '2026-11-04', 2000, cat: 'rent'),
          row(6, '2026-12-04', 2100, cat: 'rent'),
        ],
        december,
        GroupBy.category,
        categoryName: name,
      )!;
      final by = {for (final s in g.slices) s.key: s};
      expect(by['groceries']!.deltaPercent, 50);
      expect(by['dining']!.deltaPercent, isNull);
      expect(by['rent']!.deltaPercent, isNull);
    });

    test('shops group by counterparty and a refund is netted', () {
      final g = groupBy(
        [
          row(1, '2026-12-02', 1000, cp: 7, name: 'Demo Cafe'),
          row(
            2,
            '2026-12-03',
            400,
            cp: 7,
            name: 'Demo Cafe',
            dir: Direction.incoming,
            refund: true,
          ),
          row(3, '2026-12-03', 500, cp: null, name: 'Street Stall'),
        ],
        december,
        GroupBy.shop,
        categoryName: name,
      )!;
      expect(g.slices.map((s) => (s.name, s.paisa)), [
        ('Demo Cafe', 60000),
        ('Street Stall', 50000),
      ]);
      expect(g.slices.first.counterpartyId, 7);
      expect(g.slices.last.counterpartyId, isNull);
    });

    test('sources: the one most paid through, or the only one', () {
      expect(
        line([
          row(1, '2026-12-02', 6100),
          row(2, '2026-12-03', 3900, source: 'retail_receipt'),
        ], GroupBy.source),
        'Most of it went through wallet payments (61%).',
      );
      expect(
        line([
          row(1, '2026-12-02', 100, source: 'retail_receipt'),
        ], GroupBy.source),
        'All from shop bills.',
      );
      expect(
        line([
          row(1, '2026-12-02', 400),
          row(2, '2026-12-03', 350, source: 'retail_receipt'),
          row(3, '2026-12-03', 250, source: 'bank_transfer'),
        ], GroupBy.source),
        'Wallet payments led with 40%.',
      );
    });
  });

  group('stackedBuckets (V4)', () {
    Stacked? stack(
      List<ReportRow> rows, [
      PeriodContext? c,
      Set<String> spikes = const {},
    ]) => stackedBuckets(
      rows,
      c ?? december,
      spikeDays: spikes,
      categoryName: name,
    );

    test('empty: nothing', () => expect(stack(const []), isNull));

    test('under 3 days with spend: drawn, with a modest line', () {
      final s = stack([row(1, '2026-12-02', 500), row(2, '2026-12-04', 600)])!;
      expect(s.insight, 'Not much yet this month.');
      expect(s.unit, BucketUnit.day);
      expect(s.buckets.length, 31);
    });

    test('the biggest day and its main category', () {
      final s = stack([
        row(1, '2026-12-10', 6000, cat: 'transport'),
        row(2, '2026-12-10', 337),
        row(3, '2026-12-02', 500),
        row(4, '2026-12-03', 500),
      ])!;
      expect(
        s.insight,
        'Your biggest day was Thu 10 Dec: Rs 6,337 (mostly Transport).',
      );
    });

    test('top 4 categories and the rest as other, per bar', () {
      final s = stack([
        for (var i = 0; i < 6; i++)
          row(i, '2026-12-02', 1000 - i * 100, cat: 'c$i'),
      ])!;
      expect(s.categories, ['c0', 'c1', 'c2', 'c3', otherKey]);
      expect(s.buckets[1].byCategory[otherKey], (600 + 500) * 100);
      expect(s.buckets[1].total, (1000 + 900 + 800 + 700 + 600 + 500) * 100);
    });

    test('bucket size follows the period: day, week, month', () {
      final r = [row(1, '2026-12-02', 100), row(2, '2026-12-14', 100)];
      expect(stack(r, ctx(PeriodKind.week, '2026-12-13'))!.buckets.length, 7);
      final q = stack(r, ctx(PeriodKind.quarter, '2026-12-13'))!;
      expect(q.unit, BucketUnit.week);
      expect(q.buckets.length, inInclusiveRange(13, 15));
      final y = stack(r, ctx(PeriodKind.year, '2026-12-13'))!;
      expect(y.unit, BucketUnit.month);
      expect(y.buckets.length, 12);
    });

    test('last period shows as a tick only with 5 earlier records; spikes are flagged', () {
      final r = [...novemberFive, row(1, '2026-12-02', 500)];
      final s = stack(r, december, {'2026-12-02'})!;
      expect(s.buckets[1].previousTotal, 100000);
      expect(s.buckets[1].spike, isTrue);
      expect(s.buckets[2].spike, isFalse);
      expect(
        stack([row(1, '2026-12-02', 500), row(2, '2026-11-02', 100)])!
            .buckets[1]
            .previousTotal,
        isNull,
      );
    });
  });

  group('heatmap (V5)', () {
    final spend = [
      row(1, '2026-12-02', 100),
      row(2, '2026-12-03', 200),
      row(3, '2026-12-05', 15000),
      row(4, '2026-12-08', 300),
      row(5, '2026-12-10', 400),
    ];

    test('hidden for a week, a year, a long custom run and under 7 days', () {
      expect(heatmap(spend, ctx(PeriodKind.week, '2026-12-13')), isNull);
      expect(heatmap(spend, ctx(PeriodKind.year, '2026-12-13')), isNull);
      expect(
        heatmap(
          spend,
          ctx(PeriodKind.month, '2026-12-05', today: '2026-12-05'),
        ),
        isNull,
      );
      final long = PeriodContext(
        Period.custom(DateTime.utc(2026, 9, 1), DateTime.utc(2026, 12, 13)),
        today: '2026-12-13',
      );
      expect(heatmap(spend, long), isNull);
    });

    test('quiet days, the heaviest day and the 4-step levels', () {
      final h = heatmap(spend, december)!;
      expect(h.quietDays, 8);
      expect(
        h.insight,
        '8 days with no spending so far. Heaviest: Sat 5 Dec (Rs 15,000).',
      );
      expect(h.levels['2026-12-05'], 4);
      expect(h.levels['2026-12-02'], 1);
      expect(h.levels.containsKey('2026-12-04'), isFalse);
    });

    test(
      'a quarter keeps its three months; a finished month drops "so far"',
      () {
        expect(
          heatmap(spend, ctx(PeriodKind.quarter, '2026-12-13')),
          isNotNull,
        );
        final done = heatmap(
          spend,
          ctx(PeriodKind.month, '2026-12-13', today: '2027-01-20'),
        )!;
        expect(done.quietDays, 26);
        expect(
          done.insight,
          '26 days with no spending. Heaviest: Sat 5 Dec (Rs 15,000).',
        );
      },
    );
  });

  group('movers (V6)', () {
    test('empty, or fewer than 5 earlier records: nothing', () {
      expect(movers(const [], december, categoryName: name), isNull);
      expect(
        movers(
          [
            row(1, '2026-11-02', 900, cat: 'transport'),
            row(2, '2026-12-02', 5000, cat: 'transport'),
          ],
          december,
          categoryName: name,
        ),
        isNull,
      );
    });

    test('biggest rupee change first, with the exact sentence', () {
      final m = movers(
        [
          for (var i = 1; i <= 5; i++)
            row(i, '2026-11-0$i', 100, cat: 'transport'),
          row(10, '2026-12-02', 3953, cat: 'transport'),
          row(11, '2026-11-02', 2000, cat: 'rent'),
          row(12, '2026-12-02', 1500, cat: 'rent'),
        ],
        december,
        categoryName: name,
      )!;
      expect(m.items.map((x) => x.key), ['transport', 'rent']);
      expect(m.items.first.deltaPaisa, 345300);
      expect(
        m.insight,
        'Transport went up most: Rs 3,453 more than last month.',
      );
    });

    test('small categories are skipped; a fall reads "went down most"', () {
      final m = movers(
        [
          for (var i = 1; i <= 5; i++) row(i, '2026-11-0$i', 1000, cat: 'rent'),
          row(10, '2026-12-02', 1000, cat: 'rent'),
          row(11, '2026-11-02', 400, cat: 'tiny'),
          row(12, '2026-12-02', 900, cat: 'tiny'),
        ],
        december,
        categoryName: name,
      )!;
      expect(m.items.map((x) => x.key), ['rent']);
      expect(m.insight, 'Rent went down most: Rs 4,000 less than last month.');
    });
  });

  group('inOut (V7)', () {
    test('empty: nothing', () => expect(inOut(const [], december), isNull));

    test('money kept', () {
      final v = inOut([
        row(1, '2026-12-02', 5000, dir: Direction.incoming, cat: 'salary'),
        row(2, '2026-12-03', 2700),
      ], december)!;
      expect(v.keptPercent, 46);
      expect(v.headline, 'You kept Rs 2,300 (46% of income).');
      expect(v.insight, 'You kept 46% of what came in.');
    });

    test('more went out than came in; no income is said plainly', () {
      final over = inOut([
        row(1, '2026-12-02', 1000, dir: Direction.incoming, cat: 'salary'),
        row(2, '2026-12-03', 4200),
      ], december)!;
      expect(over.keptPercent, isNull);
      expect(over.insight, 'You spent Rs 3,200 more than came in.');
      final none = inOut([row(2, '2026-12-03', 4200)], december)!;
      expect(none.headline, isNull);
      expect(
        none.insight,
        'No money-in recorded for this month. Salary screenshots count once you share them.',
      );
    });

    test('a refund is not income; a quarter lists its months', () {
      final v = inOut([
        row(1, '2026-10-05', 3000, dir: Direction.incoming, cat: 'salary'),
        row(2, '2026-11-05', 1000),
        row(3, '2026-12-05', 500),
        row(4, '2026-12-06', 100, dir: Direction.incoming, refund: true),
      ], ctx(PeriodKind.quarter, '2026-12-13'))!;
      expect(v.incomePaisa, 300000);
      expect(v.expensePaisa, 140000);
      expect(v.months.map((m) => (m.label, m.income, m.expense)), [
        ('Oct', 300000, 0),
        ('Nov', 0, 100000),
        ('Dec', 0, 40000),
      ]);
    });
  });

  group('weekdayPattern (V9)', () {
    test('empty, or under 21 days of history: nothing', () {
      expect(weekdayPattern(const [], december), isNull);
      expect(
        weekdayPattern([
          row(1, '2026-12-01', 100),
          row(2, '2026-12-05', 100),
        ], december),
        isNull,
      );
    });

    test('one heavy weekday is named with its usual amount', () {
      final fridays = [
        for (var i = 0; i < 13; i++) row(i, day(2 + 7 * i), 2400),
      ];
      final w = weekdayPattern(fridays, december)!;
      expect(w.top, 5);
      expect(w.averagePaisa[5], 240000);
      expect(w.insight, 'You spend most on Fridays: about Rs 2,400.');
    });

    test('even spending is said to be even', () {
      final w = weekdayPattern([
        for (var i = 0; i < 60; i++) row(i, day(i), 100),
      ], december)!;
      expect(w.insight, 'Your spending is even across the week.');
    });
  });

  group('dayParts (V10)', () {
    int at(int d, int h, int m) =>
        NptDate.toUtc(2026, 12, d, h, m).millisecondsSinceEpoch;
    List<ReportRow> evening(int n) => [
      for (var i = 0; i < n; i++)
        row(
          i,
          '2026-12-${(i % 9 + 1).toString().padLeft(2, '0')}',
          100,
          at: at(i % 9 + 1, 18, 30),
        ),
    ];

    test('empty and too few timed bills: hidden', () {
      expect(dayParts(const [], december), isNull);
      expect(dayParts(evening(14), december), isNull);
    });

    test('timed bills must be 40% of the bills', () {
      final plain = [
        for (var i = 0; i < 40; i++) row(100 + i, '2026-12-02', 100),
      ];
      expect(dayParts([...evening(16), ...plain], december), isNull);
      expect(
        dayParts([...evening(16), ...plain.take(20)], december),
        isNotNull,
      );
    });

    test('midnight, import time and refunds do not count as a time', () {
      final d = dayParts([
        ...evening(20),
        row(50, '2026-12-02', 100, at: at(2, 0, 0)),
        row(51, '2026-12-02', 100, at: at(2, 9, 0), dateSource: 'import_time'),
      ], december)!;
      expect(d.basis, 20);
      expect(d.sharePercent, [0, 0, 100, 0]);
      expect(d.insight, 'Most spending happens in the evening (5-9 pm).');
    });
  });

  group('counterpartySparks (V11)', () {
    test(
      'empty: nothing',
      () => expect(counterpartySparks(const [], december), isNull),
    );

    test('top payees with bills, average and eight weekly totals', () {
      final p = counterpartySparks([
        row(1, '2026-12-03', 15000, cp: 2, name: 'Landlord Demo'),
        row(2, '2026-12-05', 300, cp: 3, name: 'Demo Cafe'),
        row(3, '2026-12-12', 500, cp: 3, name: 'Demo Cafe'),
      ], december)!;
      expect(p.rows.map((x) => x.name), ['Landlord Demo', 'Demo Cafe']);
      expect(p.rows[1].count, 2);
      expect(p.rows[1].averagePaisa, 40000);
      expect(p.rows[1].weekly.length, 8);
      expect(p.rows[1].weekly.last, 50000);
      expect(p.insight, 'Landlord Demo is your biggest payee this month.');
    });

    test('at most five payees', () {
      final p = counterpartySparks([
        for (var i = 0; i < 8; i++)
          row(i, '2026-12-03', 100 + i, cp: i, name: 'P$i'),
      ], december)!;
      expect(p.rows.length, 5);
      expect(p.rows.first.name, 'P7');
    });
  });

  group('recurring (V12)', () {
    List<ReportRow> rent(
      List<String> dates, {
      int rupees = 15000,
      int? cp = 9,
    }) => [
      for (var i = 0; i < dates.length; i++)
        row(
          200 + i,
          dates[i],
          rupees,
          cat: 'rent',
          cp: cp,
          name: 'Landlord Demo',
        ),
    ];

    test('empty, or under 60 days of history: nothing', () {
      expect(recurring(const [], december), isNull);
      expect(recurring(rent(['2026-11-03', '2026-12-03']), december), isNull);
    });

    test('monthly rent: usual amount, next date, paid this month', () {
      final r = recurring([
        ...rent([
          '2026-08-03',
          '2026-09-03',
          '2026-10-03',
          '2026-11-03',
          '2026-12-03',
        ]),
        row(1, '2026-09-10', 500, cp: 4, name: 'Demo Cafe'),
        row(2, '2026-12-10', 500, cp: 4, name: 'Demo Cafe'),
      ], december)!;
      final p = r.payments.single;
      expect(p.name, 'Landlord Demo');
      expect(p.cadence, Cadence.monthly);
      expect(p.usualPaisa, 1500000);
      expect(NptDate.formatDay(p.nextAround), '2027-01-02');
      expect(p.paidThisCycle, isTrue);
      expect(r.insight, '1 regular payment, about Rs 15,000 a month together.');
    });

    test(
      'changing amounts, uneven gaps and unknown payees are not regular',
      () {
        final dates = ['2026-08-03', '2026-09-03', '2026-10-03', '2026-11-03'];
        expect(
          recurring([
            for (var i = 0; i < 4; i++)
              row(i, dates[i], [1000, 5000, 900, 7000][i], cp: 9),
          ], december),
          isNull,
        );
        expect(
          recurring(
            rent(['2026-08-03', '2026-08-20', '2026-11-03', '2026-12-03']),
            december,
          ),
          isNull,
        );
        expect(recurring(rent(dates, cp: null), december), isNull);
      },
    );

    test('weekly payments and a month not paid yet', () {
      final weekly = recurring([
        for (var i = 0; i < 12; i++)
          row(i, day(i * 7 + 1), 600, cp: 5, name: 'Milk Demo'),
        ...rent(['2026-08-03', '2026-09-03', '2026-10-03', '2026-11-03']),
      ], december)!;
      expect(weekly.payments.map((p) => p.cadence), [
        Cadence.monthly,
        Cadence.weekly,
      ]);
      expect(weekly.payments.first.paidThisCycle, isFalse);
      expect(weekly.payments.last.paidThisCycle, isTrue);
      expect(
        weekly.insight,
        '2 regular payments, about Rs 17,600 a month together.',
      );
    });
  });

  group('projection (V13)', () {
    List<ReportRow> thirteenDays([int perDay = 2769]) => [
      for (var i = 0; i < 13; i++) row(i, day(i), perDay),
    ];

    test(
      'empty: nothing',
      () =>
          expect(projection(const [], december, unusualIds: const {}), isNull),
    );

    test('a week or under 7 days: only the daily average', () {
      final w = projection(
        thirteenDays(),
        ctx(PeriodKind.week, '2026-12-13'),
        unusualIds: const {},
      )!;
      expect(w.projectedPaisa, isNull);
      expect(w.insight, isNull);
      final early = projection(
        [row(1, '2026-12-02', 700)],
        ctx(PeriodKind.month, '2026-12-05', today: '2026-12-05'),
        unusualIds: const {},
      )!;
      expect(early.projectedPaisa, isNull);
      expect(early.averagePerDayPaisa, 14000);
    });

    test('a running month is projected and rounded to Rs 1,000', () {
      final p = projection(
        [for (var i = 0; i < 13; i++) row(i, day(i), 2769)],
        december,
        unusualIds: const {},
      )!;
      expect(p.averagePerDayPaisa, 276900);
      expect(p.projectedPaisa, 8600000);
      expect(p.insight, 'On track for about Rs 86,000.');
    });

    test(
      'unusual bills and regular payments do not stretch the daily average',
      () {
        final rows = [
          for (var i = 0; i < 13; i++) row(i, day(i), 1000),
          row(100, '2026-12-05', 10000, cp: 8),
        ];
        final base = projection(rows, december, unusualIds: const {})!;
        final calm = projection(rows, december, unusualIds: const {100})!;
        expect(calm.projectedPaisa, lessThan(base.projectedPaisa!));
        expect(calm.averagePerDayPaisa, base.averagePerDayPaisa);
      },
    );

    test('a regular payment not seen yet is added', () {
      final rows = thirteenDays(1000);
      final due = Regulars(
        [
          RegularPayment(
            counterpartyId: 99,
            name: 'Landlord Demo',
            cadence: Cadence.monthly,
            usualPaisa: 1500000,
            lastSeen: DateTime.utc(2026, 11, 3),
            nextAround: DateTime.utc(2026, 12, 20),
            paidThisCycle: false,
          ),
        ],
        1500000,
        null,
      );
      final without = projection(rows, december, unusualIds: const {})!;
      final withDue = projection(
        rows,
        december,
        unusualIds: const {},
        regulars: due,
      )!;
      expect(
        withDue.projectedPaisa! - without.projectedPaisa!,
        closeTo(1500000, 100000),
      );
    });
  });

  group('monthByMonth (V15)', () {
    test('a week has no month strip; one month of spend is too little', () {
      expect(
        monthByMonth([
          row(1, '2026-12-02', 100),
        ], ctx(PeriodKind.week, '2026-12-13')),
        isNull,
      );
      expect(monthByMonth([row(1, '2026-12-02', 100)], december), isNull);
      expect(monthByMonth(const [], december), isNull);
    });

    test('six months, the running one partial, with the average sentence', () {
      final m = monthByMonth(
        [
          for (final d in [
            '2026-07-10',
            '2026-08-10',
            '2026-09-10',
            '2026-10-10',
            '2026-11-10',
          ])
            row(1, d, 5000),
          row(2, '2026-12-10', 3000),
        ],
        december,
        projectedMonthEnd: 400000,
      )!;
      expect(m.months.map((x) => x.label), [
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ]);
      expect(m.months.last.isPartial, isTrue);
      expect(
        m.insight,
        'December is on track to be lower than your 5-month average (Rs 5,000).',
      );
    });

    test(
      'a finished month is compared as it was; a year shows up to 12 months',
      () {
        final rows = [
          for (var i = 1; i <= 11; i++)
            row(i, '2026-${i.toString().padLeft(2, '0')}-10', 1000),
          row(20, '2026-12-10', 3000),
        ];
        final done = monthByMonth(
          rows,
          ctx(PeriodKind.month, '2026-12-13', today: '2027-01-20'),
        )!;
        expect(done.months.last.isPartial, isFalse);
        expect(
          done.insight,
          'December was higher than your 5-month average (Rs 1,000).',
        );
        final year = monthByMonth(rows, ctx(PeriodKind.year, '2026-12-13'))!;
        expect(year.months.length, 12);
      },
    );
  });
}
