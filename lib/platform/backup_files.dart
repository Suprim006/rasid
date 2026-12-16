import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

/// The system dialogs for saving an export file (backup or labelled examples) and choosing a backup.
abstract class BackupFiles {
  /// False when the user closed the dialog without saving.
  Future<bool> save(File backup);

  /// A readable copy of the chosen file; null when the user backs out.
  Future<String?> pick();
}

class FilePickerBackupFiles implements BackupFiles {
  @override
  Future<bool> save(File backup) async =>
      await FilePicker.saveFile(
        dialogTitle: 'Save file (not encrypted)',
        fileName: p.basename(backup.path),
        bytes: await backup.readAsBytes(),
      ) !=
      null;

  @override
  Future<String?> pick() async => (await FilePicker.pickFile())?.path;
}
