import 'dart:convert';

import '../domain/ocr_types.dart';

DateTime fromMs(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

DateTime? fromMsOrNull(Object? ms) => ms == null ? null : fromMs(ms as int);

int? toMs(DateTime? t) => t?.millisecondsSinceEpoch;

List<Map<String, Object?>> linesToMaps(List<OcrLine> lines) => [
  for (final l in lines)
    {
      'text': l.text,
      'l': l.box.left,
      't': l.box.top,
      'r': l.box.right,
      'b': l.box.bottom,
      'conf': l.confidence,
      'script': l.script.name,
    },
];

String linesToJson(List<OcrLine> lines) => jsonEncode(linesToMaps(lines));

OcrResult linesFromJson(String json, String engine) => OcrResult([
  for (final l in jsonDecode(json) as List)
    OcrLine(
      l['text'] as String,
      Box(
        (l['l'] as num).toDouble(),
        (l['t'] as num).toDouble(),
        (l['r'] as num).toDouble(),
        (l['b'] as num).toDouble(),
      ),
      confidence: (l['conf'] as num?)?.toDouble(),
      script: OcrScript.values.byName(l['script'] as String),
    ),
], engine: engine);

String textOf(OcrResult r) => r.lines.map((l) => l.text).join('\n');
