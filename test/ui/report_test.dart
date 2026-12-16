import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/ui/design/cards.dart';
import 'package:rasid/ui/design/lists.dart';
import 'package:rasid/ui/report/drill.dart';
import 'package:rasid/ui/report/report_card.dart' show tightCeil;
import 'package:rasid/ui/report/report_screen.dart';
import 'package:rasid/ui/report_controller.dart';

import '../support/harness.dart';
import '../support/seed.dart';
import '../support/ui_rig.dart';

/// Real glyph widths: flutter_test otherwise draws every glyph one em wide and a 1.3x text test
/// would overflow where a phone does not.
Future<void> loadFonts() async {
  for (final (family, file) in [
    ('Manrope', 'assets/fonts/Manrope.ttf'),
    ('NotoSansDevanagari', 'assets/fonts/NotoSansDevanagari.ttf'),
  ]) {
    final bytes = await File(file).readAsBytes();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

Future<UiRig> openReport(
  WidgetTester tester, {
  List<Bill> bills = const [],
  VoidCallback? onCheck,
  VoidCallback? onAdd,
  Size? size,
}) async {
  final rig = await UiRig.create(tester);
  if (size != null) tester.view.physicalSize = size;
  await tester.runAsync(() => seedBills(rig.h.store, bills));
  await tester.runAsync(rig.review.load);
  await tester.pumpWidget(
    rig.app(ReportScreen(onCheck: onCheck ?? () {}, onAdd: onAdd ?? () {})),
  );
  await settleUntil(tester, find.byType(ReportScreen));
  await settle(tester);
  return rig;
}

/// The count-up number inside the hero (the "Rs " prefix is its own text).
/// An insight sentence as drawn: "Rs" and its amount are joined by a non-breaking space.
Finder insight(String text) => find.text(text.replaceAll('Rs ', 'Rs '));

Finder inHero(String number) =>
    find.descendant(of: find.byType(HeroCard), matching: find.text(number));

Finder card(String key) => find.byKey(Key('report.$key'));

Future<void> scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

void main() {
  setUpAll(loadFonts);

  testWidgets('month: hero, change pill, summary, cards and the totals', (
    tester,
  ) async {
    await openReport(tester, bills: decemberAndNovember);

    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Mangsir - Poush 2083'), findsOneWidget);
    expect(inHero('7,700'), findsOneWidget);
    expect(find.text('40% more than 1-13 Nov'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsWidgets);
    expect(
      insight(
        'Groceries up 50% on the same days last month (Rs 6,000 vs Rs 4,000).',
      ),
      findsOneWidget,
    );

    expect(find.text('Where it went'), findsOneWidget);
    expect(find.text('Dining & snacks'), findsWidgets);
    expect(
      find.descendant(of: card('where'), matching: find.text('78%')),
      findsOneWidget,
    ); // groceries 6000 of 7700
    expect(find.text('You kept Rs 42,300 (85% of income).'), findsOneWidget);
    await scrollTo(tester, find.text('Biggest bills'));
    expect(insight('Biggest: Rs 3,200 to Demo Mart on 2 Dec.'), findsOneWidget);
    await scrollTo(tester, find.text('Top shops and people'));
    expect(find.text('Top shops and people'), findsOneWidget);
    await scrollTo(tester, find.text('Month by month'));
    expect(find.text('Month by month'), findsOneWidget);
  });

  testWidgets('the insight cards page through the summary lines', (
    tester,
  ) async {
    await openReport(tester, bills: decemberAndNovember);
    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await settle(tester);
    expect(
      insight(
        'Income Rs 50,000, spent Rs 7,700: Rs 42,300 more came in than went out.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'week view: chip, previous week, thin weeks say how many bills are missing',
    (tester) async {
      await openReport(tester, bills: decemberAndNovember);
      await tester.tap(find.text('Week'));
      await settle(tester);
      expect(find.text('13 Dec - 19 Dec 2026'), findsOneWidget);
      expect(inHero('0'), findsOneWidget);
      expect(card('months'), findsNothing);

      await tester.tap(find.byTooltip('Previous'));
      await settle(tester);
      expect(find.text('6 Dec - 12 Dec 2026'), findsOneWidget);
      expect(inHero('4,500'), findsOneWidget);
      expect(find.textContaining('than the week before'), findsNothing);
      expect(card('more'), findsOneWidget);
      expect(find.text('Add 1 more bill to see patterns.'), findsOneWidget);
      expect(card('days'), findsNothing);

      await tester.tap(find.byTooltip('Next'));
      await settle(tester);
      expect(find.text('13 Dec - 19 Dec 2026'), findsOneWidget);
      // The current period is the last one: "Next" is disabled.
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('3 months, year and a custom run are labelled and remembered', (
    tester,
  ) async {
    final rig = await openReport(tester, bills: decemberAndNovember);
    await tester.tap(find.text('3 months'));
    await settle(tester);
    expect(find.text('Oct - Dec 2026'), findsOneWidget);
    expect(
      await tester.runAsync(() => rig.h.store.repos.settings.reportPeriod()),
      'quarter',
    );
    await tester.tap(find.text('Year'));
    await settle(tester);
    expect(find.text('2026'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous'));
    await settle(tester);
    expect(find.text('2025'), findsOneWidget);

    await tester.runAsync(
      () => rig.report.setCustom(
        DateTime.utc(2026, 12, 1),
        DateTime.utc(2026, 12, 10),
      ),
    );
    await settle(tester);
    expect(find.text('1 Dec - 10 Dec 2026'), findsOneWidget);
    expect(rig.report.kind, PeriodKind.custom);
    await tester.runAsync(() => rig.report.goPrevious());
    await settle(tester);
    expect(find.text('21 Nov - 30 Nov 2026'), findsOneWidget);
  });

  testWidgets('the saved kind opens the report next time', (tester) async {
    final rig = await UiRig.create(tester);
    await tester.runAsync(() => seedBills(rig.h.store, decemberAndNovember));
    await tester.runAsync(
      () => rig.h.store.repos.settings.setReportPeriod('year'),
    );
    await tester.runAsync(rig.review.load);
    await tester.pumpWidget(
      rig.app(ReportScreen(onCheck: () {}, onAdd: () {})),
    );
    await settle(tester);
    expect(rig.report.kind, PeriodKind.year);
    expect(find.text('2026'), findsOneWidget);
  });

  testWidgets('less spending shows the down arrow and "less than"', (
    tester,
  ) async {
    await openReport(
      tester,
      bills: [
        for (var i = 0; i < 5; i++)
          Bill('2026-11-0${i + 1}', 'Demo Mart', 'groceries', 1000),
        const Bill('2026-12-02', 'Demo Mart', 'groceries', 1000),
      ],
    );
    expect(find.text('80% less than 1-13 Nov'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(HeroCard),
        matching: find.byIcon(Icons.arrow_downward_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a refund lowers the spending instead of adding income', (
    tester,
  ) async {
    await openReport(
      tester,
      bills: const [
        Bill('2026-12-02', 'Demo Mart', 'groceries', 1000),
        Bill(
          '2026-12-03',
          'Demo Mart',
          'groceries',
          400,
          direction: Direction.incoming,
          refund: true,
        ),
      ],
    );
    expect(inHero('600'), findsOneWidget);
  });

  testWidgets('first run: one next step and a faded sketch, no period bar', (
    tester,
  ) async {
    var added = 0;
    await openReport(tester, onAdd: () => added++);
    expect(find.text('Your report starts with one bill'), findsOneWidget);
    expect(find.text('Week'), findsNothing, reason: 'no period controls yet');
    await tester.tap(find.widgetWithText(FilledButton, 'Add a bill'));
    expect(added, 1);
  });

  testWidgets('bills exist but none in this period: hero and a plain note', (
    tester,
  ) async {
    await openReport(
      tester,
      bills: const [Bill('2026-09-02', 'Demo Mart', 'groceries', 1000)],
    );
    expect(find.text('Your report starts with one bill'), findsNothing);
    expect(inHero('0'), findsOneWidget);
    expect(find.text('No counted bills in this period.'), findsOneWidget);
  });

  testWidgets('the review strip counts bills waiting and opens the queue', (
    tester,
  ) async {
    var checks = 0;
    final rig = await openReport(
      tester,
      bills: decemberAndNovember,
      onCheck: () => checks++,
    );
    expect(find.textContaining('to check'), findsNothing);

    await rig.addBills(tester, [
      fixture('wallet_payment/w14_someone_elses_payment'),
    ]);
    await settle(tester);
    expect(
      find.text('1 bill to check · Rs 1,500 not counted yet'),
      findsOneWidget,
    );
    // Not counted: the hero stays as it was.
    expect(inHero('7,700'), findsOneWidget);
    await tester.tap(find.text('Check'));
    expect(checks, 1);
    final footer = find.text(
      'Counted: 6 bills. Not counted: 1 waiting for a check.',
    );
    await scrollTo(tester, footer);
    expect(footer, findsOneWidget);
  });

  testWidgets('a payment far above its category history is flagged Unusual', (
    tester,
  ) async {
    await openReport(
      tester,
      bills: [
        for (var i = 1; i <= 5; i++)
          Bill('2026-10-0$i', 'Demo Ride', 'transport', 100),
        const Bill('2026-12-04', 'Demo Ride', 'transport', 3000),
        const Bill('2026-12-05', 'Demo Mart', 'groceries', 900),
      ],
    );
    expect(find.text('Unusual'), findsOneWidget);
  });

  testWidgets('a legend row opens the bills of that category with its filter', (
    tester,
  ) async {
    await openReport(tester, bills: decemberAndNovember);
    final row = find.descendant(
      of: card('where'),
      matching: find.text('Groceries'),
    );
    await tester.ensureVisible(row);
    await tester.tap(row);
    await settleUntil(tester, find.text('2 counted bills · Rs 6,000'));
    final filter = tester
        .widget<FilteredBillsScreen>(find.byType(FilteredBillsScreen))
        .filter;
    expect(filter.categoryKey, 'groceries');
    expect(filter.from, '2026-12-01');
    expect(filter.toExclusive, '2027-01-01');
    expect(find.text('Rs 3,200'), findsOneWidget);
    expect(find.text('Rs 2,800'), findsOneWidget);
    expect(find.text('Demo Cafe'), findsNothing);
  });

  testWidgets('group by shop and by source re-draws the donut rows', (
    tester,
  ) async {
    await openReport(tester, bills: decemberAndNovember);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Shop'));
    await settle(tester);
    final inWhere = find.descendant(
      of: card('where'),
      matching: find.text('Demo Mart'),
    );
    expect(inWhere, findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Source'));
    await settle(tester);
    expect(
      find.descendant(
        of: card('where'),
        matching: find.text('Wallet payments'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Most of it went through wallet payments (100%).'),
      findsNothing,
    );
    expect(find.text('All from wallet payments.'), findsWidgets);
  });

  testWidgets('the where card reads out as one sentence for a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openReport(tester, bills: decemberAndNovember);
    expect(
      tester.getSemantics(card('where')).label,
      'Where it went. Groceries was 78% of your spending. '
      'Groceries Rs 6,000, Dining & snacks Rs 1,000, Transport Rs 700.',
    );
    handle.dispose();
  });

  testWidgets(
    'the calendar draws 31 days for December and a day opens its bills',
    (tester) async {
      await openReport(tester, bills: decemberAndNovember);
      await scrollTo(tester, card('calendar'));
      final cells = find.descendant(
        of: card('calendar'),
        matching: find.byType(InkWell),
      );
      expect(cells, findsNWidgets(31));
      await tester.tap(find.bySemanticsLabel('Wednesday 9 December, Rs 2,800'));
      await settleUntil(tester, find.text('1 bill · Rs 2,800'));
      expect(find.text('Wed 9 Dec'), findsOneWidget);
      expect(find.text('1 bill · Rs 2,800'), findsOneWidget);
    },
  );

  testWidgets('income and spending shows only when money came in', (
    tester,
  ) async {
    await openReport(tester, bills: decemberAndNovember);
    expect(card('inout'), findsOneWidget);
    await tester.tap(find.text('Week'));
    await settle(tester);
    await tester.tap(find.byTooltip('Previous'));
    await settle(tester);
    expect(inHero('4,500'), findsOneWidget);
    expect(card('inout'), findsNothing);
  });

  testWidgets(
    'cards below their data thresholds are left out, not shown empty',
    (tester) async {
      await openReport(tester, bills: decemberAndNovember);
      // 12 bills over 6 weeks: no time-of-day (needs 15 timed), no regular payments (needs 60 days).
      for (final key in ['timeofday', 'regular']) {
        expect(card(key), findsNothing, reason: key);
      }
      // Enough for these.
      for (final key in [
        'where',
        'days',
        'calendar',
        'movers',
        'inout',
        'sources',
        'weekday',
        'payees',
        'biggest',
        'months',
      ]) {
        await scrollTo(tester, card(key));
        expect(card(key), findsOneWidget, reason: key);
      }
    },
  );

  testWidgets('a whole year of bills fills every card', (tester) async {
    await openReport(tester, bills: richYear());
    for (final key in [
      'where',
      'days',
      'calendar',
      'movers',
      'inout',
      'sources',
      'weekday',
      'timeofday',
      'payees',
      'regular',
      'biggest',
      'months',
    ]) {
      await scrollTo(tester, card(key));
      expect(card(key), findsOneWidget, reason: key);
    }
  });

  testWidgets('no card says the same sentence twice', (tester) async {
    final rig = await openReport(
      tester,
      bills: richYear(),
      size: const Size(800, 12000),
    );
    final seen = <String>{};
    final twice = <String>[];
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final s = t.data ?? t.textSpan?.toPlainText() ?? '';
      if (s.length >= 24 && !seen.add(s)) twice.add(s);
    }
    expect(twice, isEmpty);

    // The summary carousel must not repeat what a card below says in its own insight line.
    final v = rig.report.view!;
    final ins = v.insights;
    final cardLines = {
      for (final line in [
        ins.category?.insight,
        ins.shop?.insight,
        ins.source?.insight,
        ins.movers?.insight,
        ins.inOut?.insight,
        ins.weekday?.insight,
        ins.dayParts?.insight,
        ins.payees?.insight,
        ins.regulars?.insight,
        ins.stacked?.insight,
        ins.heatmap?.insight,
      ])
        ?line,
    };
    expect(
      v.summary.where(cardLines.contains),
      isEmpty,
      reason: 'a summary line that a card repeats',
    );
  });

  testWidgets(
    'money in and out says it once: the headline, not the insight too',
    (tester) async {
      final rig = await openReport(
        tester,
        bills: richYear(),
        size: const Size(800, 12000),
      );
      final io = rig.report.view!.insights.inOut!;
      expect(io.headline, isNotNull);
      expect(find.text(io.headline!), findsOneWidget);
      expect(find.text(io.insight!), findsNothing);
    },
  );

  testWidgets(
    'biggest changes: a signed amount and a bar that can be seen for each',
    (tester) async {
      await openReport(tester, bills: richYear(), size: const Size(800, 12000));
      final signed = find.descendant(
        of: card('movers'),
        matching: find.textContaining(RegExp(r'^[+−] Rs ')),
      );
      expect(signed, findsWidgets);
      final bars = [
        for (final e
            in find
                .descendant(
                  of: card('movers'),
                  matching: find.byType(DecoratedBox),
                )
                .evaluate())
          tester.getSize(find.byWidget(e.widget)),
      ].where((s) => s.height == 14);
      expect(bars, isNotEmpty);
      for (final s in bars) {
        expect(s.width, greaterThanOrEqualTo(28), reason: 'a visible bar');
      }
    },
  );

  test('the day chart axis ends just above the tallest bar, not a whole step higher', () {
    expect(tightCeil(16800), 18000);
    expect(tightCeil(100), 100);
    expect(tightCeil(2400), 2500);
    expect(tightCeil(0), 1);
  });

  testWidgets(
    'at 360 x 740 and 1.3x text nothing overflows down the whole report',
    (tester) async {
      final rig = await UiRig.create(tester);
      tester.view.physicalSize = const Size(360, 740);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.runAsync(() => seedBills(rig.h.store, richYear()));
      await tester.runAsync(rig.review.load);
      await tester.pumpWidget(
        rig.app(ReportScreen(onCheck: () {}, onAdd: () {})),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      final list = find.byType(CustomScrollView);
      var sawBills = false;
      for (var i = 0; i < 40; i++) {
        await tester.drag(list, const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: 'step $i');
        sawBills |= find.byType(BillRow).evaluate().isNotEmpty;
      }
      expect(sawBills, isTrue, reason: 'the biggest bills scrolled past');
    },
  );

  test('a failed load leaves no view and says so', () async {
    final h = await Harness.create(onDisk: false, inline: true);
    final controller = ReportController(h.store, changes: ChangeNotifier());
    await h.store.db.close();
    await controller.load();
    expect(controller.failed, isTrue);
    expect(controller.view, isNull);
    await h.dispose();
  });
}
