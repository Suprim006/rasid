import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';
import 'package:rasid/parse/bank_parser.dart';
import 'package:rasid/parse/parser.dart';
import 'package:rasid/parse/pipeline.dart';
import 'package:rasid/parse/retail_parser.dart';
import 'package:rasid/parse/utility_parser.dart';
import 'package:rasid/parse/wallet_parser.dart';

import '../../tool/fixture_loader.dart';

final _ctx = ParseContext(importedAtUtc: DateTime.utc(2026, 12, 13, 6));
final _owner = OwnerProfile.fromRaw(
  names: ['Kamal Demo Shrestha'],
  phones: ['9801234567'],
  walletIds: ['9801234567'],
  accountTails: ['4421'],
);

ParsePipeline pipeline([OwnerProfile? owner]) {
  final seed = (jsonDecode(
    File('assets/merchant_seed.json').readAsStringSync(),
  ) as Map).keys.cast<String>().toSet();
  return ParsePipeline(
    parsers: [
      UtilityParser(),
      WalletParser(),
      BankParser(),
      RetailParser(seed),
    ],
    owner: OwnerMatcher(owner ?? _owner),
    threshold: 0.85,
  );
}

OcrLine line(
  String t,
  double top, {
  double left = 0,
  OcrScript s = OcrScript.latin,
}) => OcrLine(t, Box(left, top, left + 200, top + 20), script: s);

void main() {
  final byId = {for (final f in loadFixtures()) f.id: f};

  test('a clean wallet receipt runs end to end to auto_accepted, out', () {
    final r = pipeline().runRows(
      byId['w01_esewa_fonepay_merchant']!.rows,
      _ctx,
    );
    expect(r.record.parserId, 'wallet');
    expect(r.decision.status, Status.autoAccepted);
    expect(r.decision.direction, Direction.outgoing);
  });

  test('nothing recognised falls back to the generic parser and review', () {
    final r = pipeline().runRows(byId['g01_hotel_note_with_total']!.rows, _ctx);
    expect(r.record.parserId, 'generic');
    expect(r.decision.status, Status.needsReview);
  });

  test('owner-match reasons reach the record and the decision', () {
    final r = pipeline().runRows(
      byId['b06_masked_name_only_receiver']!.rows,
      _ctx,
    );
    expect(r.decision.direction, Direction.incoming);
    expect(r.record.reasons, contains(Reason.weakOwnerMatch));
    expect(r.decision.reasons, contains(Reason.weakOwnerMatch));
    expect(r.decision.status, Status.needsReview);
  });

  test('without an owner profile the payment direction is unknown and it is reviewed', () {
    final r = pipeline(OwnerProfile.fromRaw())
        .runRows(byId['w01_esewa_fonepay_merchant']!.rows, _ctx);
    expect(r.decision.direction, Direction.unknown);
    expect(r.decision.reasons, contains(Reason.noOwnerProfile));
    expect(r.decision.status, Status.needsReview);
  });

  test("someone else's payment is not_mine and goes to review", () {
    final r = pipeline().runRows(byId['w14_someone_elses_payment']!.rows, _ctx);
    expect(
      [r.decision.direction, r.decision.status],
      [Direction.notMine, Status.needsReview],
    );
  });

  test('junk input never throws and always ends in a decision', () {
    final junk = [
      '',
      '\u0000',
      '9' * 40,
      'Total',
      'Total Rs',
      'Rs 99999999999999999999',
      '(((',
      '-',
      'Date: 2026-13-45',
      '\u0967\u0968\u0969',
      'Amount : -',
      'Grand Total\nGrand Total\nGrand Total',
      'Reference Code\nStatus\nAmount\nPaid By',
      'Transaction Date 99 Foo 2026',
      'Send Money\nAmount : 1,2,3,4.5.6',
      'x' * 5000,
    ];
    final p = pipeline();
    for (final j in junk) {
      final r = p.runRows(rowsFromTxt(j), _ctx);
      expect(r.decision.status, isNot(Status.autoAccepted), reason: 'junk: $j');
    }
  });

  group('Devanagari merge', () {
    test('no Devanagari result: Latin lines as they are', () {
      final lines = [line('Total', 0)];
      expect(
        ParsePipeline.mergeScripts(OcrResult(lines), null).map((l) => l.text),
        ['Total'],
      );
    });
    test(
      'good Latin line keeps its place, the Devanagari duplicate is dropped',
      () {
        final merged = ParsePipeline.mergeScripts(
          OcrResult([line('Rs 1,250.00', 0)]),
          OcrResult([
            line('\u0930\u0942 1,250.00', 0, s: OcrScript.devanagari),
          ]),
        );
        expect(merged.map((l) => l.text), ['Rs 1,250.00']);
      },
    );
    test('Latin noise over a Devanagari line is replaced by it', () {
      final merged = ParsePipeline.mergeScripts(
        OcrResult([
          line('\u093E\u093E \u0964\u0964', 0),
          line('Total Rs 100.00', 40),
        ]),
        OcrResult([
          line('\u0928\u0947\u092A\u093E\u0932', 0, s: OcrScript.devanagari),
        ]),
      );
      expect(
        merged.map((l) => l.text),
        unorderedEquals(['\u0928\u0947\u092A\u093E\u0932', 'Total Rs 100.00']),
      );
    });
    test('a Devanagari line with no Latin counterpart is added', () {
      final merged = ParsePipeline.mergeScripts(
        OcrResult([line('Total Rs 100.00', 0)]),
        OcrResult([
          line('\u0928\u0947\u092A\u093E\u0932', 60, s: OcrScript.devanagari),
        ]),
      );
      expect(merged.length, 2);
    });
    test(
      'OCR result to a utility record, header only readable in Devanagari',
      () {
        final r = pipeline().run(
          OcrResult([
            line('\u093E\u093E \u0964\u0964', 0),
            line('Transcation Date: Fri Nov. 20 2026 04:08 PM', 30),
            line('SC No: 009.15.082', 60),
            line('Total Paid Amount: Rs 836.65', 90),
          ]),
          OcrResult([
            line(
              '\u0928\u0947\u092A\u093E\u0932 \u0935\u093F\u0926\u094D\u092F\u0941\u0924 \u092A\u094D\u0930\u093E\u0927\u093F\u0915\u0930\u0923',
              0,
              s: OcrScript.devanagari,
            ),
          ]),
          _ctx,
        );
        expect(r.record.parserId, 'utility');
        expect(r.record.amountPaisa!.value, 83665);
        expect(r.record.merchantName!.value, 'Nepal Electricity Authority');
        expect(r.rows.length, 4);
      },
    );
  });
}
