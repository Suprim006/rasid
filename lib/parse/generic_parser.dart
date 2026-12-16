import '../domain/enums.dart';
import '../domain/models.dart';
import '../domain/reasons.dart';
import 'confidence.dart';
import 'kit.dart';
import 'parser.dart';
import 'rows.dart';

/// Fallback for anything no other parser recognises: every field is a guess and the record is always reviewed.
class GenericParser implements BillParser {
  @override
  String get id => 'generic';
  @override
  int get version => 1;
  @override
  SourceType get sourceType => SourceType.generic;

  /// Never wins detection; the pipeline uses it when nothing else reaches 0.5.
  @override
  double detect(List<Row> rows) => 0;

  @override
  ParsedRecord parse(List<Row> rows, ParseContext ctx) {
    final pick = guessLargest(rows);
    final reasons = <Reason>[
      Reason.genericParser,
      if (pick != null) Reason.amountGuessed,
    ];
    final first = rows
        .where((r) => RegExp(r'[A-Za-z\u0900-\u097F]{3,}').hasMatch(r.text))
        .firstOrNull;
    final date = resolveDate(rows, ctx);
    return ParsedRecord(
      sourceType: sourceType,
      parserId: id,
      parserVersion: version,
      amountPaisa: pick?.field,
      currency: pick == null ? 'NPR' : currencyOf(pick.row),
      occurredAt: date.field,
      dateSource: date.source,
      bsDateText: date.bsText,
      merchantName: first == null
          ? null
          : Field(
              cleanName(first.text),
              ruleConfidence['merchant_first_row']!,
              'merchant_first_row',
              evidenceRow: first.index,
            ),
      isRefund: looksLikeRefund(rows),
      reasons: [...reasons, ...date.reasons],
    );
  }
}
