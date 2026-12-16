import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/parse/confidence.dart';
import 'package:rasid/parse/detector.dart';
import 'package:rasid/parse/parser.dart';
import 'package:rasid/parse/retail_parser.dart';

import '../../tool/fixture_loader.dart';

final _ctx = ParseContext(importedAtUtc: DateTime.utc(2026, 12, 13, 6));
String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Reasons that decide() adds; the parser alone does not emit them.
const _decideLevel = {
  'non_npr',
  'negative_total',
  'large_unchecked',
  'possible_duplicate',
};

void main() {
  final seed = (jsonDecode(
    File('assets/merchant_seed.json').readAsStringSync(),
  ) as Map).keys.cast<String>().toSet();
  final parser = RetailParser(seed);
  final fixtures = loadFixtures('retail_receipt');

  test('at least 8 retail fixtures, each with the SYNTHETIC header', () {
    expect(fixtures.length, greaterThanOrEqualTo(8));
    for (final f in fixtures) {
      expect(f.header, contains('SYNTHETIC'), reason: f.id);
      expect(
        f.header,
        anyOf(contains('invented layout'), contains('imitates research/01')),
        reason: f.id,
      );
    }
  });

  for (final f in fixtures) {
    test('${f.id}: detected and parsed as the fixture says', () {
      expect(SourceDetector([parser]).pick(f.rows), same(parser));
      final r = parser.parse(f.rows, _ctx).refundFromNegative();
      final e = f.expected;
      final guessed = (e['must_have_reasons'] as List? ?? []).contains(
        'amount_guessed',
      );
      // A guessed amount is expected to differ from the gold; the review reason is what is asserted.
      if (e.containsKey('amount_paisa') && !guessed) {
        expect(r.amountPaisa?.value, e['amount_paisa']);
      }
      if (e.containsKey('local_date')) {
        expect(NptDate.localDateOf(r.occurredAt!.value), e['local_date']);
      }
      if (e.containsKey('currency')) expect(r.currency, e['currency']);
      if (e.containsKey('is_refund')) expect(r.isRefund, e['is_refund']);
      if (e.containsKey('counterparty_name')) {
        expect(
          _norm(r.merchantName!.value),
          _norm(e['counterparty_name'] as String),
        );
      }
      final got = r.reasons.map((x) => x.code).toSet();
      for (final want
          in (e['must_have_reasons'] as List? ?? []).cast<String>()) {
        if (!_decideLevel.contains(want)) expect(got, contains(want));
      }
    });
  }

  ParsedRecord parse(String id) =>
      parser.parse(fixtures.firstWhere((f) => f.id.startsWith(id)).rows, _ctx);

  test('VAT mismatch drops the record confidence below the 0.85 threshold', () {
    final r = parse('r06');
    expect(r.crossChecks['vat'], isFalse);
    expect(r.crossChecks['sum'], isTrue);
    expect(
      combine([
        r.amountPaisa!.confidence,
        r.merchantName!.confidence,
        r.occurredAt!.confidence,
      ], r.crossChecks.values),
      lessThan(0.85),
    );
  });

  test('a clean receipt passes every cross-check at full confidence', () {
    final r = parse('r01');
    expect(r.crossChecks, {
      'vat': true,
      'sum': true,
      'items': true,
      'cash': true,
    });
    expect(
      combine([
        r.amountPaisa!.confidence,
        r.merchantName!.confidence,
        r.occurredAt!.confidence,
      ], r.crossChecks.values),
      0.95,
    );
    expect(r.vatPaisa, 13000);
    expect(r.subtotalPaisa, 100000);
    expect(r.lineItems.map((i) => i.name), [
      'Rice 5kg',
      'Milk 1L',
      'Cooking Oil 1L',
    ]);
    expect(r.lineItems.map((i) => i.amountPaisa), [60000, 20000, 20000]);
    expect(r.lineItems[1].qtyMilli, 2000);
  });

  test('wrapped Grand / Total reads the Total row, at the lower keyword confidence', () {
    final r = parse('r07');
    expect(r.amountPaisa!.value, 125000);
    expect(r.amountPaisa!.ruleId, 'amount_keyword_lower');
  });

  test('restaurant service charge and ride 5% VAT both reconcile', () {
    expect(parse('r05').crossChecks, {
      'vat': true,
      'sum': true,
      'items': true,
      'cash': null,
    });
    final ride = parse('r11');
    expect(ride.crossChecks['vat'], isTrue);
    expect(ride.crossChecks['sum'], isTrue);
  });

  test(
    'a repaired total keeps full confidence only because the checks passed',
    () {
      final r = parse('r09');
      expect(r.reasons.map((x) => x.code), contains('ocr_digit_fix'));
      expect(r.amountPaisa!.confidence, 0.95);
      expect(r.crossChecks.values, contains(true));
    },
  );

  test('no total keyword -> largest-amount guess at 0.5, and it is the wrong row (cash)', () {
    final r = parse('r10');
    expect(r.amountPaisa!.confidence, 0.5);
    expect(r.amountPaisa!.value, 50000);
  });

  test('negative discount in brackets and a credit note', () {
    expect(parse('r13').crossChecks['sum'], isTrue);
    expect(parse('r14').isRefund, isTrue);
  });

  test('retail anchors do not claim a wallet receipt', () {
    final rows = rowsFromTxt(
      'Payment Receipt\nReference Code : 0VABC12\nStatus : COMPLETE\nAmount : 100.00',
    );
    expect(SourceDetector([parser]).pick(rows), isNull);
  });
}
