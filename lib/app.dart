import 'dart:async';

import 'package:flutter/material.dart';

import 'ui/add/add_screen.dart';
import 'ui/app_scope.dart';
import 'ui/bills/bills_screen.dart';
import 'ui/design/colors.dart';
import 'ui/lock_gate.dart';
import 'ui/onboarding/onboarding_screen.dart';
import 'ui/onboarding/profile_screen.dart';
import 'ui/report/report_screen.dart';
import 'ui/review/review_screen.dart';
import 'ui/settings/settings_screen.dart';
import 'ui/theme.dart';

class RasidApp extends StatelessWidget {
  const RasidApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: MaterialApp(
        title: 'Rasid',
        theme: rasidTheme(Brightness.light),
        darkTheme: rasidTheme(Brightness.dark),
        home: const AppHome(),
      ),
    );
  }
}

/// First run shows the profile form; after that the tabs. The lock sits above both.
class AppHome extends StatelessWidget {
  const AppHome({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        if (!settings.loaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return AppLockGate(
          child: settings.needsOnboarding
              ? const OnboardingScreen()
              : const AppShell(),
        );
      },
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _add = 2, _review = 3;
  var _index = 0;
  var _wasBusy = false;
  late final AppServices _services;
  late final StreamSubscription<void> _addRequests;

  @override
  void initState() {
    super.initState();
    // The services never change while the app runs, so no dependency is needed.
    _services = context.getInheritedWidgetOfExactType<AppScope>()!.services;
    _services.review.load();
    _services.importer.addListener(_onImport);
    if (_services.importer.launchedToAdd) _index = _add;
    _addRequests = _services.importer.addRequests.listen(
      (_) => setState(() => _index = _add),
    );
  }

  @override
  void dispose() {
    _services.importer.removeListener(_onImport);
    _addRequests.cancel();
    super.dispose();
  }

  /// A share can arrive on any tab: show its progress; refresh the queue once it is read.
  void _onImport() {
    final busy = _services.importer.busy;
    if (busy && !_wasBusy) {
      setState(() => _index = _add);
    } else if (!busy && _wasBusy) {
      _services.review.load();
    }
    _wasBusy = busy;
  }

  @override
  Widget build(BuildContext context) {
    final review = _services.review;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          ReportScreen(
            onCheck: () => setState(() => _index = _review),
            onAdd: () => setState(() => _index = _add),
          ),
          BillsScreen(onAdd: () => setState(() => _index = _add)),
          AddScreen(onCheck: () => setState(() => _index = _review)),
          ReviewScreen(
            onOpenProfile: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
            ),
          ),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: review,
        builder: (context, _) {
          final accent = context.rasid.accent;
          final ink = Theme.of(context).colorScheme.onSurface;
          Widget check(IconData icon) => Badge(
            isLabelVisible: review.queue.isNotEmpty,
            backgroundColor: accent,
            textColor: ink,
            label: Text('${review.queue.length}'),
            child: Icon(icon),
          );
          return NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights_rounded),
                label: 'Report',
              ),
              const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded),
                label: 'Bills',
              ),
              const NavigationDestination(
                icon: _AddIcon(),
                selectedIcon: _AddIcon(),
                label: 'Add',
              ),
              NavigationDestination(
                icon: check(Icons.fact_check_outlined),
                selectedIcon: check(Icons.fact_check_rounded),
                label: 'Check',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The centre tab: a filled circle, so the main action reads as one thing.
class _AddIcon extends StatelessWidget {
  const _AddIcon();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Icon(Icons.add_rounded, color: scheme.onPrimary),
    );
  }
}
