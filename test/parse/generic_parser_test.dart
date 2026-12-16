import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/parse/generic_parser.dart';

import '../../tool/fixture_loader.dart';
import '../support/parser_checks.dart';

void main() {
  final generic = GenericParser();
  final fixtures = loadFixtures('generic');

  test('at least 3 generic fixtures', () {
    expect(fixtures.length, greaterThanOrEqualTo(3));
    for (final f in fixtures) {
      expect(f.header, contains('SYNTHETIC'), reason: f.id);
    }
  });

  test('never claims a bill by detection: it is only the fallback', () {
    for (final f in loadFixtures()) {
      expect(generic.detect(f.rows), 0, reason: f.id);
    }
  });

  for (final f in fixtures) {
    test('${f.id}: amount guess, date fallback and the generic reason', () {
      final r = generic.parse(f.rows, fixtureCtx);
      expect(r.sourceType.key, 'generic');
      expect(r.reasons.map((x) => x.code), contains('generic_parser'));
      // g02's gold is the balance (250); the parser can only guess the larger printed amount, and says so.
      if (f.expected.containsKey('amount_paisa') && !f.id.startsWith('g02')) {
        expect(r.amountPaisa!.value, f.expected['amount_paisa']);
      }
      expect(r.amountPaisa?.confidence ?? 0.5, 0.5);
    });
  }

  test('largest printed amount is the guess when nothing says total', () {
    expect(
      generic
          .parse(
            fixtures.firstWhere((f) => f.id.startsWith('g02')).rows,
            fixtureCtx,
          )
          .amountPaisa!
          .value,
      45000,
    );
  });

  test('keyword rows win over a larger unlabelled amount', () {
    final rows = rowsFromTxt('Shop\nRs 5,000.00\nTotal Rs 300.00');
    expect(generic.parse(rows, fixtureCtx).amountPaisa!.value, 30000);
  });

  test('noise gives no amount and does not throw', () {
    final r = generic.parse(rowsFromTxt('~~\n..'), fixtureCtx);
    expect(r.amountPaisa, isNull);
    expect(r.occurredAt!.ruleId, 'date_from_import');
  });
}
