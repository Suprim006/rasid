import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';

import '../support/records.dart';

final profile = OwnerProfile.fromRaw(
  names: ['Kamal Demo Shrestha', 'K. D. Shrestha'],
  phones: ['+977-9801234567'],
  walletIds: ['9801234567'],
  accountTails: ['4421'],
);
final matcher = OwnerMatcher(profile);

ParsedRecord pay({
  PartyRef? sender,
  PartyRef? receiver,
  Direction? stated,
  SourceType source = SourceType.walletPayment,
}) => ParsedRecord(
  sourceType: source,
  parserId: 't',
  parserVersion: 1,
  dateSource: DateSource.parsedAd,
  sender: sender,
  receiver: receiver,
  statedDirection: stated,
);

void main() {
  group('normalisePhone', () {
    test('country code, spaces, dashes and brackets are stripped', () {
      for (final raw in [
        '+977-9812345678',
        '977 9812345678',
        '(+977) 98-1234-5678',
        '9812345678',
        '09812345678',
        '+9779812345678',
      ]) {
        expect(normalisePhone(raw), '9812345678', reason: raw);
      }
    });
    test('masked numbers keep only the visible digits', () {
      expect(normalisePhone('98XXXXX123'), '98XXXXX123');
      expect(normalisePhone('98*****123'), '98XXXXX123');
      expect(normalisePhone('98#####123'), '98XXXXX123');
    });
    test('not a mobile number', () {
      for (final raw in ['12345', '', 'abc', '01-4412345', '98123456789']) {
        expect(normalisePhone(raw), isNull, reason: raw);
      }
    });
  });

  group('normaliseName', () {
    test('lower case, honorifics out, spaces collapsed, tokens sorted', () {
      expect(normaliseName('Mr. Kamal  DEMO Shrestha'), 'demo kamal shrestha');
      expect(normaliseName('Shree Ram Thapa'), 'ram thapa');
      expect(normaliseName('Dr Sita Gurung'), 'gurung sita');
      expect(normaliseName('Mrs. Sita-Devi Gurung'), 'devi gurung sita');
    });
    test('masks are dropped, visible tail kept', () {
      expect(normaliseName('***** *** SHRESTHA'), 'shrestha');
    });
    test('Devanagari names survive', () {
      expect(normaliseName('श्री राम थापा'), 'थापा राम');
    });
  });

  group('matchScore', () {
    test('exact phone, wallet id, tail', () {
      expect(matcher.matchScore(const PartyRef(phone: '9801234567')), 1.0);
      expect(matcher.matchScore(const PartyRef(walletId: '9801234567')), 1.0);
      expect(matcher.matchScore(const PartyRef(accountTail: '4421')), 0.9);
      expect(matcher.matchScore(const PartyRef(accountTail: '421')), 0.6);
      expect(matcher.matchScore(const PartyRef(accountTail: '9999')), 0);
    });
    test('names: full match strong, masked tail weak, partial weak', () {
      expect(
        matcher.matchScore(const PartyRef(name: 'KAMAL DEMO SHRESTHA')),
        0.95,
      );
      expect(
        matcher.matchScore(const PartyRef(name: 'Shrestha Kamal Demo')),
        0.95,
      );
      expect(
        matcher.matchScore(const PartyRef(name: '***** *** SHRESTHA')),
        0.6,
      );
      expect(matcher.matchScore(const PartyRef(name: 'Kamal Shrestha')), 0.8);
      expect(matcher.matchScore(const PartyRef(name: 'Ram Thapa')), 0);
      expect(matcher.matchScore(const PartyRef(name: 'Kamal')), 0);
    });
    test('masked phone: visible head and tail must agree', () {
      expect(matcher.matchScore(const PartyRef(phone: '98XXXXX567')), 0.6);
      expect(matcher.matchScore(const PartyRef(phone: '98XXXXX999')), 0);
      expect(matcher.matchScore(const PartyRef(phone: '97XXXXX567')), 0);
    });
    test('the best field wins', () {
      expect(
        matcher.matchScore(
          const PartyRef(name: 'Ram Thapa', phone: '9801234567'),
        ),
        1.0,
      );
    });
    test('an empty profile matches nothing', () {
      expect(
        OwnerMatcher(OwnerProfile.fromRaw())
            .matchScore(const PartyRef(phone: '9801234567')),
        0,
      );
    });
  });

  group('direction', () {
    const me = PartyRef(name: 'Kamal Demo Shrestha', phone: '9801234567');
    const other = PartyRef(name: 'Sita Invented Gurung', phone: '9807654321');
    test(
      'sender is me -> out, receiver is me -> in, both -> self_transfer',
      () {
        expect(
          matcher.direction(pay(sender: me, receiver: other)),
          Direction.outgoing,
        );
        expect(
          matcher.direction(pay(sender: other, receiver: me)),
          Direction.incoming,
        );
        expect(
          matcher.direction(pay(sender: me, receiver: me)),
          Direction.selfTransfer,
        );
      },
    );
    test('neither side is me -> not_mine', () {
      expect(
        matcher.direction(
          pay(
            sender: other,
            receiver: const PartyRef(name: 'Hari Magar'),
          ),
        ),
        Direction.notMine,
      );
    });
    test('Debit / Credit wording decides only when the stated side has no name or phone', () {
      const tailOnly = PartyRef(accountTail: '9999');
      expect(
        matcher.direction(pay(receiver: other, stated: Direction.outgoing)),
        Direction.outgoing,
      );
      expect(
        matcher.direction(
          pay(sender: tailOnly, receiver: other, stated: Direction.outgoing),
        ),
        Direction.outgoing,
      );
      expect(
        matcher.direction(
          pay(sender: other, receiver: other, stated: Direction.outgoing),
        ),
        Direction.notMine,
      );
      expect(
        matcher.direction(pay(sender: other, stated: Direction.incoming)),
        Direction.incoming,
      );
    });
    test('no parties and no wording -> unknown', () {
      expect(matcher.direction(pay()), Direction.unknown);
    });
    test('retail, utility and generic bills are the owner paying', () {
      for (final s in [
        SourceType.retailReceipt,
        SourceType.utilityBill,
        SourceType.generic,
      ]) {
        expect(matcher.direction(rec(source: s)), Direction.outgoing);
      }
    });
    test(
      'masked-name-only match is weak: direction found, review reason added',
      () {
        final a = matcher.assess(
          pay(
            sender: other,
            receiver: const PartyRef(name: '***** SHRESTHA'),
          ),
        );
        expect(a.direction, Direction.incoming);
        expect(a.reasons, [Reason.weakOwnerMatch]);
      },
    );
    test('a strong match carries no reasons', () {
      expect(matcher.assess(pay(sender: me, receiver: other)).reasons, isEmpty);
    });
    test('no owner profile: unknown unless the receipt states it (wallet and bank only)', () {
      final none = OwnerMatcher(OwnerProfile.fromRaw());
      final a = none.assess(pay(sender: me, receiver: other));
      expect(
        [a.direction, a.reasons],
        [
          Direction.unknown,
          [Reason.noOwnerProfile],
        ],
      );
      expect(
        none.assess(pay(sender: other, stated: Direction.incoming)).direction,
        Direction.incoming,
      );
      expect(
        none.assess(rec(source: SourceType.retailReceipt)).reasons,
        isEmpty,
      );
    });
  });
}
