import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/ui/design/app_mark.dart';
import 'package:rasid/ui/design/bars.dart';
import 'package:rasid/ui/design/cards.dart';
import 'package:rasid/ui/design/feedback.dart';
import 'package:rasid/ui/design/lists.dart';
import 'package:rasid/ui/share/share_tutorial.dart';

import 'components_test.dart' show loadFonts, pumpAt13;

/// The components R3 added, each on a 360x740 phone at 1.3x text, light and dark: no exception.
void main() {
  setUpAll(loadFonts);
  const long =
      'डेमो किराना पसल and a very long shop name that cannot fit one line';

  for (final b in Brightness.values) {
    testWidgets('IconCircle, DateBlock and PartyAvatar ($b)', (tester) async {
      await pumpAt13(
        tester,
        const Row(
          children: [
            IconCircle(
              icon: Icons.bolt_rounded,
              color: Colors.teal,
              warn: true,
            ),
            DateBlock(day: '13', month: 'Dec'),
            PartyAvatar(name: long, badge: Icons.storefront_rounded),
            PartyAvatar(name: '', badge: Icons.person_rounded, size: 56),
          ],
        ),
        brightness: b,
      );
    });

    testWidgets('FactRow, flagged and long ($b)', (tester) async {
      await pumpAt13(
        tester,
        const Column(
          children: [
            FactRow(label: 'Date', value: 'Sun 14 Dec 2026 · 28 Mangsir 2083'),
            FactRow(
              label: 'Paid to',
              value: long,
              flag: true,
              leading: Icon(Icons.storefront_rounded),
            ),
          ],
        ),
        brightness: b,
      );
      expect(find.text('Check this'), findsOneWidget);
    });

    testWidgets('BillRow failed and received ($b)', (tester) async {
      await pumpAt13(
        tester,
        const Column(
          children: [
            BillRow(
              icon: Icons.bolt_rounded,
              color: Colors.teal,
              title: long,
              subtitle: 'Groceries · Wallet payment',
              amount: 'Rs 1,50,000',
              failed: true,
            ),
            BillRow(
              icon: Icons.bolt_rounded,
              color: Colors.teal,
              title: 'Employer',
              subtitle: 'Salary',
              amount: '+ Rs 85,000',
              received: true,
            ),
          ],
        ),
        brightness: b,
      );
      expect(find.text('Payment failed'), findsOneWidget);
    });

    testWidgets('ShareBar and MiniBars ($b)', (tester) async {
      await pumpAt13(
        tester,
        Column(
          children: [
            ShareBar(
              items: const [
                LegendItem('Groceries and everything else', 60, Colors.blue),
                LegendItem('Dining & snacks', 30, Colors.orange),
                LegendItem('Other', 10, Colors.grey),
              ],
              weights: const [60, 30, 10],
            ),
            MiniBars(
              values: const [0, 5, 120, 80, 0, 40],
              labels: const ['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
              valueLabels: const ['', '5', '1.2K', '80', '', '40'],
            ),
            const MiniBars(
              values: [1, 2, 3, 0, 0, 1, 2, 3, 4, 5, 6, 7],
              barWidth: 14,
            ),
          ],
        ),
        brightness: b,
      );
    });

    testWidgets('Notice and SectionLabel ($b)', (tester) async {
      await pumpAt13(
        tester,
        const Column(
          children: [
            SectionLabel('Sharing'),
            Notice(
              lines: [
                'We guessed the shop name from the top of the bill.',
                'The date could be day/month or month/day, which is a long line.',
              ],
            ),
          ],
        ),
        brightness: b,
      );
    });

    testWidgets('EmptyState with the checked receipt ($b)', (tester) async {
      await pumpAt13(
        tester,
        const EmptyState(
          done: true,
          title: 'All checked',
          body: 'New bills that need a look will show up here.',
        ),
        brightness: b,
      );
    });

    testWidgets('AppMark and the share tutorial ($b)', (tester) async {
      await pumpAt13(
        tester,
        const Column(
          children: [AppMark(size: 88), ShareRowSketch(), ShareTutorial()],
        ),
        brightness: b,
      );
      expect(find.text('Put Rasid first when you share'), findsOneWidget);
    });
  }
}
