import 'dates.dart';
import 'enums.dart';
import 'models.dart';

/// Layers 2 and 3 of PLAN D6 over already-stored transactions (layer 1 is the file hash).
class DuplicateCheck {
  static const _window = Duration(minutes: 15);

  static bool _counts(Txn t) =>
      t.status != Status.rejected &&
      t.status != Status.duplicate &&
      t.status != Status.failedPayment;

  /// Same source and the same transaction id: certain duplicate of [existing].
  static Txn? exactRef(ParsedRecord r, Iterable<Txn> existing) {
    final ref = r.txnRef?.value;
    if (ref == null) {
      return null;
    }
    for (final t in existing) {
      if (t.status != Status.rejected &&
          t.status != Status.duplicate &&
          t.sourceType == r.sourceType &&
          t.txnRef == ref) {
        return t;
      }
    }
    return null;
  }

  static bool _timeless(DateTime utc) {
    final l = NptDate.toLocal(utc);
    return l.hour == 0 && l.minute == 0 && l.second == 0;
  }

  /// Same amount and counterparty within 15 minutes (same local date when a time is missing).
  static Txn? possible(
    ParsedRecord r,
    int? counterpartyId,
    Iterable<Txn> existing,
  ) {
    final amount = r.amountPaisa?.value;
    final at = r.occurredAt?.value;
    if (amount == null || at == null || counterpartyId == null) {
      return null;
    }
    for (final t in existing) {
      if (!_counts(t) ||
          t.amountPaisa != amount ||
          t.counterpartyId != counterpartyId ||
          t.occurredAt == null) {
        continue;
      }
      if (r.txnRef != null && t.txnRef == r.txnRef!.value) {
        continue;
      }
      final other = t.occurredAt!;
      final near = _timeless(at) || _timeless(other)
          ? NptDate.localDateOf(at) == NptDate.localDateOf(other)
          : at.difference(other).abs() <= _window;
      if (near) {
        return t;
      }
    }
    return null;
  }
}
