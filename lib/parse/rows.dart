import '../domain/ocr_types.dart';

/// One reading-order row of OCR text. [text] is normalised once [fixes] is set.
class Row {
  const Row(this.index, this.text, {this.fixes = 0, this.label, this.value});
  final int index;
  final String text;

  /// Set when geometry paired a table label with its (possibly wrapped) value; [text] is
  /// then `label  value`. Lets the screen show `Label: value`.
  final String? label, value;

  /// Number of OCR digit confusions repaired in [text].
  final int fixes;
}

/// A label and value of a two-column table, merged into one line by [RowBuilder].
class _PairLine extends OcrLine {
  _PairLine(this.label, this.value, Box box) : super('$label  $value', box);
  final String label, value;
}

class _Group {
  _Group(OcrLine first)
    : lines = [first],
      top = first.box.top,
      bottom = first.box.bottom;
  final List<OcrLine> lines;
  double top, bottom;
}

class RowBuilder {
  /// Lines whose vertical ranges overlap by >= 50% of the smaller height share
  /// a row; rows run top to bottom, lines inside a row left to right, joined
  /// with two spaces (PLAN 9.1). Rejoins columns that ML Kit returns as blocks.
  static List<Row> build(List<OcrLine> lines) {
    final sorted =
        _pairTable([
          for (final l in lines)
            if (l.text.trim().isNotEmpty) l,
        ])..sort(
          (a, b) =>
              (a.box.top + a.box.bottom).compareTo(b.box.top + b.box.bottom),
        );
    final groups = <_Group>[];
    for (final l in sorted) {
      _Group? best;
      var bestRatio = 0.5;
      for (final g in groups) {
        final overlap =
            (l.box.bottom < g.bottom ? l.box.bottom : g.bottom) -
            (l.box.top > g.top ? l.box.top : g.top);
        final smaller = l.box.height < g.bottom - g.top
            ? l.box.height
            : g.bottom - g.top;
        if (smaller <= 0 || overlap <= 0) {
          continue;
        }
        final ratio = overlap / smaller;
        if (ratio >= bestRatio) {
          best = g;
          bestRatio = ratio;
        }
      }
      if (best == null) {
        groups.add(_Group(l));
      } else {
        best.lines.add(l);
        if (l.box.top < best.top) best.top = l.box.top;
        if (l.box.bottom > best.bottom) best.bottom = l.box.bottom;
      }
    }
    groups.sort((a, b) => a.top.compareTo(b.top));
    return [
      for (var i = 0; i < groups.length; i++)
        () {
          final ls = groups[i].lines
            ..sort((a, b) => a.box.left.compareTo(b.box.left));
          final only = ls.length == 1 ? ls.single : null;
          return Row(
            i,
            ls.map((l) => l.text.trim()).join('  '),
            label: only is _PairLine ? only.label : null,
            value: only is _PairLine ? only.value : null,
          );
        }(),
    ];
  }

  static double _overlap(Box a, Box b) =>
      (a.bottom < b.bottom ? a.bottom : b.bottom) -
      (a.top > b.top ? a.top : b.top);

  /// The line of [others] that sits on the same text row as [a] (>= 50% of the smaller height).
  static OcrLine? _sameRow(OcrLine a, List<OcrLine> others) {
    for (final o in others) {
      final smaller = a.box.height < o.box.height ? a.box.height : o.box.height;
      if (smaller > 0 && _overlap(a.box, o.box) / smaller >= 0.5) return o;
    }
    return null;
  }

  /// Consecutive lines of one column whose gap is under about one line height are one wrapped
  /// cell, unless they already sit on rows of their own in the other column (a compact table,
  /// not a wrap).
  static List<List<OcrLine>> _cells(List<OcrLine> column, List<OcrLine> other) {
    final sorted = [...column]..sort((a, b) => a.box.top.compareTo(b.box.top));
    final cells = <List<OcrLine>>[];
    for (final l in sorted) {
      if (cells.isNotEmpty) {
        final prev = cells.last.last;
        final gap = l.box.top - prev.box.bottom;
        final pa = _sameRow(prev, other);
        final pb = _sameRow(l, other);
        // A line on its own row of the other column starts a new cell when that row-mate
        // does not reach back to the previous line (a top-aligned or centred label does).
        final apart =
            (pa != null && pb != null && !identical(pa, pb)) ||
            (pb != null && _overlap(pb.box, prev.box) <= 0);
        if (gap < 1.1 * (prev.box.height + l.box.height) / 2 && !apart) {
          cells.last.add(l);
          continue;
        }
      }
      cells.add([l]);
    }
    return cells;
  }

