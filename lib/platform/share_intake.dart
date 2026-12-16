import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Images other apps shared to Rasid (Android Share sheet). The Kotlin side has already copied
/// every stream into the app cache, so these are plain file paths that stay readable.
class ShareIntake {
  ShareIntake([this._channel = const MethodChannel('rasid/share')]) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') {
        _incoming.add(List<String>.from(call.arguments as List));
      } else if (call.method == 'openAdd') {
        _openAdd.add(null);
      }
    });
  }

  final MethodChannel _channel;
  final _incoming = StreamController<List<String>>.broadcast();
  final _openAdd = StreamController<void>.broadcast();

  /// The share that started the app (cold start); empty when it was started normally. Asking twice
  /// does not return the same share again.
  Future<List<String>> initialImages() async => List<String>.from(
    await _channel.invokeMethod<List<Object?>>('getInitialShared') ?? const [],
  );

  /// Shares that arrive while the app is open.
  Stream<List<String>> get stream => _incoming.stream;

  /// The "Add bill" launcher shortcut was tapped while the app was open.
  Stream<void> get openAdd => _openAdd.stream;

  /// `'add'` when the app was started by the "Add bill" shortcut, else null. Asking twice does not
  /// return it again.
  Future<String?> launchAction() =>
      _channel.invokeMethod<String>('getLaunchAction');

  /// Tells Android a share just reached Rasid, which it takes as a reason to rank the
  /// "Add to Rasid" share target higher. Never fails the caller.
  Future<void> reportUsed() async {
    try {
      await _channel.invokeMethod<void>('reportUsed');
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }
}

/// Deletes copies in [shareDir] (the Kotlin handler's cache folder) older than [maxAge]. The
/// import removes its copies when it finishes; this catches the ones a crash left behind.
/// Returns how many were removed.
Future<int> sweepSharedCache(
  Directory shareDir, {
  required DateTime now,
  Duration maxAge = const Duration(days: 1),
}) async {
  if (!await shareDir.exists()) {
    return 0;
  }
  var removed = 0;
  await for (final f in shareDir.list()) {
    if (f is File && now.difference(await f.lastModified()) > maxAge) {
      try {
        await f.delete();
        removed++;
      } on FileSystemException {
        continue;
      }
    }
  }
  return removed;
}
