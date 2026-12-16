import '../domain/enums.dart';
import '../domain/models.dart';
import '../domain/reasons.dart';
import 'amount_words.dart';
import 'bank_qr.dart';
import 'confidence.dart';
import 'kit.dart';
import 'parser.dart';
import 'rows.dart';

/// Shared reading of payment receipts (wallet apps and bank apps); the two
/// subclasses differ only in what they detect.
abstract class PaymentReceiptParser implements BillParser {
  @override
  int get version => 1;

  List<(RegExp, double)> get anchors;

  static final _amountLabels = [
    rx(r'total\s*amount'),
    rx(r'total\s*calculated\s*amount'),
    rx(r'transaction\s*amount'),
    rx(
      r'(?<!total\s)(?<!calculated\s)(?<!charge\s)(?<!transaction\s)(?<!bill\s)(?<!esewa\s)(?<!service\s)\bamount\b',
    ),
    rx(r'you have (?:sent|received)'),
  ];
  static final _baseAmount = [_amountLabels[2], _amountLabels[3]];
  static final _feeLabels = [
    rx(r'service\s*charge'),
    rx(r'charge\s*amount'),
    rx(r'esewa\s*charge'),
    rx(r'(?<!service\s)(?<!esewa\s)\bcharge\b(?!\s*amount)'),
    rx(r'\bfee\b'),
  ];
  static final _refLabels = [
    labelRe(r'reference\s*code'),
    labelRe(r'trans[a-z]{0,2}tion\s*(?:id|no)'),
    labelRe(r'txn\s*id'),
    labelRe(r'reference\s*id'),
    labelRe(r'receipt\s*(?:id|no)'),
    labelRe(r'vendor\s*transaction\s*id'),
    labelRe(r'bank\s*ref(?:erence)?'),
  ];
  static final _senderLabels = <(RegExp, bool, bool)>[
    (labelRe(r'initiator\s*name'), false, false),
    (labelRe(r'initiator'), false, false),
    (labelRe(r'paid\s*by'), false, false),
    (labelRe(r"sender'?s?\s*name"), false, false),
    (labelRe(r'source\s*mobile'), false, false),
    (labelRe(r'sender\s*(?:esewa|khalti)\s*id'), true, false),
    (labelRe(r'from(?!\s*account)'), false, false),
    (
      labelRe(
        r"sender'?s?\s*account|from\s*account|transaction\s*account|debit\s*account",
      ),
      false,
      true,
    ),
  ];
  static final _receiverLabels = <(RegExp, bool, bool)>[
    (labelRe(r'(?:qr\s*)?merchant\s*name'), false, false),
    (labelRe(r"receiver'?s?\s*name"), false, false),
    (labelRe(r'receiver\s*(?:esewa|khalti)\s*id'), true, false),
    (labelRe(r'wallet\s*id'), true, false),
    (labelRe(r'to(?!\s*account)'), false, false),
    (labelRe(r'paid\s*to'), false, false),
    (labelRe(r'benefic\w*\s*name'), false, false),
    (labelRe(r'account\s*holder\s*name'), false, false),
    (
      labelRe(r"receiver'?s?\s*account|to\s*account|benefic\w*\s*account"),
      false,
      true,
    ),
  ];
  static final _merchant = labelRe(r'(?:qr\s*)?merchant\s*name');
  static final _note = [
    labelRe(r'remarks?'),
    labelRe(r'particulars?'),
    labelRe(r'purpose'),
  ];
  // Rows whose numbers are not the paid amount: free text and the amount spelled in words.
  static final _noteRow = rx(
    r'^\s*(?:remarks?|purpose|particulars?|description|narration|memo|note|amount\s*in\s*words)\b',
  );
  static final _words = labelRe(r'amount\s*in\s*words');
  static final _attribute = labelRe(r'payment\s*attribute');
  static final _yourPayment = rx(r'\byour payment of\b');
  static final _typeDebit = rx(r'transaction\s*type\s*:?\s*(debit|credit)');
  static final _sentWords = rx(r'you have sent');
  static final _receivedWords = rx(r'you have received');
  static final _sent = rx(r'you have sent .*? to (.+?)\s*\.?\s*$');
  static final _received = rx(r'you have received .*? from (.+?)\s*\.?\s*$');
  static final _accountName = labelRe(r'account\s*name\.?');
  static final _accountNo = labelRe(r'account\s*no\.?');

  @override
  double detect(List<Row> rows) => anchorScore(rows, anchors);

  PartyRef? _side(List<Row> rows, List<(RegExp, bool, bool)> labels) =>
      mergeParties([
        for (final (re, isId, isAcct) in labels)
          () {
            final v = labelValue(rows, re);
            return v == null
                ? null
                : partyFromValue(v.value, isWalletId: isId, isAccount: isAcct);
          }(),
      ]);

