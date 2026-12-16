import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/reasons.dart';

const _keep = Object();

/// A clean, auto-acceptable record; pass a field (or null) to override it.
ParsedRecord rec({
  SourceType source = SourceType.walletPayment,
  Object? amount = _keep,
  Object? date = _keep,
  Object? status = _keep,
  Object? ref = _keep,
  Object? merchant = _keep,
  Object? receiver = _keep,
  Object? sender,
  String currency = 'NPR',
  List<Reason> reasons = const [],
  Map<String, bool?> checks = const {},
  bool refund = false,
  String? note,
}) {
  final isPayment =
      source == SourceType.walletPayment || source == SourceType.bankTransfer;
  return ParsedRecord(
    sourceType: source,
    parserId: 't',
    parserVersion: 1,
    dateSource: DateSource.parsedAd,
    amountPaisa: identical(amount, _keep)
        ? const Field(10000, 0.95, 'a')
        : amount as Field<int>?,
    currency: currency,
    occurredAt: identical(date, _keep)
        ? Field(DateTime.utc(2026, 12, 10, 6), 0.95, 'd')
        : date as Field<DateTime>?,
    paymentStatus: identical(status, _keep)
        ? (isPayment ? const Field(PaymentStatus.success, 0.95, 's') : null)
        : status as Field<PaymentStatus>?,
    txnRef: identical(ref, _keep)
        ? (isPayment ? const Field('REF123456', 0.95, 'r') : null)
        : ref as Field<String>?,
    merchantName: identical(merchant, _keep)
        ? (isPayment || source == SourceType.generic
              ? null
              : const Field('Demo Shop', 0.95, 'm'))
        : merchant as Field<String>?,
    receiver: identical(receiver, _keep)
        ? (isPayment ? const PartyRef(name: 'Demo Receiver') : null)
        : receiver as PartyRef?,
    sender: sender as PartyRef?,
    isRefund: refund,
    note: note,
    reasons: reasons,
    crossChecks: checks,
  );
}
