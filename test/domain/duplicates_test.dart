import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/duplicates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';

import '../support/records.dart';

Txn txn(
  int id, {
  String? ref = 'REF123456',
  int? amount = 10000,
  int? cp = 7,
  DateTime? at,
  Status status = Status.autoAccepted,
  SourceType source = SourceType.walletPayment,
}) => Txn(
  id: id,
  sourceType: source,
  status: status,
  txnRef: ref,
  amountPaisa: amount,
  counterpartyId: cp,
  occurredAt: at ?? NptDate.toUtc(2026, 12, 10, 18, 17),
);

void main() {
  group('exactRef', () {
    test('same source and reference is a certain duplicate', () {
      expect(DuplicateCheck.exactRef(rec(), [txn(1)])?.id, 1);
    });
    test('different reference, source, or no reference is not', () {
      expect(
        DuplicateCheck.exactRef(rec(), [txn(1, ref: 'OTHER12345')]),
        isNull,
      );
      expect(
        DuplicateCheck.exactRef(rec(), [
          txn(1, source: SourceType.bankTransfer),
        ]),
        isNull,
      );
      expect(
        DuplicateCheck.exactRef(rec(ref: null), [txn(1, ref: null)]),
        isNull,
      );
    });
    test('rejected and duplicate rows do not count as originals', () {
      expect(
        DuplicateCheck.exactRef(rec(), [
          txn(1, status: Status.rejected),
          txn(2, status: Status.duplicate),
        ]),
        isNull,
      );
      expect(
        DuplicateCheck.exactRef(rec(), [
          txn(1, status: Status.rejected),
          txn(2),
        ])?.id,
        2,
      );
    });
  });

  group('possible', () {
    final at = NptDate.toUtc(2026, 12, 10, 18, 22);
    ParsedRecord at5(DateTime t) => rec(
      date: Field(t, 0.95, 'd'),
      ref: const Field('NEWREF9999', 0.95, 'r'),
    );

    test('same amount and counterparty within 15 minutes', () {
      expect(DuplicateCheck.possible(at5(at), 7, [txn(1)])?.id, 1);
      final edge = NptDate.toUtc(2026, 12, 10, 18, 32);
      expect(DuplicateCheck.possible(at5(edge), 7, [txn(1)])?.id, 1);
      final late = NptDate.toUtc(2026, 12, 10, 18, 33);
      expect(DuplicateCheck.possible(at5(late), 7, [txn(1)]), isNull);
    });
    test('different amount or counterparty is not a duplicate', () {
      expect(
        DuplicateCheck.possible(at5(at), 7, [txn(1, amount: 10001)]),
        isNull,
      );
      expect(DuplicateCheck.possible(at5(at), 8, [txn(1)]), isNull);
      expect(
        DuplicateCheck.possible(at5(at), null, [txn(1, cp: null)]),
        isNull,
      );
    });
    test('without a time of day the same local date is enough', () {
      final midnight = NptDate.toUtc(2026, 12, 10);
      final other = NptDate.toUtc(2026, 12, 10, 21, 0);
      expect(
        DuplicateCheck.possible(at5(midnight), 7, [txn(1, at: other)])?.id,
        1,
      );
      expect(
        DuplicateCheck.possible(at5(NptDate.toUtc(2026, 12, 11)), 7, [
          txn(1, at: other),
        ]),
        isNull,
      );
    });
    test('the same reference is the exact check, not a possible duplicate', () {
      expect(DuplicateCheck.possible(rec(), 7, [txn(1)]), isNull);
    });
    test('rejected, duplicate and failed rows are ignored', () {
      for (final s in [
        Status.rejected,
        Status.duplicate,
        Status.failedPayment,
      ]) {
        expect(
          DuplicateCheck.possible(at5(at), 7, [txn(1, status: s)]),
          isNull,
          reason: s.key,
        );
      }
    });
    test('nothing to compare without an amount', () {
      expect(
        DuplicateCheck.possible(rec(amount: null), 7, [txn(1, amount: null)]),
        isNull,
      );
    });
  });
}
