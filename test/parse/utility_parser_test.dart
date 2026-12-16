import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/parse/bank_parser.dart';
import 'package:rasid/parse/retail_parser.dart';
import 'package:rasid/parse/utility_parser.dart';
import 'package:rasid/parse/wallet_parser.dart';

import '../../tool/fixture_loader.dart';
import '../support/parser_checks.dart';

void main() {
  final seed = (jsonDecode(
    File('assets/merchant_seed.json').readAsStringSync(),
  ) as Map).keys.cast<String>().toSet();
  final utility = UtilityParser();
  final all = [utility, WalletParser(), BankParser(), RetailParser(seed)];
  final fixtures = loadFixtures('utility_bill');

  test('at least 6 utility fixtures', () {
    expect(fixtures.length, greaterThanOrEqualTo(6));
    for (final f in fixtures) {
      expect(f.header, contains('SYNTHETIC'), reason: f.id);
    }
  });

  checkFixtures(utility, all, fixtures);

  test('a biller anchor outranks eSewa anchors only when the biller is the service', () {
    for (final f in loadFixtures('wallet_payment')) {
      expect(utility.detect(f.rows), lessThan(0.5), reason: f.id);
    }
  });

  test(
    'NEA receipt: paid-total keyword, bill month note, SC number as biller id',
    () {
      final r = parseById(utility, fixtures, 'u01');
      expect(r.amountPaisa!.ruleId, 'amount_keyword_priority1');
      expect(r.note, 'Kartik/2083');
      expect(r.receiver!.billerId, '009.15.082');
      expect(r.merchantName!.value, 'Nepal Electricity Authority');
      expect(statusOf(r), PaymentStatus.success);
      expect(r.paymentStatus!.ruleId, 'status_phrase');
    },
  );

  test('unpaid-looking bills have no status and say so', () {
    for (final id in ['u04', 'u06']) {
      final r = parseById(utility, fixtures, id);
      expect(r.paymentStatus, isNull, reason: id);
      expect(
        r.reasons.map((x) => x.code),
        contains('bill_not_payment'),
        reason: id,
      );
    }
  });

  test('a labelled status word overrides the paid-total phrase', () {
    final r = parseById(utility, fixtures, 'u05');
    expect(r.paymentStatus!.ruleId, 'status_word');
    expect(r.receiver!.billerId, 'demo_user05');
    expect(r.txnRef!.value, '0VDEMOU5');
  });

  test('top-up subscriber number is the biller id', () {
    expect(
      parseById(utility, fixtures, 'u02').receiver!.billerId,
      '9841000002',
    );
    expect(
      parseById(utility, fixtures, 'u03').receiver!.billerId,
      '9812345000',
    );
  });

  test('amount alone on the row after its label', () {
    final rows = rowsFromTxt(
      'NEA Online Payment\nGrand Total Rs\n836.65\nSC No: 009.15.082',
    );
    expect(utility.parse(rows, fixtureCtx).amountPaisa!.value, 83665);
  });

  test('a negative ADVANCE row is not the total', () {
    final r = parseById(utility, fixtures, 'u01');
    expect(r.amountPaisa!.value, 83665);
  });
}
