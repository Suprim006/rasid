import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';

import '../../tool/eval_core.dart';

void main() {
  late List<EvalResult> results;

  setUpAll(() async {
    results = await runSyntheticEval();
    stdout.writeln(renderEvalTable(results));
  });

  test('fixture counts per source meet the EVAL_DESIGN minimums', () {
    int n(String s) => results.where((r) => r.fixture.source == s).length;
    expect(n('retail_receipt'), greaterThanOrEqualTo(8));
    expect(n('wallet_payment'), greaterThanOrEqualTo(10));
    expect(n('bank_transfer'), greaterThanOrEqualTo(4));
    expect(n('utility_bill'), greaterThanOrEqualTo(6));
    expect(n('generic'), greaterThanOrEqualTo(3));
    expect(results.length, greaterThanOrEqualTo(31));
  });

  test('no fixture is wrong and confident', () {
    final bad = results
        .where((r) => r.wrongConfident)
        .map((r) => '${r.fixture.id}: ${r.mismatches}')
        .toList();
    expect(bad, isEmpty);
  });

  test('every fixture ends in the status its expected.json says, via the parser it names', () {
    for (final r in results) {
      final e = r.fixture.expected;
      expect(r.decision.status.key, e['expect_status'], reason: r.fixture.id);
      expect(r.record.parserId, e['parser_id'], reason: r.fixture.id);
      expect(r.record.sourceType.key, e['source_type'], reason: r.fixture.id);
      final got = r.decision.reasons.map((x) => x.code).toSet();
      for (final want
          in (e['must_have_reasons'] as List? ?? []).cast<String>()) {
        expect(
          got,
          contains(want),
          reason: '${r.fixture.id} must have reason $want',
        );
      }
    }
  });

  test('every auto-accepted fixture has every scored field right', () {
    for (final r in results.where(
      (r) => r.decision.status == Status.autoAccepted,
    )) {
      expect(r.mismatches, isEmpty, reason: r.fixture.id);
    }
  });

  test(
    'robustness cases (EVAL_DESIGN b) each reach their expected outcome',
    () {
      EvalResult f(String prefix) =>
          results.firstWhere((r) => r.fixture.id.startsWith(prefix));
      expect(
        f('r09').decision.reasons.map((x) => x.code),
        contains('ocr_digit_fix'),
      );
      expect(f('r09').decision.status, Status.autoAccepted);
      expect(f('w17').decision.status, Status.needsReview);
      for (final id in ['r02', 'r19', 'r20']) {
        expect(f(id).record.amountPaisa!.value, 15000000, reason: id);
      }
      expect(
        f('r15').decision.reasons.map((x) => x.code),
        contains('odd_grouping'),
      );
      expect(f('r03').record.amountPaisa!.value, 125000);
      expect(f('r03').record.bsDateText, '2083-08-28');
      expect(
        f('r17').decision.reasons.map((x) => x.code),
        contains('bs_out_of_range'),
      );
      expect(f('r07').decision.status, Status.autoAccepted);
      expect(f('r08').decision.status, Status.needsReview);
      expect(f('w15').decision.status, Status.duplicate);
      expect(f('w16').decision.status, Status.needsReview);
      expect(f('w11').decision.status, Status.failedPayment);
      expect(f('b05').decision.status, Status.failedPayment);
      expect(f('w12').decision.status, Status.needsReview);
      expect(f('w13').decision.status, Status.needsReview);
      expect(f('w18').record.isRefund, isTrue);
      expect(f('r14').record.isRefund, isTrue);
      expect(f('u01').record.amountPaisa!.value, 83665);
      expect(f('u07').decision.status, Status.needsReview);
      expect(f('r12').decision.reasons.map((x) => x.code), contains('non_npr'));
      expect(f('w09').record.amountPaisa!.value, 101000);
      expect(f('w14').decision.direction, Direction.notMine);
      expect(f('r10').decision.status, Status.needsReview);
      expect(f('r11').decision.status, Status.autoAccepted);
    },
  );

  test('duplicates: the same-reference screenshot is caught, the near one is only flagged, nothing else is', () {
    final d = duplicateTally(results);
    expect(d.refCaught, d.refTotal);
    expect(d.nearCaught, d.nearTotal);
    expect(d.refTotal, greaterThanOrEqualTo(1));
    expect(d.nearTotal, greaterThanOrEqualTo(1));
    expect(d.falseDuplicates, 0);
  });

  test('the table carries the honest header and no accuracy claim', () {
    final t = renderEvalTable(results);
    expect(t, startsWith('SYNTHETIC PIPELINE CHECK - NOT ACCURACY'));
    expect(t.toLowerCase(), isNot(contains('accuracy:')));
    expect(t, contains('wrong_conf'));
    expect(t, contains('wwc_rate'));
  });
}
