import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';
import 'package:rasid/parse/bank_parser.dart';
import 'package:rasid/parse/kit.dart';
import 'package:rasid/parse/normalise.dart';
import 'package:rasid/parse/parser.dart';
import 'package:rasid/parse/pipeline.dart';
import 'package:rasid/parse/retail_parser.dart';
import 'package:rasid/parse/rows.dart';
import 'package:rasid/parse/utility_parser.dart';
import 'package:rasid/parse/wallet_parser.dart';

final _ctx = ParseContext(importedAtUtc: DateTime.utc(2026, 12, 13, 6));
final _owner = OwnerProfile.fromRaw(
  names: ['Kamal Demo Shrestha'],
  phones: ['9801234567'],
  walletIds: ['9801234567'],
  accountTails: ['4421'],
);

PipelineResult run(String text, {OwnerProfile? owner}) {
  final seed = (jsonDecode(
    File('assets/merchant_seed.json').readAsStringSync(),
  ) as Map).keys.cast<String>().toSet();
  final pipeline = ParsePipeline(
    parsers: [
      UtilityParser(),
      WalletParser(),
      BankParser(),
      RetailParser(seed),
    ],
    owner: OwnerMatcher(owner ?? _owner),
    threshold: 0.85,
  );
  final raw = [
    for (final (i, l) in text.trim().split('\n').indexed) Row(i, l.trim()),
  ];
  return pipeline.runRows(Normaliser.rows(raw), _ctx);
}

Set<Reason> reasonsOf(PipelineResult r) => r.decision.reasons.toSet();

const _head = '''Bhat-Bhateni Super Market
Tax Invoice
PAN : 300000001
Bill No : 12345
Date : 2026-12-10''';

String wallet({
  String amount = '1000.00',
  String status = 'COMPLETE',
  String remarks = 'lunch',
  String total = '1000.00',
}) =>
    '''Fonepay Payment
PAYMENT RECEIPT
Reference Code : 0VDEMO1
Date : 2026-12-10 06:17 PM NPT
Amount : $amount
Channel : App
Status : $status
Merchant Name : Demo Cafe Pokhara
Initiator : 9801234567
Description : Fonepay QR payment
Remarks : $remarks
Payment Method : eSewa Wallet
Paid By : 9801234567
Total Calculated Amount : $total''';

