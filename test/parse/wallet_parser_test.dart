import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/parse/bank_parser.dart';
import 'package:rasid/parse/detector.dart';
import 'package:rasid/parse/retail_parser.dart';
import 'package:rasid/parse/utility_parser.dart';
import 'package:rasid/parse/wallet_parser.dart';

import '../../tool/fixture_loader.dart';
import '../support/parser_checks.dart';

void main() {
  final seed = (jsonDecode(
    File('assets/merchant_seed.json').readAsStringSync(),
  ) as Map).keys.cast<String>().toSet();
  final wallet = WalletParser();
  final all = [UtilityParser(), wallet, BankParser(), RetailParser(seed)];
  final fixtures = loadFixtures('wallet_payment');

  test(
    'at least 10 wallet fixtures including fee, failed, pending, received',
    () {
      expect(fixtures.length, greaterThanOrEqualTo(10));
      for (final f in fixtures) {
        expect(f.header, contains('SYNTHETIC'), reason: f.id);
      }
    },
  );

  checkFixtures(wallet, all, fixtures);

  test('retail receipts are not claimed by the wallet or bank parsers', () {
    for (final f in loadFixtures('retail_receipt')) {
      expect(SourceDetector(all).pick(f.rows)?.id, 'retail', reason: f.id);
    }
  });

  test('fee case: Total Amount wins and the fee reconciles', () {
    final r = parseById(wallet, fixtures, 'w09');
    expect(r.amountPaisa!.value, 101000);
    expect(r.amountPaisa!.ruleId, 'amount_keyword_priority1');
    expect(r.feePaisa, 1000);
    expect(r.crossChecks['fee'], isTrue);
  });

  test('amount and status on one row, date and time on two rows', () {
    final r = parseById(wallet, fixtures, 'w06');
    expect(r.amountPaisa!.value, 200000);
    expect(statusOf(r), PaymentStatus.success);
    expect(r.occurredAt!.value, DateTime.utc(2026, 1, 14, 4, 32));
  });

  test('IME alert: status comes from the sentence at phrase confidence', () {
    final r = parseById(wallet, fixtures, 'w07');
    expect(statusOf(r), PaymentStatus.success);
    expect(r.paymentStatus!.ruleId, 'status_phrase');
    expect(r.statedDirection, Direction.outgoing);
    expect(r.receiver!.name, 'Binod');
  });

  test('sent vs received: parties are kept on the right side', () {
    final sent = parseById(wallet, fixtures, 'w02');
    expect(sent.sender!.phone, '9801234567');
    expect(sent.sender!.name, 'Kamal Demo Shrestha');
    expect(sent.receiver!.name, 'Sita Invented Gurung');
    expect(sent.receiver!.walletId, '9807654321');
    final got = parseById(wallet, fixtures, 'w10');
    expect(got.receiver!.name, 'Kamal Demo Shrestha');
    expect(got.sender!.name, 'Sita Invented Gurung');
    expect(got.sender!.phone, '9807654321');
  });

  test('Khalti Name(phone) splits into name and phone', () {
    final r = parseById(wallet, fixtures, 'w05');
    expect(r.sender!.name, 'Kamal Demo Shrestha');
    expect(r.sender!.phone, '9801234567');
    expect(r.receiver!.phone, '9812300045');
  });

  test('bank-app receipts: account tail from a masked account', () {
    final r = parseById(wallet, fixtures, 'w03');
    expect(r.sender!.accountTail, '4421');
    expect(r.merchantName!.value, 'Demo Bakery Thamel');
    expect(r.statedDirection, Direction.outgoing);
    expect(parseById(wallet, fixtures, 'w04').receiver!.accountTail, '0055');
  });

  test('failed, pending and unknown statuses are never read as success', () {
    expect(statusOf(parseById(wallet, fixtures, 'w11')), PaymentStatus.failed);
    expect(statusOf(parseById(wallet, fixtures, 'w12')), PaymentStatus.pending);
    expect(statusOf(parseById(wallet, fixtures, 'w13')), PaymentStatus.unknown);
  });

  test('a repaired amount without a numeric cross-check loses confidence', () {
    final r = parseById(wallet, fixtures, 'w17');
    expect(r.amountPaisa!.value, 150000);
    expect(r.amountPaisa!.confidence, closeTo(0.68, 1e-9));
  });

  test('two screenshots of one payment share the reference', () {
    expect(
      parseById(wallet, fixtures, 'w15').txnRef!.value,
      parseById(wallet, fixtures, 'w01').txnRef!.value,
    );
  });

  test('refund wording sets isRefund', () {
    expect(parseById(wallet, fixtures, 'w18').isRefund, isTrue);
    expect(parseById(wallet, fixtures, 'w01').isRefund, isFalse);
  });

  test('a missing reference is a failed check, not an invented value', () {
    final rows = rowsFromTxt(
      'Send Money\nPAYMENT RECEIPT\nAmount : 100.00\nStatus : COMPLETE\nPaid By : 9801234567',
    );
    final r = wallet.parse(rows, fixtureCtx);
    expect(r.txnRef, isNull);
    expect(r.crossChecks['txn_ref'], isFalse);
  });

  test('parse never throws on empty or junk input', () {
    expect(() => wallet.parse(const [], fixtureCtx), returnsNormally);
    expect(
      () => wallet.parse(rowsFromTxt('???\n\u0905\u0906'), fixtureCtx),
      returnsNormally,
    );
  });
}
