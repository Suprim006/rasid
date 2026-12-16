import 'package:flutter/services.dart';

/// Putting an "Add bill" shortcut on the home screen (Android asks the owner to confirm).
abstract class PinShortcut {
  /// False when this launcher cannot pin shortcuts: the Settings row is then not shown.
  Future<bool> get supported;

  /// Asks Android to pin it; true when the request was handed over.
  Future<bool> request();
}

class ChannelPinShortcut implements PinShortcut {
  ChannelPinShortcut([this._channel = const MethodChannel('rasid/pin')]);

  final MethodChannel _channel;

  @override
  Future<bool> get supported => _ask('supported');

  @override
  Future<bool> request() => _ask('request');

  Future<bool> _ask(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
