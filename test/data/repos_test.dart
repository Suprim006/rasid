import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/store.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';

import '../support/db.dart';

void main() {
  late Store store;
  setUp(() async => store = await memoryStore());

  test('a transaction with line items and reasons round-trips', () async {
    final r = store.repos;
    final id = await r.txns.insert(
      txnRow(
        ref: 'R1',
        amount: 12345,
        items: const [LineItem('Milk', 5000, qtyMilli: 2000)],
      ),
    );
    final back = (await r.txns.get(id))!;
    expect(back.id, id);
    expect(back.amountPaisa, 12345);
    expect(back.occurredAt, t0);
    expect(back.status, Status.autoAccepted);
    expect(back.lineItems.single.name, 'Milk');
    expect(back.lineItems.single.qtyMilli, 2000);
    expect(await r.txns.get(999), isNull);
  });

  test('reasons are stored as codes', () async {
    final r = store.repos;
    final id = await r.txns.insert(
      txnRow(reasons: [Reason.ambiguousDate, Reason.oddGrouping]),
    );
    expect((await r.txns.get(id))!.reasons, [
      Reason.ambiguousDate,
      Reason.oddGrouping,
    ]);
  });

  test(
    'findByRef and findNear see only earlier rows of the right kind',
    () async {
      final r = store.repos;
      final a = await r.txns.insert(txnRow(ref: 'R1', counterpartyId: null));
      await r.txns.insert(txnRow(ref: 'R1', source: SourceType.bankTransfer));
      final cp = await r.counterparties.create(
        CounterpartyKind.merchant,
        'Shop',
      );
      final n = await r.txns.insert(txnRow(counterpartyId: cp, amount: 700));
      final b = await r.txns.insert(txnRow(ref: 'R1'));

      expect(
        (await r.txns.findByRef(
          SourceType.walletPayment,
          'R1',
          beforeId: b,
        )).map((t) => t.id),
        [a],
      );
      expect(
        (await r.txns.findByRef(SourceType.walletPayment, 'R1')).length,
        2,
      );
      expect(
        (await r.txns.findNear(700, cp, beforeId: n + 1)).map((t) => t.id),
        [n],
      );
      expect(await r.txns.findNear(700, cp, beforeId: n), isEmpty);
      expect(await r.txns.findNear(701, cp), isEmpty);
    },
  );

  test('counterparty aliases keep their first owner', () async {
    final c = store.repos.counterparties;
    final a = await c.create(CounterpartyKind.merchant, 'A');
    final b = await c.create(CounterpartyKind.merchant, 'B');
    await c.addAlias(a, AliasKind.merchantName, 'shop');
    await c.addAlias(b, AliasKind.merchantName, 'shop');
    expect(await c.findByAlias(AliasKind.merchantName, 'shop'), a);
    expect(await c.findByAlias(AliasKind.phone, 'shop'), isNull);
    expect((await c.get(a))!.displayName, 'A');
    await c.setUserLabel(a, 'Ram - flatmate');
    expect((await c.get(a))!.userLabel, 'Ram - flatmate');
    expect(await c.get(77), isNull);
  });

  test('rules are upserted and read back with the category key', () async {
    final r = store.repos;
    final groceries = (await r.categories.idByKey('groceries'))!;
    final fuel = (await r.categories.idByKey('fuel'))!;
    await r.rules.upsert(RuleKind.counterparty, '5', groceries, null);
    await r.rules.upsert(RuleKind.counterparty, '5', fuel, null);
    await r.rules.upsert(RuleKind.keyword, 'pharmacy', groceries, null);
    final rules = await r.rules.all();
    expect(rules.length, 2);
    final cp = rules.firstWhere((x) => x.kind == RuleKind.counterparty);
    expect([cp.matchValue, cp.categoryKey], ['5', 'fuel']);
    expect(await r.categories.keyById(fuel), 'fuel');
    expect(await r.categories.idByKey('nope'), isNull);
  });

  test('owner profile and settings persist', () async {
    final r = store.repos;
    expect((await r.owner.load()).isEmpty, isTrue);
    final profile = OwnerProfile.fromRaw(
      names: ['Kamal Demo Shrestha'],
      phones: ['+977-9801234567'],
      walletIds: ['9801234567'],
      accountTails: ['4421'],
    );
    await r.owner.save(profile);
    await r.owner.save(profile);
    final back = await r.owner.load();
    expect(back.names, profile.names);
    expect(back.phones, {'9801234567'});
    expect(back.walletIds, profile.walletIds);
    expect(back.accountTails, {'4421'});

    expect((await r.settings.get()).reviewThreshold, 0.85);
    await r.settings.save(
      (await r.settings.get()).copyWith(onboarded: true, secureScreen: true),
    );
    final s = await r.settings.get();
    expect([s.onboarded, s.secureScreen, s.lockEnabled], [true, true, false]);
  });

  test('images, OCR text and the text we read for a transaction', () async {
    final r = store.repos;
    final img = await r.images.insert(
      sha256: 'abc',
      relPath: 'abc.png',
      source: ImageSource.share,
      fileModifiedAt: t0,
      importedAt: t0,
    );
    expect((await r.images.findBySha('abc'))!.id, img);
    expect(await r.images.findBySha('zzz'), isNull);
    await r.images.addRun(
      img,
      'fake',
      const OcrResult([
        OcrLine('Total 100', Box(0, 0, 100, 10), confidence: 0.9),
        OcrLine('दुई', Box(0, 12, 100, 22), script: OcrScript.devanagari),
      ]),
      OcrScript.latin,
      t0,
    );
    await r.images.addRun(
      img,
      'fake',
      const OcrResult([
        OcrLine('दुई', Box(0, 12, 100, 22), script: OcrScript.devanagari),
      ]),
      OcrScript.devanagari,
      t0,
    );
    final id = await r.txns.insert(txnRow(imageId: img));
    final runs = (await r.images.runsFor(img))!;
    expect(runs.latin.lines.first.text, 'Total 100');
    expect(runs.latin.lines.first.box.right, 100);
    expect(runs.latin.lines.first.confidence, 0.9);
    expect(runs.devanagari!.lines.single.script, OcrScript.devanagari);

    final text = (await r.images.textFor(id))!;
    expect(text.latin, 'Total 100\nदुई');
    expect(text.devanagari, 'दुई');
    expect(await r.images.textFor(id + 1), isNull);
  });

  test('corrections: latest value per field; labels upsert', () async {
    final r = store.repos;
    final id = await r.txns.insert(txnRow());
    await r.corrections.add(id, CorrectionField.amount, '1', '2', t0);
    final second = await r.corrections.add(
      id,
      CorrectionField.amount,
      '2',
      '3',
      t0,
    );
    await r.corrections.add(id, CorrectionField.category, null, 'fuel', t0);
    final latest = await r.corrections.latestByField(id);
    expect(latest.keys.toSet(), {
      CorrectionField.amount,
      CorrectionField.category,
    });
    expect(latest[CorrectionField.amount]!.id, second);
    expect(latest[CorrectionField.amount]!.newValue, '3');
    expect(await r.corrections.has(id, CorrectionField.category), isTrue);
    expect(await r.corrections.has(id, CorrectionField.date), isFalse);

    await r.labels.upsert(id, {'amount_paisa': 1}, t0);
    await r.labels.upsert(id, {'amount_paisa': 2}, t0);
    final all = await r.labels.all();
    expect(all.single.gold['amount_paisa'], 2);
    expect((await r.labels.forTxn(id))!.transactionId, id);
  });
}
