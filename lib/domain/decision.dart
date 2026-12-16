import '../parse/confidence.dart';
import 'enums.dart';
import 'models.dart';
import 'reasons.dart';

const _reviewReasons = {
  Reason.ambiguousDate,
  Reason.dateFromImage,
  Reason.dateFromImport,
  Reason.oddGrouping,
  Reason.billNotPayment,
  Reason.genericParser,
  Reason.bsOutOfRange,
  Reason.weakOwnerMatch,
  Reason.amountTie,
  Reason.statusPending,
  Reason.statusUnknown,
  Reason.notMine,
  Reason.directionUnknown,
  Reason.nonNpr,
  Reason.negativeTotal,
  Reason.largeUnchecked,
  Reason.possibleDuplicate,
  Reason.refund,
  Reason.amountGuessed,
  Reason.noOwnerProfile,
  Reason.amountWordsMismatch,
  Reason.categoryUncertain,
};

/// Checks that compare amounts with each other; a status word or a reference says nothing
/// about the amount.
const _numericChecks = ['vat', 'sum', 'items', 'cash', 'fee', 'words'];
const _largeAmountPaisa = 10000000;

bool _hasOtherSide(ParsedRecord r, Direction d) {
  if (d == Direction.incoming) {
    return r.sender != null;
  }
  if (d == Direction.outgoing) {
    return r.receiver != null || r.merchantName != null;
  }
  return r.sender != null || r.receiver != null || r.merchantName != null;
}

/// Confidence score, reasons and the review / failed / auto-accept status (PLAN 9.3).
Decision decide(
  ParsedRecord r, {
  required Direction direction,
  required double threshold,
  required bool possibleDuplicate,
}) {
  final reasons = [...r.reasons];
  void add(Reason x) {
    if (!reasons.contains(x)) {
      reasons.add(x);
    }
  }

  var missing = false;
  void need(bool present, Reason why) {
    if (!present) {
      add(why);
      missing = true;
    }
  }

  need(r.amountPaisa != null, Reason.missingAmount);
  final required = <double?>[
    r.amountPaisa?.confidence,
    r.occurredAt?.confidence,
  ];
  switch (r.sourceType) {
    case SourceType.retailReceipt || SourceType.utilityBill:
      need(r.merchantName != null, Reason.missingMerchant);
      required.add(r.merchantName?.confidence);
    case SourceType.walletPayment || SourceType.bankTransfer:
      need(r.paymentStatus != null, Reason.missingStatus);
      need(r.txnRef != null, Reason.missingRef);
      need(_hasOtherSide(r, direction), Reason.missingCounterparty);
      required.addAll([r.paymentStatus?.confidence, r.txnRef?.confidence]);
    case SourceType.generic || SourceType.manual:
      break;
  }

  final confidence = missing
      ? 0.0
      : combine(required.whereType<double>(), r.crossChecks.values);
  final payment = r.paymentStatus?.value;
  if (payment == PaymentStatus.failed) {
    return Decision(Status.failedPayment, confidence, reasons, direction);
  }

  if (payment == PaymentStatus.pending) add(Reason.statusPending);
  if (payment == PaymentStatus.unknown) add(Reason.statusUnknown);
  if (direction == Direction.notMine) add(Reason.notMine);
  if (direction == Direction.unknown) add(Reason.directionUnknown);
  if (r.currency != 'NPR') add(Reason.nonNpr);
  final amount = r.amountPaisa?.value ?? 0;
  if (amount < 0) add(Reason.negativeTotal);
  if (amount > _largeAmountPaisa &&
      !_numericChecks.any((k) => r.crossChecks[k] == true)) {
    add(Reason.largeUnchecked);
  }
  if (possibleDuplicate) add(Reason.possibleDuplicate);

  final review =
      missing || confidence < threshold || reasons.any(_reviewReasons.contains);
  return Decision(
    review ? Status.needsReview : Status.autoAccepted,
    confidence,
    reasons,
    direction,
  );
}
