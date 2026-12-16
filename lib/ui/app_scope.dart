import 'package:flutter/widgets.dart';

import '../platform/picker.dart';
import 'bills_controller.dart';
import 'import_controller.dart';
import 'report_controller.dart';
import 'review_controller.dart';
import 'settings_controller.dart';

/// Everything the screens use, built once at start-up (or from fakes in tests).
class AppServices {
  const AppServices({
    required this.importer,
    required this.picker,
    required this.review,
    required this.report,
    required this.bills,
    required this.settings,
  });

  final ImportController importer;
  final Picker picker;
  final ReviewController review;
  final ReportController report;
  final BillsController bills;
  final SettingsController settings;
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope missing above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope old) => services != old.services;
}
