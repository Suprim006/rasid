import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/ui/bills/bills_screen.dart';
import 'package:rasid/ui/bills/counterparty_screen.dart';
import 'package:rasid/ui/design/lists.dart';

import '../support/seed.dart';
import '../support/ui_rig.dart';

const bills = [
  Bill('2026-12-02', 'Demo Mart', 'groceries', 3200),
  Bill(
    '2026-12-05',
    'Employer Demo',
    'salary',
    50000,
    direction: Direction.incoming,
  ),
  Bill('2026-12-07', 'Demo Cafe', 'dining', 500),
  Bill(
    '2026-11-20',
    'Demo Bank',
    'fees_charges',
    25,
    source: SourceType.bankTransfer,
  ),
  Bill('2026-09-01', 'Demo Ride', 'transport', 700),
];

Future<UiRig> openBills(
  WidgetTester tester, {
  Widget? home,
  List<Bill> seed = bills,
  VoidCallback? onAdd,
}) async {
  final rig = await UiRig.create(tester);
  await tester.runAsync(() => seedBills(rig.h.store, seed));
  await tester.runAsync(rig.review.load);
  await tester.pumpWidget(rig.app(home ?? BillsScreen(onAdd: onAdd ?? () {})));
  if (home == null && seed.isNotEmpty) {
    await settleUntil(tester, find.text('Demo Mart'));
  }
  return rig;
}

Future<void> pick(WidgetTester tester, String chip, String option) async {
  await tester.tap(find.widgetWithText(FilterChip, chip));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await settle(tester);
}

/// A shop's own screen, after [seed] is in the database.
Future<void> openShop(WidgetTester tester, List<Bill> seed, String name) async {
  final rig = await openBills(tester, home: const SizedBox(), seed: seed);
  final id = (await tester.runAsync(rig.bills.counterparties))!
      .firstWhere((s) => s.counterparty.displayName == name)
      .counterparty
      .id;
  await tester.pumpWidget(rig.app(CounterpartyScreen(id: id)));
  await settleUntil(tester, find.text('Rename'));
}

