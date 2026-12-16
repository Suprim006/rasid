import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/ui/design/cards.dart';
import 'package:rasid/ui/design/feedback.dart';
import 'package:rasid/ui/design/lists.dart';
import 'package:rasid/ui/theme.dart';

/// Pumps [child] on a 360x740 phone at 1.3x text and expects no layout exception.
Future<void> pumpAt13(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  bool sliver = false,
}) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: rasidTheme(brightness),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: c!,
      ),
      home: Scaffold(
        body: sliver
            ? CustomScrollView(slivers: [child])
            : SingleChildScrollView(
                padding: const EdgeInsets.all(pagePadding),
                child: child,
              ),
      ),
    ),
  );
  expect(tester.takeException(), isNull);
}

/// flutter_test draws every glyph as a one-em box unless a font is loaded; load the real ones so
/// widths match a phone.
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

void main() {
  setUpAll(loadFonts);
  const long =
      'डेमो किराना पसल and a very long shop name that cannot fit one line';

  for (final b in Brightness.values) {
    testWidgets('RasidCard ($b)', (tester) async {
      await pumpAt13(
        tester,
        RasidCard(
          title: 'Where it went',
          subtitle: long,
          trailing: TextButton(onPressed: () {}, child: const Text('See all')),
          child: const Text('body'),
        ),
        brightness: b,
      );
      expect(find.text('Where it went'), findsOneWidget);
    });
  }

  testWidgets('HeroCard with sparkline, delta and stats', (tester) async {
    await pumpAt13(
      tester,
      HeroCard(
        label: 'Spent this week',
        amountPaisa: 15000000,
        delta: const DeltaPill(
          text: '24% less than Nov 1-14',
          up: false,
          onHero: true,
        ),
        current: const [0, 10, 30, 30, 80],
        previous: const [0, 20, 40, 60, 90],
        stats: const ['Rs 2,773 a day', 'On track for about Rs 86,000'],
      ),
    );
    expect(find.text('1,50,000'), findsOneWidget);
    expect(find.text('Rs '), findsOneWidget);
  });

  testWidgets('HeroCard without sparkline fits a huge amount', (tester) async {
    await pumpAt13(
      tester,
      const HeroCard(label: 'Spent', amountPaisa: 12345678900),
    );
    expect(find.text('12,34,56,789'), findsOneWidget);
  });

  testWidgets('DeltaPill plain and small', (tester) async {
    await pumpAt13(
      tester,
      const Column(
        children: [
          DeltaPill(
            text: '12% more than last week and then some more words',
            up: true,
          ),
          DeltaPill(text: '5% less', up: false, small: true),
        ],
      ),
    );
  });

  testWidgets('InsightLine wraps long text', (tester) async {
    await pumpAt13(
      tester,
      const InsightLine(
        text:
            'Rent was 39% of your spending, '
            'which is a long sentence that wraps over several lines at large text.',
      ),
    );
  });

  testWidgets('PeriodBar scrolls chips, selects, disables next', (
    tester,
  ) async {
    var picked = -1;
    await pumpAt13(
      tester,
      PeriodBar(
        labels: const ['Week', 'Month', '3 months', 'Year', 'Custom…'],
        selected: 1,
        onSelected: (i) => picked = i,
        title: 'December 2026',
        subtitle: 'Mangsir – Poush 2083',
        onPrevious: () {},
      ),
    );
    await tester.tap(find.text('Week'));
    expect(picked, 0);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('BillRow plain and needing a check', (tester) async {
    await pumpAt13(
      tester,
      Column(
        children: [
          BillRow(
            icon: Icons.shopping_basket_rounded,
            color: Colors.teal,
            title: long,
            subtitle: 'Groceries · eSewa',
            amount: 'Rs 1,50,000',
          ),
          const BillRow(
            icon: Icons.bolt_rounded,
            color: Colors.orange,
            title: 'NEA',
            subtitle: 'Bills · Wallet',
            amount: 'Rs 640',
            needsCheck: true,
          ),
        ],
      ),
    );
    expect(find.text('Needs a check'), findsOneWidget);
    expect(find.text('Bills · Wallet'), findsNothing);
  });

  testWidgets('DayHeader pins above scrolling content', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: rasidTheme(Brightness.light),
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: c!,
        ),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              const DayHeader(label: 'Sat 13 Dec', total: 'Rs 1,50,000'),
              SliverList.builder(
                itemCount: 40,
                itemBuilder: (_, i) =>
                    SizedBox(height: 64, child: Text('row $i')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pump();
    expect(find.text('Sat 13 Dec'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Sat 13 Dec')).dy, lessThan(40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('RankBar with delta', (tester) async {
    await pumpAt13(
      tester,
      const RankBar(
        label: long,
        amount: 'Rs 15,000',
        fraction: 0.4,
        color: Colors.indigo,
        delta: DeltaPill(text: '20%', up: true, small: true),
      ),
    );
  });

  testWidgets('Legend selects by tap', (tester) async {
    int? tapped;
    await pumpAt13(
      tester,
      Legend(
        items: const [
          LegendItem('Groceries', 14, Colors.green),
          LegendItem(long, 39, Colors.blue),
          LegendItem('Other', 7, Colors.grey),
        ],
        selected: 0,
        onTap: (i) => tapped = i,
      ),
    );
    await tester.tap(find.text('Groceries'));
    expect(tapped, 0);
  });

  testWidgets('EmptyState with action', (tester) async {
    var pressed = false;
    await pumpAt13(
      tester,
      EmptyState(
        title: 'Your report starts with one bill',
        body:
            'Rasid reads a bill photo or payment screenshot and adds it here.',
        actionLabel: 'Add a bill',
        onAction: () => pressed = true,
      ),
    );
    await tester.tap(find.text('Add a bill'));
    expect(pressed, isTrue);
  });

  testWidgets('Skeleton pulses and stops when animations are off', (
    tester,
  ) async {
    await pumpAt13(
      tester,
      const Column(
        children: [
          Skeleton(height: 120, radius: 24),
          SizedBox(height: 8),
          Skeleton(width: 200),
        ],
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.byType(Skeleton), findsNWidgets(2));
  });

  testWidgets('showRasidSnackBar shows text and action', (tester) async {
    await pumpAt13(
      tester,
      Builder(
        builder: (context) => FilledButton(
          onPressed: () => showRasidSnackBar(
            context,
            'Counted. 2 left.',
            actionLabel: 'Undo',
          ),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Counted. 2 left.'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
