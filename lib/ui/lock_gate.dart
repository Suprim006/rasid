import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'design/app_mark.dart';
import 'design/colors.dart';
import 'design/tokens.dart';
import 'settings_controller.dart';

/// How long the app may stay in the background before it asks again.
const lockAfter = Duration(seconds: 60);

/// Covers [child] with a lock screen at start-up and after [lockAfter] in the background, when
/// the owner turned the lock on. The child stays mounted underneath, so the tab and any
/// half-typed form survive an unlock. If the phone's own screen lock has been removed the
/// screen says so and opens only when the owner taps, so nobody is shut out and nobody is
/// left thinking Rasid is still locked. A clock set back counts as time away.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child, this.now = DateTime.now});

  final Widget child;
  final DateTime Function() now;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late final SettingsController _settings;
  late bool _locked;
  var _asking = false;
  var _noPhoneLock = false;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    // The services never change while the app runs, so no dependency is needed.
    _settings = context
        .getInheritedWidgetOfExactType<AppScope>()!
        .services
        .settings;
    _locked = _settings.settings.lockEnabled;
    WidgetsBinding.instance.addObserver(this);
    if (_locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lockAndAsk());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _leftAt = widget.now();
    } else if (state == AppLifecycleState.resumed && _leftAt != null) {
      final away = widget.now().difference(_leftAt!);
      _leftAt = null;
      if (away >= lockAfter || away.isNegative) {
        _lockAndAsk();
      }
    }
  }

  Future<void> _lockAndAsk() async {
    if (!_settings.settings.lockEnabled) {
      if (mounted) {
        setState(() => _locked = false);
      }
      return;
    }
    final available = await _settings.lock.isAvailable();
    if (mounted) {
      setState(() {
        _locked = true;
        _noPhoneLock = !available;
      });
    }
    if (available) {
      await _ask();
    }
  }

  Future<void> _ask() async {
    if (_asking) {
      return;
    }
    _asking = true;
    final ok = await _settings.lock.authenticate();
    _asking = false;
    if (ok && mounted) {
      setState(() => _locked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Visibility(visible: !_locked, maintainState: true, child: widget.child),
        if (_locked)
          _LockScreen(
            noPhoneLock: _noPhoneLock,
            onUnlock: _noPhoneLock
                ? () => setState(() => _locked = false)
                : _ask,
          ),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({required this.onUnlock, required this.noPhoneLock});

  final VoidCallback onUnlock;
  final bool noPhoneLock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.rasid;
    return Scaffold(
      body: SafeArea(
        child: Align(
          // About 38% down the screen, where the eye rests.
          alignment: const Alignment(0, -0.24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: s8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (noPhoneLock)
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: c.warningContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_open_rounded,
                      size: 40,
                      color: c.warning,
                    ),
                  )
                else
                  const AppMark(size: 88),
                const SizedBox(height: s6),
                Text(
                  noPhoneLock ? 'Rasid is not locked' : 'Rasid is locked',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: s3),
                Text(
                  noPhoneLock
                      ? "Rasid's lock is on, but this phone has no screen lock, so "
                            'nothing can check that it is you. Set a PIN, pattern or '
                            'fingerprint in your phone settings.'
                      : 'Unlock with your fingerprint, PIN or pattern.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: s8),
                SizedBox(
                  width: 240,
                  child: FilledButton.icon(
                    onPressed: onUnlock,
                    icon: Icon(
                      noPhoneLock
                          ? Icons.lock_open_rounded
                          : Icons.fingerprint_rounded,
                    ),
                    label: Text(noPhoneLock ? 'Open Rasid' : 'Unlock'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
