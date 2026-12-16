import '../domain/enums.dart';
import '../domain/models.dart';
import '../domain/reasons.dart';
import 'confidence.dart';
import 'kit.dart';
import 'parser.dart';
import 'rows.dart';

/// Electricity, telecom and internet bills and top-ups, including ones paid through a wallet.
class UtilityParser implements BillParser {
  @override
  String get id => 'utility';
  @override
  int get version => 1;
  @override
  SourceType get sourceType => SourceType.utilityBill;

  static RegExp _rowStart(String biller) =>
      rx('^\\s*(?:(?:service|feature|product)\\s*name\\s*:?\\s*)?(?:$biller)');

  /// Biller rows start with the biller name (or `Service Name : ...`) so a remark such as
  /// "ncell recharge" on a person-to-person receipt does not turn it into a utility bill.
  static final _billers = <(String, RegExp)>[
    (
      'Nepal Electricity Authority',
      _rowStart(
        r'\u0928\u0947\u092A\u093E\u0932 \u0935\u093F\u0926\u094D\u092F\u0941\u0924|nepal electricity authority|nea\b',
      ),
    ),
    (
      'Nepal Telecom',
      _rowStart(
        r'nt\s+(?:prepaid|postpaid|namaste|landline|ftth)|nepal telecom',
      ),
    ),
    ('Ncell', _rowStart(r'ncell')),
    ('WorldLink', _rowStart(r'world\s*link')),
    ('Vianet', _rowStart(r'vianet')),
    ('Subisu', _rowStart(r'subisu')),
    ('Classic Tech', _rowStart(r'classic\s*tech')),
    ('DishHome', _rowStart(r'dish\s*home')),
    ('NetTV', _rowStart(r'net\s*tv')),
    ('SimTV', _rowStart(r'sim\s*tv')),
  ];

  static final _anchors = <(RegExp, double)>[
    for (final b in _billers) (b.$2, 0.9),
    (rx(r'\bsc\s*no|consumer\s*id|customer\s*id'), 0.4),
    (rx(r'subscriber\s*no|postpaid number|landline no|mobile number'), 0.3),
    (rx(r'invoice\s*(id|no)|username|user\s*id'), 0.2),
    (rx(r'bill amount|payable amount|total paid amount'), 0.3),
    (rx(r'due date'), 0.2),
    (rx(r'top-?up'), 0.3),
  ];

  static final _amountLabels = [
    rx(r'total\s*paid\s*amount'),
    rx(r'payable\s*amount'),
    rx(r'grand\s*total'),
    rx(r'total\s*amount'),
    rx(r'bill\s*amount'),
    rx(r'(?<!total\s)(?<!bill\s)(?<!payable\s)\bamount\b'),
  ];
  static final _paid = rx(
    r'total\s*paid\s*amount|amount\s*paid|payment success|(?<!to\s+be\s)(?<!not\s)\bpaid\b(?!\s*(by|to))',
  );
  static final _refLabels = [
    labelRe(r'reference\s*code'),
    labelRe(r'trans[a-z]{0,2}tion\s*(?:id|no)'),
    labelRe(r'invoice\s*(?:id|no)\.?'),
    labelRe(r'receipt\s*(?:id|no)'),
    labelRe(r'vendor\s*transaction\s*id'),
  ];
  static final _billerIdLabels = [
    labelRe(r'sc\s*(?:no|number)\.?'),
    labelRe(r'subscriber\s*no\.?'),
    labelRe(r'(?:postpaid|mobile)\s*number'),
    labelRe(r'landline\s*no\.?'),
    labelRe(r'user\s*(?:id|name)'),
    labelRe(r'(?:consumer|customer)\s*id'),
  ];
  static final _month = rx(
    r'(baisakh|jestha|ashadh|shrawan|bhadra|ashwin|kartik|mangsir|poush|magh|falgun|chaitra)\s*/\s*\d{4}',
  );

  @override
  double detect(List<Row> rows) => anchorScore(rows, _anchors);

  @override
  ParsedRecord parse(List<Row> rows, ParseContext ctx) {
    final reasons = <Reason>[];
    final pick = pickAmount(rows, _amountLabels);
    if (pick != null && pick.tie) {
      reasons.add(Reason.amountTie);
    }
    if (pick != null && pick.hit.oddGrouping) {
      reasons.add(Reason.oddGrouping);
    }

    var status = findStatus(rows);
    if (status == null) {
      final paidRow = rows.where((r) => _paid.hasMatch(r.text)).firstOrNull;
      if (paidRow != null) {
        status = Field(
          PaymentStatus.success,
          ruleConfidence['status_phrase']!,
          'status_phrase',
          evidenceRow: paidRow.index,
        );
      } else {
        reasons.add(Reason.billNotPayment);
      }
    }

    var amount = pick?.field;
    if (amount != null && pick!.hit.fixed) {
      reasons.add(Reason.ocrDigitFix);
      amount = Field(
        amount.value,
        amount.confidence * ocrFixFactor,
        amount.ruleId,
        evidenceRow: amount.evidenceRow,
      );
    }

    String? billerName;
    Row? billerRow;
    for (final r in rows.take(15)) {
      for (final (name, re) in _billers) {
        if (billerName == null && re.hasMatch(r.text)) {
          billerName = name;
          billerRow = r;
        }
      }
    }
    String? billerId;
    for (final l in _billerIdLabels) {
      final v = labelValue(rows, l);
      final token = v?.value.split(RegExp(r'\s+')).first;
      if (token != null && RegExp(r'^[A-Za-z0-9._/-]{4,}$').hasMatch(token)) {
        billerId = token;
        break;
      }
    }

    final refund = looksLikeRefund(rows);
    if (refund) {
      reasons.add(Reason.refund);
    }
    final date = resolveDate(rows, ctx);
    return ParsedRecord(
      sourceType: sourceType,
      parserId: id,
      parserVersion: version,
      amountPaisa: amount,
      currency: pick == null ? 'NPR' : currencyOf(pick.row),
      occurredAt: date.field,
      dateSource: date.source,
      bsDateText: date.bsText,
      paymentStatus: status,
      txnRef: findRef(rows, _refLabels),
      receiver: billerName == null && billerId == null
          ? null
          : PartyRef(name: billerName, billerId: billerId),
      merchantName: billerName == null
          ? null
          : Field(
              billerName,
              ruleConfidence['merchant_seed']!,
              'merchant_seed',
              evidenceRow: billerRow!.index,
            ),
      isRefund: refund,
      note: rows
          .map((r) => _month.firstMatch(r.text)?.group(0))
          .whereType<String>()
          .firstOrNull,
      reasons: [...reasons, ...date.reasons],
    );
  }
}