  static Box _span(List<OcrLine> cell) => Box(
    cell.map((l) => l.box.left).reduce((a, b) => a < b ? a : b),
    cell.first.box.top,
    cell.map((l) => l.box.right).reduce((a, b) => a > b ? a : b),
    cell.last.box.bottom,
  );

  static double _median(Iterable<double> v) {
    final s = v.toList()..sort();
    return s[s.length ~/ 2];
  }

  /// Two-column tables (label column, value column) are paired by geometry: the value cell
  /// whose vertical span contains or overlaps the label cell's centre. ML Kit returns such a
  /// table as one block per cell, labels first, values second, values wrapped, and the label
  /// centred against a wrapped value, so reading order says nothing about who pairs with whom.
  /// Anything that is not clearly two columns (a third column in the same rows, fewer than
  /// three pairs) is left to the plain row grouping.
  static List<OcrLine> _pairTable(List<OcrLine> lines) {
    if (lines.length < 6) return lines;
    final pageRight = lines
        .map((l) => l.box.right)
        .reduce((a, b) => a > b ? a : b);
    final tol = pageRight * 0.012 < 8 ? 8.0 : pageRight * 0.012;
    final byLeft = [...lines]..sort((a, b) => a.box.left.compareTo(b.box.left));
    final clusters = <List<OcrLine>>[];
    for (final l in byLeft) {
      if (clusters.isNotEmpty &&
          l.box.left - clusters.last.last.box.left <= tol) {
        clusters.last.add(l);
      } else {
        clusters.add([l]);
      }
    }
    final big = [
      for (final c in clusters)
        if (c.length >= 3) c,
    ];
    List<(List<OcrLine>, List<OcrLine>, double)>? best;
    Set<OcrLine>? bestUsed;
    for (final a in big) {
      for (final b in big) {
        if (_median(b.map((l) => l.box.left)) -
                _median(a.map((l) => l.box.left)) <
            6 * tol) {
          continue;
        }
        final labels = _cells(a, b);
        final values = _cells(b, a);
        final taken = <int>{};
        final candidates = <(int, int, double, bool)>[];
        for (var i = 0; i < labels.length; i++) {
          final ls = _span(labels[i]);
          final centre = (ls.top + ls.bottom) / 2;
          for (var j = 0; j < values.length; j++) {
            final vs = _span(values[j]);
            final o = _overlap(ls, vs);
            if (o > 0) {
              candidates.add((
                i,
                j,
                o,
                centre >= vs.top && centre <= vs.bottom,
              ));
            }
          }
        }
        candidates.sort((x, y) {
          if (x.$4 != y.$4) return x.$4 ? -1 : 1;
          return y.$3.compareTo(x.$3);
        });
        final pairs = <(List<OcrLine>, List<OcrLine>, double)>[];
        final usedLabels = <int>{};
        for (final (i, j, o, _) in candidates) {
          if (usedLabels.contains(i) || taken.contains(j)) continue;
          usedLabels.add(i);
          taken.add(j);
          pairs.add((labels[i], values[j], o));
        }
        if (pairs.length < 3 || (best != null && pairs.length <= best.length)) {
          continue;
        }
        final used = <OcrLine>{
          for (final p in pairs) ...[...p.$1, ...p.$2],
        };
        final top = pairs
            .map((p) => _span([...p.$1, ...p.$2]).top)
            .reduce((x, y) => x < y ? x : y);
        final bottom = pairs
            .map((p) => _span([...p.$1, ...p.$2]).bottom)
            .reduce((x, y) => x > y ? x : y);
        final inColumns = {...a, ...b};
        final foreign = lines.any(
          (l) =>
              !inColumns.contains(l) &&
              l.box.bottom > top &&
              l.box.top < bottom,
        );
        if (foreign) continue;
        best = pairs;
        bestUsed = used;
      }
    }
    if (best == null) return lines;
    return [
      for (final l in lines)
        if (!bestUsed!.contains(l)) l,
      for (final (label, value, _) in best)
        _PairLine(
          label.map((l) => l.text.trim()).join(' '),
          value.map((l) => l.text.trim()).join(' '),
          _span([...label, ...value]),
        ),
    ];
  }
}

/// One line per row; a paired table row reads `Label: value`.
String readableText(List<Row> rows) => rows
    .map((r) => r.label == null ? r.text : '${r.label}: ${r.value}')
    .join('\n');
