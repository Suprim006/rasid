import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/parse/bank_parser.dart';
import 'package:rasid/parse/wallet_parser.dart';

import '../../tool/fixture_loader.dart';
import '../support/parser_checks.dart';

void main() {
  final bank = BankParser();
  final all = [WalletParser(), bank];
  final fixtures = loadFixtures('bank_transfer');

  test('at least 4 bank fixtures', () {
    expect(fixtures.length, greaterThanOrEqualTo(4));
    for (final f in fixtures) {
      expect(f.header, contains('SYNTHETIC'), reason: f.id);
    }
  });

  checkFixtures(bank, all, fixtures);

  test(
    'connectIPS: both account blocks, charge kept apart from the amount',
    () {
      final r = parseById(bank, fixtures, 'b03');
      expect(r.sender!.name, 'Kamal Demo Shrestha');
      expect(r.sender!.accountTail, '4421');
      expect(r.receiver!.name, 'Binod Sample Landlord');
      expect(r.receiver!.accountTail, '0044');
      expect(r.amountPaisa!.value, 4000000);
      expect(r.feePaisa, 904);
      expect(r.note, 'rent');
    },
  );

  test('masked names and accounts are kept as written', () {
    final r = parseById(bank, fixtures, 'b01');
    expect(r.sender!.name, '***** *** SHRESTHA');
    expect(r.sender!.accountTail, '4421');
    expect(r.amountPaisa!.value, 10000000);
  });

  test('a receipt with no status line has no status, not a success', () {
    final r = parseById(bank, fixtures, 'b01');
    expect(r.paymentStatus, isNull);
    expect(r.crossChecks['status_word'], isFalse);
  });

  test(
    'one failed side makes the payment failed even when the other succeeded',
    () {
      expect(statusOf(parseById(bank, fixtures, 'b05')), PaymentStatus.failed);
    },
  );

  test('Transaction Type Debit / Credit become the stated direction', () {
    expect(
      parseById(bank, fixtures, 'b02').statedDirection,
      Direction.outgoing,
    );
    expect(
      parseById(bank, fixtures, 'b06').statedDirection,
      Direction.incoming,
    );
  });

  test('zero charge is recorded as zero', () {
    expect(parseById(bank, fixtures, 'b02').feePaisa, 0);
  });
}
