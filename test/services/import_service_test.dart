import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/errors.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';
import 'package:rasid/services/import_service.dart';

import '../support/harness.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  final w01 = fixture('wallet_payment/w01_esewa_fonepay_merchant');

  test('a bill is read, parsed and stored with its evidence', () async {
    final events = await h.run([w01]);
    expect(events[0], isA<Queued>().having((q) => q.count, 'count', 1));
    final done = events[1] as Done;
    expect(done.status, Status.autoAccepted);

    final r = h.store.repos;
    final t = (await r.txns.get(done.txnId))!;
    expect(t.amountPaisa, 100000);
    expect(t.localDate, '2026-12-10');
    expect(t.txnRef, '0VDEMO1');
    expect(t.direction, Direction.outgoing);
    expect(t.createdAt, importedAt);
    expect(await r.categories.keyById(t.categoryId), 'dining');
    expect(
      (await r.counterparties.get(t.counterpartyId!))!.displayName,
      'Demo Cafe Pokhara',
    );

    final img = (await h.store.db.query('images')).single;
    expect(
      File('${h.dir.path}/images/${img['rel_path']}').existsSync(),
      isTrue,
    );
    expect(h.ocr.reads, [OcrScript.latin, OcrScript.devanagari]);
    final text = (await r.images.textFor(done.txnId))!;
    expect(text.latin, contains('Reference Code : 0VDEMO1'));
    expect(text.devanagari, '');
  });

  test('the same image bytes are skipped before OCR runs', () async {
    final first = (await h.run([w01]))[1] as Done;
    final reads = h.ocr.reads.length;
    final events = await h.run([w01]);
    final skipped = events[1] as SkippedDuplicateImage;
    expect(skipped.existingTxnId, first.txnId);
    expect(skipped.sha256, hasLength(64));
    expect(h.ocr.reads.length, reads);
    expect(await h.store.db.query('transactions'), hasLength(1));
    expect(await h.store.db.query('images'), hasLength(1));
  });

  test(
    'the same transaction reference on another screenshot is a duplicate',
    () async {
      final first = await h.add(w01);
      final second =
          (await h.run([
                fixture('wallet_payment/w15_same_payment_second_screenshot'),
              ]))[1]
              as Done;
      expect(second.status, Status.duplicate);
      final t = (await h.store.repos.txns.get(second.txnId))!;
      expect(t.duplicateOf, first);
      expect((await h.store.repos.reports.model(_december)).countedRecords, 1);
    },
  );

  test(
    'a confident printed receipt is paid, so it counts in reports',
    () async {
      final done =
          (await h.run([fixture('retail_receipt/r01_bhatbhateni_vat13')]))[1]
              as Done;
      expect(done.status, Status.autoAccepted);
      final t = (await h.store.repos.txns.get(done.txnId))!;
      expect(t.paymentStatus, PaymentStatus.success);
      final month = Period.containing(PeriodKind.month, t.localDate);
      expect((await h.store.repos.reports.model(month)).countedRecords, 1);
    },
  );

  test('same amount and shop minutes apart is held for review', () async {
    final first = await h.add(w01);
    final near =
        (await h.run([
              fixture('wallet_payment/w16_same_shop_five_minutes_later'),
            ]))[1]
            as Done;
    expect(near.status, Status.needsReview);
    final t = (await h.store.repos.txns.get(near.txnId))!;
    expect(t.reasons, contains(Reason.possibleDuplicate));
    expect(t.duplicateOf, first);
  });

  test('a failing OCR engine stores nothing and removes the copy', () async {
    h.ocr.fail = true;
    final failed = (await h.run([w01]))[1] as Failed;
    expect(failed.error, isA<OcrFailed>());
    expect(await h.store.db.query('transactions'), isEmpty);
    expect(await h.store.db.query('images'), isEmpty);
    expect(Directory('${h.dir.path}/images').listSync(), isEmpty);
  });

  test('a missing file is reported and the batch carries on', () async {
    final good = h.write(w01);
    final events = await h.importer.importImages([
      '${h.dir.path}/nope.png',
      good,
    ], ImageSource.gallery).toList();
    expect(events.map((e) => e.runtimeType), [Queued, Failed, Done]);
    expect((events[1] as Failed).error, isA<ImageUnreadable>());
  });

  test('the owner profile and threshold come from the database', () async {
    await h.store.repos.owner.save(const OwnerProfile());
    final t = (await h.store.repos.txns.get(await h.add(w01)))!;
    expect(t.reasons, contains(Reason.noOwnerProfile));
  });
}

final _december = Period.containing(PeriodKind.month, '2026-12-10');
