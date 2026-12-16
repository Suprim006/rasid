import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'app.dart';
import 'data/db.dart';
import 'data/migrations.dart';
import 'data/store.dart';
import 'domain/categoriser.dart';
import 'platform/backup_files.dart';
import 'platform/lock.dart';
import 'platform/ml_kit_ocr.dart';
import 'platform/picker.dart';
import 'platform/pin_shortcut.dart';
import 'platform/share_intake.dart';
import 'services/backup_service.dart';
import 'services/correction_service.dart';
import 'services/counterparty_service.dart';
import 'services/import_service.dart';
import 'services/label_service.dart';
import 'services/photo_service.dart';
import 'services/record_processor.dart';
import 'services/reparse_service.dart';
import 'ui/app_scope.dart';
import 'ui/bills_controller.dart';
import 'ui/design/licenses.dart';
import 'ui/import_controller.dart';
import 'ui/report_controller.dart';
import 'ui/review_controller.dart';
import 'ui/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  final categories = await rootBundle.loadString('assets/categories.json');
  final seed = parseSeed(
    await rootBundle.loadString('assets/merchant_seed.json'),
  );
  final migrations = rasidMigrations(categories);
  final dbPath = p.join(await getDatabasesPath(), 'rasid.db');
  final store = Store(
    await openRasidDb(dbPath, databaseFactory, migrations: migrations),
  );
  final imagesDir = Directory(
    p.join((await getApplicationSupportDirectory()).path, 'images'),
  );
  final processor = RecordProcessor(seed);
  final importService = ImportService(
    store: store,
    ocr: MlKitOcrEngine(),
    processor: processor,
    imagesDir: imagesDir,
  );
  final photos = PhotoService(store, imagesDir);
  final review = ReviewController(
    store: store,
    corrections: CorrectionService(store),
    labels: LabelService(store),
    photos: photos,
    imagesDir: imagesDir,
  );
  final importer = ImportController(importService.importImages);
  final settings = SettingsController(
    store,
    backup: BackupService(
      store: store,
      dbPath: dbPath,
      factory: databaseFactory,
      migrations: migrations,
      tmpDir: Directory(p.join((await getTemporaryDirectory()).path, 'backup')),
    ),
    files: FilePickerBackupFiles(),
    reparse: ReparseService(store, processor),
    photos: photos,
    labels: LabelService(store),
    lock: LocalAuthLock(),
    secure: ChannelSecureScreen(),
    pin: ChannelPinShortcut(),
    importsIdle: () => importer.idle,
    onDataChanged: review.load,
  );
  await settings.load();
  await sweepSharedCache(
    Directory(p.join((await getTemporaryDirectory()).path, 'share')),
    now: DateTime.now(),
  );
  await importer.attachShare(ShareIntake());
  runApp(
    RasidApp(
      services: AppServices(
        importer: importer,
        picker: ImagePickerPicker(),
        review: review,
        report: ReportController(store, changes: review),
        bills: BillsController(
          store,
          CounterpartyService(store),
          changes: review,
          onDataChanged: review.load,
        ),
        settings: settings,
      ),
    ),
  );
}
