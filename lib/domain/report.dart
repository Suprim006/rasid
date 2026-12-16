import 'dates.dart';
import 'enums.dart';

/// One counted transaction (status auto_accepted / confirmed, NPR, success) as the report sees it.
/// Amounts are positive; refunds are flagged, not negated.
class ReportRow {
  const ReportRow({
    required this.id,
    required this.localDate,
    required this.amountPaisa,
    required this.direction,
    required this.categoryKey,
    required this.counterpartyId,
    required this.counterpartyName,
    required this.isRefund,
    this.sourceType = 'wallet_payment',
    this.occurredAtMs,
    this.dateSource = 'parsed_ad',
  });
  final int id;
  final String localDate;
  final int amountPaisa;
  final Direction direction;
  final String categoryKey;
  final int? counterpartyId;
  final String counterpartyName;
  final bool isRefund;

  /// `source_type` key, the instant in UTC milliseconds (null when the bill has none) and the
  /// `date_source` key: what the source split and the time-of-day chart read.
  final String sourceType, dateSource;
  final int? occurredAtMs;
}

class ReportModel {
  const ReportModel({
    required this.expensePaisa,
    required this.incomePaisa,
    required this.byCategory,
    required this.byDay,
    required this.topCounterparties,
    required this.biggest,
    required this.countedRecords,
    required this.pendingReviewPaisa,
    required this.pendingReviewCount,
  });
  final int expensePaisa, incomePaisa;

  /// Net of refunds; categories at or below zero are left out.
  final Map<String, int> byCategory;
  final Map<String, int> byDay;
  final List<(String name, int count, int paisa)> topCounterparties;
  final List<ReportRow> biggest;
  final int countedRecords;
  final int pendingReviewPaisa, pendingReviewCount;
}

/// Pure grouping over [rows]; self transfers, other people's payments and unknowns are ignored.
/// A refund subtracts from its category, day and counterparty instead of counting as income.
ReportModel buildReport(
  List<ReportRow> rows,
  Period p, {
  required int pendingCount,
  required int pendingPaisa,
}) {
  final counted = [
    for (final r in rows)
      if (p.contains(r.localDate) &&
          (r.direction == Direction.outgoing ||
              r.direction == Direction.incoming))
        r,
  ];
  var income = 0;
  final cats = <String, int>{};
  final days = <String, int>{};
  final cps = <Object, ({String name, int count, int paisa})>{};
  for (final r in counted) {
    if (r.direction == Direction.incoming && !r.isRefund) {
      income += r.amountPaisa;
      continue;
    }
    final signed = r.isRefund ? -r.amountPaisa : r.amountPaisa;
    cats.update(r.categoryKey, (v) => v + signed, ifAbsent: () => signed);
    days.update(r.localDate, (v) => v + signed, ifAbsent: () => signed);
    final key = r.counterpartyId ?? r.counterpartyName;
    final old = cps[key];
    cps[key] = (
      name: old?.name ?? r.counterpartyName,
      count: (old?.count ?? 0) + (r.isRefund ? 0 : 1),
      paisa: (old?.paisa ?? 0) + signed,
    );
  }
  cats.removeWhere((_, v) => v <= 0);
  days.removeWhere((_, v) => v <= 0);
  final top = [
    for (final c in cps.values)
      if (c.paisa > 0) (c.name, c.count, c.paisa),
  ]..sort((a, b) => b.$3 != a.$3 ? b.$3.compareTo(a.$3) : a.$1.compareTo(b.$1));
  final biggest =
      [
        for (final r in counted)
          if (r.direction == Direction.outgoing && !r.isRefund) r,
      ]..sort(
        (a, b) => b.amountPaisa != a.amountPaisa
            ? b.amountPaisa.compareTo(a.amountPaisa)
            : a.id.compareTo(b.id),
      );
  return ReportModel(
    expensePaisa: cats.values.fold(0, (a, b) => a + b),
    incomePaisa: income,
    byCategory: cats,
    byDay: days,
    topCounterparties: top.take(5).toList(),
    biggest: biggest.take(5).toList(),
    countedRecords: counted.length,
    pendingReviewPaisa: pendingPaisa,
    pendingReviewCount: pendingCount,
  );
}