void main() {
  testWidgets(
    'lists bills newest first under day headers, with a summary line, and filters by each field',
    (tester) async {
      await openBills(tester);
      final names = [
        for (final r in tester.widgetList<BillRow>(find.byType(BillRow)))
          r.title,
      ];
      expect(names, [
        'Demo Cafe',
        'Employer Demo',
        'Demo Mart',
        'Demo Bank',
        'Demo Ride',
      ]);
      expect(find.text('Mon 7 Dec'), findsOneWidget);
      expect(find.text('Wed 2 Dec'), findsOneWidget);
      expect(
        find.text('5 bills · Rs 4,425 spent'),
        findsOneWidget,
        reason: 'money received is not spending',
      );
      expect(find.text('+ Rs 50,000'), findsOneWidget);

      await pick(tester, 'Period', 'This month');
      expect(find.text('Demo Bank'), findsNothing);
      expect(find.text('Demo Ride'), findsNothing);
      expect(find.text('Demo Mart'), findsOneWidget);
      expect(find.text('This month'), findsOneWidget);
      expect(find.text('3 bills · Rs 3,700 spent'), findsOneWidget);

      await pick(tester, 'Category', 'Dining & snacks');
      expect(find.text('Demo Cafe'), findsOneWidget);
      expect(find.text('Demo Mart'), findsNothing);

      await tester.tap(find.text('Clear filters'));
      await settle(tester);
      expect(find.text('Demo Ride'), findsOneWidget);

      await pick(tester, 'Source', 'Bank transfer');
      expect(find.text('Demo Bank'), findsOneWidget);
      expect(find.text('Demo Mart'), findsNothing);

      await tester.tap(find.text('Clear filters'));
      await settle(tester);
      await pick(tester, 'Type', 'You received');
      expect(find.text('Employer Demo'), findsOneWidget);
      expect(find.text('Demo Cafe'), findsNothing);
    },
  );

  testWidgets(
    'a bill waiting for a check says so and is not in the spent total',
    (tester) async {
      await openBills(
        tester,
        seed: const [
          Bill('2026-12-02', 'Demo Mart', 'groceries', 3200),
          Bill(
            '2026-12-03',
            'Demo Cafe',
            'dining',
            900,
            status: Status.needsReview,
          ),
        ],
      );
      expect(find.text('Needs a check'), findsOneWidget);
      expect(
        find.text('2 bills · Rs 3,200 spent · 1 to check'),
        findsOneWidget,
      );
    },
  );

  testWidgets('no bills at all: an empty state with a button to the Add tab', (
    tester,
  ) async {
    var opened = 0;
    await openBills(tester, seed: const [], onAdd: () => opened++);
    await settle(tester);
    expect(find.text('No bills yet'), findsOneWidget);
    expect(
      find.text('Share a payment screenshot or take a photo of a bill.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Add a bill'));
    expect(opened, 1);
  });

  testWidgets('search finds a name or an amount; no match says so', (
    tester,
  ) async {
    await openBills(tester);
    await tester.enterText(find.byType(TextField), 'cafe');
    await settle(tester);
    expect(find.text('Demo Cafe'), findsOneWidget);
    expect(find.text('Demo Mart'), findsNothing);

    await tester.enterText(find.byType(TextField), '3200');
    await settle(tester);
    expect(find.text('Demo Mart'), findsOneWidget);
    expect(find.text('Demo Cafe'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester);
    expect(find.text('No bills match these filters.'), findsOneWidget);
  });

  testWidgets('a bill opens in the detail screen', (tester) async {
    await openBills(tester);
    await tester.tap(find.text('Demo Mart'));
    await settleUntil(tester, find.text('Show text we read'));
    expect(find.text('Rs 3,200'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Counted in your report'), findsOneWidget);
  });

  testWidgets('shops and people: list, rename, then join two into one', (
    tester,
  ) async {
    final rig = await openBills(tester);
    await tester.tap(find.byTooltip('Shops and people'));
    await settleUntil(tester, find.text('Shops and people'));
    await settle(tester);
    expect(find.text('Shop · 1 bill'), findsWidgets);

    await tester.tap(find.text('Demo Cafe'));
    await settleUntil(tester, find.text('Rename'));
    expect(find.text('Rs 500'), findsWidgets);
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Cafe - lunch spot');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Cafe - lunch spot'), findsWidgets);
    expect(find.text('Bills say Demo Cafe'), findsOneWidget);

    await tester.tap(find.text('Merge with…'));
    await settleUntil(tester, find.text('Same as which one?'));
    await tester.tap(find.text('Demo Mart'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Move 1 bill'), findsOneWidget);
    await tester.tap(find.text('Join them'));
    await settle(tester);

    // Back on the list: one entry fewer, and the label moved to the joined one.
    expect(find.text('Demo Cafe'), findsNothing);
    expect(find.text('Cafe - lunch spot'), findsWidgets);
    final summaries = await tester.runAsync(rig.bills.counterparties);
    expect(summaries!.length, 4);
    final mart = summaries.firstWhere(
      (s) => s.counterparty.displayName == 'Demo Mart',
    );
    expect(mart.bills, 2);
    expect(mart.paisa, 370000);
    expect(mart.counterparty.userLabel, 'Cafe - lunch spot');
  });

  testWidgets(
    'counterparty screen shows the total, the average and how bills name them',
    (tester) async {
      await openShop(tester, bills, 'Demo Mart');
      expect(find.text('Rs 3,200'), findsWidgets);
      expect(find.text('1 bill since 2 Dec · avg Rs 3,200'), findsOneWidget);
      expect(find.text('Shop'), findsOneWidget);
    },
  );

  const regular = [
    Bill('2026-11-02', 'Demo Cafe', 'dining', 400),
    Bill('2026-11-08', 'Demo Cafe', 'dining', 450),
    Bill('2026-11-14', 'Demo Cafe', 'dining', 500),
    Bill('2026-11-20', 'Demo Cafe', 'dining', 450),
    Bill('2026-11-21', 'Demo Cafe', 'groceries', 150),
  ];

  testWidgets(
    'four counted bills draw the visits chart and name the usual gap; three do not',
    (tester) async {
      await openShop(tester, regular, 'Demo Cafe');
      expect(find.byKey(const Key('party.visits')), findsOneWidget);
      expect(find.text('Usually every 6 days'), findsOneWidget);
      expect(find.text('5 bills since 2 Nov · avg Rs 390'), findsOneWidget);
    },
  );

  testWidgets('under four bills there is no visits chart', (tester) async {
    await openShop(tester, regular.take(3).toList(), 'Demo Cafe');
    expect(find.byKey(const Key('party.visits')), findsNothing);
  });

  testWidgets('what you buy appears when the bills span two categories', (
    tester,
  ) async {
    await openShop(tester, regular, 'Demo Cafe');
    expect(find.byKey(const Key('party.mix')), findsOneWidget);
  });

  testWidgets('no mix of categories when every bill is in one', (tester) async {
    await openShop(tester, regular.take(4).toList(), 'Demo Cafe');
    expect(find.byKey(const Key('party.mix')), findsNothing);
  });

  testWidgets('the shop list sorts by spending, bill count or name', (
    tester,
  ) async {
    final rig = await openBills(tester, home: const SizedBox());
    await tester.pumpWidget(rig.app(const CounterpartyListScreen()));
    await settleUntil(tester, find.text('Demo Mart'));
    List<String> order() => [
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        if (const {
          'Demo Mart',
          'Employer Demo',
          'Demo Cafe',
          'Demo Bank',
          'Demo Ride',
        }.contains(t.data))
          t.data!,
    ];
    expect(order().first, 'Demo Mart');
    await tester.tap(find.text('A–Z'));
    await tester.pump();
    expect(order().first, 'Demo Bank');
  });
}
