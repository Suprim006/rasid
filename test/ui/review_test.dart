import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/ui/review/review_card.dart';
import 'package:rasid/ui/review/review_screen.dart';

import '../support/harness.dart';
import '../support/ui_rig.dart';

final _counts = fixture('retail_receipt/r10_no_total_keyword');
final _notMine = fixture('wallet_payment/w14_someone_elses_payment');
final _shop = fixture('wallet_payment/w01_esewa_fonepay_merchant');
final _shopAgain = fixture('wallet_payment/w16_same_shop_five_minutes_later');

Future<UiRig> _open(WidgetTester tester, List<String> bills) async {
  final rig = await UiRig.create(tester);
  await rig.addBills(tester, bills);
  await tester.pumpWidget(rig.app(ReviewScreen(onOpenProfile: () {})));
  await settle(tester);
  return rig;
}

Future<T> _db<T>(WidgetTester tester, Future<T> Function() read) async =>
    (await tester.runAsync(read)) as T;

Future<void> _openFirst(WidgetTester tester) async {
  await tester.tap(find.byType(ListTile).first);
  await settle(tester);
}

void main() {
  testWidgets(
    'the queue lists what needs a check, with amount and the first reason',
    (tester) async {
      final rig = await _open(tester, [_notMine, _shop]);
      expect(
        find.byType(ListTile),
        findsOneWidget,
        reason: 'the confident bill is not queued',
      );
      expect(find.text('Rs 1,500'), findsOneWidget);
      expect(find.textContaining("someone else's"), findsOneWidget);
      expect(rig.review.queue.length, 1);
    },
  );

  testWidgets('an empty queue says so; a missing profile gets a banner', (
    tester,
  ) async {
    final rig = await UiRig.create(tester);
    await _db(tester, () async {
      await rig.h.store.repos.owner.save(const OwnerProfile());
      await rig.review.load();
    });
    var opened = 0;
    await tester.pumpWidget(
      rig.app(ReviewScreen(onOpenProfile: () => opened++)),
    );
    expect(find.textContaining('All checked'), findsOneWidget);
    expect(find.textContaining('Add your name and phone'), findsOneWidget);
    await tester.tap(find.text('Set up'));
    expect(opened, 1);
  });

  testWidgets('"Looks right" moves the bill into the counted set', (
    tester,
  ) async {
    final rig = await _open(tester, [_counts]);
    final before = (await _db(tester, () => rig.h.store.repos.txns.get(1)))!;
    final month = Period.containing(PeriodKind.month, before.localDate);
    expect(before.status, Status.needsReview);
    expect(
      (await _db(
        tester,
        () => rig.h.store.repos.reports.model(month),
      )).countedRecords,
      0,
    );

    await _openFirst(tester);
    await tester.tap(find.text('Looks right'));
    await settle(tester);
    await tester.pumpAndSettle();

    final t = (await _db(tester, () => rig.h.store.repos.txns.get(1)))!;
    expect(t.status, Status.confirmed);
    expect(
      (await _db(
        tester,
        () => rig.h.store.repos.reports.model(month),
      )).countedRecords,
      1,
    );
    expect(find.textContaining('All checked'), findsWidgets);
  });

  testWidgets(
    '"Looks right" says how many are left and moves on to the next bill',
    (tester) async {
      final rig = await _open(tester, [_notMine, _counts]);
      expect(rig.review.queue, hasLength(2));
      await _openFirst(tester);
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.tap(find.text('Looks right'));
      await settle(tester);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));

      expect(find.text('Counted. 1 left.'), findsOneWidget);
      expect(find.text('Check this bill'), findsOneWidget);
      expect(
        find.text('1 of 1'),
        findsOneWidget,
        reason: 'the next bill, not the screen we left',
      );
      expect(rig.review.queue, hasLength(1));
    },
  );

  testWidgets('the doubtful field is marked and the reason is in plain words', (
    tester,
  ) async {
    await _open(tester, [_notMine]);
    await _openFirst(tester);
    expect(
      find.text("This looks like someone else's payment."),
      findsOneWidget,
    );
    expect(
      find.text('Check this'),
      findsOneWidget,
      reason: 'the Type row carries the mark',
    );
  });

  testWidgets('"Not a payment" rejects the bill and it never counts', (
    tester,
  ) async {
    final rig = await _open(tester, [_notMine]);
    await _openFirst(tester);
    await tester.tap(find.text('Not a payment'));
    await settle(tester);
    expect(
      (await _db(tester, () => rig.h.store.repos.txns.get(1)))!.status,
      Status.rejected,
    );
    expect(rig.review.queue, isEmpty);
  });

  testWidgets(
    'editing the amount keeps the correction; a bad amount is refused',
    (tester) async {
      final rig = await _open(tester, [_notMine]);
      await _openFirst(tester);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amount'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.textContaining('Type an amount'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '2,500.50');
      await tester.tap(find.text('Save'));
      await settleUntil(tester, find.text('Rs 2,500.50'));
      expect(find.text('Rs 2,500.50'), findsOneWidget);
      final t = (await _db(tester, () => rig.h.store.repos.txns.get(1)))!;
      expect(t.amountPaisa, 250050);
      expect(
        await _db(
          tester,
          () => rig.h.store.repos.corrections.has(1, CorrectionField.amount),
        ),
        isTrue,
      );
      expect(
        t.status,
        Status.needsReview,
        reason: 'a fix alone does not confirm',
      );
    },
  );

  testWidgets('editing the date and the type', (tester) async {
    final rig = await _open(tester, [_notMine]);
    await _openFirst(tester);
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(
      (await _db(tester, () => rig.h.store.repos.txns.get(1)))!.localDate,
      '2026-12-15',
    );

    await tester.tap(find.text('Type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('You paid'));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(
      (await _db(tester, () => rig.h.store.repos.txns.get(1)))!.direction,
      Direction.outgoing,
    );
    expect(find.text('You paid'), findsOneWidget);
  });

  testWidgets(
    'editing the category asks whether to always do it, and says how many earlier bills change',
    (tester) async {
      final rig = await _open(tester, [_shop, _shopAgain]);
      await _openFirst(tester);
      await tester.tap(find.text('Category'));
      await settle(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entertainment & subscriptions'));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('also changes 1 earlier bill'),
        findsOneWidget,
      );
      await tester.tap(find.text('Always'));
      await settle(tester);
      await tester.pumpAndSettle();

      expect(
        await _db(tester, () => rig.h.store.repos.rules.all()),
        hasLength(1),
      );
      final first = (await _db(tester, () => rig.h.store.repos.txns.get(1)))!;
      final second = (await _db(tester, () => rig.h.store.repos.txns.get(2)))!;
      expect(
        first.categoryId,
        second.categoryId,
        reason: 'the earlier bill followed the rule',
      );
    },
  );

  testWidgets('"Just this bill" fixes one record and stores no rule', (
    tester,
  ) async {
    final rig = await _open(tester, [_shop, _shopAgain]);
    await _openFirst(tester);
    await tester.tap(find.text('Category'));
    await settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entertainment & subscriptions'));
    await settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Just this bill'));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(await _db(tester, () => rig.h.store.repos.rules.all()), isEmpty);
    expect(find.text('Entertainment & subscriptions'), findsOneWidget);
  });

  testWidgets(
    'editing who was paid offers to move the other bills of that name',
    (tester) async {
      final rig = await _open(tester, [_shop, _shopAgain]);
      await _openFirst(tester);
      await tester.tap(find.text('Paid to'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Corner Cafe');
      await tester.tap(find.text('Save'));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('always "Corner Cafe"'), findsOneWidget);
      await tester.tap(find.text('Yes, change them all'));
      await settle(tester);
      await tester.pumpAndSettle();
      final a = (await _db(tester, () => rig.h.store.repos.txns.get(1)))!;
      final b = (await _db(tester, () => rig.h.store.repos.txns.get(2)))!;
      expect(a.counterpartyId, b.counterpartyId);
      expect(find.text('Corner Cafe'), findsWidgets);
    },
  );

  testWidgets('a possible duplicate shows both bills side by side', (
    tester,
  ) async {
    final rig = await _open(tester, [_shop, _shopAgain]);
    expect(rig.review.queue.single.txn.duplicateOf, 1);
    await _openFirst(tester);
    expect(find.text('This may be the same bill added twice.'), findsOneWidget);
    expect(find.text('This bill'), findsOneWidget);
    expect(find.text('Earlier bill'), findsOneWidget);
    expect(
      find.text('Rs 1,000'),
      findsNWidgets(3),
      reason: 'both bills and the field',
    );
    await tester.tap(find.text('Same bill, skip it'));
    await settle(tester);
    expect(
      (await _db(tester, () => rig.h.store.repos.txns.get(2)))!.status,
      Status.rejected,
    );
  });

  testWidgets('"Show text we read" shows the stored text of both scripts', (
    tester,
  ) async {
    await _open(tester, [_notMine]);
    await _openFirst(tester);
    await tester.tap(find.text('Show text we read'));
    await tester.pumpAndSettle();
    // The tidy reading and the raw phone order both carry the line.
    expect(find.textContaining('TRANSFER RECEIPT'), findsNWidgets(2));
    expect(find.text('Text as the phone returned it (Latin)'), findsOneWidget);
    expect(find.text('Text we read (Devanagari)'), findsOneWidget);
  });

  testWidgets(
    '"keep it as a labelled example" (in the menu) confirms and writes a label',
    (tester) async {
      final rig = await _open(tester, [_notMine]);
      await _openFirst(tester);
      expect(
        find.text('Looks right, and keep it as a labelled example'),
        findsNothing,
        reason: 'the third action is no longer on the bar',
      );
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Looks right · save as example'));
      await settle(tester);
      final label = await _db(tester, () => rig.h.store.repos.labels.forTxn(1));
      expect(label, isNotNull);
      expect(label!.gold['amount_paisa'], 150000);
      expect(
        (await _db(tester, () => rig.h.store.repos.txns.get(1)))!.status,
        Status.confirmed,
      );
    },
  );

  testWidgets('a confirmed bill can be labelled later from its card', (
    tester,
  ) async {
    final rig = await _open(tester, [_notMine]);
    await _db(tester, () async {
      await rig.h.corrections.confirm(1);
    });
    await tester.pumpWidget(rig.app(const SizedBox()));
    await tester.pumpWidget(
      rig.app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ReviewCard(txnId: 1),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('Looks right'), findsNothing);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use as a labelled example'));
    await settle(tester);
    expect(find.text('Saved as a labelled example.'), findsOneWidget);
    expect(
      await _db(tester, () => rig.h.store.repos.labels.forTxn(1)),
      isNotNull,
    );
  });

  testWidgets(
    '"Delete photo, keep the record" removes the file and the button',
    (tester) async {
      final rig = await _open(tester, [_notMine]);
      await _openFirst(tester);
      final file = rig.h.importer.imagesDir.listSync().whereType<File>().single;
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Delete photo, keep the record'), findsOneWidget);
      await tester.tap(find.text('Delete photo, keep the record'));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(file.existsSync(), isFalse);
      expect(find.text('Delete photo, keep the record'), findsNothing);
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(
        find.text('Delete photo, keep the record'),
        findsNothing,
        reason: 'no photo left to delete',
      );
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(
        find.text('Show text we read'),
        findsOneWidget,
        reason: 'the text stays',
      );
      expect(
        (await _db(tester, () => rig.h.store.repos.txns.get(1)))!.amountPaisa,
        150000,
      );
    },
  );

  testWidgets(
    'on a phone-sized screen "Looks right" is on screen without scrolling',
    (tester) async {
      final rig = await _open(tester, [_counts]);
      // 411 x 800 dp, a small phone: the photo-less card is the short case, the card with
      // five fields and the reason the long one.
      tester.view.physicalSize = const Size(411, 800);
      await _openFirst(tester);
      final confirm = find.widgetWithText(FilledButton, 'Looks right');
      expect(confirm, findsOneWidget);
      final rect = tester.getRect(confirm);
      expect(rect.bottom, lessThanOrEqualTo(800));
      expect(rect.top, greaterThan(0));
      expect(rig.review.queue, hasLength(1));
    },
  );
}
