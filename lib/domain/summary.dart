import 'dates.dart';
import 'money.dart';
import 'report.dart';

/// Deterministic plain-language lines (PLAN 12): category changes, net, biggest.
class SummaryWriter {
  SummaryWriter({this.categoryNames = const {}});

  final Map<String, String> categoryNames;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _name(String key) {
    final n = categoryNames[key];
    if (n != null) {
      return n;
    }
    final spaced = key.replaceAll('_', ' ');
    return spaced.isEmpty ? key : spaced[0].toUpperCase() + spaced.substring(1);
  }

  List<String> lines(
    ReportModel cur,
    ReportModel prev, {
    required String prevLabel,
  }) {
    if (cur.countedRecords < 5) {
      return const ['Not enough bills yet for a summary. Add a few more.'];
    }
    final changes = <(String, int, int, int)>[];
    for (final e in cur.byCategory.entries) {
      final before = prev.byCategory[e.key];
      if (before == null || before < 100000 || e.value < 100000) {
        continue;
      }
      final diff = e.value - before;
      if (diff.abs() * 100 >= 15 * before && diff.abs() >= 50000) {
        changes.add((e.key, e.value, before, diff));
      }
    }
    changes.sort((a, b) => b.$4.abs().compareTo(a.$4.abs()));
    final out = <String>[
      for (final (key, now, before, diff) in changes.take(2))
        '${_name(key)} ${diff > 0 ? 'up' : 'down'} ${(diff.abs() * 100 / before).round()}% on $prevLabel '
            '(${formatRs(now)} vs ${formatRs(before)}).',
    ];
    if (cur.incomePaisa > 0) {
      final left = cur.incomePaisa - cur.expensePaisa;
      out.add(
        'Income ${formatRs(cur.incomePaisa)}, spent ${formatRs(cur.expensePaisa)}: '
        '${formatRs(left.abs())} more ${left >= 0 ? 'came in than went out' : 'went out than came in'}.',
      );
    }
    if (cur.biggest.isNotEmpty) {
      final b = cur.biggest.first;
      final d = NptDate.parseDay(b.localDate);
      final who = b.counterpartyName.isEmpty ? '' : ' to ${b.counterpartyName}';
      out.add(
        'Biggest: ${formatRs(b.amountPaisa)}$who on ${d.day} ${_months[d.month - 1]}.',
      );
    }
    return out.take(3).toList();
  }
}
