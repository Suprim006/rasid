import '../domain/enums.dart';
import '../domain/models.dart';
import '../domain/reasons.dart';
import 'confidence.dart';
import 'date_parser.dart';
import 'money_parser.dart';
import 'parser.dart';
import 'rows.dart';

RegExp rx(String pattern) => RegExp(pattern, caseSensitive: false);

/// Sum of the weights of distinct anchors present in the first 40 rows, capped at 1.
double anchorScore(List<Row> rows, List<(RegExp, double)> anchors) {
  final head = rows.take(40).toList();
  var sum = 0.0;
  for (final (re, weight) in anchors) {
    if (head.any((r) => re.hasMatch(r.text))) sum += weight;
  }
  return sum > 1 ? 1 : sum;
}

/// First amount after [from] in the row, preferring one that looks like money.
MoneyHit? hitAfter(Row row, int from) {
  final hits = MoneyParser.parseAll(row).where((h) => h.start >= from).toList();
  for (final h in hits) {
    if (h.hasDecimal || h.hasCurrency) return h;
  }
  return hits.isEmpty ? null : hits.first;
}

class AmountPick {
  const AmountPick(this.field, this.row, this.hit, {required this.tie});
  final Field<int> field;
  final Row row;
  final MoneyHit hit;

  /// Two different amounts matched the same keyword priority.
  final bool tie;
}

final _onlyAmount = RegExp(r'^[\s:]*(Rs)?[\s:]*$');

/// Amount on the first keyword in [labels] (highest priority first) that has one.
/// A label alone on a row takes the next row when that row is only an amount.
AmountPick? pickAmount(
  List<Row> rows,
  List<RegExp> labels, {
  RegExp? skipRow,
  int priority1Count = 2,
}) {
  for (var i = 0; i < labels.length; i++) {
    final found = <(Row, MoneyHit)>[];
    for (final r in rows) {
      if (skipRow != null && skipRow.hasMatch(r.text)) continue;
      final m = labels[i].firstMatch(r.text);
      if (m == null) continue;
      var hit = hitAfter(r, m.end);
      var row = r;
      if (hit == null && r.index + 1 < rows.length) {
        final next = rows[r.index + 1];
        final nh = MoneyParser.parseAll(next);
        if (nh.length == 1 &&
            _onlyAmount.hasMatch(
              next.text.replaceRange(nh.first.start, nh.first.end, ''),
            )) {
          hit = nh.first;
          row = next;
        }
      }
      if (hit != null) found.add((row, hit));
    }
    if (found.isEmpty) continue;
    final top = i < priority1Count
        ? 'amount_keyword_priority1'
        : 'amount_keyword_lower';
    final (row, hit) = found.first;
    return AmountPick(
      Field(hit.paisa, ruleConfidence[top]!, top, evidenceRow: row.index),
      row,
      hit,
      tie: found.map((f) => f.$2.paisa).toSet().length > 1,
    );
  }
  return null;
}

/// Amount after one keyword; [moneyLike] ignores bare integers such as counters.
int? amountOf(
  List<Row> rows,
  RegExp label, {
  RegExp? skipRow,
  bool moneyLike = false,
}) {
  final p = pickAmount(rows, [label], skipRow: skipRow);
  if (p == null || (moneyLike && !(p.hit.hasDecimal || p.hit.hasCurrency))) {
    return null;
  }
  return p.field.value;
}

final _totalWords = rx(
  r'total|amount|paid|\u091C\u092E\u094D\u092E\u093E|\u0915\u0941\u0932',
);

/// Largest money-looking amount, preferring rows that say total/amount/paid.
AmountPick? guessLargest(List<Row> rows) {
  AmountPick? best;
  for (final keywordOnly in [true, false]) {
    for (final r in rows) {
      if (keywordOnly && !_totalWords.hasMatch(r.text)) continue;
      for (final h in MoneyParser.parseAll(r)) {
        if (!(h.hasCurrency || h.hasDecimal)) continue;
        if (best == null || h.paisa > best.hit.paisa) {
          best = AmountPick(
            Field(
              h.paisa,
              ruleConfidence['amount_largest']!,
              'amount_largest',
              evidenceRow: r.index,
            ),
            r,
            h,
            tie: false,
          );
        }
      }
    }
    if (best != null) return best;
  }
  return null;
}

class DateResolution {
  const DateResolution(this.field, this.source, this.bsText, this.reasons);
  final Field<DateTime> field;
  final DateSource source;
  final String? bsText;
  final List<Reason> reasons;
}

