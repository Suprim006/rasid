import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/breakdowns.dart';
import 'package:rasid/domain/dates.dart';

void main() {
  group('visits', () {
    test('needs four bills: three gaps are the least that show a habit', () {
      expect(visits([], '2026-12-13'), isNull);
      expect(
        visits(['2026-12-01', '2026-12-05', '2026-12-09'], '2026-12-13'),
        isNull,
      );
    });

    test(
      'counts bills per week (Sunday to Saturday) and finds the usual gap',
      () {
        final v = visits([
          '2026-11-01',
          '2026-11-07',
          '2026-11-13',
          '2026-12-09',
          '2026-12-13',
        ], '2026-12-13')!;
        expect(v.weekly, hasLength(12));
        // 2026-12-13 is a Sunday: its week holds only itself; 12-09 is the week before.
        expect(v.weekly.last, 1);
        expect(v.weekly[10], 1);
        expect(v.weekly.reduce((a, b) => a + b), 5);
        expect(v.everyDays, 6);
        expect(v.insight, 'Usually every 6 days');
      },
    );

    test('bills older than twelve weeks stay out of the chart; same-day bills do not break the gap', () {
      final v = visits([
        '2026-01-01',
        '2026-12-10',
        '2026-12-10',
        '2026-12-11',
        '2026-12-12',
      ], '2026-12-13')!;
      expect(v.weekly.reduce((a, b) => a + b), 4);
      expect(v.everyDays, 1);
      expect(v.insight, 'Usually every day');
    });
  });

  group('monthlySpend', () {
    test('six months ending with this one, empty months are zero, a year boundary works', () {
      final m = monthlySpend([
        ('2026-12-02', 100),
        ('2026-12-09', -30),
        ('2026-10-20', 500),
        ('2026-07-01', 900),
        ('2026-06-30', 900),
      ], '2026-12-13');
      expect(
        [for (final x in m) x.label],
        ['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
      );
      expect([for (final x in m) x.paisa], [900, 0, 0, 500, 0, 70]);
      expect(m.last.current, isTrue);
      expect(m.where((x) => x.current), hasLength(1));
    });

    test('January looks back into the previous year', () {
      final m = monthlySpend([('2025-12-31', 40)], '2026-01-05', months: 3);
      expect([for (final x in m) x.label], ['Nov', 'Dec', 'Jan']);
      expect([for (final x in m) x.paisa], [0, 40, 0]);
    });

    test('nothing in, zeros out', () {
      expect(monthlySpend([], '2026-12-13').every((x) => x.paisa == 0), isTrue);
    });
  });

  test('rankedSums sums by key, biggest first, ties by key', () {
    expect(rankedSums([('b', 5), ('a', 5), ('c', 9), ('a', 1)]), [
      ('c', 9),
      ('a', 6),
      ('b', 5),
    ]);
    expect(rankedSums([]), isEmpty);
  });

  test('BsDisplay.longFromAd writes the Nepali date in words, null outside the trusted years', () {
    expect(BsDisplay.longFromAd(DateTime.utc(2026, 12, 14)), '28 Mangsir 2083');
    expect(BsDisplay.longFromAd(DateTime.utc(1990, 1, 1)), isNull);
  });
}
