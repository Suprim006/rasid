import 'parser.dart';
import 'rows.dart';

class SourceDetector {
  const SourceDetector(this.parsers);
  final List<BillParser> parsers;

  /// Highest detect() score >= 0.5 wins; ties go to the earlier parser; none -> null (caller uses generic).
  BillParser? pick(List<Row> rows) {
    BillParser? best;
    var bestScore = 0.5;
    for (final p in parsers) {
      final s = p.detect(rows);
      if (s >= bestScore && (best == null || s > bestScore)) {
        best = p;
        bestScore = s;
      }
    }
    return best;
  }
}