  @override
  ParsedRecord parse(List<Row> rows, ParseContext ctx) {
    final reasons = <Reason>[];
    final pick = pickAmount(rows, _amountLabels, skipRow: _noteRow);
    if (pick != null && pick.hit.oddGrouping) reasons.add(Reason.oddGrouping);

    final fee = pickAmount(rows, _feeLabels, skipRow: _noteRow)?.field.value;
    final base = pickAmount(rows, _baseAmount, skipRow: _noteRow)?.field.value;
    final totalKeyword =
        pick != null && pick.field.ruleId == 'amount_keyword_priority1';
    bool? feeCheck;
    if (totalKeyword && fee != null && base != null) {
      feeCheck = amountsNear(base + fee, pick.field.value);
    }
    // A total that no fee explains must agree with the plain amount.
    final tie =
        pick != null &&
        (pick.tie ||
            (totalKeyword &&
                base != null &&
                feeCheck != true &&
                !amountsNear(base, pick.field.value)));
    if (tie) reasons.add(Reason.amountTie);
    if (feeCheck == false) reasons.add(Reason.feeMismatch);
    if (totalKeyword && fee != null && fee > 0) reasons.add(Reason.feeIncluded);

    final status = findStatus(rows);
    final ref = findRef(rows, _refLabels);
    final checks = <String, bool?>{
      'amount_unique': pick == null ? null : !tie,
      'status_word': status != null && status.value != PaymentStatus.unknown,
      'txn_ref': ref != null,
      'fee': feeCheck,
    };

    final qr = readQrHeader(rows);
    var amount = pick?.field;
    if (amount == null && qr?.amountPaisa != null) {
      amount = Field(
        qr!.amountPaisa!,
        ruleConfidence['amount_keyword_lower']!,
        'amount_header',
      );
    }
    final headerOk = qr?.amountPaisa == null || amount == null
        ? null
        : qr!.amountPaisa == amount.value;
    if (headerOk == false) reasons.add(Reason.amountTie);
    checks['header_amount'] = headerOk;
    final words = labelValue(rows, _words);
    final spelled = words == null ? null : parseAmountWords(words.value);
    final wordsOk = spelled == null || amount == null
        ? null
        : spelled == amount.value;
    if (wordsOk == false) reasons.add(Reason.amountWordsMismatch);
    checks['words'] = wordsOk;
    if (amount != null && pick != null && pick.hit.fixed) {
      reasons.add(Reason.ocrDigitFix);
      // Only a numeric check (amount + fee = total) can vouch for a repaired digit.
      if (feeCheck != true) {
        amount = Field(
          amount.value,
          amount.confidence * ocrFixFactor,
          amount.ruleId,
          evidenceRow: amount.evidenceRow,
        );
      }
    }

    final block = _accountBlocks(rows);
    var sender = mergeParties([
      _side(rows, _senderLabels),
      block.$1,
      qr?.owner,
    ]);
    var receiver = mergeParties([_side(rows, _receiverLabels), block.$2]);
    for (final r in rows) {
      final s = _sent.firstMatch(r.text);
      final g = _received.firstMatch(r.text);
      if (s != null) {
        receiver = mergeParties([
          receiver,
          PartyRef(name: cleanName(s.group(1)!)),
        ]);
      }
      if (g != null) {
        sender = mergeParties([sender, PartyRef(name: cleanName(g.group(1)!))]);
      }
    }

    final merchantValue = labelValue(rows, _merchant);
    final attribute = labelValue(rows, _attribute);
    final fromAttribute = attribute == null
        ? null
        : merchantFromAttribute(attribute.value);
    final merchant = merchantValue != null
        ? Field(
            cleanName(merchantValue.value),
            ruleConfidence['merchant_labelled']!,
            'merchant_labelled',
            evidenceRow: merchantValue.row,
          )
        : fromAttribute == null
        ? null
        : Field(
            fromAttribute,
            ruleConfidence['merchant_attribute']!,
            'merchant_attribute',
            evidenceRow: attribute!.row,
          );

    final refund = looksLikeRefund(rows);
    if (refund) reasons.add(Reason.refund);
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
      txnRef: ref,
      sender: sender,
      receiver: receiver,
      merchantName: merchant,
      feePaisa: fee,
      isRefund: refund,
      statedDirection: _statedDirection(rows),
      note: _noteOf(rows),
      reasons: [...reasons, ...date.reasons],
      crossChecks: checks,
    );
  }

  Direction? _statedDirection(List<Row> rows) {
    for (final r in rows) {
      final t = _typeDebit.firstMatch(r.text);
      if (t != null) {
        return t.group(1)!.toLowerCase() == 'debit'
            ? Direction.outgoing
            : Direction.incoming;
      }
      if (_sentWords.hasMatch(r.text)) return Direction.outgoing;
      if (_receivedWords.hasMatch(r.text)) return Direction.incoming;
      if (_yourPayment.hasMatch(r.text)) return Direction.outgoing;
    }
    return null;
  }

  String? _noteOf(List<Row> rows) {
    for (final l in _note) {
      final v = labelValue(rows, l);
      if (v != null) return v.value;
    }
    return null;
  }

  /// connectIPS-style receipts print two `Account Name` / `Account No` blocks: debit side first.
  (PartyRef?, PartyRef?) _accountBlocks(List<Row> rows) {
    final names = [
      for (final r in rows)
        if (_accountName.hasMatch(r.text)) r,
    ];
    final nos = [
      for (final r in rows)
        if (_accountNo.hasMatch(r.text)) r,
    ];
    if (names.length != 2) return (null, null);
    PartyRef? at(int i) {
      final n = partyFromValue(
        _accountName.firstMatch(names[i].text)!.group(1)!,
      );
      final a = i < nos.length
          ? partyFromValue(
              _accountNo.firstMatch(nos[i].text)!.group(1)!,
              isAccount: true,
            )
          : null;
      return mergeParties([n, a]);
    }

    return (at(0), at(1));
  }
}
