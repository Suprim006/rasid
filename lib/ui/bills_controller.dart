import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show ChangeNotifier, Listenable;

import '../data/counterparty_repo.dart';
import '../data/store.dart';
import '../data/txn_repo.dart';
import '../domain/dates.dart';
import '../domain/enums.dart';
import '../domain/models.dart';
import '../services/counterparty_service.dart';

enum BillPeriod {
  all('All time'),
  thisWeek('This week'),
  thisMonth('This month'),
  lastMonth('Last month'),
  last90('Last 3 months');

  const BillPeriod(this.label);
  final String label;
}

/// What a report chart point stands for: counted bills in a run of days (`to` exclusive),
/// optionally of one category, shop or source type.
class BillsFilter {
  const BillsFilter({
    required this.title,
    required this.subtitle,
    required this.from,
    required this.toExclusive,
    this.categoryKey,
    this.counterpartyId,
    this.source,
  });

  final String title, subtitle;
  final String from, toExclusive;
  final String? categoryKey;
  final int? counterpartyId;
  final SourceType? source;
}

/// A shop or person with the bills the user has on them.
class CounterpartyDetail {
  const CounterpartyDetail(this.summary, this.aliases, this.bills);
  final CounterpartySummary summary;
  final List<(AliasKind, String)> aliases;
  final List<TxnListItem> bills;
}

/// The bills list with its filters, plus the shop and person screens.
class BillsController extends ChangeNotifier {
  BillsController(
    this._store,
    this._service, {
    required Listenable changes,
    required this.onDataChanged,
  }) {
    changes.addListener(() {
      load();
    });
  }

  static const pageSize = 50;

  /// Records a user can see in lists; duplicates and "not a payment" stay hidden.
  static const shown = {
    Status.autoAccepted,
    Status.confirmed,
    Status.needsReview,
    Status.failedPayment,
  };

  final Store _store;
  final CounterpartyService _service;

  /// Called after a rename or merge so every screen reloads.
  final Future<void> Function() onDataChanged;

  BillPeriod period = BillPeriod.all;
  String? categoryKey;
  SourceType? source;
  Direction? direction;
  String search = '';

  List<TxnListItem> items = const [];

  /// Set when the last load failed; the screen then offers "Try again".
  var failed = false;

  /// Display order; the filter sheet and the tiles' colours read it.
  List<Category> categories = const [];
  var loaded = false;
  var hasMore = false;
  var _limit = pageSize;
  var _generation = 0;

  bool get filtering =>
      period != BillPeriod.all ||
      categoryKey != null ||
      source != null ||
      direction != null ||
      search.trim().isNotEmpty;

  /// Local date range of [period]; the end is exclusive. Null ends are open.
  (String?, String?) _range() {
    final today = NptDate.localDateOf(_store.clock());
    String day(DateTime d) => NptDate.formatDay(d);
    switch (period) {
      case BillPeriod.all:
        return (null, null);
      case BillPeriod.thisWeek:
        final p = Period.containing(PeriodKind.week, today);
        return (day(p.startLocal), day(p.endLocalExclusive));
      case BillPeriod.thisMonth:
        final p = Period.containing(PeriodKind.month, today);
        return (day(p.startLocal), day(p.endLocalExclusive));
      case BillPeriod.lastMonth:
        final p = Period.containing(PeriodKind.month, today).previous();
        return (day(p.startLocal), day(p.endLocalExclusive));
      case BillPeriod.last90:
        final end = NptDate.parseDay(today).add(const Duration(days: 1));
        return (day(end.subtract(const Duration(days: 90))), day(end));
    }
  }

  Future<void> load() async {
    final generation = ++_generation;
    try {
      final r = _store.repos;
      final key = categoryKey;
      final cats = await r.categories.all();
      final categoryId = key == null ? null : await r.categories.idByKey(key);
      final (from, to) = _range();
      final rows = await r.txns.list(
        statuses: shown,
        fromLocalDate: from,
        toLocalDate: to,
        categoryId: categoryId,
        sourceType: source,
        direction: direction,
        search: search,
        limit: _limit + 1,
      );
      if (generation != _generation) {
        return;
      }
      categories = cats;
      hasMore = rows.length > _limit;
      items = hasMore ? rows.take(_limit).toList() : rows;
      failed = false;
    } catch (e, s) {
      developer.log('bills failed', error: e, stackTrace: s);
      if (generation != _generation) {
        return;
      }
      failed = true;
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _refilter() {
    _limit = pageSize;
    return load();
  }

  Future<void> setPeriod(BillPeriod value) {
    period = value;
    return _refilter();
  }

  Future<void> setCategory(String? key) {
    categoryKey = key;
    return _refilter();
  }

  Future<void> setSource(SourceType? value) {
    source = value;
    return _refilter();
  }

  Future<void> setDirection(Direction? value) {
    direction = value;
    return _refilter();
  }

  Future<void> setSearch(String text) {
    search = text;
    return _refilter();
  }

  Future<void> clearFilters() {
    period = BillPeriod.all;
    categoryKey = null;
    source = null;
    direction = null;
    search = '';
    return _refilter();
  }

  Future<void> showMore() {
    _limit += pageSize;
    return load();
  }

  /// Counted bills of one category over the six months ending with this one, newest first.
  Future<List<TxnListItem>> categoryHistory(String key) async {
    final r = _store.repos;
    final today = NptDate.parseDay(NptDate.localDateOf(_store.clock()));
    return r.txns.list(
      statuses: {Status.autoAccepted, Status.confirmed},
      fromLocalDate: NptDate.formatDay(
        DateTime.utc(today.year, today.month - 5),
      ),
      toLocalDate: NptDate.formatDay(today.add(const Duration(days: 1))),
      categoryId: await r.categories.idByKey(key),
    );
  }

  /// The counted bills a report chart point adds up, newest first.
  Future<List<TxnListItem>> countedBills(BillsFilter f) async {
    final r = _store.repos;
    final key = f.categoryKey;
    return r.txns.list(
      statuses: {Status.autoAccepted, Status.confirmed},
      fromLocalDate: f.from,
      toLocalDate: f.toExclusive,
      categoryId: key == null ? null : await r.categories.idByKey(key),
      counterpartyId: f.counterpartyId,
      sourceType: f.source,
    );
  }

  Future<List<CounterpartySummary>> counterparties() =>
      _store.repos.counterparties.summaries();

  Future<CounterpartyDetail?> counterparty(int id) async {
    final r = _store.repos;
    final summary = (await r.counterparties.summaries())
        .where((s) => s.counterparty.id == id)
        .firstOrNull;
    if (summary == null) {
      return null;
    }
    return CounterpartyDetail(
      summary,
      await r.counterparties.aliases(id),
      await r.txns.list(statuses: shown, counterpartyId: id),
    );
  }

  Future<void> rename(int id, String name) async {
    await _service.rename(id, name);
    await onDataChanged();
  }

  Future<void> merge(int from, int into) async {
    await _service.merge(from, into);
    await onDataChanged();
  }
}
