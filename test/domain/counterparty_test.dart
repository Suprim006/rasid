import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/counterparty.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';

import '../../tool/in_memory_lookup.dart';
import '../support/records.dart';

ParsedRecord pay({
  PartyRef? sender,
  PartyRef? receiver,
  String? merchant,
  SourceType source = SourceType.walletPayment,
}) => ParsedRecord(
  sourceType: source,
  parserId: 't',
  parserVersion: 1,
  dateSource: DateSource.parsedAd,
  sender: sender,
  receiver: receiver,
  merchantName: merchant == null ? null : Field(merchant, 0.9, 'm'),
);

void main() {
  late InMemoryCounterpartyLookup lookup;
  late CounterpartyResolver resolver;
  setUp(() {
    lookup = InMemoryCounterpartyLookup();
    resolver = CounterpartyResolver(lookup);
  });

  group('candidate', () {
    test('outgoing: the receiver, or the merchant name when there is one', () {
      final c = CounterpartyResolver.candidate(
        pay(
          receiver: const PartyRef(
            name: 'Sita Invented Gurung',
            phone: '9807654321',
          ),
        ),
        Direction.outgoing,
      )!;
      expect(
        [c.kind, c.displayName],
        [CounterpartyKind.person, 'Sita Invented Gurung'],
      );
      expect(
        c.aliases,
        containsAll([
          (AliasKind.phone, '9807654321'),
          (AliasKind.personName, 'gurung invented sita'),
        ]),
      );
      final m = CounterpartyResolver.candidate(
        pay(merchant: 'Demo Cafe Pokhara'),
        Direction.outgoing,
      )!;
      expect(
        [m.kind, m.displayName],
        [CounterpartyKind.merchant, 'Demo Cafe Pokhara'],
      );
      expect(m.aliases, [(AliasKind.merchantName, 'demo cafe pokhara')]);
    });
    test('incoming: the sender', () {
      final c = CounterpartyResolver.candidate(
        pay(
          sender: const PartyRef(name: 'Sita Gurung'),
          receiver: const PartyRef(name: 'Me'),
        ),
        Direction.incoming,
      )!;
      expect(c.displayName, 'Sita Gurung');
    });
    test('utility biller keeps the biller id', () {
      final c = CounterpartyResolver.candidate(
        rec(
          source: SourceType.utilityBill,
          merchant: const Field('Nepal Telecom', 0.95, 'm'),
          receiver: const PartyRef(
            name: 'Nepal Telecom',
            billerId: '9841000002',
          ),
        ),
        Direction.outgoing,
      )!;
      expect(c.kind, CounterpartyKind.biller);
      expect(
        c.aliases,
        containsAll([
          (AliasKind.billerId, '9841000002'),
          (AliasKind.merchantName, 'nepal telecom'),
        ]),
      );
    });
    test('an account tail is an alias only when it is the only identifier', () {
      final only = CounterpartyResolver.candidate(
        pay(receiver: const PartyRef(accountTail: '0055')),
        Direction.outgoing,
      )!;
      expect(
        [only.kind, only.displayName],
        [CounterpartyKind.bank, 'Account ending 0055'],
      );
      expect(only.aliases, [(AliasKind.accountTail, '0055')]);
      final named = CounterpartyResolver.candidate(
        pay(
          receiver: const PartyRef(name: 'Ram Thapa', accountTail: '9580'),
        ),
        Direction.outgoing,
      )!;
      expect(named.aliases.map((a) => a.$1), [AliasKind.personName]);
    });
    test('wallet id only, nothing at all', () {
      final w = CounterpartyResolver.candidate(
        pay(receiver: const PartyRef(walletId: 'demo_wallet')),
        Direction.outgoing,
      )!;
      expect(
        [w.kind, w.displayName],
        [CounterpartyKind.wallet, 'Wallet demo_wallet'],
      );
      expect(CounterpartyResolver.candidate(pay(), Direction.outgoing), isNull);
    });
  });

  group('resolve', () {
    test(
      'same phone joins, even when the name is spelled differently',
      () async {
        final a = await resolver.resolve(
          pay(
            receiver: const PartyRef(name: 'Sita Gurung', phone: '9807654321'),
          ),
          Direction.outgoing,
        );
        final b = await resolver.resolve(
          pay(
            receiver: const PartyRef(name: 'SITA G.', phone: '+977 9807654321'),
          ),
          Direction.outgoing,
        );
        expect(b!.id, a!.id);
        expect([a.created, b.created], [true, false]);
        expect(lookup.count, 1);
      },
    );
    test('merchant names match across case and punctuation', () async {
      final a = await resolver.resolve(
        rec(
          source: SourceType.retailReceipt,
          merchant: const Field('BHAT-BHATENI SUPERMARKET', 0.95, 'm'),
        ),
        Direction.outgoing,
      );
      final b = await resolver.resolve(
        rec(
          source: SourceType.retailReceipt,
          merchant: const Field('Bhat Bhateni  Supermarket.', 0.95, 'm'),
        ),
        Direction.outgoing,
      );
      expect(b!.id, a!.id);
    });
    test(
      'a person name alone is only a suggestion, never a silent merge',
      () async {
        final a = await resolver.resolve(
          pay(
            receiver: const PartyRef(name: 'Ram Thapa', phone: '9811111111'),
          ),
          Direction.outgoing,
        );
        final b = await resolver.resolve(
          pay(receiver: const PartyRef(name: 'ram thapa')),
          Direction.outgoing,
        );
        expect(b!.id, isNot(a!.id));
        expect(b.created, isTrue);
        expect(b.suggestedId, a.id);
      },
    );
    test('a joined counterparty learns the new aliases', () async {
      final a = await resolver.resolve(
        pay(
          receiver: const PartyRef(name: 'Sita Gurung', phone: '9807654321'),
        ),
        Direction.outgoing,
      );
      await resolver.resolve(
        pay(
          receiver: const PartyRef(
            name: 'Sita G Gurung',
            phone: '9807654321',
            walletId: '9807654321',
          ),
        ),
        Direction.outgoing,
      );
      final byWallet = await resolver.resolve(
        pay(receiver: const PartyRef(walletId: '9807654321')),
        Direction.outgoing,
      );
      expect(byWallet!.id, a!.id);
    });
    test('biller id joins a biller seen under another spelling', () async {
      final a = await resolver.resolve(
        rec(
          source: SourceType.utilityBill,
          merchant: const Field('WorldLink', 0.95, 'm'),
          receiver: const PartyRef(name: 'WorldLink', billerId: 'demo_user05'),
        ),
        Direction.outgoing,
      );
      final b = await resolver.resolve(
        rec(
          source: SourceType.utilityBill,
          merchant: const Field('World Link Communications', 0.95, 'm'),
          receiver: const PartyRef(billerId: 'demo_user05'),
        ),
        Direction.outgoing,
      );
      expect(b!.id, a!.id);
    });
    test('nothing to resolve gives null', () async {
      expect(await resolver.resolve(pay(), Direction.outgoing), isNull);
    });
  });
}
