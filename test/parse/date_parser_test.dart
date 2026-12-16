import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/parse/date_parser.dart';
import 'package:rasid/parse/normalise.dart';
import 'package:rasid/parse/rows.dart';

DateHit? parse(List<String> raw) => DateParser.parse(
  Normaliser.rows([for (var i = 0; i < raw.length; i++) Row(i, raw[i])]),
);

/// [wall] is the Nepal wall clock the bill printed; the hit is the UTC instant.
void expectAd(String raw, DateTime wall) {
  final h = parse([raw]);
  expect(h, isNotNull, reason: raw);
  expect(
    h!.utc,
    NptDate.toUtc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
    ),
    reason: raw,
  );
  expect(h.source, DateSource.parsedAd, reason: raw);
  expect(h.ambiguous, isFalse, reason: raw);
}

void main() {
  test('every AD form seen on receipts', () {
    expectAd('2025-04-11 06:17 PM NPT', DateTime.utc(2025, 4, 11, 18, 17, 0));
    expectAd(
      'Date : 2025-04-11 06:17 PM NPT',
      DateTime.utc(2025, 4, 11, 18, 17, 0),
    );
    expectAd(
      'Transaction Date 12-Aug-2025,07:10 PM',
      DateTime.utc(2025, 8, 12, 19, 10, 0),
    );
    expectAd(
      'Date/Time 06 Sep 2024,02:08 PM',
      DateTime.utc(2024, 9, 6, 14, 8, 0),
    );
    expectAd(
      'Transaction Date Wednesday July 31, 2024 09:49 PM',
      DateTime.utc(2024, 7, 31, 21, 49, 0),
    );
    expectAd(
      'Timestamp 2024-04-19 07:27:28 PM',
      DateTime.utc(2024, 4, 19, 19, 27, 28),
    );
    expectAd(
      'Transaction Date : 16/05/2016 10:22:37 AM',
      DateTime.utc(2016, 5, 16, 10, 22, 37),
    );
    expectAd(
      'Transcation Date: Fri Nov. 19 2021 04:08 PM',
      DateTime.utc(2021, 11, 19, 16, 8, 0),
    );
    expectAd('21-OCT-20 07:56:59', DateTime.utc(2020, 10, 21, 7, 56, 59));
    expectAd(
      'Date/Time 15 Mar 2025,05 53 PM',
      DateTime.utc(2025, 3, 15, 17, 53, 0),
    );
    expectAd('2026-12-13', DateTime.utc(2026, 12, 13, 0, 0, 0));
    expectAd('13/12/2026', DateTime.utc(2026, 12, 13, 0, 0, 0));
    expectAd('Date: 2026-12-13 18:57', DateTime.utc(2026, 12, 13, 18, 57, 0));
    expectAd('Date 12:05 AM 2026-12-13', DateTime.utc(2026, 12, 13, 0, 5, 0));
  });

  test('BS year-first, Devanagari and with markers', () {
    final want = BsDisplay.toAd(2082, 9, 15)!;
    for (final raw in ['2082/09/15', '2082-09-15 B.S.', 'मिति २०८२/०९/१५']) {
      final h = parse([raw])!;
      expect(h.source, DateSource.parsedBs, reason: raw);
      expect(NptDate.localDateOf(h.utc!), NptDate.formatDay(want), reason: raw);
      expect(h.bsText, '2082-09-15');
      expect(h.ambiguous, isFalse);
    }
    final dev = parse(['२०८३/०८/२८'])!;
    expect(dev.source, DateSource.parsedBs);
    expect(dev.bsText, '2083-08-28');
  });

  test('BS outside 2070-2083 is flagged and never guessed', () {
    for (final raw in ['2084/01/10', '2085/01/10', '2083/02/45']) {
      final h = parse([raw])!;
      expect(h.bsOutOfRange, isTrue, reason: raw);
      expect(h.utc, isNull, reason: raw);
    }
  });

  test('ambiguous day/month reads dd/mm and says so', () {
    final h = parse(['03/04/2026'])!;
    expect(h.ambiguous, isTrue);
    expect(NptDate.localDateOf(h.utc!), '2026-04-03');
    expect(parse(['03/03/2026'])!.ambiguous, isFalse);
    expect(parse(['13/04/2026'])!.ambiguous, isFalse);
  });

  test('a labelled Date row beats Due Date and other dates', () {
    final h = parse([
      'Due Date: 2026-12-31',
      'Bill Date 2026-11-01',
      'Transaction Date: 2026-12-13 10:00 AM',
    ])!;
    expect(NptDate.localDateOf(h.utc!), '2026-12-13');
    expect(h.evidenceRow, 2);
  });

  test('Due Date alone is not the payment date', () {
    expect(parse(['Due Date: 2026-12-31']), isNull);
  });

  test('time on a separate Time row', () {
    final h = parse(['Date: 2025-01-14', 'Transfer Time 10:17 AM'])!;
    expect(h.utc, NptDate.toUtc(2025, 1, 14, 10, 17));
    expect(h.hasTime, isTrue);
  });

  test('no date, no time flag', () {
    expect(parse(['hello 1,250.00']), isNull);
    expect(parse(['2026-12-13'])!.hasTime, isFalse);
  });

  test('years outside AD 2000-2069 and BS 2070+ are not dates', () {
    expect(parse(['1999-01-01']), isNull);
    expect(parse(['Phone 0144-12-33']), isNull);
  });
}
