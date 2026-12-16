import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/data/migrations.dart';
import 'package:rasid/platform/pin_shortcut.dart';
import 'package:rasid/services/backup_service.dart';
import 'package:rasid/services/counterparty_service.dart';
import 'package:rasid/services/photo_service.dart';
import 'package:rasid/ui/app_scope.dart';
import 'package:rasid/ui/bills_controller.dart';
import 'package:rasid/ui/import_controller.dart';
import 'package:rasid/ui/report_controller.dart';
import 'package:rasid/ui/review_controller.dart';
import 'package:rasid/ui/settings_controller.dart';
import 'package:rasid/ui/theme.dart';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'db.dart';
import 'fakes.dart';
import 'harness.dart';

/// A real in-memory database with the real services behind the real controllers; only the picker,
/// the OCR engine and the share intake are fakes. The database runs inline (no worker isolate),
/// so a query finishes in the test's own microtasks; [settle] only has to let file work (copies,
/// deletes, the temporary export) and the frames that follow it finish.
class UiRig {
  UiRig._(this.h, this.services, this.files, this.lock, this.secure);

  final Harness h;
  final AppServices services;
  final FakeBackupFiles files;
  final FakeAppLock lock;
  final FakeSecureScreen secure;

  ReviewController get review => services.review;
  ReportController get report => services.report;
  BillsController get bills => services.bills;
  SettingsController get settings => services.settings;
  FakePicker get picker => services.picker as FakePicker;

  static Future<UiRig> create(
    WidgetTester tester, {
    ImportRun? importRun,
    bool onboarded = true,
    PinShortcut? pin,
  }) async {
    // A tall screen keeps every button of a long card built, so tests need no scrolling.
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = (await tester.runAsync(
      () => Harness.create(onDisk: true, inline: true),
    ))!;
    final photos = PhotoService(h.store, h.importer.imagesDir);
    late final ReviewController review;
    final files = FakeBackupFiles();
    final lock = FakeAppLock();
    final secure = FakeSecureScreen();
    final importer = ImportController(importRun ?? h.importer.importImages);
    final settings = SettingsController(
      h.store,
      backup: BackupService(
        store: h.store,
        dbPath: h.dbPath!,
        factory: databaseFactoryFfiNoIsolate,
        migrations: rasidMigrations(categoriesJson()),
        tmpDir: Directory('${h.dir.path}/backup'),
      ),
      files: files,
      reparse: h.reparse,
      photos: photos,
      labels: h.labels,
      lock: lock,
      secure: secure,
      pin: pin,
      importsIdle: () => importer.idle,
      onDataChanged: () => review.load(),
    );
    review = ReviewController(
      store: h.store,
      corrections: h.corrections,
      labels: h.labels,
      photos: photos,
      imagesDir: h.importer.imagesDir,
    );
    await tester.runAsync(() async {
      if (onboarded) {
        await h.store.atomic(
          (r) async => r.settings.save(
            (await r.settings.get()).copyWith(onboarded: true),
          ),
        );
      }
      await settings.load();
      await review.load();
    });
    addTearDown(() async {
      // The report and bills controllers reload in the background after every change.
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await h.dispose();
      });
    });
    return UiRig._(
      h,
      AppServices(
        importer: importer,
        picker: FakePicker(),
        review: review,
        report: ReportController(h.store, changes: review),
        bills: BillsController(
          h.store,
          CounterpartyService(h.store),
          changes: review,
          onDataChanged: review.load,
        ),
        settings: settings,
      ),
      files,
      lock,
      secure,
    );
  }

  /// Imports bills through the real service and refreshes the queue.
  Future<List<int>> addBills(WidgetTester tester, List<String> texts) async {
    return (await tester.runAsync(() async {
      final ids = [for (final t in texts) await h.add(t)];
      await review.load();
      return ids;
    }))!;
  }

  /// Like the real app: the scope sits above the navigator so pushed screens see it too.
  Widget app(Widget home) => AppScope(
    services: services,
    child: MaterialApp(theme: rasidTheme(Brightness.light), home: home),
  );
}

/// Lets queued futures finish, then rebuilds. File work replies in real time but its
/// continuation only runs when the test pumps, so a chain of N awaits needs about N short rounds.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 80; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 6)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// Like [settle], but waits (up to ten seconds) until [finder] matches.
Future<void> settleUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await settle(tester);
  }
}
