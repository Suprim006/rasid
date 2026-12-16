import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/enums.dart';

import '../support/db.dart';

void main() {
  late Store store;
  late int shop, cafe, imageId;

  setUp(() async {
    store = await memoryStore();
    final r = store.repos;
    shop = await r.counterparties.create(
      CounterpartyKind.merchant,
      'Demo Mart',
    );
    cafe = await r.counterparties.create(
      CounterpartyKind.merchant,
      'Demo Cafe',
    );
    await r.counterparties.setUserLabel(cafe, 'Cafe - lunch spot');
    imageId = await r.images.insert(
      sha256: 'a' * 64,
      relPath: 'a.jpg',
      source: ImageSource.share,
      importedAt: t0,
    );
    await r.txns.insert(
      txnRow(
        status: Status.needsReview,
        counterpartyId: shop,
        localDate: '2026-12-01',
        imageId: imageId,
      ),
    );
    await r.txns.insert(
      txnRow(
        status: Status.needsReview,
        counterpartyId: cafe,
        localDate: '2026-12-09',
        categoryId: 2,
      ),
    );
    await r.txns.insert(
      txnRow(
        status: Status.confirmed,
        counterpartyId: shop,
        localDate: '2026-12-05',
      ),
    );
    await r.txns.insert(
      txnRow(status: Status.rejected, localDate: '2026-11-20'),
    );
  });
  tearDown(() => store.db.close());

  test(
    'the review queue is the needs_review rows, newest first, with names',
    () async {
      final items = await store.repos.txns.list(statuses: {Status.needsReview});
      expect(items.map((i) => i.txn.localDate), ['2026-12-09', '2026-12-01']);
      expect(
        items.first.counterpartyName,
        'Cafe - lunch spot',
        reason: 'user label wins',
      );
      expect(items.last.counterpartyName, 'Demo Mart');
      expect(items.first.categoryKey, isNotEmpty);
      expect(await store.repos.txns.count(statuses: {Status.needsReview}), 2);
    },
  );

  test(
    'filters combine: period, counterparty, category, status, paging',
    () async {
      final t = store.repos.txns;
      expect((await t.list()).length, 4);
      expect(
        (await t.list(
          fromLocalDate: '2026-12-01',
          toLocalDate: '2026-12-06',
        )).length,
        2,
      );
      expect((await t.list(counterpartyId: shop)).length, 2);
      expect(
        (await t.list(categoryId: 2)).single.counterpartyName,
        'Cafe - lunch spot',
      );
      expect(
        (await t.list(statuses: {Status.confirmed, Status.rejected})).length,
        2,
      );
      expect(
        (await t.list(limit: 1, offset: 1)).single.txn.localDate,
        '2026-12-05',
      );
      expect((await t.list(statuses: {Status.duplicate})), isEmpty);
    },
  );

  test('a row without a counterparty lists with no name', () async {
    final rejected = (await store.repos.txns.list(statuses: {Status.rejected}))
        .single;
    expect(rejected.counterpartyName, isNull);
  });

  test('categories list in sort order without archived ones', () async {
    final all = await store.repos.categories.all();
    expect(all.first.key, 'groceries');
    expect(
      all.map((c) => c.sortOrder),
      orderedEquals([...all.map((c) => c.sortOrder)]..sort()),
    );
    expect(all.length, greaterThan(20));
  });

  test(
    'a photo is found by id, can be marked deleted, and old ones are listed',
    () async {
      final r = store.repos;
      final newer = await r.images.insert(
        sha256: 'b' * 64,
        relPath: 'b.jpg',
        source: ImageSource.gallery,
        importedAt: t0.add(const Duration(days: 100)),
      );
      final old = await r.images.olderThan(t0.add(const Duration(days: 50)));
      expect(old.map((i) => i.id), [imageId]);
      expect((await r.images.byId(imageId))!.relPath, 'a.jpg');

      await r.images.markDeleted(imageId, t0);
      expect((await r.images.byId(imageId))!.deletedAt, t0);
      expect(
        await r.images.olderThan(t0.add(const Duration(days: 500))),
        hasLength(1),
        reason: 'the already deleted photo is not listed again',
      );
      expect(
        (await r.images.olderThan(t0.add(const Duration(days: 500)))).single.id,
        newer,
      );
    },
  );
}
