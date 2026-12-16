import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/decision.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/reasons.dart';

import '../support/records.dart';

Decision d(
  ParsedRecord r, {
  Direction dir = Direction.outgoing,
  bool dup = false,
  double t = 0.85,
}) => decide(r, direction: dir, threshold: t, possibleDuplicate: dup);

void main() {
  test('a clean record is auto-accepted at the lowest required confidence', () {
    final x = d(rec());
    expect(x.status, Status.autoAccepted);
    expect(x.confidence, 0.95);
    expect(x.direction, Direction.outgoing);
    expect(x.reasons, isEmpty);
  });

  test('confidence = min(required) x cross-check factors (fail 0.6, absent 1.0, pass 1.0)', () {
    expect(d(rec(checks: {'a': true, 'b': null})).confidence, 0.95);
    final failed = d(rec(checks: {'a': false}));
    expect(failed.confidence, closeTo(0.57, 1e-9));
    expect(failed.status, Status.needsReview);
    expect(
      d(rec(checks: {'a': false, 'b': false})).confidence,
      closeTo(0.342, 1e-9),
    );
    expect(d(rec(amount: const Field(10000, 0.8, 'a'))).confidence, 0.8);
  });

  test('threshold edge: equal passes, just below goes to review', () {
    expect(
      d(rec(amount: const Field(10000, 0.85, 'a'))).status,
      Status.autoAccepted,
    );
    expect(
      d(rec(amount: const Field(10000, 0.849, 'a'))).status,
      Status.needsReview,
    );
    expect(d(rec(), t: 0.96).status, Status.needsReview);
  });

  test('each review-trigger reason forces review even at full confidence', () {
    for (final r in [
      Reason.ambiguousDate,
      Reason.dateFromImage,
      Reason.dateFromImport,
      Reason.oddGrouping,
      Reason.billNotPayment,
      Reason.genericParser,
      Reason.bsOutOfRange,
      Reason.weakOwnerMatch,
      Reason.amountTie,
    ]) {
      final x = d(rec(reasons: [r]));
      expect(x.status, Status.needsReview, reason: r.code);
      expect(x.reasons, contains(r));
    }
  });

  test('informational reasons do not force review', () {
    for (final r in [Reason.ocrDigitFix, Reason.feeIncluded]) {
      expect(d(rec(reasons: [r])).status, Status.autoAccepted, reason: r.code);
    }
  });

  test('an amount over Rs 1,00,000 needs a passing numeric cross-check', () {
    const big = Field(10000001, 0.95, 'a');
    final unchecked = d(rec(amount: big));
    expect(unchecked.status, Status.needsReview);
    expect(unchecked.reasons, contains(Reason.largeUnchecked));
    expect(
      d(rec(amount: big, checks: {'status_word': true, 'txn_ref': true}))
          .status,
      Status.needsReview,
      reason: 'a status word or a reference does not vouch for the amount',
    );
    expect(
      d(rec(amount: big, checks: {'sum': true, 'vat': null})).status,
      Status.autoAccepted,
    );
    expect(
      d(rec(amount: const Field(10000000, 0.95, 'a'))).status,
      Status.autoAccepted,
      reason: 'exactly Rs 1,00,000 is not over',
    );
  });

  test(
    'a refund, a guessed amount and a missing profile always go to review',
    () {
      for (final r in [
        Reason.refund,
        Reason.amountGuessed,
        Reason.noOwnerProfile,
      ]) {
        expect(d(rec(reasons: [r])).status, Status.needsReview, reason: r.code);
      }
    },
  );

  test(
    'missing required fields go to review with a reason and zero confidence',
    () {
      var x = d(rec(amount: null));
      expect([x.status, x.confidence], [Status.needsReview, 0.0]);
      expect(x.reasons, contains(Reason.missingAmount));
      expect(d(rec(status: null)).reasons, contains(Reason.missingStatus));
      expect(d(rec(ref: null)).reasons, contains(Reason.missingRef));
      expect(
        d(rec(receiver: null)).reasons,
        contains(Reason.missingCounterparty),
      );
      expect(
        d(rec(source: SourceType.retailReceipt, merchant: null)).reasons,
        contains(Reason.missingMerchant),
      );
      expect(
        d(rec(source: SourceType.utilityBill, merchant: null)).status,
        Status.needsReview,
      );
      x = d(rec(source: SourceType.retailReceipt));
      expect(x.status, Status.autoAccepted);
    },
  );

  test('which side must exist depends on direction', () {
    final onlySender = rec(
      receiver: null,
      sender: const PartyRef(name: 'Demo Sender'),
    );
    expect(d(onlySender, dir: Direction.incoming).status, Status.autoAccepted);
    expect(
      d(onlySender, dir: Direction.outgoing).reasons,
      contains(Reason.missingCounterparty),
    );
    expect(
      d(rec(merchant: const Field('Demo Shop', 0.9, 'm'), receiver: null))
          .status,
      Status.autoAccepted,
    );
  });

  test('pending and unknown payment status', () {
    var x = d(rec(status: const Field(PaymentStatus.pending, 0.95, 's')));
    expect(
      [x.status, x.reasons],
      [Status.needsReview, contains(Reason.statusPending)],
    );
    x = d(rec(status: const Field(PaymentStatus.unknown, 0.95, 's')));
    expect(
      [x.status, x.reasons],
      [Status.needsReview, contains(Reason.statusUnknown)],
    );
  });

  test('failed payment is stored as failed_payment, not queued for review', () {
    final x = d(
      rec(
        status: const Field(PaymentStatus.failed, 0.95, 's'),
        reasons: [Reason.genericParser],
      ),
    );
    expect(x.status, Status.failedPayment);
    expect(
      d(
        rec(status: const Field(PaymentStatus.failed, 0.3, 's')),
        dir: Direction.notMine,
      ).status,
      Status.failedPayment,
    );
  });

  test('direction: not_mine and unknown need review, the rest do not', () {
    expect(d(rec(), dir: Direction.notMine).reasons, contains(Reason.notMine));
    expect(
      d(rec(), dir: Direction.unknown).reasons,
      contains(Reason.directionUnknown),
    );
    for (final dir in [
      Direction.outgoing,
      Direction.incoming,
      Direction.selfTransfer,
    ]) {
      expect(
        d(
          rec(sender: const PartyRef(name: 'x')),
          dir: dir,
        ).status,
        Status.autoAccepted,
        reason: dir.key,
      );
    }
  });

  test('non-NPR currency and negative total', () {
    final usd = d(rec(currency: 'USD'));
    expect(
      [usd.status, usd.reasons],
      [Status.needsReview, contains(Reason.nonNpr)],
    );
    final neg = d(rec(amount: const Field(-500, 0.95, 'a')));
    expect(
      [neg.status, neg.reasons],
      [Status.needsReview, contains(Reason.negativeTotal)],
    );
  });

  test('possible duplicate is a review trigger', () {
    final x = d(rec(), dup: true);
    expect(
      [x.status, x.reasons],
      [Status.needsReview, contains(Reason.possibleDuplicate)],
    );
  });

  test('reasons are not repeated and the parser reasons are kept in order', () {
    final x = d(
      rec(amount: null, reasons: [Reason.refund, Reason.missingAmount]),
    );
    expect(x.reasons.where((r) => r == Reason.missingAmount).length, 1);
    expect(x.reasons.first, Reason.refund);
  });

  test('generic and manual need only an amount and a date', () {
    expect(
      d(rec(source: SourceType.generic, reasons: [Reason.genericParser]))
          .status,
      Status.needsReview,
    );
    expect(d(rec(source: SourceType.manual)).status, Status.autoAccepted);
  });
}
