import '../domain/enums.dart';
import '../domain/models.dart';
import 'rows.dart';

class ParseContext {
  const ParseContext({required this.importedAtUtc, this.fileModifiedUtc});
  final DateTime importedAtUtc;
  final DateTime? fileModifiedUtc;
}

abstract class BillParser {
  String get id;
  int get version;
  SourceType get sourceType;

  /// 0..1 from weighted anchors in the first 40 rows.
  double detect(List<Row> rows);

  /// Never throws: missing data becomes null fields and reasons.
  ParsedRecord parse(List<Row> rows, ParseContext ctx);
}