/// Parsed date, else the photo's modified time, else import time (PLAN 9.1).
DateResolution resolveDate(List<Row> rows, ParseContext ctx) {
  final hit = DateParser.parse(rows);
  if (hit != null && hit.utc != null) {
    final key = hit.ambiguous ? 'date_ambiguous' : 'date_parsed';
    return DateResolution(
      Field(hit.utc!, ruleConfidence[key]!, key, evidenceRow: hit.evidenceRow),
      hit.source,
      hit.bsText,
      [if (hit.ambiguous) Reason.ambiguousDate],
    );
  }
  final reasons = <Reason>[
    if (hit != null && hit.bsOutOfRange) Reason.bsOutOfRange,
  ];
  if (ctx.fileModifiedUtc != null) {
    return DateResolution(
      Field(
        ctx.fileModifiedUtc!,
        ruleConfidence['date_from_image']!,
        'date_from_image',
      ),
      DateSource.imageTime,
      hit?.bsText,
      [...reasons, Reason.dateFromImage],
    );
  }
  return DateResolution(
    Field(
      ctx.importedAtUtc,
      ruleConfidence['date_from_import']!,
      'date_from_import',
    ),
    DateSource.importTime,
    hit?.bsText,
    [...reasons, Reason.dateFromImport],
  );
}

final _refundWords = rx(
  r'\b(refund(ed)?|reversal credit|credit note|sales return)\b',
);
final _negation = rx(r"\b(no|not|non|never|without|cannot|unable)\b|n't\b");
final _refundNegated = rx(
  r"\b(not|non|never|without|cannot)\b|n't\b|\bno\s+(?:\w+\s+)?refund",
);

/// A refund label: `Status : Refunded`, `Remarks : Refund for ...`, `Refund Amount : ...`.
final _refundLabel = rx(
  r'^\s*(?:(?:payment|transaction)\s+)?(?:status|type|remarks?|purpose|particulars?)\s*:\s*(?:refund(?:ed)?|reversal credit)\b|^\s*refund(?:ed)?\s+amount\b',
);

/// A document is a refund only by its own markers: a short title row (`CREDIT NOTE`, `Sales
/// Return`) or a refund label. A refund word inside a longer sentence, or one that is negated
/// (`Goods once sold are not refunded`), is policy text on an ordinary purchase.
bool looksLikeRefund(List<Row> rows) => rows.any((r) {
  final t = r.text;
  if (_refundNegated.hasMatch(t)) return false;
  if (_refundLabel.hasMatch(t)) return true;
  return _refundWords.hasMatch(t) && t.trim().split(RegExp(r'\s+')).length <= 5;
});

/// Rupee code or a foreign code written on the row.
String currencyOf(Row row) => MoneyParser.foreignCurrency(row) ?? 'NPR';

bool amountsNear(int a, int b) => (a - b).abs() <= 100;

