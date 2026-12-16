/// Axis-aligned box in image pixels (no dart:ui in pure code).
class Box {
  const Box(this.left, this.top, this.right, this.bottom);
  final double left, top, right, bottom;
  double get height => bottom - top;
  double get width => right - left;
}

enum OcrScript { latin, devanagari }

class OcrLine {
  const OcrLine(
    this.text,
    this.box, {
    this.confidence,
    this.script = OcrScript.latin,
  });
  final String text;
  final Box box;
  final double? confidence;
  final OcrScript script;
}

class OcrResult {
  const OcrResult(this.lines, {this.engine = 'unknown'});
  final List<OcrLine> lines;
  final String engine;
}
