import '../../domain/enums.dart';
import '../../domain/money.dart';

export '../../domain/money.dart' show plural;

abstract final class Money {
  /// `Rs 1,50,000`. Whole rupees unless [exact]: paisa belong only on bill amounts the user edits.
  static String format(int paisa, {bool exact = false}) =>
      exact ? formatRs(paisa) : formatRupees(paisa);

  /// Axis label without prefix: `25K`, `1.5L`.
  static String compact(int paisa) => formatRs(paisa, compact: true);
}

String sourceLabel(SourceType s) => switch (s) {
  SourceType.retailReceipt => 'Shop receipt',
  SourceType.walletPayment => 'Wallet payment',
  SourceType.bankTransfer => 'Bank transfer',
  SourceType.utilityBill => 'Utility bill',
  SourceType.generic => 'Other bill',
  SourceType.manual => 'Typed in',
};
