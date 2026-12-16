import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';
import 'package:rasid/parse/bank_parser.dart';
import 'package:rasid/parse/parser.dart';
import 'package:rasid/parse/pipeline.dart';
import 'package:rasid/parse/retail_parser.dart';
import 'package:rasid/parse/rows.dart';
import 'package:rasid/parse/utility_parser.dart';
import 'package:rasid/parse/wallet_parser.dart';

import '../../tool/fixture_loader.dart';

/// Bank-app QR payment confirmation: a two-column table that ML Kit returns as one block per
/// cell, labels first and values second, with wrapped values and a vertically centred label.
/// The fixture carries the ML Kit box geometry of a real screenshot with invented values.
final _ctx = ParseContext(importedAtUtc: DateTime.utc(2026, 12, 13, 6));
final _owner = OwnerProfile.fromRaw(
  names: ['Kamal Demo Shrestha'],
  phones: ['9801234567'],
  walletIds: ['9801234567'],
  accountTails: ['4421'],
);

ParsePipeline _pipeline() => ParsePipeline(
  parsers: [UtilityParser(), WalletParser(), BankParser(), RetailParser({})],
  owner: OwnerMatcher(_owner),
  threshold: 0.85,
);

List<OcrLine> _base() => ocrLinesFromBoxJson(
  jsonDecode(File('test/fixtures/boxes/bank_qr_bakery.json').readAsStringSync())
      as Map<String, dynamic>,
);

OcrLine _swap(OcrLine l, String from, String to) => l.text == from
    ? OcrLine(to, l.box, confidence: l.confidence, script: l.script)
    : l;

PipelineResult _run(List<OcrLine> lines, {List<OcrLine>? devanagari}) =>
    _pipeline().run(
      OcrResult(lines),
      devanagari == null ? null : OcrResult(devanagari, engine: 'dev'),
      _ctx,
    );

