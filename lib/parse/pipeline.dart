import '../domain/decision.dart';
import '../domain/models.dart';
import '../domain/ocr_types.dart';
import '../domain/owner_match.dart';
import 'detector.dart';
import 'generic_parser.dart';
import 'normalise.dart';
import 'parser.dart';
import 'rows.dart';

class PipelineResult {
  const PipelineResult(this.record, this.decision, this.rows);
  final ParsedRecord record;
  final Decision decision;
  final List<Row> rows;
}

/// OCR lines -> rows -> parser -> owner direction -> decision. Duplicates, counterparty and
/// category come after this, and a possible duplicate re-runs decide().
class ParsePipeline {
  ParsePipeline({
    required List<BillParser> parsers,
    required this.owner,
    required this.threshold,
  }) : _detector = SourceDetector(parsers);

  final OwnerMatcher owner;
  final double threshold;
  final SourceDetector _detector;
  final _generic = GenericParser();

  PipelineResult run(
    OcrResult latin,
    OcrResult? devanagari,
    ParseContext ctx,
  ) => runRows(
    Normaliser.rows(RowBuilder.build(mergeScripts(latin, devanagari))),
    ctx,
  );

  /// [rows] must already be normalised.
  PipelineResult runRows(List<Row> rows, ParseContext ctx) {
    final parsed = (_detector.pick(rows) ?? _generic)
        .parse(rows, ctx)
        .refundFromNegative();
    final who = owner.assess(parsed);
    final record = parsed.withReasons(who.reasons);
    final decision = decide(
      record,
      direction: who.direction,
      threshold: threshold,
      possibleDuplicate: false,
    );
    return PipelineResult(record, decision, rows);
  }

  static bool _overlap(Box a, Box b) {
    final w =
        (a.right < b.right ? a.right : b.right) -
        (a.left > b.left ? a.left : b.left);
    final h =
        (a.bottom < b.bottom ? a.bottom : b.bottom) -
        (a.top > b.top ? a.top : b.top);
    if (w <= 0 || h <= 0) {
      return false;
    }
    final smaller = a.width * a.height < b.width * b.height
        ? a.width * a.height
        : b.width * b.height;
    return smaller > 0 && w * h / smaller >= 0.5;
  }

  static double _asciiShare(String s) {
    final t = s.replaceAll(RegExp(r'\s'), '');
    return t.isEmpty
        ? 0
        : RegExp(r'[A-Za-z0-9]').allMatches(t).length / t.length;
  }

  /// A Devanagari line is used only where its Latin counterpart (overlapping box) is missing or
  /// under 50% ASCII letters and digits; that Latin noise is dropped in its favour.
  static List<OcrLine> mergeScripts(OcrResult latin, OcrResult? devanagari) {
    final keep = [...latin.lines];
    final extra = <OcrLine>[];
    for (final d in devanagari?.lines ?? const <OcrLine>[]) {
      final counterparts = latin.lines
          .where((l) => _overlap(l.box, d.box))
          .toList();
      if (counterparts.isEmpty) {
        extra.add(d);
      } else if (_asciiShare(counterparts.map((l) => l.text).join(' ')) < 0.5) {
        keep.removeWhere(counterparts.contains);
        extra.add(d);
      }
    }
    return [...keep, ...extra];
  }
}
