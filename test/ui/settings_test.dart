import 'dart:io';

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/export_import.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/ui/design/licenses.dart';
import 'package:rasid/ui/settings/settings_screen.dart';

import '../support/db.dart';
import '../support/fakes.dart';
import '../support/harness.dart';
import '../support/ui_rig.dart';

final _w01 = fixture('wallet_payment/w01_esewa_fonepay_merchant');

Future<UiRig> _open(WidgetTester tester, {FakePin? pin}) async {
  final rig = await UiRig.create(tester, pin: pin);
  await tester.pumpWidget(rig.app(const SettingsScreen()));
  await settle(tester);
  return rig;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await settle(tester);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'groups: you, sharing, privacy, backup, tidy up, advanced, about',
    (tester) async {
      await _open(tester);
      for (final t in [
        'You',
        'Sharing',
        'Privacy',
        'Backup',
        'Tidy up',
        'Advanced',
        'About',
        'Your details',
        'Save a backup',
        'Restore from a backup',
        'Delete photos older than 90 days',
        'Re-read all bills',
        'Put Rasid first in the share list',
        'Open-source licences',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.textContaining('not encrypted'), findsWidgets);
      expect(
        find.text(
          'How sure Rasid must be before counting a bill without asking: 85%. '
          'Lower means fewer checks, more mistakes.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('without a pin shortcut at all the row is hidden', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text("Add 'Add bill' to home screen"), findsNothing);
  });

  testWidgets(
    'with pinning available the row asks Android and says what happens next',
    (tester) async {
      final pin = FakePin();
      await _open(tester, pin: pin);
      await _tap(tester, "Add 'Add bill' to home screen");
      expect(pin.requests, 1);
      expect(
        find.textContaining('Android will ask you to confirm'),
        findsOneWidget,
      );
    },
  );

  testWidgets('a launcher that cannot pin hides the row', (tester) async {
    await _open(tester, pin: FakePin(isSupported: false));
    expect(find.text("Add 'Add bill' to home screen"), findsNothing);
  });

  testWidgets('"Put Rasid first in the share list" opens the tutorial', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, 'Put Rasid first in the share list');
    expect(find.text('Put Rasid first when you share'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);
  });

  test('the licence page lists both bundled fonts', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFontLicenses();
    final packages = <String>{};
    await for (final l in LicenseRegistry.licenses) {
      packages.addAll(l.packages);
    }
    expect(packages, containsAll(['Manrope', 'Noto Sans Devanagari']));
  });

  test('the version shown under About is the pubspec version', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(line, startsWith('version: $appVersion'));
  });

  testWidgets(
    'saving a backup offers one UNENCRYPTED file and removes the temp copy',
    (tester) async {
      final rig = await _open(tester);
      await rig.addBills(tester, [_w01]);
      await _tap(tester, 'Save a backup');

      final (name, size) = rig.files.saved.single;
      expect(name, matches(RegExp(r'^rasid-backup-\d{8}-UNENCRYPTED\.db$')));
      expect(size, greaterThan(4096));
      expect(
        find.textContaining('Backup saved. It is not encrypted'),
        findsOneWidget,
      );
      final tmp = Directory('${rig.h.dir.path}/backup');
      expect(tmp.existsSync() ? tmp.listSync() : const [], isEmpty);
    },
  );

  testWidgets('a cancelled save says so', (tester) async {
    final rig = await _open(tester);
    rig.files.saves = false;
    await _tap(tester, 'Save a backup');
    expect(find.text('Backup cancelled.'), findsOneWidget);
  });

  testWidgets(
    'restoring asks first, then replaces everything and refreshes the lists',
    (tester) async {
      final rig = await _open(tester);
      await rig.addBills(tester, [_w01]);
      // A backup made elsewhere with a different bill.
      final other = (await tester.runAsync(() async {
        final s = await fileStore('${rig.h.dir.path}/elsewhere.db');
        await s.repos.txns.insert(txnRow(amount: 777700, ref: 'else'));
        final f = await exportDb(
          s.db,
          Directory('${rig.h.dir.path}/picked'),
          DateTime.utc(2026, 12, 1),
        );
        await s.db.close();
        return f;
      }))!;
      rig.files.picks = other.path;

      await tester.tap(find.text('Restore from a backup'));
      await tester.pumpAndSettle();
      expect(find.textContaining('will be replaced'), findsOneWidget);
      await tester.tap(find.text('Replace'));
      await settle(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining('Backup restored'), findsOneWidget);
      final rows = (await tester.runAsync(
        () => rig.h.store.repos.txns.list(),
      ))!;
      expect(rows.single.txn.amountPaisa, 777700);
      expect(
        other.existsSync(),
        isFalse,
        reason: 'the picked copy is removed after the restore',
      );
    },
  );

  testWidgets('declining the question restores nothing', (tester) async {
    final rig = await _open(tester);
    await rig.addBills(tester, [_w01]);
    await tester.tap(find.text('Restore from a backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(
      (await tester.runAsync(() => rig.h.store.repos.txns.list()))!.length,
      1,
    );
    expect(find.textContaining('Backup restored'), findsNothing);
  });

  testWidgets(
    'a file that is not a backup is refused in one sentence and nothing changes',
    (tester) async {
      final rig = await _open(tester);
      await rig.addBills(tester, [_w01]);
      final junk = File('${rig.h.dir.path}/notes.db')
        ..writeAsStringSync('just some text, not sqlite');
      rig.files.picks = junk.path;
      await _tap(tester, 'Restore from a backup');
      await tester.tap(find.text('Replace'));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This file is not a usable Rasid backup: it is not a database file',
        ),
        findsOneWidget,
      );
      expect(
        (await tester.runAsync(() => rig.h.store.repos.txns.list()))!.length,
        1,
      );
    },
  );

  testWidgets('deleting old photos reports how many went', (tester) async {
    final rig = await _open(tester);
    await rig.addBills(tester, [_w01]);
    await tester.runAsync(() async {
      File('${rig.h.importer.imagesDir.path}/old.jpg').writeAsStringSync('x');
      await rig.h.store.repos.images.insert(
        sha256: 'c' * 64,
        relPath: 'old.jpg',
        source: ImageSource.gallery,
        importedAt: importedAt.subtract(const Duration(days: 120)),
      );
    });
    await tester.tap(find.text('Delete photos older than 90 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('Deleted 1 photo.'), findsOneWidget);
  });

  testWidgets('re-read all runs again on the saved text', (tester) async {
    final rig = await _open(tester);
    await rig.addBills(tester, [_w01]);
    await _tap(tester, 'Re-read all bills');
    expect(find.text('Re-read 1 bill.'), findsOneWidget);
  });
}
