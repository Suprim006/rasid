import '../domain/enums.dart';
import '../domain/keyword.dart';
import '../domain/models.dart';
import '../domain/reasons.dart';
import 'confidence.dart';
import 'kit.dart';
import 'money_parser.dart';
import 'parser.dart';
import 'rows.dart';

/// Supermarket, pasal, restaurant and ride receipts built on Nepal's tax-invoice terms.
class RetailParser implements BillParser {
  RetailParser(this.knownMerchants);

  /// Lower-case merchant keywords from the seed dictionary.
  final Set<String> knownMerchants;

  @override
  String get id => 'retail';
  @override
  int get version => 1;
  @override
  SourceType get sourceType => SourceType.retailReceipt;

  static final _anchors = <(RegExp, double)>[
    (rx(r'\bPAN\b|\bVAT\s*(no|reg|number)'), 0.3),
    (
      rx(r'tax\s*invoice|abbreviated|\u0915\u0930\s*\u092C\u0940\u091C\u0915'),
      0.4,
    ),
    (
      rx(
        r'\b(bill|invoice|inv|receipt)\s*(no|number|#)|\u092C\u093F\u0932\s*\u0928\u0902',
      ),
      0.2,
    ),
    (rx(r'sub\s*-?\s*total|taxable'), 0.2),
    (
      rx(r'grand\s*total|net\s*(total|amount)|\u091C\u092E\u094D\u092E\u093E'),
      0.2,
    ),
    (rx(r'\bVAT\b'), 0.15),
    (rx(r'\b(cash|change|tender)'), 0.15),
    (rx(r'in\s*words|\bonly\b|\u092E\u093E\u0924\u094D\u0930'), 0.1),
    (
      rx(
        r'super\s*market|\bmart\b|\bstore\b|pasal|restaurant|\bcafe\b|bhat-?bhateni|salesberry|pathao|indrive',
      ),
      0.2,
    ),
  ];

  static final _skip = rx(
    r'cash|tender|change|received|balance|round(?:ing)?\s*off|rounding',
  );
  static final _totalLabels = [
    rx(r'grand\s*total'),
    rx(r'net\s*(total|amount|payable)'),
    rx(
      r'total\s*amount|amount\s*payable|bill\s*total|bill\s*amount|total\s*payable|\u091C\u092E\u094D\u092E\u093E',
    ),
    rx(
      r'(?<!sub\s)(?<!sub-)(?<!grand\s)(?<!taxable\s)\btotal\b(?!\s*(qty|quantity|items?|savings?|discount|vat|tax))',
    ),
  ];
  static final _sub = rx(r'sub\s*-?\s*total');
  static final _taxable = rx(r'taxable(\s*(amount|value|total))?');
  static final _vat = rx(r'\bVAT\b(?!\s*(no|reg|number|#))');
  static final _discount = rx(r'\bdiscount\b|\bdisc\b');
  static final _service = rx(r'service\s*charge');
  static final _cash = rx(r'\b(cash|tendered?)\b');
  static final _change = rx(r'\b(change|balance returned)\b');
  static final _rate = RegExp(r'(\d+)(?:\.\d+)?\s*%');
  static final _meta = rx(
    r'\b(pan|vat|bill|invoice|inv|date|time|tel|phone|mob|address|cashier|table|counter|customer|name|particulars?|item|description|qty|rate|amount|user|reg|no)\b',
  );
  static final _stop = rx(r'sub\s*-?\s*total|taxable|\btotal\b|grand');
  static final _qty = RegExp(r'(\d+(?:\.\d+)?)\s*[xX\u00D7*]');

  @override
  double detect(List<Row> rows) => anchorScore(rows, _anchors);

