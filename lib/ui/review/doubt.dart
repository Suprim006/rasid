import 'package:flutter/material.dart';

import '../../domain/reasons.dart';

/// Which field of a bill a reason is about, so the card can point at it.
enum Doubt { amount, date, shop, type, other }

Doubt doubtOf(Reason r) => switch (r) {
  Reason.ocrDigitFix ||
  Reason.oddGrouping ||
  Reason.missingAmount ||
  Reason.amountTie ||
  Reason.amountGuessed ||
  Reason.vatMismatch ||
  Reason.totalMismatch ||
  Reason.itemsMismatch ||
  Reason.cashMismatch ||
  Reason.feeMismatch ||
  Reason.negativeTotal ||
  Reason.largeUnchecked ||
  Reason.nonNpr => Doubt.amount,
  Reason.ambiguousDate ||
  Reason.dateFromImage ||
  Reason.dateFromImport ||
  Reason.bsOutOfRange => Doubt.date,
  Reason.merchantGuessed ||
  Reason.missingMerchant ||
  Reason.missingCounterparty => Doubt.shop,
  Reason.billNotPayment ||
  Reason.noOwnerProfile ||
  Reason.weakOwnerMatch ||
  Reason.notMine ||
  Reason.directionUnknown => Doubt.type,
  _ => Doubt.other,
};

IconData doubtIcon(Reason r) => switch (r) {
  Reason.notMine => Icons.person_off_rounded,
  Reason.billNotPayment => Icons.receipt_long_rounded,
  _ => switch (doubtOf(r)) {
    Doubt.amount => Icons.currency_rupee_rounded,
    Doubt.date => Icons.calendar_month_rounded,
    _ => Icons.help_outline_rounded,
  },
};
