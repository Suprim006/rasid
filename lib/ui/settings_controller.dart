import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/owner_repo.dart';
import '../data/store.dart';
import '../domain/errors.dart';
import '../domain/owner_match.dart';
import '../platform/backup_files.dart';
import '../platform/lock.dart';
import '../platform/pin_shortcut.dart';
import '../services/backup_service.dart';
import '../services/label_service.dart';
import '../services/photo_service.dart';
import '../services/reparse_service.dart';

/// The owner profile and settings row, and the whole-data actions of the settings screen. Each
/// action returns one plain sentence for the screen to show.
class SettingsController extends ChangeNotifier {
  SettingsController(
    this._store, {
    required this.backup,
    required this.files,
    required this.reparse,
    required this.photos,
    required this.labels,
    required this.lock,
    required this.secure,
    required this.importsIdle,
    required this.onDataChanged,
    this.pin,
  });

  final Store _store;
  final BackupService backup;
  final BackupFiles files;
  final ReparseService reparse;
  final PhotoService photos;
  final LabelService labels;
  final AppLock lock;
  final SecureScreen secure;

  /// The home-screen shortcut; null where the platform has none.
  final PinShortcut? pin;

  /// Completes when no import is running; a restore closes the database, so it waits.
  final Future<void> Function() importsIdle;

  /// Called after anything that changes many records (restore, re-read) so lists reload.
  final VoidCallback onDataChanged;

  Settings settings = const Settings();
  OwnerProfile owner = const OwnerProfile();
  bool loaded = false;

  /// "Got it" was tapped on the share tutorial: the Add tip card stays away.
  bool shareTipSeen = false;

  /// The launcher can pin the "Add bill" shortcut.
  bool canPin = false;

  /// First run: the profile screen has not been finished or skipped yet.
  bool get needsOnboarding => loaded && !settings.onboarded;

  Future<void> load() async {
    final r = _store.repos;
    settings = await r.settings.get();
    owner = await r.owner.load();
    shareTipSeen = await r.settings.shareTipSeen();
    canPin = await pin?.supported ?? false;
    await secure.set(settings.secureScreen);
    loaded = true;
    notifyListeners();
  }

  Future<void> setShareTipSeen(bool seen) async {
    await _store.repos.settings.setShareTipSeen(seen);
    await load();
  }

  Future<String> pinAddShortcut() => _guard(() async {
    return await pin!.request()
        ? 'Android will ask you to confirm. Then "Add bill" sits on your home screen.'
        : 'This phone did not add the shortcut.';
  }());

  /// Stores the owner's identity (normalised, see [OwnerProfile.fromRaw]) and ends onboarding.
  /// The first typed name is kept as typed for greetings. The lock starts on when the phone has
  /// a screen lock and confirms it (the same proof [setLock] asks for).
  Future<void> saveProfile({
    required List<String> names,
    required List<String> phones,
    required List<String> walletIds,
    required List<String> accountTails,
  }) async {
    final lockOn = await _firstRunLock();
    await _store.atomic((r) async {
      await r.owner.save(
        OwnerProfile.fromRaw(
          names: names,
          phones: phones,
          walletIds: walletIds,
          accountTails: accountTails,
        ),
      );
      await r.settings.save(
        (await r.settings.get()).copyWith(
          ownerDisplayName: names.isEmpty ? null : names.first,
          onboarded: true,
          lockEnabled: lockOn,
        ),
      );
    });
    await load();
  }

  /// "Set up later": the review banner keeps asking until a profile exists.
  Future<void> skipOnboarding() async {
    final lockOn = await _firstRunLock();
    await _save((s) => s.copyWith(onboarded: true, lockEnabled: lockOn));
  }

  Future<bool> _firstRunLock() async =>
      await lock.isAvailable() && await lock.authenticate();

  Future<String> _guard(Future<String> action) async {
    try {
      return await action;
    } on RasidError catch (e) {
      return e.sentence;
    } catch (e) {
      return StorageFailed('settings', e).sentence;
    }
  }

  Future<String> exportBackup() => _guard(() async {
    final file = await backup.export();
    try {
      return await files.save(file)
          ? 'Backup saved. It is not encrypted, so keep it somewhere safe.'
          : 'Backup cancelled.';
    } finally {
      await file.delete();
    }
  }());

  /// Saves the labelled examples as one file for `tool/eval.dart --labels`.
  Future<String> exportLabels() => _guard(() async {
    final file = await labels.exportLabels(backup.tmpDir);
    if (file == null) {
      return 'No labelled examples yet. Open a confirmed bill and tap "Use as a labelled example".';
    }
    try {
      return await files.save(file)
          ? 'Examples saved. The file holds your names, phone numbers and bills and is not encrypted: keep it private.'
          : 'Export cancelled.';
    } finally {
      await file.delete();
    }
  }());

  /// Turning the lock on first proves the phone's check works, so the owner cannot lock
  /// themselves out.
  Future<String> setLock(bool on) => _guard(() async {
    if (on) {
      if (!await lock.isAvailable()) {
        return 'Set a screen lock (PIN, pattern or fingerprint) in your phone settings first.';
      }
      if (!await lock.authenticate()) {
        return 'The lock stays off: the phone did not confirm it was you.';
      }
    }
    await _save((s) => s.copyWith(lockEnabled: on));
    return on ? 'Lock turned on.' : 'Lock turned off.';
  }());

  Future<void> setSecureScreen(bool on) async {
    await _save((s) => s.copyWith(secureScreen: on));
    await secure.set(on);
  }

  Future<void> _save(Settings Function(Settings) change) async {
    await _store.atomic(
      (r) async => r.settings.save(change(await r.settings.get())),
    );
    await load();
  }

  /// Replaces everything with the chosen backup (the screen asks first).
  Future<String> importBackup() => _guard(() async {
    final path = await files.pick();
    if (path == null) {
      return 'Nothing was chosen.';
    }
    try {
      await importsIdle();
      await backup.importFrom(path);
    } finally {
      // The picker's cache copy holds every bill: never leave it behind.
      try {
        File(path).deleteSync();
      } on FileSystemException {
        // already gone
      }
    }
    await load();
    onDataChanged();
    return 'Backup restored. Photos are not part of a backup.';
  }());

  Future<String> reparseAll() => _guard(() async {
    final n = await reparse.reparseAll();
    onDataChanged();
    return n == 1 ? 'Re-read 1 bill.' : 'Re-read $n bills.';
  }());

  Future<String> deleteOldPhotos() => _guard(() async {
    final n = await photos.deleteOlderThan(const Duration(days: 90));
    return n == 1 ? 'Deleted 1 photo.' : 'Deleted $n photos.';
  }());
}