void main() {
  test('row builder pairs each label with its wrapped value by geometry', () {
    final json = jsonDecode(
      File('test/fixtures/boxes/bank_qr_bakery.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final rows = RowBuilder.build(ocrLinesFromBoxJson(json));
    expect(
      rows.map((r) => r.text).toList(),
      (json['expected_rows'] as List).cast<String>(),
    );
  });

  test('line order from OCR does not matter (labels first, values first, shuffled)', () {
    final lines = _base();
    final expected = RowBuilder.build(lines).map((r) => r.text).toList();
    final shuffled = [...lines]..shuffle(Random(7));
    for (final order in [lines.reversed.toList(), shuffled]) {
      expect(RowBuilder.build(order).map((r) => r.text).toList(), expected);
    }
  });

  test('the stored text view shows Label: value, one line per table row', () {
    final text = readableText(RowBuilder.build(_base())).split('\n');
    expect(text, contains('Reference Code: 123456789'));
    expect(text, contains('Date/Time: 12 Dec 2026,06:40 PM'));
    expect(
      text,
      contains('Amount In Words (NPR): Two Hundred Forty Five Rupees Only'),
    );
    expect(text, contains('Transaction Success'));
    expect(
      text.indexOf('Transaction Success'),
      lessThan(text.indexOf('Reference Code: 123456789')),
    );
  });

  test('a paired row remembers its label and value for display', () {
    final rows = RowBuilder.build(_base());
    final date = rows.singleWhere((r) => r.text.startsWith('Date/Time'));
    expect([date.label, date.value], ['Date/Time', '12 Dec 2026,06:40 PM']);
    expect(rows.firstWhere((r) => r.text == 'X').label, isNull);
  });

  test(
    'the QR confirmation is read as a payment, not by the generic parser',
    () {
      final r = _run(_base());
      expect(r.record.parserId, 'wallet');
      expect(r.record.sourceType, SourceType.walletPayment);
      expect(r.record.reasons, isNot(contains(Reason.genericParser)));
    },
  );

  test('amount, status, reference, date, merchant and remarks', () {
    final r = _run(_base()).record;
    expect(r.amountPaisa!.value, 24500);
    expect(r.currency, 'NPR');
    expect(r.paymentStatus!.value, PaymentStatus.success);
    expect(r.txnRef!.value, '123456789');
    // 12 Dec 2026 06:40 PM Nepal time
    expect(r.occurredAt!.value, DateTime.utc(2026, 12, 12, 12, 55));
    expect(r.dateSource, DateSource.parsedAd);
    expect(r.merchantName!.value, 'Demo Bakery House');
    expect(r.note, 'bakery');
  });

  test('direction: Initiator is the owner phone, Dear <name> and the account tail help', () {
    final out = _run(_base());
    expect(out.decision.direction, Direction.outgoing);
    expect(out.record.sender!.phone, '9801234567');
    expect(out.record.sender!.name, 'Kamal');
    expect(out.record.sender!.accountTail, '421');
    expect(out.record.statedDirection, Direction.outgoing);
  });

  test('the owner is recognised from "Dear <name>" and the tail when the phone is absent', () {
    final lines = [
      for (final l in _base())
        if (l.text != 'Initiator' && l.text != '9801234567') l,
    ];
    final owner = OwnerProfile.fromRaw(names: ['Kamal'], accountTails: ['421']);
    final r = ParsePipeline(
      parsers: [WalletParser(), BankParser()],
      owner: OwnerMatcher(owner),
      threshold: 0.85,
    ).run(OcrResult(lines), null, _ctx);
    expect(r.decision.direction, Direction.outgoing);
    expect(r.record.sender!.accountTail, '421');
  });

  test('a clean confirmation is auto-accepted', () {
    final r = _run(_base());
    expect(r.decision.reasons, isEmpty);
    expect(r.decision.status, Status.autoAccepted);
  });

  test('amount in words that disagrees with the number goes to review', () {
    final lines = [for (final l in _base()) _swap(l, 'Forty Five', 'Fifty')];
    final r = _run(lines);
    expect(r.record.amountPaisa!.value, 24500);
    expect(r.decision.reasons, contains(Reason.amountWordsMismatch));
    expect(r.decision.status, Status.needsReview);
  });

  test('amount in words that agrees is a passing cross-check', () {
    expect(_run(_base()).record.crossChecks['words'], isTrue);
  });

  test('unreadable words are no check at all, not a failure', () {
    final lines = [
      for (final l in _base()) _swap(l, 'Forty Five', 'F0rty F1ve'),
    ];
    final r = _run(lines);
    expect(r.record.crossChecks['words'], isNull);
    expect(r.decision.reasons, isNot(contains(Reason.amountWordsMismatch)));
  });

  test('the header sentence must agree with the table amount', () {
    final lines = [
      for (final l in _base())
        _swap(
          l,
          'Dear Kamal, your payment of NPR 245.00 with',
          'Dear Kamal, your payment of NPR 345.00 with',
        ),
    ];
    final r = _run(lines);
    expect(r.decision.reasons, contains(Reason.amountTie));
    expect(r.decision.status, Status.needsReview);
  });

  test(
    'merchant is the Qr Merchant Name, else the last Payment Attribute segment',
    () {
      final noMerchantRow = [
        for (final l in _base())
          if (l.text != 'Qr Merchant Name' && l.box.top != 2373) l,
      ];
      final r = _run(noMerchantRow).record;
      expect(r.merchantName!.value, 'Demo Bakery House');
      final renamed = [
        for (final l in _base())
          l.box.top == 2373 ? _swap(l, 'Demo Bakery House', 'Other Name') : l,
      ];
      expect(_run(renamed).record.merchantName!.value, 'Other Name');
    },
  );

  test(
    'account tail with a letter O for zero (O12###421) is read as 012###421',
    () {
      final r = _run(_base()).record;
      expect(r.sender!.accountTail, '421');
      final lowercase = [
        for (final l in _base())
          _swap(l, 'O12###421 is successful.', 'o12###421 is successful.'),
      ];
      expect(_run(lowercase).record.sender!.accountTail, '421');
    },
  );

  test(
    'Devanagari digits in a Latin context never replace a Latin ASCII line',
    () {
      final dev = [
        OcrLine(
          'charge \u0966.\u0966\u0966 for ab12CDef34 from account',
          _base().firstWhere((l) => l.text.startsWith('charge')).box,
          script: OcrScript.devanagari,
        ),
        OcrLine(
          '\u0966\u0967\u0968###421 is successful.',
          _base().firstWhere((l) => l.text.startsWith('O12')).box,
          script: OcrScript.devanagari,
        ),
      ];
      final both = _run(_base(), devanagari: dev);
      expect(both.rows.any((r) => r.text.contains('\u0966')), isFalse);
      expect(both.record.feePaisa, 0);
      expect(both.record.amountPaisa!.value, 24500);
    },
  );

  test('a line only the Devanagari pass saw still gives ASCII digits', () {
    final lines = [
      for (final l in _base())
        if (!l.text.startsWith('charge')) l,
    ];
    final dev = [
      OcrLine(
        'charge \u0966.\u0966\u0966 for ab12CDef34 from account',
        _base().firstWhere((l) => l.text.startsWith('charge')).box,
        script: OcrScript.devanagari,
      ),
    ];
    final r = _run(lines, devanagari: dev);
    expect(r.rows.any((x) => x.text.contains('charge 0.00 for')), isTrue);
    expect(r.record.feePaisa, 0);
  });

  test(
    'the same table with plain row-wise line order and no wrapping still reads',
    () {
      final lines = <OcrLine>[];
      var y = 0.0;
      for (final (label, value) in [
        ('Reference Code', '123456789'),
        ('Date/Time', '12 Dec 2026,06:40 PM'),
        ('Amount (NPR)', '245.00'),
        ('Initiator', '9801234567'),
        ('Qr Merchant Name', 'Demo Bakery House'),
        ('Remarks', 'khaja'),
        ('Status', 'SUCCESS'),
      ]) {
        lines
          ..add(OcrLine(label, Box(160, y, 520, y + 34)))
          ..add(OcrLine(value, Box(600, y + 2, 1000, y + 36)));
        y += 100;
      }
      final r = _run(lines).record;
      expect(r.parserId, 'wallet');
      expect(r.amountPaisa!.value, 24500);
      expect(r.note, 'khaja');
      expect(r.merchantName!.value, 'Demo Bakery House');
    },
  );

  test('a three-column items table is not treated as label/value pairs', () {
    final lines = <OcrLine>[];
    for (var i = 0; i < 4; i++) {
      final y = 100.0 + i * 50;
      lines
        ..add(OcrLine('Item $i', Box(20, y, 200, y + 24)))
        ..add(OcrLine('${i + 1}', Box(300, y, 330, y + 24)))
        ..add(OcrLine('${(i + 1) * 100}.00', Box(500, y, 620, y + 24)));
    }
    expect(
      RowBuilder.build(lines).map((r) => r.text).first,
      'Item 0  1  100.00',
    );
  });
}
