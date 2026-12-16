import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/report.dart';

import '../support/harness.dart';

String _creditNote(String total) => '''BHAT-BHATENI SUPERMARKET
PAN : 100200300
CREDIT NOTE
Bill No : CN-0040
Date : 2026-12-12 02:15 PM
Grand Total  $total''';

void main() {
  final december = Period.containing(PeriodKind.month, '2026-12-10');

  Future<ReportModel> spendingAfterRefund(String printedTotal) async {
    final h = await Harness.create();
    addTearDown(h.dispose);
    await h.add(fixture('retail_receipt/r01_bhatbhateni_vat13'));
    final id = await h.add(_creditNote(printedTotal));
    await h.corrections.confirm(id);
    final stored = (await h.store.repos.txns.get(id))!;
    expect(
      stored.amountPaisa,
      50000,
      reason: 'refunds are stored as a positive amount',
    );
    expect(stored.isRefund, isTrue);
    return buildReport(
      await h.store.repos.reports.rows(december),
      december,
      pendingCount: 0,
      pendingPaisa: 0,
    );
  }

  test(
    'a confirmed credit note printed with a minus reduces spending once',
    () async {
      final m = await spendingAfterRefund('-500.00');
      expect(m.expensePaisa, 113000 - 50000);
      expect(m.byCategory['groceries'], 113000 - 50000);
    },
  );

  test(
    'a confirmed credit note printed without a minus reduces spending once',
    () async {
      final m = await spendingAfterRefund('500.00');
      expect(m.expensePaisa, 113000 - 50000);
    },
  );

  test('buildReport trusts the positive amount: a refund row subtracts its magnitude', () {
    final rows = [
      for (final (id, paisa, refund) in [(1, 113000, false), (2, 50000, true)])
        ReportRow(
          id: id,
          localDate: '2026-12-12',
          amountPaisa: paisa,
          direction: Direction.outgoing,
          categoryKey: 'groceries',
          counterpartyId: 1,
          counterpartyName: 'Shop',
          isRefund: refund,
        ),
    ];
    final m = buildReport(rows, december, pendingCount: 0, pendingPaisa: 0);
    expect(m.expensePaisa, 63000);
  });
}