void main() {
  group('R1-01 refund markers', () {
    test('a "not refunded" footer leaves a purchase a purchase', () {
      final r = run('''$_head
Sub Total : 1,000.00
VAT 13% : 130.00
Grand Total : 1,130.00
Goods once sold are not refunded''');
      expect(r.record.isRefund, isFalse);
      expect(r.record.amountPaisa?.value, 113000);
      expect(r.decision.status, Status.autoAccepted);
    });

    test('other footers that mention refunds are not markers', () {
      for (final footer in [
        'No refund after 7 days',
        'Non-refundable items cannot be returned',
        'Refund within 7 days with this bill',
      ]) {
        final r = run('$_head\nGrand Total : 1,130.00\n$footer');
        expect(r.record.isRefund, isFalse, reason: footer);
      }
    });

    test('a title, a status or a refund amount label marks a refund', () {
      expect(
        run('$_head\nCREDIT NOTE\nGrand Total : 565.00').record.isRefund,
        isTrue,
      );
      expect(
        run('$_head\nSales Return\nGrand Total : 565.00').record.isRefund,
        isTrue,
      );
      expect(run(wallet(status: 'Refunded')).record.isRefund, isTrue);
      expect(run('$_head\nRefund Amount : 565.00').record.isRefund, isTrue);
    });

    test('a refund is never auto-accepted', () {
      final r = run('$_head\nCREDIT NOTE\nGrand Total : 565.00');
      expect(r.decision.status, Status.needsReview);
      expect(reasonsOf(r), contains(Reason.refund));
    });
  });

  group('R1-02 remarks never set the amount', () {
    test('"total amount 9,999,999.00" in Remarks is ignored', () {
      final r = run(wallet(remarks: 'total amount 9,999,999.00'));
      expect(r.record.amountPaisa?.value, 100000);
    });

    test('a labelled amount far from the paid amount goes to review', () {
      final r = run('''Fonepay Payment
PAYMENT RECEIPT
Reference Code : 0VDEMO1
Date : 2026-12-10 06:17 PM NPT
Total Amount : 9,999,999.00
Amount : 1000.00
Status : COMPLETE
Merchant Name : Demo Cafe Pokhara
Initiator : 9801234567''');
      expect(r.decision.status, Status.needsReview);
      expect(reasonsOf(r), contains(Reason.amountTie));
    });
  });

  group('R1-03 negated status words are never success', () {
    for (final s in [
      'Not Successful',
      'Payment not completed',
      'not complete',
      'Unsuccessful',
      'Not done',
      'Unpaid',
      '\u0905\u0938\u092B\u0932',
      '\u092D\u0941\u0915\u094D\u0924\u093E\u0928\u0940 \u092D\u090F\u0928',
    ]) {
      test('Status : $s', () {
        final r = run(wallet(status: s));
        expect(r.record.paymentStatus?.value, isNot(PaymentStatus.success));
        expect(r.decision.status, isNot(Status.autoAccepted));
      });
    }

    test('"not successful" is failed', () {
      expect(classifyStatus('Not Successful'), PaymentStatus.failed);
      expect(classifyStatus('Payment not completed'), PaymentStatus.failed);
    });

    test('a negated success sentence is not a status phrase', () {
      final rows = Normaliser.rows([
        Row(0, 'Payment was not successfully processed'),
      ]);
      expect(findStatus(rows), isNull);
    });
  });

  group('R1-04 a refund reduces spending once', () {
    test('a negative printed total becomes a positive refund', () {
      final r = run('$_head\nCREDIT NOTE\nGrand Total : -500.00');
      expect(r.record.isRefund, isTrue);
      expect(r.record.amountPaisa?.value, 50000);
      expect(r.decision.status, Status.needsReview);
    });

    test('a negative total with no marker is a refund held for review', () {
      final r = run('$_head\nGrand Total : -500.00');
      expect(r.record.isRefund, isTrue);
      expect(r.record.amountPaisa?.value, 50000);
      expect(r.decision.status, Status.needsReview);
    });
  });

  group('R1-05 no owner profile', () {
    test('received money is not auto-accepted as spending', () {
      final r = run('''eSewa
Transaction Successful
Transaction ID : 0ABCD12345
Date : 2026-12-10 06:17 PM
Amount : Rs 5,000.00
Status : Complete
From : Ram Thapa (9841111111)
To : Kamal Demo Shrestha (9801234567)''', owner: const OwnerProfile());
      expect(r.decision.direction, Direction.unknown);
      expect(r.decision.status, Status.needsReview);
    });

    test('an explicit Debit wording is kept but still reviewed', () {
      final r = run('''Fund Transfer
Transaction Date 27-Jul-2026,08:05 AM
Transaction ID V5DEMOBK02
Feature Name Fonepay IBFT Via Account Number
Beneficary Bank Name DEMO BANK LTD
Beneficary Name Ram Sample Thapa
Transaction Amount 10,000.00
Transaction Type Debit
Status Success''', owner: const OwnerProfile());
      expect(r.decision.direction, Direction.outgoing);
      expect(r.decision.status, Status.needsReview);
      expect(reasonsOf(r), contains(Reason.noOwnerProfile));
    });
  });

  group('R1-06 / R1-07 the amount is read, not guessed', () {
    test('"Grand Total (Rounded)" is the total, not a guess', () {
      final r = run('''$_head
Sub Total : 1,000.00
VAT 13% : 130.00
Grand Total (Rounded) : 1,130.00''');
      expect(r.record.amountPaisa?.value, 113000);
      expect(reasonsOf(r), isNot(contains(Reason.amountGuessed)));
      expect(r.decision.status, Status.autoAccepted);
    });

    test('a "Round Off" row is still skipped', () {
      final r = run('''$_head
Sub Total : 1,000.00
VAT 13% : 130.00
Round Off : -0.50
Net Payable : 1,129.50''');
      expect(r.record.amountPaisa?.value, 112950);
    });

    test(
      'a guessed amount is always reviewed, even with a big loyalty balance',
      () {
        final r = run('''$_head
Loyalty points balance : 99,999.00
Amount due 1,130.00''');
        expect(reasonsOf(r), contains(Reason.amountGuessed));
        expect(r.decision.status, Status.needsReview);
      },
    );

    test(
      'items larger than the total (no subtotal) lower confidence into review',
      () {
        final r = run('''$_head
Rice 25kg 5,000.00
Total : 500.00''');
        expect(reasonsOf(r), contains(Reason.itemsMismatch));
        expect(r.decision.status, Status.needsReview);
      },
    );

    test('items below the total (VAT on top, no subtotal) are fine', () {
      final r = run('''$_head
Rice 25kg 1,000.00
Total : 1,130.00''');
      expect(reasonsOf(r), isNot(contains(Reason.itemsMismatch)));
    });
  });

  group('R2-06 an invoice that says what is still to be paid is not proof of payment', () {
    String invoice(String totalLine) =>
        '''WorldLink Communications Ltd. DEMO COPY
TAX INVOICE
Invoice No.: 647191
Date: 01-DEC-26 07:56:59
Username: demo_user01
Internet 100Mbps/1mth  4,500.00
Total 4,500.00
VAT 13%  585.00
$totalLine
In Words : Five Thousand Eighty-five Only''';

    for (final line in [
      'Amount to be paid 5,085.00',
      'Unpaid amount 5,085.00',
      'Amount not paid 5,085.00',
    ]) {
      test(line, () {
        final r = run(invoice(line));
        expect(reasonsOf(r), contains(Reason.billNotPayment));
        expect(r.decision.status, Status.needsReview);
      });
    }

    test('"Amount Paid" is still proof of payment', () {
      final r = run(invoice('Amount Paid 5,085.00'));
      expect(reasonsOf(r), isNot(contains(Reason.billNotPayment)));
    });
  });
}
