import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';

void main() {
  group('NptDate', () {
    test('UTC 18:20 is already the next local day', () {
      expect(
        NptDate.localDateOf(DateTime.utc(2026, 12, 13, 18, 20)),
        '2026-12-14',
      );
      expect(
        NptDate.localDateOf(DateTime.utc(2026, 12, 13, 18, 14)),
        '2026-12-13',
      );
    });
    test('toUtc is the inverse of the local wall clock', () {
      final utc = NptDate.toUtc(2026, 12, 14, 0, 5);
      expect(utc, DateTime.utc(2026, 12, 13, 18, 20));
    });
  });

  group('Period', () {
    test('week runs Sunday to Saturday', () {
      final sun = Period.containing(PeriodKind.week, '2026-12-13');
      expect(NptDate.formatDay(sun.startLocal), '2026-12-13');
      expect(NptDate.formatDay(sun.endLocalExclusive), '2026-12-20');
      expect(
        Period.containing(PeriodKind.week, '2026-12-19').startLocal,
        sun.startLocal,
      );
      expect(
        Period.containing(PeriodKind.week, '2026-12-20').startLocal,
        isNot(sun.startLocal),
      );
      expect(
        Period.containing(PeriodKind.week, '2026-12-16').startLocal,
        sun.startLocal,
      );
    });
    test('month and previous', () {
      final dec = Period.containing(PeriodKind.month, '2026-12-31');
      expect(dec.contains('2026-12-01'), isTrue);
      expect(dec.contains('2026-12-31'), isTrue);
      expect(dec.contains('2027-01-01'), isFalse);
      expect(dec.contains('2026-11-30'), isFalse);
      expect(NptDate.formatDay(dec.previous().startLocal), '2026-11-01');
      final jan = Period.containing(PeriodKind.month, '2027-01-05');
      expect(NptDate.formatDay(jan.previous().startLocal), '2026-12-01');
      expect(jan.dayCount, 31);
    });
    test(
      'a quarter is three months ending with the chosen one, across a year',
      () {
        final q = Period.containing(PeriodKind.quarter, '2027-01-05');
        expect(NptDate.formatDay(q.startLocal), '2026-11-01');
        expect(NptDate.formatDay(q.endLocalExclusive), '2027-02-01');
        expect(q.dayCount, 92);
        final before = q.previous();
        expect(NptDate.formatDay(before.startLocal), '2026-08-01');
        expect(NptDate.formatDay(before.endLocalExclusive), '2026-11-01');
        expect(NptDate.formatDay(q.next().startLocal), '2027-02-01');
        expect(q.next().previous().startLocal, q.startLocal);
      },
    );
    test('a year is the calendar year and steps by years', () {
      final y = Period.containing(PeriodKind.year, '2026-12-13');
      expect(NptDate.formatDay(y.startLocal), '2026-01-01');
      expect(y.dayCount, 365);
      expect(NptDate.formatDay(y.previous().startLocal), '2025-01-01');
      expect(NptDate.formatDay(y.next().endLocalExclusive), '2028-01-01');
    });
    test(
      'a custom period is inclusive and its previous has the same length',
      () {
        final c = Period.custom(
          DateTime.utc(2026, 12, 1),
          DateTime.utc(2026, 12, 10),
        );
        expect(c.dayCount, 10);
        expect(c.contains('2026-12-10'), isTrue);
        expect(c.contains('2026-12-11'), isFalse);
        final before = c.previous();
        expect(NptDate.formatDay(before.startLocal), '2026-11-21');
        expect(before.dayCount, 10);
        expect(NptDate.formatDay(before.endLocalExclusive), '2026-12-01');
        expect(
          () => Period.containing(PeriodKind.custom, '2026-12-01'),
          throwsArgumentError,
        );
      },
    );
    test('previous week', () {
      final w = Period.containing(PeriodKind.week, '2026-12-13').previous();
      expect(NptDate.formatDay(w.startLocal), '2026-12-06');
      expect(w.dayCount, 7);
    });
  });

  group('BsDisplay', () {
    test('README pairs', () {
      expect(BsDisplay.toAd(2081, 1, 1), DateTime.utc(2024, 4, 13));
      expect(BsDisplay.fromAd(DateTime.utc(2019, 5, 14)), '2076-01-31');
    });
    test('only 2070-2083 and real days convert', () {
      expect(BsDisplay.toAd(2084, 1, 1), isNull);
      expect(BsDisplay.toAd(2069, 12, 30), isNull);
      expect(BsDisplay.toAd(2082, 2, 40), isNull);
      expect(BsDisplay.toAd(2082, 13, 1), isNull);
      expect(BsDisplay.toAd(2083, 8, 28), isNotNull);
    });
  });
}
