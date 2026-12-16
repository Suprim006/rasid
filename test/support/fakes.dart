import 'dart:io';

import 'package:rasid/platform/backup_files.dart';
import 'package:rasid/platform/lock.dart';
import 'package:rasid/platform/picker.dart';
import 'package:rasid/platform/pin_shortcut.dart';

/// The phone's screen lock: [available] says whether one is set, [passes] what the user does at
/// the prompt; [asked] counts the prompts.
class FakeAppLock implements AppLock {
  bool available = true;
  bool passes = true;
  int asked = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate() async {
    asked++;
    return passes;
  }
}

class FakeSecureScreen implements SecureScreen {
  bool on = false;

  @override
  Future<void> set(bool on) async => this.on = on;
}

class FakePicker implements Picker {
  String? camera;
  List<String> gallery = const [];

  @override
  Future<String?> pickCamera() async => camera;

  @override
  Future<List<String>> pickGallery() async => gallery;
}

/// The launcher's "pin a shortcut" ability: [isSupported] says whether it can, [requests] counts
/// the asks.
class FakePin implements PinShortcut {
  FakePin({this.isSupported = true});

  final bool isSupported;
  int requests = 0;

  @override
  Future<bool> get supported async => isSupported;

  @override
  Future<bool> request() async {
    requests++;
    return true;
  }
}

class FakeBackupFiles implements BackupFiles {
  /// What the user does in the save dialog.
  bool saves = true;

  /// The names and sizes of files offered to the save dialog.
  final saved = <(String, int)>[];

  /// What the user picks in the open dialog (a cache copy, deleted after the import).
  String? picks;

  @override
  Future<bool> save(File backup) async {
    saved.add((backup.uri.pathSegments.last, backup.lengthSync()));
    return saves;
  }

  @override
  Future<String?> pick() async => picks;
}
