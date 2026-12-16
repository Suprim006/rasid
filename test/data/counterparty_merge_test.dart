import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/services/counterparty_service.dart';

import '../support/db.dart';
import '../support/seed.dart';

void main() {
  late Store store;
  late CounterpartyService service;
  late int mart, martTwo;

  setUp(() async {
    store = await memoryStore();
    service = CounterpartyService(store);
    await seedBills(store, const [
      Bill('2026-12-02', 'Demo Mart', 'groceries', 1000),
      Bill('2026-12-03', 'Demo Mart Pokhara', 'groceries', 500),
      Bill('2026-12-04', 'Demo Mart Pokhara', 'groceries', 250),
    ]);
    final all = await store.repos.counterparties.summaries();
    mart = all
        .firstWhere((s) => s.counterparty.displayName == 'Demo Mart')
        .counterparty
        .id;
    martTwo = all
        .firstWhere((s) => s.counterparty.displayName == 'Demo Mart Pokhara')
        .counterparty
        .id;
    await store.atomic((r) async {
      await r.counterparties.addAlias(
        mart,
        AliasKind.merchantName,
        'demo mart',
      );
      await r.counterparties.addAlias(
        martTwo,
        AliasKind.merchantName,
        'demo mart pokhara',
      );
      await r.counterparties.addAlias(martTwo, AliasKind.phone, '9800000000');
    });
  });

  tearDown(() => store.db.close());

  test('summaries count only paid, counted bills, biggest first', () async {
    final rows = await store.repos.counterparties.summaries();
    expect(
      [for (final s in rows) s.counterparty.displayName],
      ['Demo Mart', 'Demo Mart Pokhara'],
    );
    expect(rows.first.bills, 1);
    expect(rows.first.paisa, 100000);
    expect(rows.last.bills, 2);
    expect(rows.last.paisa, 75000);
  });

  test('rename sets the label; an empty name clears it', () async {
    await service.rename(mart, '  Mart - near home ');
    expect(
      (await store.repos.counterparties.get(mart))!.userLabel,
      'Mart - near home',
    );
    await service.rename(mart, '   ');
    expect((await store.repos.counterparties.get(mart))!.userLabel, isNull);
  });

  test(
    'merge moves aliases and bills, removes the old one, keeps the label',
    () async {
      await service.rename(martTwo, 'Mart - Pokhara');
      await service.merge(martTwo, mart);

      expect(await store.repos.counterparties.get(martTwo), isNull);
      final into = (await store.repos.counterparties.get(mart))!;
      expect(into.userLabel, 'Mart - Pokhara');
      final aliases = await store.repos.counterparties.aliases(mart);
      expect(
        aliases,
        containsAll([
          (AliasKind.merchantName, 'demo mart'),
          (AliasKind.merchantName, 'demo mart pokhara'),
          (AliasKind.phone, '9800000000'),
        ]),
      );
      expect(
        await store.repos.counterparties.findByAlias(
          AliasKind.phone,
          '9800000000',
        ),
        mart,
      );
      final bills = await store.repos.txns.list(counterpartyId: mart);
      expect(bills.length, 3);
      final summary = (await store.repos.counterparties.summaries()).single;
      expect(summary.paisa, 175000);
    },
  );

  test(
    'merge keeps a label the target already has and moves the category rule',
    () async {
      await service.rename(mart, 'Mart');
      await service.rename(martTwo, 'Other');
      final cat = (await store.repos.categories.idByKey('groceries'))!;
      await store.atomic(
        (r) => r.rules.upsert(RuleKind.counterparty, '$martTwo', cat, null),
      );
      await service.merge(martTwo, mart);
      expect((await store.repos.counterparties.get(mart))!.userLabel, 'Mart');
      final rules = await store.repos.rules.all();
      expect(rules.map((r) => r.matchValue), ['$mart']);
    },
  );

  test(
    'a rule on both: the target keeps its own, none points at the deleted one',
    () async {
      final groceries = (await store.repos.categories.idByKey('groceries'))!;
      final dining = (await store.repos.categories.idByKey('dining'))!;
      await store.atomic((r) async {
        await r.rules.upsert(RuleKind.counterparty, '$mart', groceries, null);
        await r.rules.upsert(RuleKind.counterparty, '$martTwo', dining, null);
      });
      await service.merge(martTwo, mart);
      final rules = await store.repos.rules.all();
      expect(rules.length, 1);
      expect(rules.single.matchValue, '$mart');
      expect(rules.single.categoryKey, 'groceries');
    },
  );

  test('merging into itself does nothing', () async {
    await service.merge(mart, mart);
    expect(await store.repos.counterparties.get(mart), isNotNull);
    expect((await store.repos.txns.list(counterpartyId: mart)).length, 1);
  });

  test(
    'list filters: source, direction and search (name, label, amount)',
    () async {
      await seedBills(store, const [
        Bill(
          '2026-12-05',
          'Demo Bank',
          'fees_charges',
          12,
          source: SourceType.bankTransfer,
        ),
        Bill(
          '2026-12-06',
          'Employer Demo',
          'salary',
          50000,
          direction: Direction.incoming,
        ),
      ]);
      final txns = store.repos.txns;
      expect((await txns.list(sourceType: SourceType.bankTransfer)).length, 1);
      expect((await txns.list(direction: Direction.incoming)).length, 1);
      expect((await txns.list(search: 'pokhara')).length, 2);
      expect((await txns.list(search: '500')).length, 1);
      expect((await txns.list(search: '50,000')).length, 1);
      await service.rename(mart, 'Rasan pasal');
      expect((await txns.list(search: 'rasan')).length, 1);
      expect((await txns.list(search: 'nothing like this')), isEmpty);
    },
  );
}
