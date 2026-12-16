import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/parse/rows.dart';

import '../../tool/fixture_loader.dart';

void main() {
  for (final name in [
    'two_column_receipt',
    'skewed_line',
    'wallet_screen',
    'bank_qr_bakery',
  ]) {
    test('box fixture $name', () {
      final json = jsonDecode(
        File('test/fixtures/boxes/$name.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final lines = ocrLinesFromBoxJson(json);
      final rows = RowBuilder.build(lines);
      expect(
        rows.map((r) => r.text).toList(),
        (json['expected_rows'] as List).cast<String>(),
      );
      expect([
        for (final r in rows) r.index,
      ], List.generate(rows.length, (i) => i));
    });
  }

  test('rows from different lines never merge when they do not overlap', () {
    final rows = RowBuilder.build(const [
      OcrLine('a', Box(0, 0, 10, 20)),
      OcrLine('b', Box(0, 21, 10, 40)),
    ]);
    expect(rows.length, 2);
  });

  test('blank lines are dropped and input order does not matter', () {
    final rows = RowBuilder.build(const [
      OcrLine('right', Box(100, 0, 150, 20)),
      OcrLine('  ', Box(0, 0, 10, 20)),
      OcrLine('left', Box(0, 2, 50, 22)),
    ]);
    expect(rows.single.text, 'left  right');
  });

  test(
    'txt fixture loader: one row per line, # comments and blanks skipped',
    () {
      final rows = rowsFromTxt(
        '# SYNTHETIC\n# layout: invented layout\nAlpha  1.00\n\nBeta\n',
      );
      expect(rows.map((r) => r.text).toList(), ['Alpha  1.00', 'Beta']);
      expect(rows.map((r) => r.index).toList(), [0, 1]);
    },
  );
}
