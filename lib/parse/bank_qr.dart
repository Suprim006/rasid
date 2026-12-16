import '../domain/models.dart';
import 'kit.dart';
import 'rows.dart';

/// The sentence above a bank app's QR confirmation table:
/// `Dear NAME, your payment of NPR 130.00 with charge 0.00 for ID from account 098###407
/// is successful.` It wraps over several rows, so it is read from the joined head of the page.
class QrHeader {
  const QrHeader({this.amountPaisa, this.owner});
  final int? amountPaisa;

  /// The name after `Dear` and the masked account tail: the sender, which is the owner.
  final PartyRef? owner;
}

final _header = rx(
  r'dear\s+([^,]{2,40}),\s*your\s+payment\s+of\s+(?:rs\.?\s*)?(\d[\d,]*(?:\.\d{1,2})?)\s+with\s+charge\s+[\d,.]+\s+for\s+\S+\s+from\s+account\s+([A-Za-z0-9#*]+)',
);

QrHeader? readQrHeader(List<Row> rows) {
  final head = rows.take(14).map((r) => r.text).join(' ');
  final m = _header.firstMatch(head);
  if (m == null) return null;
  final parts = m.group(2)!.replaceAll(',', '').split('.');
  final paise = parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0;
  // A letter O printed for a zero is the usual misread in a masked account number.
  final account = m.group(3)!.replaceAll(RegExp('[Oo]'), '0');
  return QrHeader(
    amountPaisa: int.parse(parts[0]) * 100 + paise,
    owner: mergeParties([
      partyFromValue(m.group(1)!),
      partyFromValue(account, isAccount: true),
    ]),
  );
}

/// `digits/purpose/id/merchant` printed as `Payment Attribute`, wrapped over several
/// lines, so a space may sit before or after a slash. The merchant is the last segment.
String? merchantFromAttribute(String attribute) {
  final tidy = attribute.replaceAll(RegExp(r'\s*/\s*'), '/');
  final segments = tidy.split('/');
  if (segments.length < 2) return null;
  final last = cleanName(segments.last);
  return RegExp(r'[A-Za-z\u0900-\u097F]{3,}').hasMatch(last) ? last : null;
}
