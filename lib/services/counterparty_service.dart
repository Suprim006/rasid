import '../data/store.dart';

/// The user's own naming of shops and people.
class CounterpartyService {
  CounterpartyService(this._store);
  final Store _store;

  /// "Ram - flatmate"; an empty name clears the label and the bill's own name shows again.
  Future<void> rename(int id, String name) {
    final label = name.trim();
    return _store.atomic(
      (r) => r.counterparties.setUserLabel(id, label.isEmpty ? null : label),
    );
  }

  /// Moves [from]'s aliases and bills to [into] and removes [from]; undone only by a backup.
  Future<void> merge(int from, int into) async {
    if (from == into) {
      return;
    }
    await _store.atomic((r) => r.counterparties.merge(from, into));
  }
}
