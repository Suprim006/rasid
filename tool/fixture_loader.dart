import 'dart:convert';
import 'dart:io';

import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/parse/normalise.dart';
import 'package:rasid/parse/rows.dart';

/// txt fixtures: one row per line; `#` lines (the SYNTHETIC header) and blanks are skipped.
List<Row> rowsFromTxt(String content) {
  final rows = <Row>[];
  for (final line in content.split(RegExp(r'\r?\n'))) {
    final t = line.trimRight();
    if (t.trim().isEmpty || t.trimLeft().startsWith('#')) {
      continue;
    }
    rows.add(Row(rows.length, t));
  }
  return Normaliser.rows(rows);
}

/// box fixtures: `{"lines": [{"text", "l", "t", "r", "b"}]}`.
List<OcrLine> ocrLinesFromBoxJson(Map<String, dynamic> json) => [
  for (final l in json['lines'] as List)
    OcrLine(
      l['text'] as String,
      Box(
        (l['l'] as num).toDouble(),
        (l['t'] as num).toDouble(),
        (l['r'] as num).toDouble(),
        (l['b'] as num).toDouble(),
      ),
    ),
];

class SyntheticFixture {
  const SyntheticFixture(
    this.id,
    this.source,
    this.header,
    this.rows,
    this.expected,
  );

  /// File stem, unique across sources.
  final String id;

  /// Folder name under test/fixtures/synthetic.
  final String source;

  /// The `#` comment lines at the top of the txt file.
  final String header;

  /// Normalised rows.
  final List<Row> rows;
  final Map<String, dynamic> expected;
}

const syntheticRoot = 'test/fixtures/synthetic';

/// Fixtures of one source folder (or all when [source] is null), sorted by id.
List<SyntheticFixture> loadFixtures([String? source]) {
  final root = Directory(syntheticRoot);
  final txts = [
    for (final f in root.listSync(recursive: true))
      if (f is File &&
          f.path.endsWith('.txt') &&
          (source == null || f.parent.path.endsWith(source)))
        f,
  ]..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final f in txts)
      () {
        final text = f.readAsStringSync();
        final stem = f.uri.pathSegments.last.replaceAll('.txt', '');
        final expected = jsonDecode(
          File(f.path.replaceAll('.txt', '.expected.json')).readAsStringSync(),
        );
        return SyntheticFixture(
          stem,
          f.parent.uri.pathSegments.where((s) => s.isNotEmpty).last,
          text.split('\n').where((l) => l.startsWith('#')).join('\n'),
          rowsFromTxt(text),
          expected as Map<String, dynamic>,
        );
      }(),
  ];
}
