import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/ui/lock_gate.dart';
import 'package:rasid/ui/settings/settings_screen.dart';

import '../support/harness.dart';
import '../support/ui_rig.dart';

const _secret = Text('your bills');

var _clock = DateTime.utc(2026, 12, 13, 6);

/// The gate over a one-line screen, with the lock switched on the way the settings do it.
Future<UiRig> _open(WidgetTester tester, {bool lockOn = true}) async {
  final rig = await UiRig.create(tester);
  if (lockOn) {
    await tester.runAsync(() => rig.settings.setLock(true));
    rig.lock.asked = 0;
  }
  _clock = DateTime.utc(2026, 12, 13, 6);
  await tester.pumpWidget(
    rig.app(AppLockGate(now: () => _clock, child: _secret)),
  );
  await tester.pump();
  return rig;
}

Future<void> _away(WidgetTester tester, Duration d) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  _clock = _clock.add(d);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('with the lock off the bills show at once and nothing is asked', (
    tester,
  ) async {
    final rig = await _open(tester, lockOn: false);
    expect(find.text('your bills'), findsOneWidget);
    expect(find.text('Rasid is locked'), findsNothing);
    expect(rig.lock.asked, 0);
  });

  testWidgets('cold start asks once and opens when the phone says yes', (
    tester,
  ) async {
    final rig = await _open(tester);
    expect(rig.lock.asked, 1);
    expect(find.text('your bills'), findsOneWidget);
  });

  testWidgets('a refused check keeps the bills hidden until it passes', (
    tester,
  ) async {
    final rig = await UiRig.create(tester);
    await tester.runAsync(() => rig.settings.setLock(true));
    rig.lock.passes = false;
    await tester.pumpWidget(rig.app(const AppLockGate(child: _secret)));
    await tester.pump();
    expect(find.text('Rasid is locked'), findsOneWidget);
    expect(find.text('your bills'), findsNothing);

    rig.lock.passes = true;
    await tester.tap(find.text('Unlock'));
    await tester.pump();
    expect(find.text('your bills'), findsOneWidget);
    expect(find.text('Rasid is locked'), findsNothing);
  });

  testWidgets('half a minute away does not lock, a minute does', (
    tester,
  ) async {
    final rig = await _open(tester);
    await _away(tester, const Duration(seconds: 30));
    expect(rig.lock.asked, 1);
    expect(find.text('your bills'), findsOneWidget);

    rig.lock.passes = false;
    await _away(tester, lockAfter);
    expect(rig.lock.asked, 2);
    expect(find.text('Rasid is locked'), findsOneWidget);
    expect(find.text('your bills'), findsNothing);
  });

  testWidgets(
    'a phone whose screen lock was removed says so and opens only when asked',
    (tester) async {
      final rig = await UiRig.create(tester);
      await tester.runAsync(() => rig.settings.setLock(true));
      rig.lock.available = false;
      await tester.pumpWidget(rig.app(const AppLockGate(child: _secret)));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('has no screen lock'), findsOneWidget);
      expect(find.text('your bills'), findsNothing);
      expect(
        rig.lock.asked,
        1,
        reason: 'only the check made when it was enabled',
      );

      await tester.tap(find.text('Open Rasid'));
      await tester.pump();
      expect(find.text('your bills'), findsOneWidget);
    },
  );

  testWidgets('setting the clock back does not skip the lock', (tester) async {
    final rig = await _open(tester);
    rig.lock.passes = false;
    await _away(tester, const Duration(minutes: -5));
    expect(rig.lock.asked, 2);
    expect(find.text('Rasid is locked'), findsOneWidget);
    expect(find.text('your bills'), findsNothing);
  });

  testWidgets('the lock covers the whole app, and the tab survives an unlock', (
    tester,
  ) async {
    final rig = await UiRig.create(tester);
    await tester.runAsync(() => rig.settings.setLock(true));
    final counter = ValueNotifier(0);
    await tester.pumpWidget(
      rig.app(
        AppLockGate(
          now: () => _clock,
          child: ValueListenableBuilder(
            valueListenable: counter,
            builder: (_, n, _) => Text('tab $n'),
          ),
        ),
      ),
    );
    await tester.pump();
    counter.value = 3;
    rig.lock.passes = false;
    await _away(tester, lockAfter);
    expect(find.text('tab 3'), findsNothing);
    rig.lock.passes = true;
    await tester.tap(find.text('Unlock'));
    await tester.pump();
    expect(find.text('tab 3'), findsOneWidget);
  });

  group('settings', () {
    Future<UiRig> openSettings(WidgetTester tester) async {
      final rig = await UiRig.create(tester);
      await tester.pumpWidget(rig.app(const SettingsScreen()));
      return rig;
    }

    testWidgets('turning the lock on asks the phone first, then stays on', (
      tester,
    ) async {
      final rig = await openSettings(tester);
      expect(rig.settings.settings.lockEnabled, isFalse);
      await tester.tap(find.text('Lock Rasid'));
      await settle(tester);
      expect(rig.lock.asked, 1);
      expect(rig.settings.settings.lockEnabled, isTrue);
      expect(find.text('Lock turned on.'), findsOneWidget);
    });

    testWidgets('a failed check leaves the lock off', (tester) async {
      final rig = await openSettings(tester);
      rig.lock.passes = false;
      await tester.tap(find.text('Lock Rasid'));
      await settle(tester);
      expect(rig.settings.settings.lockEnabled, isFalse);
      expect(find.textContaining('lock stays off'), findsOneWidget);
    });

    testWidgets(
      'no phone screen lock: the switch explains instead of locking',
      (tester) async {
        final rig = await openSettings(tester);
        rig.lock.available = false;
        await tester.tap(find.text('Lock Rasid'));
        await settle(tester);
        expect(rig.settings.settings.lockEnabled, isFalse);
        expect(rig.lock.asked, 0);
        expect(find.textContaining('Set a screen lock'), findsOneWidget);
      },
    );

    testWidgets('turning the lock off needs no check', (tester) async {
      final rig = await openSettings(tester);
      await tester.runAsync(() => rig.settings.setLock(true));
      rig.lock.asked = 0;
      await settle(tester);
      await tester.tap(find.text('Lock Rasid'));
      await settle(tester);
      expect(rig.settings.settings.lockEnabled, isFalse);
      expect(rig.lock.asked, 0);
    });

    testWidgets('the secure-screen switch sets the flag and keeps it', (
      tester,
    ) async {
      final rig = await openSettings(tester);
      expect(rig.secure.on, isFalse);
      await tester.tap(find.text('Hide Rasid in recent apps and screenshots'));
      await settle(tester);
      expect(rig.secure.on, isTrue);
      expect(rig.settings.settings.secureScreen, isTrue);

      await tester.runAsync(rig.settings.load);
      expect(rig.secure.on, isTrue, reason: 'applied again when settings load');
    });

    testWidgets('first-run setup turns the lock on only if the phone has one', (
      tester,
    ) async {
      final rig = await UiRig.create(tester, onboarded: false);
      await tester.runAsync(rig.settings.skipOnboarding);
      expect(rig.settings.settings.lockEnabled, isTrue);

      final bare = await UiRig.create(tester, onboarded: false);
      bare.lock.available = false;
      await tester.runAsync(
        () => bare.settings.saveProfile(
          names: ['Kamal Demo'],
          phones: const [],
          walletIds: const [],
          accountTails: const [],
        ),
      );
      expect(bare.settings.settings.lockEnabled, isFalse);
    });

    testWidgets(
      'first-run setup asks the phone to confirm before the lock is on',
      (tester) async {
        final rig = await UiRig.create(tester, onboarded: false);
        rig.lock.passes = false;
        await tester.runAsync(rig.settings.skipOnboarding);
        expect(rig.lock.asked, 1);
        expect(rig.settings.settings.lockEnabled, isFalse);
        expect(rig.settings.settings.onboarded, isTrue);

        final saved = await UiRig.create(tester, onboarded: false);
        saved.lock.passes = false;
        await tester.runAsync(
          () => saved.settings.saveProfile(
            names: ['Kamal Demo'],
            phones: const [],
            walletIds: const [],
            accountTails: const [],
          ),
        );
        expect(saved.lock.asked, 1);
        expect(saved.settings.settings.lockEnabled, isFalse);
      },
    );

    testWidgets(
      'the threshold is shown as uncalibrated and the statement opens',
      (tester) async {
        await openSettings(tester);
        expect(
          find.textContaining('without asking: 85%'),
          findsOneWidget,
          reason: 'the threshold copy is reworded (DESIGN_SPEC c10)',
        );
        await tester.tap(find.text('Privacy statement'));
        await tester.pumpAndSettle();
        expect(find.textContaining('no internet permission'), findsOneWidget);
        expect(find.textContaining('not encrypted'), findsOneWidget);
      },
    );

    testWidgets('export of labelled examples: none yet, then one file', (
      tester,
    ) async {
      final rig = await openSettings(tester);
      await tester.tap(find.text('Export labelled examples'));
      await settle(tester);
      expect(find.textContaining('No labelled examples yet'), findsOneWidget);
      expect(rig.files.saved, isEmpty);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();

      final id = (await rig.addBills(tester, [walletBill()])).single;
      await tester.runAsync(() async {
        await rig.h.corrections.confirm(id);
        await rig.h.labels.labelTxn(id);
      });
      await tester.tap(find.text('Export labelled examples'));
      await settle(tester);
      final (name, size) = rig.files.saved.single;
      expect(
        name,
        matches(RegExp(r'^rasid-labels-\d{8}-PERSONAL-UNENCRYPTED\.json$')),
      );
      expect(size, greaterThan(100));
      expect(find.textContaining('Examples saved'), findsOneWidget);
      expect(find.textContaining('phone numbers and bills'), findsWidgets);
      expect(find.textContaining('keep it private'), findsOneWidget);
    });
  });
}
