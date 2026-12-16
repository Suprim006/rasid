import '../domain/enums.dart';
import 'kit.dart';
import 'payment_parser.dart';

/// Fonepay, eSewa, Khalti and IME Pay receipts, including ones issued by a bank app.
class WalletParser extends PaymentReceiptParser {
  @override
  String get id => 'wallet';
  @override
  SourceType get sourceType => SourceType.walletPayment;

  @override
  final anchors = <(RegExp, double)>[
    (rx(r'fone\s*pay'), 0.35),
    (rx(r'\be-?sewa\b'), 0.35),
    (rx(r'khalti'), 0.45),
    (rx(r'ime\s*pay'), 0.45),
    (rx(r'transfer receipt|cash transferred receipt'), 0.3),
    (rx(r'send money'), 0.3),
    (rx(r'load to wallet|wallet id'), 0.3),
    (rx(r'you have (sent|received)'), 0.3),
    (rx(r'reference code|transaction id|txn id'), 0.2),
    (rx(r'merchant name|receiver name|paid by|initiator'), 0.25),
    // Bank-app QR payment confirmation (label wordings of the owner's own screenshot).
    (rx(r'qr\s*merchant\s*name'), 0.3),
    (rx(r'payment\s*attribute'), 0.25),
    (rx(r'amount\s*in\s*words'), 0.15),
    (rx(r'your payment of'), 0.2),
    (rx(r'transaction success'), 0.15),
  ];
}
