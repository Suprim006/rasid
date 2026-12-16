import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../domain/enums.dart';
import '../domain/errors.dart';
import '../platform/share_intake.dart';
import '../services/import_service.dart';

typedef ImportRun = Stream<ImportProgress> Function(
  List<String> paths,
  ImageSource source,
);

/// Queues every batch of images (camera, gallery, share) and runs them one at a time, so a share
/// that arrives during a gallery import waits its turn. Counters describe the batches since the
/// queue was last empty.
class ImportController extends ChangeNotifier {
  ImportController(this._run);

  final ImportRun _run;
  Future<void> _tail = Future.value();
  StreamSubscription<List<String>>? _shares;
  StreamSubscription<void>? _addRequests;
  ShareIntake? _intake;
  final _openAdd = StreamController<void>.broadcast();
  var _pending = 0;
  var _total = 0, _finished = 0, _added = 0, _toCheck = 0, _alreadyAdded = 0;
  final _problems = <String>[];

  bool get busy => _pending > 0;
  int get total => _total;
  int get finished => _finished;

  /// Bills stored (needing a check or not).
  int get added => _added;
  int get toCheck => _toCheck;
  int get alreadyAdded => _alreadyAdded;

  /// One plain sentence per image that could not be read.
  List<String> get problems => List.unmodifiable(_problems);

  /// True when the app was started by the "Add bill" launcher shortcut.
  bool launchedToAdd = false;

  /// The "Add bill" shortcut was tapped while the app was open.
  Stream<void> get addRequests => _openAdd.stream;

  /// Completes when everything queued so far is done.
  Future<void> get idle => _tail;

  void enqueue(List<String> paths, ImageSource source) {
    if (paths.isEmpty) {
      return;
    }
    if (!busy) {
      _total = _finished = _added = _toCheck = _alreadyAdded = 0;
      _problems.clear();
    }
    _total += paths.length;
    _pending++;
    notifyListeners();
    _tail = _tail.then((_) => _drain(paths, source));
  }

  Future<void> _drain(List<String> paths, ImageSource source) async {
    var seen = 0, saved = 0;
    try {
      await for (final event in _run(paths, source)) {
        switch (event) {
          case Queued():
            continue;
          case Done(:final status):
            _added++;
            saved++;
            if (status == Status.needsReview) {
              _toCheck++;
            }
          case SkippedDuplicateImage():
            _alreadyAdded++;
          case Failed(:final error):
            _problems.add(error.sentence);
        }
        seen++;
        _finished++;
        notifyListeners();
      }
    } catch (e) {
      _problems.add(StorageFailed('import', e).sentence);
    }
    _finished += paths.length - seen;
    for (final path in paths) {
      _discard(path);
    }
    _pending--;
    if (source == ImageSource.share && saved > 0) {
      unawaited(_intake?.reportUsed());
    }
    notifyListeners();
  }

  /// Picker and share paths are cache copies; the stored copy is made by the import.
  void _discard(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException {
      return;
    }
  }

  /// Imports the share that started the app, then every share that arrives while it is open.
  Future<void> attachShare(ShareIntake intake) async {
    _intake = intake;
    _shares = intake.stream.listen((p) => enqueue(p, ImageSource.share));
    _addRequests = intake.openAdd.listen(_openAdd.add);
    launchedToAdd = await intake.launchAction() == 'add';
    enqueue(await intake.initialImages(), ImageSource.share);
  }

  @override
  void dispose() {
    _shares?.cancel();
    _addRequests?.cancel();
    _openAdd.close();
    super.dispose();
  }
}
