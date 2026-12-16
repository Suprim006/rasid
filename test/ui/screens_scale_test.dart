import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/ui/add/add_screen.dart';
import 'package:rasid/ui/app_scope.dart';
import 'package:rasid/ui/bills/bills_screen.dart';
import 'package:rasid/ui/bills/category_screen.dart';
import 'package:rasid/ui/bills/counterparty_screen.dart';
import 'package:rasid/ui/onboarding/onboarding_screen.dart';
import 'package:rasid/ui/review/review_card.dart';
import 'package:rasid/ui/review/review_screen.dart';
import 'package:rasid/ui/settings/privacy_screen.dart';
import 'package:rasid/ui/settings/settings_screen.dart';
import 'package:rasid/ui/share/share_tutorial.dart';
import 'package:rasid/ui/theme.dart';

import '../support/harness.dart';
import '../support/seed.dart';
import '../support/ui_rig.dart';
import 'design/components_test.dart' show loadFonts;

/// Every redesigned screen on a 360x740 phone at 1.3x text, light and dark: no layout exception
/// while it loads, and none after scrolling to the end.
void main() {
  setUpAll(loadFonts);

  final shop = fixture('wallet_payment/w01_esewa_fonepay_merchant');
  final notMine = fixture('wallet_payment/w14_someone_elses_payment');

  Future<void> check(
    WidgetTester tester,
    Widget Function(UiRig rig) screen, {
    Brightness brightness = Brightness.light,
    bool onboarded = true,
  }) async {
    final rig = await UiRig.create(tester, onboarded: onboarded);
    tester.view.physicalSize = const Size(360, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.runAsync(() => seedBills(rig.h.store, richYear()));
    await rig.addBills(tester, [notMine, shop]);
    await tester.runAsync(rig.report.load);
    await tester.pumpWidget(
      AppScope(
        services: rig.services,
        child: MaterialApp(theme: rasidTheme(brightness), home: screen(rig)),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    final list = find.byType(Scrollable);
    if (list.evaluate().isNotEmpty) {
      for (var i = 0; i < 12; i++) {
        await tester.drag(list.first, const Offset(0, -500));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: 'step $i');
      }
    }
  }

  for (final b in Brightness.values) {
    testWidgets(
      'Bills ($b)',
      (t) => check(t, (_) => BillsScreen(onAdd: () {}), brightness: b),
    );
    testWidgets(
      'Check ($b)',
      (t) => check(t, (_) => ReviewScreen(onOpenProfile: () {}), brightness: b),
    );
    testWidgets(
      'Bill detail with its reasons ($b)',
      (t) => check(
        t,
        (rig) => ReviewCard(txnId: rig.review.queue.first.txn.id),
        brightness: b,
      ),
    );
    testWidgets(
      'Add ($b)',
      (t) => check(t, (_) => AddScreen(onCheck: () {}), brightness: b),
    );
    testWidgets(
      'Settings ($b)',
      (t) => check(t, (_) => const SettingsScreen(), brightness: b),
    );
    testWidgets(
      'Privacy ($b)',
      (t) => check(t, (_) => const PrivacyScreen(), brightness: b),
    );
    testWidgets(
      'Share tutorial ($b)',
      (t) => check(t, (_) => const ShareTutorialScreen(), brightness: b),
    );
    testWidgets(
      'Onboarding ($b)',
      (t) => check(
        t,
        (_) => const OnboardingScreen(),
        brightness: b,
        onboarded: false,
      ),
    );
    testWidgets(
      'Shop ($b)',
      (t) => check(t, (rig) => CounterpartyScreen(id: 1), brightness: b),
    );
    testWidgets(
      'Shops and people ($b)',
      (t) => check(t, (_) => const CounterpartyListScreen(), brightness: b),
    );
    testWidgets(
      'Category ($b)',
      (t) => check(
        t,
        (rig) => CategoryScreen(
          category: rig.report.categories['groceries']!,
          period: Period.containing(PeriodKind.month, '2026-12-13'),
        ),
        brightness: b,
      ),
    );
  }
}