  @override
  ParsedRecord parse(List<Row> rows, ParseContext ctx) {
    final reasons = <Reason>[];
    var pick = pickAmount(rows, _totalLabels, skipRow: _skip);
    if (pick == null) {
      pick = guessLargest(rows);
      if (pick != null) reasons.add(Reason.amountGuessed);
    }
    if (pick != null && pick.tie) reasons.add(Reason.amountTie);
    if (pick != null && pick.hit.oddGrouping) reasons.add(Reason.oddGrouping);
    final total = pick?.field.value;

    final sub = amountOf(rows, _sub);
    final taxable = amountOf(rows, _taxable);
    final vatPick = pickAmount(rows, [_vat]);
    final vat = vatPick?.field.value;
    final disc = amountOf(rows, _discount)?.abs() ?? 0;
    final sc = amountOf(rows, _service) ?? 0;
    final items = _items(rows);

    var rate = 13;
    if (vatPick != null) {
      final r = int.tryParse(
        _rate.firstMatch(vatPick.row.text)?.group(1) ?? '',
      );
      if (r == 5 || r == 13) rate = r!;
    }
    bool? vatCheck;
    if (vat != null) {
      final bases = taxable != null
          ? [taxable]
          : (sub != null ? [sub - disc, sub - disc + sc] : <int>[]);
      if (bases.isNotEmpty) {
        vatCheck = bases.any((b) => amountsNear((b * rate + 50) ~/ 100, vat));
      }
    }
    bool? sumCheck;
    if (total != null) {
      if (sub != null) {
        sumCheck = amountsNear(sub - disc + sc + (vat ?? 0), total);
      } else if (taxable != null && sc == 0) {
        sumCheck = amountsNear(taxable + (vat ?? 0), total);
      }
    }
    bool? itemsCheck;
    if (items.isNotEmpty) {
      final sum = items.fold(0, (a, i) => a + i.amountPaisa);
      if (sub != null) {
        itemsCheck = amountsNear(sum, sub) || amountsNear(sum - disc, sub);
      } else if (total != null && sum > total + disc + 100) {
        // Without a subtotal, items can only be checked from above (VAT and charges add to them).
        itemsCheck = false;
      }
    }
    bool? cashCheck;
    final cash = amountOf(rows, _cash, moneyLike: true);
    final change = amountOf(rows, _change, moneyLike: true);
    if (cash != null && change != null && total != null) {
      cashCheck = amountsNear(cash - change, total);
    }

    final checks = <String, bool?>{
      'vat': vatCheck,
      'sum': sumCheck,
      'items': itemsCheck,
      'cash': cashCheck,
    };
    if (vatCheck == false) reasons.add(Reason.vatMismatch);
    if (sumCheck == false) reasons.add(Reason.totalMismatch);
    if (itemsCheck == false) reasons.add(Reason.itemsMismatch);
    if (cashCheck == false) reasons.add(Reason.cashMismatch);

    var amount = pick?.field;
    if (amount != null && pick!.hit.fixed) {
      reasons.add(Reason.ocrDigitFix);
      if (!checks.values.contains(true)) {
        amount = Field(
          amount.value,
          amount.confidence * ocrFixFactor,
          amount.ruleId,
          evidenceRow: amount.evidenceRow,
        );
      }
    }

    final date = resolveDate(rows, ctx);
    final merchant = _merchant(rows, reasons);
    final refund = looksLikeRefund(rows);
    if (refund) reasons.add(Reason.refund);

    return ParsedRecord(
      sourceType: sourceType,
      parserId: id,
      parserVersion: version,
      amountPaisa: amount,
      currency: pick == null ? 'NPR' : currencyOf(pick.row),
      occurredAt: date.field,
      dateSource: date.source,
      bsDateText: date.bsText,
      merchantName: merchant,
      vatPaisa: vat,
      subtotalPaisa: sub,
      isRefund: refund,
      lineItems: items,
      reasons: [...reasons, ...date.reasons],
      crossChecks: checks,
    );
  }

  Field<String>? _merchant(List<Row> rows, List<Reason> reasons) {
    for (final r in rows.take(4)) {
      for (final k in knownMerchants) {
        if (containsWord(r.text, k)) {
          return Field(
            cleanName(r.text),
            ruleConfidence['merchant_seed']!,
            'merchant_seed',
            evidenceRow: r.index,
          );
        }
      }
    }
    final pan = rows.indexWhere(
      (r) => RegExp(r'\bPAN\b|\bVAT\b', caseSensitive: false).hasMatch(r.text),
    );
    for (final r in rows.take(pan > 0 ? pan : 5)) {
      final letters = RegExp(r'[A-Za-z\u0900-\u097F]')
          .allMatches(r.text)
          .length;
      if (letters >= 3 &&
          !_meta.hasMatch(r.text) &&
          !RegExp(r'tax|abbreviated', caseSensitive: false).hasMatch(r.text)) {
        reasons.add(Reason.merchantGuessed);
        return Field(
          cleanName(r.text),
          ruleConfidence['merchant_first_row']!,
          'merchant_first_row',
          evidenceRow: r.index,
        );
      }
    }
    return null;
  }

  /// Rows above the first subtotal/total line that read like "name ... amount".
  List<LineItem> _items(List<Row> rows) {
    final items = <LineItem>[];
    for (final r in rows) {
      if (_stop.hasMatch(r.text)) break;
      if (_meta.hasMatch(r.text) ||
          !RegExp(r'^[A-Za-z]').hasMatch(r.text.trim())) {
        continue;
      }
      final hits = MoneyParser.parseAll(r);
      if (hits.isEmpty || !hits.last.hasDecimal) continue;
      final firstHit = hits.firstWhere(
        (h) => h.start > 0,
        orElse: () => hits.last,
      );
      final qty = _qty.firstMatch(r.text.substring(firstHit.start));
      items.add(
        LineItem(
          cleanName(r.text.substring(0, firstHit.start)),
          hits.last.paisa,
          qtyMilli: qty == null
              ? null
              : (double.parse(qty.group(1)!) * 1000).round(),
        ),
      );
    }
    return items;
  }
}