String cleanName(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// `Label : value` or `Label value` at the start of a row; [alternatives] is a regex alternation.
RegExp labelRe(String alternatives) => RegExp(
  '^\\s*(?:$alternatives)(?![A-Za-z])\\s*(?:\\([A-Za-z ]{1,12}\\))?\\s*[:\\-]?\\s*(.*)\$',
  caseSensitive: false,
);

final _knownLabel = rx(
  r'^(status|amount|remarks?|date|transaction|reference|merchant|total|channel|payment|paid|feature|product|charge|from|to|initiator|purpose|description|receiver|sender|wallet|bank|service)\b',
);
final _colonLabel = RegExp(r"^[A-Za-z][A-Za-z' /().]{1,28}\s*:");

/// Text after the first row matching [re]; an empty value takes the next row unless that row is itself a label.
({String value, int row})? labelValue(List<Row> rows, RegExp re) {
  for (final r in rows) {
    final m = re.firstMatch(r.text);
    if (m == null) continue;
    final v = m.group(1)!.trim();
    if (v.isNotEmpty) return (value: v, row: r.index);
    if (r.index + 1 < rows.length) {
      final n = rows[r.index + 1].text.trim();
      if (n.isNotEmpty &&
          !_knownLabel.hasMatch(n) &&
          !_colonLabel.hasMatch(n)) {
        return (value: n, row: r.index + 1);
      }
    }
  }
  return null;
}

final _phone = RegExp(r'(?:\+?977[-\s]?)?(?<!\d)(9[78]\d{8})(?!\d)');
final _maskedPhone = RegExp(r'(?<![\dA-Za-z])9[78][Xx*#]{3,8}\d{2,4}(?!\d)');

/// Name, phone, wallet id or account tail from one printed value such as
/// `Ram Thapa(9812345678)`, `98XXXXX123`, `##0147` or `Name`.
PartyRef? partyFromValue(
  String raw, {
  bool isWalletId = false,
  bool isAccount = false,
}) {
  var v = raw.trim();
  String? phone;
  final p = _phone.firstMatch(v) ?? _maskedPhone.firstMatch(v);
  if (p != null) {
    phone = p.groupCount >= 1 && p.group(1) != null ? p.group(1) : p.group(0);
    v = v.replaceRange(p.start, p.end, ' ');
  }
  String? tail;
  if (isAccount) {
    final t =
        RegExp(r'(\d{3,})[^\dA-Za-z]*$').firstMatch(v) ??
        RegExp(r'(\d{3,})').allMatches(v).lastOrNull;
    if (t != null) {
      final d = t.group(1)!;
      tail = d.length > 4 ? d.substring(d.length - 4) : d;
      v = v.replaceRange(t.start, t.end, ' ');
    }
  }
  final name = v
      .replaceAll(RegExp(r'[()#]+'), ' ')
      .replaceAll(RegExp(r'^[\s:,.\-]+|[\s:,.\-]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  final letters = RegExp(r'[A-Za-z\u0900-\u097F*]').allMatches(name).length;
  final cleanName = !isWalletId && letters >= 3 ? name : null;
  String? wallet;
  if (isWalletId) {
    wallet = raw.trim().split(RegExp(r'\s+')).first;
  }
  if (cleanName == null && phone == null && wallet == null && tail == null) {
    return null;
  }
  return PartyRef(
    name: cleanName,
    phone: phone,
    walletId: wallet,
    accountTail: tail,
  );
}

PartyRef? mergeParties(Iterable<PartyRef?> parts) {
  String? name, phone, wallet, tail, biller;
  for (final p in parts) {
    if (p == null) continue;
    name ??= p.name;
    phone ??= p.phone;
    wallet ??= p.walletId;
    tail ??= p.accountTail;
    biller ??= p.billerId;
  }
  if (name == null &&
      phone == null &&
      wallet == null &&
      tail == null &&
      biller == null) {
    return null;
  }
  return PartyRef(
    name: name,
    phone: phone,
    walletId: wallet,
    accountTail: tail,
    billerId: biller,
  );
}

/// Failure words, negated success words (`not successful`, `not completed`) and the Nepali
/// words for unsuccessful / failed / cancelled / not done.
final _failedWords = rx(
  r'fail|unsuccess|declin|reject|cancel|\bnot\s+(?:\w+\s+)?(?:success|complete|done|paid|processed)|\u0905\u0938\u092B\u0932|\u0935\u093F\u092B\u0932|\u0930\u0926\u094D\u0926|\u092D\u090F\u0928|\u0939\u0941\u0928\s*\u0938\u0915\u0947\u0928',
);

PaymentStatus classifyStatus(String word) {
  final w = word.toLowerCase();
  if (RegExp(r'incomplete').hasMatch(w)) return PaymentStatus.unknown;
  if (_failedWords.hasMatch(w)) return PaymentStatus.failed;
  if (_negation.hasMatch(w) || w.contains('unpaid')) {
    return PaymentStatus.unknown;
  }
  if (RegExp(r'pend|process|in progress|initiated').hasMatch(w)) {
    return PaymentStatus.pending;
  }
  if (RegExp(r'complete|success|paid|done').hasMatch(w)) {
    return PaymentStatus.success;
  }
  return PaymentStatus.unknown;
}

final _statusLabel = rx(
  r'(?:^|\s)(?:transaction\s+|debit\s+|credit\s+|payment\s+)?(?:status|state)\b\s*:?\s*(.*)$',
);
final _statusPhrase = rx(
  r'payment success(ful)?|transaction (complete(d)?|successful)|you have (sent|received)|successfully',
);

/// Labelled status word, else a success sentence, else null (unknown is never assumed success).
Field<PaymentStatus>? findStatus(List<Row> rows) {
  for (final r in rows) {
    final m = _statusLabel.firstMatch(r.text);
    if (m == null) continue;
    var v = m.group(1)!.trim();
    if (v.isEmpty && r.index + 1 < rows.length) {
      v = rows[r.index + 1].text.trim();
    }
    if (v.isEmpty) continue;
    final s = classifyStatus(v);
    // A "Status" column header in the middle of a row is not a status value.
    if (m.start > 0 && s == PaymentStatus.unknown) continue;
    return Field(
      s,
      s == PaymentStatus.unknown ? 0.5 : ruleConfidence['status_word']!,
      'status_word',
      evidenceRow: r.index,
    );
  }
  for (final r in rows) {
    if (_statusPhrase.hasMatch(r.text) && !_negation.hasMatch(r.text)) {
      return Field(
        PaymentStatus.success,
        ruleConfidence['status_phrase']!,
        'status_phrase',
        evidenceRow: r.index,
      );
    }
  }
  return null;
}

/// First labelled id-like token among [labels] (highest priority first).
Field<String>? findRef(List<Row> rows, List<RegExp> labels) {
  for (final l in labels) {
    final v = labelValue(rows, l);
    if (v == null) continue;
    final token = v.value
        .split(RegExp(r'\s+'))
        .first
        .replaceAll(RegExp(r'[.,;]+$'), '');
    if (RegExp(r'^[A-Za-z0-9/-]{6,32}$').hasMatch(token)) {
      return Field(
        token,
        ruleConfidence['txn_ref_labelled']!,
        'txn_ref_labelled',
        evidenceRow: v.row,
      );
    }
  }
  return null;
}
