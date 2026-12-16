import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/owner_match.dart';

import '../support/db.dart';
import '../support/harness.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  Future<String> categoryOf(int id) async {
    final t = (await h.store.repos.txns.get(id))!;
    return (await h.store.repos.categories.keyById(t.categoryId))!;
  }

  test('corrections survive a re-parse; everything else is re-read', () async {
    final a = await h.add(walletBill(ref: 'A1', day: 1));
    final b = await h.add(
      walletBill(merchant: 'Demo Hardware Thamel', ref: 'B1', day: 2),
    );
    await h.corrections.fixAmount(a, 555500);
    await h.corrections.fixCategory(a, 'fuel');
    await h.corrections.confirm(a);

    final r = h.store.repos;
    await r.settings.save(
      (await r.settings.get()).copyWith(reviewThreshold: 0.999),
    );
    await r.rules.upsert(
      RuleKind.keyword,
      'hardware',
      (await r.categories.idByKey('dining'))!,
      null,
    );
    expect(await h.reparse.reparseAll(), 2);

    final ta = (await r.txns.get(a))!;
    expect(ta.amountPaisa, 555500);
    expect(ta.status, Status.confirmed);
    expect(await categoryOf(a), 'fuel');
    final tb = (await r.txns.get(b))!;
    expect(tb.status, Status.needsReview);
    expect(await categoryOf(b), 'dining');
    expect(tb.amountPaisa, 100000);
  });

  test(
    'a confirmed record keeps its amount, date, direction and refund flag',
    () async {
      final a = await h.add(walletBill());
      await h.corrections.confirm(a);
      final before = (await h.store.repos.txns.get(a))!;
      expect(before.direction, Direction.outgoing);

      await h.store.repos.owner.save(
        OwnerProfile.fromRaw(names: ['Somebody Else'], phones: ['9811111111']),
      );
      await h.reparse.reparseAll();

      final t = (await h.store.repos.txns.get(a))!;
      expect(t.status, Status.confirmed);
      expect(t.direction, Direction.outgoing);
      expect(t.amountPaisa, before.amountPaisa);
      expect(
        [t.occurredAt, t.localDate],
        [before.occurredAt, before.localDate],
      );
      expect(t.isRefund, before.isRefund);
    },
  );

  test('an unconfirmed record is re-read in full', () async {
    final a = await h.add(walletBill());
    await h.store.repos.owner.save(
      OwnerProfile.fromRaw(names: ['Somebody Else'], phones: ['9811111111']),
    );
    await h.reparse.reparseAll();
    expect(
      (await h.store.repos.txns.get(a))!.direction,
      isNot(Direction.outgoing),
    );
  });

  test('a corrected merchant and date and direction are kept', () async {
    final a = await h.add(walletBill());
    await h.corrections.fixMerchant(a, 'My Cafe');
    final at = DateTime.utc(2026, 11, 3, 4);
    await h.corrections.fixDate(a, at);
    await h.corrections.fixDirection(a, Direction.incoming);
    await h.reparse.reparseAll();
    final t = (await h.store.repos.txns.get(a))!;
    expect(
      (await h.store.repos.counterparties.get(t.counterpartyId!))!.displayName,
      'My Cafe',
    );
    expect(
      [t.occurredAt, t.localDate, t.dateSource],
      [at, '2026-11-03', DateSource.user],
    );
    expect(t.direction, Direction.incoming);
  });

  test('re-parse reads the stored text, not the photo', () async {
    final a = await h.add(walletBill());
    for (final f in Directory('${h.dir.path}/images').listSync()) {
      f.deleteSync();
    }
    h.ocr.fail = true;
    expect(await h.reparse.reparseAll(), 1);
    expect((await h.store.repos.txns.get(a))!.amountPaisa, 100000);
  });

  test('a duplicate stays a duplicate of the earlier record', () async {
    final first = await h.add(
      fixture('wallet_payment/w01_esewa_fonepay_merchant'),
    );
    final dup = await h.add(
      fixture('wallet_payment/w15_same_payment_second_screenshot'),
    );
    await h.reparse.reparseAll();
    final r = h.store.repos;
    expect((await r.txns.get(first))!.status, Status.autoAccepted);
    final d = (await r.txns.get(dup))!;
    expect([d.status, d.duplicateOf], [Status.duplicate, first]);
  });

  test('line items are replaced, not appended', () async {
    final id = await h.add(fixture('retail_receipt/r01_bhatbhateni_vat13'));
    final before = (await h.store.repos.txns.get(id))!.lineItems.length;
    expect(before, greaterThan(0));
    await h.reparse.reparseAll();
    expect((await h.store.repos.txns.get(id))!.lineItems.length, before);
  });

  test('a transaction without an image is left alone', () async {
    final id = await h.store.repos.txns.insert(txnRow());
    expect(await h.reparse.reparse(id), isFalse);
  });
}
