import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/reasons.dart';

void main() {
  test('every reason has a unique code and a sentence', () {
    final codes = Reason.values.map((r) => r.code).toSet();
    expect(codes.length, Reason.values.length);
    for (final r in Reason.values) {
      expect(r.sentence.trim(), isNotEmpty);
      expect(Reason.fromCode(r.code), r);
    }
    expect(Reason.fromCode('nope'), isNull);
  });

  test('enum keys match the database vocabulary', () {
    expect(enumFromKey(Direction.values, 'in'), Direction.incoming);
    expect(
      enumFromKey(SourceType.values, 'utility_bill'),
      SourceType.utilityBill,
    );
    expect(enumFromKey(Status.values, 'failed_payment'), Status.failedPayment);
    expect(enumFromKey(Status.values, 'x'), isNull);
  });
}
