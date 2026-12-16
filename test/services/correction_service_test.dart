import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';

import '../support/harness.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  Future<String> categoryOf(int id) async {
    final t = (await h.store.repos.txns.get(id))!;
    return (await h.store.repos.categories.keyById(t.categoryId))!;
  }

  Future<int?> counterpartyOf(int id) async =>
      (await h.store.repos.txns.get(id))!.counterpartyId;

  test(
    'a category fix proposes a rule; accepting applies it to N earlier',
    () async {
      final a1 = await h.add(walletBill(ref: 'A1', day: 1));
      final a2 = await h.add(walletBill(ref: 'A2', day: 2));
      final a3 = await h.add(walletBill(ref: 'A3', day: 3));
      final a4 = await h.add(walletBill(ref: 'A4', day: 4));
      final b1 = await h.add(
        walletBill(merchant: 'Demo Hardware Thamel', ref: 'B1', day: 5),
      );
      await h.corrections.fixCategory(a2, 'fuel');

      final p = (await h.corrections.fixCategory(a4, 'dining'))!;
      expect(p.field, CorrectionField.category);
      expect(p.categoryKey, 'dining');
      expect(p.counterpartyName, 'Demo Shop Pokhara');
      expect(
        p.affected,
        2,
        reason: 'a1 and a3; a2 was fixed by hand, b1 is elsewhere',
      );
      expect(await categoryOf(a4), 'dining');
      expect(
        await categoryOf(a1),
        'uncategorised',
        reason: 'nothing before accept',
      );
      expect(await h.store.repos.rules.all(), isEmpty);

      await h.corrections.acceptRule(p);
      expect(
        [await categoryOf(a1), await categoryOf(a3)],
        ['dining', 'dining'],
      );
      expect(await categoryOf(a2), 'fuel');
      expect(await categoryOf(b1), 'uncategorised');
      expect((await h.store.repos.rules.all()).single.categoryKey, 'dining');

      final a5 = await h.add(walletBill(ref: 'A5', day: 6));
      expect(
        await categoryOf(a5),
        'dining',
        reason: 'the rule applies from now on',
      );
    },
  );

  test('every fix is written as a correction with old and new value', () async {
    final id = await h.add(walletBill());
    await h.corrections.fixAmount(id, 4200);
    await h.corrections.fixCategory(id, 'fuel');
    final c = await h.store.repos.corrections.latestByField(id);
    expect(c[CorrectionField.amount]!.oldValue, '100000');
    expect(c[CorrectionField.amount]!.newValue, '4200');
    expect(c[CorrectionField.category]!.oldValue, 'uncategorised');
    expect(c[CorrectionField.category]!.newValue, 'fuel');
    expect((await h.store.repos.txns.get(id))!.amountPaisa, 4200);
  });

  test('a rule created from a fix remembers the correction', () async {
    final id = await h.add(walletBill());
    final p = (await h.corrections.fixCategory(id, 'fuel'))!;
    await h.corrections.acceptRule(p);
    final row = (await h.store.db.query('rules')).single;
    expect(row['correction_id'], isNotNull);
    expect(row['match_value'], '${await counterpartyOf(id)}');
  });

  test('fixing to the category it already has changes nothing', () async {
    final id = await h.add(walletBill());
    expect(await h.corrections.fixCategory(id, 'uncategorised'), isNull);
    expect(await h.store.db.query('corrections'), isEmpty);
  });

  test(
    'a merchant fix moves earlier records and the name alias when accepted',
    () async {
      final c1 = await h.add(walletBill(ref: 'C1', day: 1));
      final c2 = await h.add(walletBill(ref: 'C2', day: 2));
      final c3 = await h.add(walletBill(ref: 'C3', day: 3));
      final old = await counterpartyOf(c3);

      final p = (await h.corrections.fixMerchant(c3, 'Cafe Pokhara'))!;
      expect(p.field, CorrectionField.merchant);
      expect(p.affected, 2);
      final fixed = await counterpartyOf(c3);
      expect(fixed, isNot(old));
      expect(await counterpartyOf(c1), old);

      await h.corrections.acceptRule(p);
      expect(
        [await counterpartyOf(c1), await counterpartyOf(c2)],
        [fixed, fixed],
      );

      final c4 = await h.add(walletBill(ref: 'C4', day: 4));
      expect(
        await counterpartyOf(c4),
        fixed,
        reason: 'same OCR name now joins the fixed one',
      );
    },
  );

  test(
    'confirm and "not a payment" change the status and are remembered',
    () async {
      await h.add(fixture('wallet_payment/w01_esewa_fonepay_merchant'));
      final held = await h.add(
        fixture('wallet_payment/w16_same_shop_five_minutes_later'),
      );
      await h.corrections.confirm(held);
      expect((await h.store.repos.txns.get(held))!.status, Status.confirmed);
      await h.corrections.reject(held);
      expect((await h.store.repos.txns.get(held))!.status, Status.rejected);
      final c = await h.store.repos.corrections.latestByField(held);
      expect(c[CorrectionField.status]!.newValue, 'rejected');
      expect(c[CorrectionField.status]!.oldValue, 'confirmed');
    },
  );
}
