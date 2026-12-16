import 'enums.dart';
import 'reasons.dart';

/// A parsed value with the confidence of the rule that produced it.
class Field<T> {
  const Field(this.value, this.confidence, this.ruleId, {this.evidenceRow});
  final T value;
  final double confidence;
  final String ruleId;
  final int? evidenceRow;
}

class PartyRef {
  const PartyRef({
    this.name,
    this.phone,
    this.walletId,
    this.accountTail,
    this.billerId,
  });
  final String? name, phone, walletId, accountTail, billerId;
}

class LineItem {
  const LineItem(this.name, this.amountPaisa, {this.qtyMilli});
  final String name;
  final int amountPaisa;
  final int? qtyMilli;
}

class ParsedRecord {
  const ParsedRecord({
    required this.sourceType,
    required this.parserId,
    required this.parserVersion,
    required this.dateSource,
    this.amountPaisa,
    this.currency = 'NPR',
    this.occurredAt,
    this.bsDateText,
    this.paymentStatus,
    this.txnRef,
    this.sender,
    this.receiver,
    this.merchantName,
    this.vatPaisa,
    this.subtotalPaisa,
    this.feePaisa,
    this.isRefund = false,
    this.statedDirection,
    this.lineItems = const [],
    this.note,
    this.reasons = const [],
    this.crossChecks = const {},
  });

  final SourceType sourceType;
  final String parserId;
  final int parserVersion;
  final Field<int>? amountPaisa;
  final String currency;
  final Field<DateTime>? occurredAt;
  final DateSource dateSource;
  final String? bsDateText;
  final Field<PaymentStatus>? paymentStatus;
  final Field<String>? txnRef;
  final PartyRef? sender, receiver;
  final Field<String>? merchantName;
  final int? vatPaisa, subtotalPaisa, feePaisa;
  final bool isRefund;

  /// Debit / credit or "you have sent" wording, used only when no party matches the owner.
  final Direction? statedDirection;
  final List<LineItem> lineItems;
  final String? note;
  final List<Reason> reasons;

  /// name -> pass / fail / null (check could not run).
  final Map<String, bool?> crossChecks;

  /// Same record with [extra] reasons appended (owner matching adds its own).
  ParsedRecord withReasons(Iterable<Reason> extra) => _copy(extra: extra);

  /// A printed negative total is a refund. Amounts are kept as a positive magnitude and
  /// [isRefund] carries the sign, so a refund reduces spending exactly once downstream.
  ParsedRecord refundFromNegative() {
    final a = amountPaisa;
    if (a == null || a.value >= 0) return this;
    return _copy(
      amount: Field(
        -a.value,
        a.confidence,
        a.ruleId,
        evidenceRow: a.evidenceRow,
      ),
      refund: true,
      extra: const [Reason.negativeTotal],
    );
  }

  ParsedRecord _copy({
    Field<int>? amount,
    bool? refund,
    Iterable<Reason> extra = const [],
  }) => ParsedRecord(
    sourceType: sourceType,
    parserId: parserId,
    parserVersion: parserVersion,
    dateSource: dateSource,
    amountPaisa: amount ?? amountPaisa,
    currency: currency,
    occurredAt: occurredAt,
    bsDateText: bsDateText,
    paymentStatus: paymentStatus,
    txnRef: txnRef,
    sender: sender,
    receiver: receiver,
    merchantName: merchantName,
    vatPaisa: vatPaisa,
    subtotalPaisa: subtotalPaisa,
    feePaisa: feePaisa,
    isRefund: refund ?? isRefund,
    statedDirection: statedDirection,
    lineItems: lineItems,
    note: note,
    reasons: [...reasons, ...extra.where((r) => !reasons.contains(r))],
    crossChecks: crossChecks,
  );
}

class Decision {
  const Decision(this.status, this.confidence, this.reasons, this.direction);
  final Status status;
  final double confidence;
  final List<Reason> reasons;
  final Direction direction;
}

/// A stored transaction as seen by duplicate checks.
class Txn {
  const Txn({
    required this.id,
    required this.sourceType,
    required this.status,
    this.txnRef,
    this.amountPaisa,
    this.counterpartyId,
    this.occurredAt,
  });
  final int id;
  final SourceType sourceType;
  final Status status;
  final String? txnRef;
  final int? amountPaisa;
  final int? counterpartyId;
  final DateTime? occurredAt;
}

class Counterparty {
  const Counterparty(this.id, this.kind, this.displayName, {this.userLabel});
  final int id;
  final CounterpartyKind kind;
  final String displayName;
  final String? userLabel;
}

class Category {
  const Category({
    required this.key,
    required this.name,
    required this.kind,
    required this.colorIndex,
    required this.icon,
    required this.sortOrder,
  });
  final String key, name, icon;
  final CategoryKind kind;
  final int colorIndex, sortOrder;
}

enum RuleKind { counterparty, keyword }

/// A learned "this counterparty / keyword -> category" rule.
class Rule {
  const Rule(this.kind, this.matchValue, this.categoryKey);
  final RuleKind kind;

  /// Counterparty id as text, or a lower-case keyword.
  final String matchValue;
  final String categoryKey;
}

/// One user fix to one field of a transaction (values are stored as text).
class Correction {
  const Correction({
    required this.id,
    required this.transactionId,
    required this.field,
    required this.newValue,
    required this.createdAt,
    this.oldValue,
  });
  final int id, transactionId;
  final CorrectionField field;
  final String? oldValue;
  final String newValue;
  final DateTime createdAt;
}

/// The owner's confirmed answer for one record, in the expected.json shape (EVAL_DESIGN a).
class Label {
  const Label({
    required this.id,
    required this.transactionId,
    required this.gold,
    required this.labelledAt,
  });
  final int id, transactionId;
  final Map<String, Object?> gold;
  final DateTime labelledAt;
}
