import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/app.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/ui/onboarding/profile_screen.dart';
import 'package:rasid/ui/privacy.dart';

import '../support/ui_rig.dart';

Future<UiRig> _start(WidgetTester tester, {bool clearProfile = false}) async {
  final rig = await UiRig.create(tester, onboarded: false);
  if (clearProfile) {
    await tester.runAsync(
      () => rig.h.store.repos.owner.save(const OwnerProfile()),
    );
  }
  await tester.pumpWidget(RasidApp(services: rig.services));
  await settle(tester);
  return rig;
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'first run opens on the welcome page, not the tabs; the privacy statement is one tap away',
    (tester) async {
      await _start(tester);
      expect(find.text('Rasid'), findsOneWidget);
      expect(
        find.text(
          'See where your money goes, from bills and payment screenshots.',
        ),
        findsOneWidget,
      );
      expect(find.text('Never leaves your phone'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text(privacyHeadline), findsNothing);

      await tester.tap(find.text('How we keep it private'));
      await tester.pumpAndSettle();
      expect(find.text(privacyHeadline), findsOneWidget);
    },
  );

  testWidgets(
    'the profile is page 2 of 3; Got it on page 3 stores it normalised, ends onboarding and opens the app',
    (tester) async {
      final rig = await _start(tester);
      await _next(tester);
      expect(find.text('About you'), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(
        fields.at(0),
        'Mr Kamal Demo Shrestha, Kamal Shrestha',
      );
      await tester.enterText(fields.at(1), '+977-9801234567, 9812345678');
      await tester.enterText(fields.at(2), 'demo.wallet');
      await tester.enterText(fields.at(3), '4421');
      await _next(tester);
      expect(find.text('Put Rasid first when you share'), findsOneWidget);
      expect(
        rig.settings.settings.onboarded,
        isFalse,
        reason: 'nothing is stored before the last page',
      );
      await tester.tap(find.text('Got it'));
      await settle(tester);
      await tester.pumpAndSettle();

      final owner = (await tester.runAsync(
        () => rig.h.store.repos.owner.load(),
      ))!;
      expect(owner.names, {'demo kamal shrestha', 'kamal shrestha'});
      expect(owner.phones, {'9801234567', '9812345678'});
      expect(owner.walletIds, {'demo.wallet'});
      expect(owner.accountTails, {'4421'});
      final settings = (await tester.runAsync(
        () => rig.h.store.repos.settings.get(),
      ))!;
      expect(settings.onboarded, isTrue);
      expect(settings.ownerDisplayName, 'Mr Kamal Demo Shrestha');
      expect(rig.settings.shareTipSeen, isTrue);
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );

  testWidgets('"Show me again later" ends onboarding but keeps the Add tip', (
    tester,
  ) async {
    final rig = await _start(tester);
    await _next(tester);
    await _next(tester);
    await tester.tap(find.text('Show me again later'));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(rig.settings.settings.onboarded, isTrue);
    expect(rig.settings.shareTipSeen, isFalse);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets(
    'a phone number that is not a number is refused with the number shown, on page 2',
    (tester) async {
      final rig = await _start(tester);
      await _next(tester);
      await tester.enterText(find.byType(TextField).at(1), '12345');
      await tester.tap(find.text('Next'));
      await tester.pump();
      expect(find.text('Check this number: 12345'), findsOneWidget);
      expect(find.text('About you'), findsOneWidget);
      expect(rig.settings.settings.onboarded, isFalse);
    },
  );

  testWidgets(
    '"Set up later" ends onboarding without a profile; the review banner keeps asking',
    (tester) async {
      await _start(tester, clearProfile: true);
      await _next(tester);
      await tester.tap(find.text('Set up later'));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.tap(find.text('Check'));
      await settle(tester);
      expect(find.textContaining('Add your name and phone'), findsOneWidget);
    },
  );

  testWidgets(
    'the profile can be edited later from the banner and shows what is stored',
    (tester) async {
      final rig = await UiRig.create(tester);
      await tester.pumpWidget(rig.app(const ProfileScreen()));
      await settle(tester);
      expect(find.text('Your details'), findsOneWidget);
      final names = tester.widget<TextField>(find.byType(TextField).at(0));
      expect(names.controller!.text, 'demo kamal shrestha');
      await tester.enterText(
        find.byType(TextField).at(0),
        'Kamal Demo Shrestha, K Shrestha',
      );
      await tester.tap(find.text('Save'));
      await settle(tester);
      final owner = (await tester.runAsync(
        () => rig.h.store.repos.owner.load(),
      ))!;
      expect(owner.names, {'demo kamal shrestha', 'k shrestha'});
    },
  );
}
