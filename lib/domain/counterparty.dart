import 'enums.dart';
import 'models.dart';
import 'owner_match.dart';

/// Storage the resolver needs; Phase 2 implements it over SQLite. [addAlias] must keep the first owner of an alias.
abstract interface class CounterpartyLookup {
  Future<int?> findByAlias(AliasKind kind, String valueNorm);
  Future<int> create(CounterpartyKind kind, String displayName);
  Future<void> addAlias(int id, AliasKind kind, String valueNorm);
}

class CounterpartyCandidate {
  const CounterpartyCandidate(this.kind, this.displayName, this.aliases);
  final CounterpartyKind kind;
  final String displayName;
  final List<(AliasKind, String)> aliases;
}

class Resolution {
  const Resolution(
    this.id,
    this.displayName, {
    required this.created,
    this.suggestedId,
  });
  final int id;
  final String displayName;
  final bool created;

  /// Another counterparty with the same person name: offered to the user, never merged.
  final int? suggestedId;
}

String normaliseMerchant(String raw) => raw
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
    .trim();

class CounterpartyResolver {
  CounterpartyResolver(this.lookup);
  final CounterpartyLookup lookup;

  /// Aliases that may join an existing counterparty, strongest first. Person names never do.
  static const _joinOrder = [
    AliasKind.phone,
    AliasKind.walletId,
    AliasKind.billerId,
    AliasKind.merchantName,
    AliasKind.accountTail,
  ];

  /// The other side of the payment: the sender when money came in, else the merchant or receiver.
  static CounterpartyCandidate? candidate(ParsedRecord r, Direction d) {
    final merchant = r.merchantName?.value;
    final party = d == Direction.incoming ? r.sender : r.receiver;
    final aliases = <(AliasKind, String)>[];
    void add(AliasKind k, String? v) {
      if (v != null && v.isNotEmpty) {
        aliases.add((k, v));
      }
    }

    if (merchant != null && d != Direction.incoming) {
      add(AliasKind.billerId, party?.billerId?.toLowerCase());
      add(AliasKind.merchantName, normaliseMerchant(merchant));
      final biller = r.sourceType == SourceType.utilityBill;
      return CounterpartyCandidate(
        biller ? CounterpartyKind.biller : CounterpartyKind.merchant,
        merchant,
        aliases,
      );
    }
    if (party == null) {
      return null;
    }
    final phone = party.phone == null ? null : normalisePhone(party.phone!);
    add(AliasKind.phone, phone != null && !phone.contains('X') ? phone : null);
    add(
      AliasKind.walletId,
      party.walletId == null ? null : normaliseWalletId(party.walletId!),
    );
    add(AliasKind.billerId, party.billerId?.toLowerCase());
    final masked = party.name?.contains('*') ?? false;
    if (party.name != null && !masked) {
      add(AliasKind.personName, normaliseName(party.name!));
    }
    final tail = party.accountTail;
    if (aliases.isEmpty && tail != null) {
      add(AliasKind.accountTail, tail);
    }
    if (aliases.isEmpty && party.name == null) {
      return null;
    }
    final CounterpartyKind kind;
    final String name;
    if (party.name != null) {
      kind = party.billerId != null
          ? CounterpartyKind.biller
          : CounterpartyKind.person;
      name = party.name!;
    } else if (party.phone != null) {
      kind = CounterpartyKind.person;
      name = party.phone!;
    } else if (party.walletId != null) {
      kind = CounterpartyKind.wallet;
      name = 'Wallet ${party.walletId}';
    } else {
      kind = CounterpartyKind.bank;
      name = 'Account ending $tail';
    }
    return CounterpartyCandidate(kind, name, aliases);
  }

  Future<Resolution?> resolve(ParsedRecord r, Direction d) async {
    final c = candidate(r, d);
    if (c == null) {
      return null;
    }
    int? id;
    for (final kind in _joinOrder) {
      for (final (k, v) in c.aliases) {
        if (k == kind && id == null) {
          id = await lookup.findByAlias(k, v);
        }
      }
    }
    final created = id == null;
    id ??= await lookup.create(c.kind, c.displayName);
    int? suggested;
    for (final (k, v) in c.aliases) {
      if (k == AliasKind.personName) {
        final other = await lookup.findByAlias(k, v);
        if (other != null && other != id) {
          suggested = other;
        }
      }
      await lookup.addAlias(id, k, v);
    }
    return Resolution(
      id,
      c.displayName,
      created: created,
      suggestedId: suggested,
    );
  }
}
