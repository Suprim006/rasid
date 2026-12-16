import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/parse/detector.dart';
import 'package:rasid/parse/parser.dart';

import '../../tool/fixture_loader.dart';

final fixtureCtx = ParseContext(importedAtUtc: DateTime.utc(2026, 12, 13, 6));

String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Reasons that decide(), the owner matcher or the duplicate check add, not the parser.
const nonParserReasons = {
  'non_npr',
  'negative_total',
  'large_unchecked',
  'possible_duplicate',
  'weak_owner_match',
  'missing_status',
  'missing_amount',
  'missing_merchant',
  'missing_ref',
  'missing_counterparty',
  'status_pending',
  'status_unknown',
  'not_mine',
  'direction_unknown',
  'no_owner_profile',
};

Set<String> partyNames(ParsedRecord r) => {
  for (final n in [r.merchantName?.value, r.sender?.name, r.receiver?.name])
    if (n != null) norm(n),
};

/// Parser-level expectations every fixture of [parser] must meet, via the real detector.
void checkFixtures(
  BillParser parser,
  List<BillParser> allParsers,
  List<SyntheticFixture> fixtures,
) {
  for (final f in fixtures) {
    test('${f.id}: detected as ${parser.id} and read as the fixture says', () {
      expect(SourceDetector(allParsers).pick(f.rows)?.id, parser.id);
      // The pipeline turns a printed negative total into a positive refund; the gold has that form.
      final r = parser.parse(f.rows, fixtureCtx).refundFromNegative();
      final e = f.expected;
      expect(r.sourceType.key, e['source_type']);
      if (e.containsKey('amount_paisa')) {
        expect(r.amountPaisa?.value, e['amount_paisa']);
      }
      if (e.containsKey('local_date')) {
        expect(NptDate.localDateOf(r.occurredAt!.value), e['local_date']);
      }
      if (e.containsKey('currency')) expect(r.currency, e['currency']);
      if (e.containsKey('is_refund')) expect(r.isRefund, e['is_refund']);
      if (e.containsKey('txn_ref')) expect(r.txnRef?.value, e['txn_ref']);
      if (e.containsKey('payment_status')) {
        expect(r.paymentStatus?.value.key, e['payment_status']);
      }
      if (e.containsKey('counterparty_name')) {
        expect(partyNames(r), contains(norm(e['counterparty_name'] as String)));
      }
      final got = r.reasons.map((x) => x.code).toSet();
      for (final want
          in (e['must_have_reasons'] as List? ?? []).cast<String>()) {
        if (!nonParserReasons.contains(want)) expect(got, contains(want));
      }
    });
  }
}

ParsedRecord parseById(
  BillParser p,
  List<SyntheticFixture> fixtures,
  String prefix,
) => p.parse(
  fixtures.firstWhere((f) => f.id.startsWith(prefix)).rows,
  fixtureCtx,
);

PaymentStatus? statusOf(ParsedRecord r) => r.paymentStatus?.value;
