import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// The phone's own screen lock (PIN, pattern, password or biometric); Rasid stores no secret.
abstract class AppLock {
  /// False when the phone has no screen lock set, so there is nothing to ask.
  Future<bool> isAvailable();

  /// True only when the user passed the phone's check.
  Future<bool> authenticate();
}

class LocalAuthLock implements AppLock {
  final _auth = LocalAuthentication();

  @override
  Future<bool> isAvailable() => _auth.isDeviceSupported();

  @override
  Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(localizedReason: 'Unlock Rasid');
    } on LocalAuthException {
      return false;
    }
  }
}

/// Hides the app from the recents list and from screenshots (Android FLAG_SECURE).
abstract class SecureScreen {
  Future<void> set(bool on);
}

class ChannelSecureScreen implements SecureScreen {
  static const _channel = MethodChannel('rasid/secure');

  @override
  Future<void> set(bool on) => _channel.invokeMethod<void>('set', on);
}
