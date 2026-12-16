import '../domain/enums.dart';
import 'kit.dart';
import 'payment_parser.dart';

/// Bank-app and connectIPS transfer receipts.
class BankParser extends PaymentReceiptParser {
  @override
  String get id => 'bank';
  @override
  SourceType get sourceType => SourceType.bankTransfer;

  @override
  final anchors = <(RegExp, double)>[
    (rx(r'fund transfer'), 0.45),
    (rx(r'transaction type\s*:?\s*(debit|credit)'), 0.3),
    (
      rx(
        r"from account|to account|sender'?s? (name|account)|receiver'?s? (name|account)",
      ),
      0.3,
    ),
    (rx(r'benefic'), 0.3),
    (rx(r'debit status|credit status'), 0.4),
    (
      rx(
        r'nic asia|global ime|siddhartha|nabil|himalayan|connectips|nmb|sanima|prabhu|laxmi|machhapuchhre|kumari|citizens|everest|mega bank',
      ),
      0.2,
    ),
    (rx(r'payment transaction details|transaction details'), 0.15),
  ];
}
