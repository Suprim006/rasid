import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show ChangeNotifier, Listenable;

import '../data/store.dart';
import '../domain/dates.dart';
import '../domain/models.dart';
import '../domain/report_view.dart';

/// The report for one period (week, month, 3 months, year or a custom run of days), with
/// previous / next navigation. It reloads whenever [changes] fires (every bill change goes
/// through the review controller, which notifies). The chosen kind is remembered.
class ReportController extends ChangeNotifier {
  ReportController(this._store, {required Listenable changes}) {
    changes.addListener(() {
      load();
    });
  }

  final Store _store;

  PeriodKind kind = PeriodKind.month;
  Period? period;
  ReportView? view;

  /// False until the first bill is added: the screen then explains how to start.
  var hasBills = false;

  /// Set when the last load failed; the screen then offers a pull-down retry.
  var failed = false;

  /// Local date of the oldest bill; the custom range picker starts there.
  String? firstDay;
  Map<String, Category> categories = const {};
  var _generation = 0;

  String get today => NptDate.localDateOf(_store.clock());

  /// Only finished periods lead forward: the current one is the last.
  bool get canGoNext =>
      period != null &&
      NptDate.formatDay(period!.endLocalExclusive).compareTo(today) <= 0;

  Future<void> load() async {
    final generation = ++_generation;
    try {
      final r = _store.repos;
      if (period == null) {
        final saved = await r.settings.reportPeriod();
        kind = PeriodKind.values.firstWhere(
          (k) => k.name == saved && k != PeriodKind.custom,
          orElse: () => PeriodKind.month,
        );
      }
      final p = period ??= Period.containing(kind, today);
      final cats = await r.categories.all();
      // The earlier period for the comparison, and 400 days for 13 weeks of weekdays, the
      // regular payments and the month strip.
      final earliest = p.previous().startLocal;
      final lookBack = p.endLocalExclusive.subtract(const Duration(days: 400));
      final rows = await r.reports.history(
        NptDate.formatDay(earliest.isBefore(lookBack) ? earliest : lookBack),
        NptDate.formatDay(p.endLocalExclusive),
      );
      final first = await r.reports.firstDay();
      if (generation != _generation) {
        return;
      }
      hasBills = await r.txns.count() > 0;
      firstDay = first;
      categories = {for (final c in cats) c.key: c};
      view = buildReportView(
        rows,
        p,
        today: today,
        categoryNames: {for (final c in cats) c.key: c.name},
      );
      failed = false;
    } catch (e, s) {
      developer.log('report failed', error: e, stackTrace: s);
      if (generation != _generation) {
        return;
      }
      failed = true;
    }
    notifyListeners();
  }

  /// Switches to a ready-made kind: the current period moves to the same point in the new kind.
  Future<void> setKind(PeriodKind next) async {
    if (next == kind && next != PeriodKind.custom) {
      return;
    }
    final p = period;
    final anchor = p == null || p.contains(today)
        ? today
        : NptDate.formatDay(p.startLocal);
    kind = next;
    period = Period.containing(next, anchor);
    await _store.repos.settings.setReportPeriod(next.name);
    return load();
  }

  Future<void> setCustom(DateTime first, DateTime last) {
    kind = PeriodKind.custom;
    period = Period.custom(first, last);
    return load();
  }

  Future<void> goPrevious() {
    period = period!.previous();
    return load();
  }

  Future<void> goNext() {
    period = period!.next();
    return load();
  }
}
