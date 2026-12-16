import 'package:rasid/domain/counterparty.dart';
import 'package:rasid/domain/enums.dart';

/// CounterpartyLookup over maps, for tests and the synthetic eval.
class InMemoryCounterpartyLookup implements CounterpartyLookup {
  final _byAlias = <(AliasKind, String), int>{};
  final _kinds = <int, CounterpartyKind>{};
  final names = <int, String>{};

  int get count => _kinds.length;

  @override
  Future<int?> findByAlias(AliasKind kind, String valueNorm) async =>
      _byAlias[(kind, valueNorm)];

  @override
  Future<int> create(CounterpartyKind kind, String displayName) async {
    final id = _kinds.length + 1;
    _kinds[id] = kind;
    names[id] = displayName;
    return id;
  }

  @override
  Future<void> addAlias(int id, AliasKind kind, String valueNorm) async {
    _byAlias.putIfAbsent((kind, valueNorm), () => id);
  }
}
