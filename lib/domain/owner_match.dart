import 'enums.dart';
import 'models.dart';
import 'reasons.dart';

const _honorifics = {
  'mr',
  'mrs',
  'ms',
  'miss',
  'shree',
  'shri',
  'sri',
  'dr',
  'er',
  'prof',
  '\u0936\u094D\u0930\u0940',
};

/// Lower case, no honorifics or punctuation, masked tokens dropped, tokens sorted.
String normaliseName(String raw) {
  final cleaned = raw.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{M}\p{N}\s*]', unicode: true),
    ' ',
  );
  final tokens =
      cleaned
          .split(RegExp(r'\s+'))
          .where(
            (t) => t.isNotEmpty && !t.contains('*') && !_honorifics.contains(t),
          )
          .toList()
        ..sort();
  return tokens.join(' ');
}

/// 10-digit mobile without country code, or a masked form (`98XXXXX123`); null otherwise.
String? normalisePhone(String raw) {
  var s = raw
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'[\s()\-.]'), '')
      .replaceAll(RegExp(r'[*#]'), 'X');
  if (s.startsWith('+977')) {
    s = s.substring(4);
  } else if (s.startsWith('977') && s.length >= 13) {
    s = s.substring(3);
  }
  if (s.startsWith('0') && s.length == 11) {
    s = s.substring(1);
  }
  if (RegExp(r'^9[78]\d{8}$').hasMatch(s)) {
    return s;
  }
  if (RegExp(r'^9[78][0-9X]{8}$').hasMatch(s) &&
      s.contains('X') &&
      RegExp(r'\d{2,}$').hasMatch(s)) {
    return s;
  }
  return null;
}

String normaliseWalletId(String raw) =>
    normalisePhone(raw) ?? raw.trim().toLowerCase();

class OwnerProfile {
  /// Values must already be normalised; use [OwnerProfile.fromRaw] for typed input.
  const OwnerProfile({
    this.names = const {},
    this.phones = const {},
    this.walletIds = const {},
    this.accountTails = const {},
  });

  factory OwnerProfile.fromRaw({
    Iterable<String> names = const [],
    Iterable<String> phones = const [],
    Iterable<String> walletIds = const [],
    Iterable<String> accountTails = const [],
  }) => OwnerProfile(
    names: {for (final n in names) normaliseName(n)}..remove(''),
    phones: {for (final p in phones) normalisePhone(p)}
        .whereType<String>()
        .toSet(),
    walletIds: {for (final w in walletIds) normaliseWalletId(w)}..remove(''),
    accountTails: {
      for (final t in accountTails) t.replaceAll(RegExp(r'\D'), ''),
    }..remove(''),
  );

  final Set<String> names, phones, walletIds, accountTails;

  bool get isEmpty =>
      names.isEmpty &&
      phones.isEmpty &&
      walletIds.isEmpty &&
      accountTails.isEmpty;
}

/// Decides whether money went out of, into, or between the owner's accounts.
class OwnerMatcher {
  OwnerMatcher(this.profile);
  final OwnerProfile profile;

  static const strong = 0.85;
  static const weak = 0.6;

  /// Best evidence that [p] is the owner: 1.0 phone/wallet id, 0.95 full name, 0.9 account tail,
  /// 0.8 partial name, 0.6 masked fragments.
  double matchScore(PartyRef p) {
    var best = 0.0;
    void take(double s) {
      if (s > best) {
        best = s;
      }
    }

    final phone = p.phone == null ? null : normalisePhone(p.phone!);
    if (phone != null) {
      if (!phone.contains('X')) {
        if (profile.phones.contains(phone) ||
            profile.walletIds.contains(phone)) {
          take(1.0);
        }
      } else if (profile.phones.any((o) => _maskedMatches(phone, o))) {
        take(weak);
      }
    }
    if (p.walletId != null) {
      final id = normaliseWalletId(p.walletId!);
      if (profile.walletIds.contains(id) || profile.phones.contains(id)) {
        take(1.0);
      }
    }
    if (p.accountTail != null) {
      final a = p.accountTail!.replaceAll(RegExp(r'\D'), '');
      for (final t in profile.accountTails) {
        final n = a.length < t.length ? a.length : t.length;
        if (n >= 3 && (a.endsWith(t) || t.endsWith(a))) {
          take(n >= 4 ? 0.9 : weak);
        }
      }
    }
    if (p.name != null) {
      take(_nameScore(p.name!));
    }
    return best;
  }

  static bool _maskedMatches(String masked, String full) {
    var visible = 0;
    for (var i = 0; i < 10; i++) {
      if (masked[i] == 'X') {
        continue;
      }
      visible++;
      if (masked[i] != full[i]) {
        return false;
      }
    }
    return visible >= 4;
  }

  double _nameScore(String raw) {
    final tokens = normaliseName(raw)
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toSet();
    if (tokens.isEmpty) {
      return 0;
    }
    final masked = raw.contains('*');
    var best = 0.0;
    for (final owner in profile.names) {
      final o = owner.split(' ').toSet();
      if (masked) {
        if (o.containsAll(tokens)) {
          best = best < weak ? weak : best;
        }
      } else if (o.length == tokens.length && o.containsAll(tokens)) {
        best = 0.95;
      } else {
        final small = o.length < tokens.length ? o : tokens;
        final large = identical(small, o) ? tokens : o;
        if (small.length >= 2 && large.containsAll(small) && best < 0.8) {
          best = 0.8;
        }
      }
    }
    return best;
  }

  static bool _named(PartyRef? p) =>
      p != null && (p.name != null || p.phone != null || p.walletId != null);

  ({Direction direction, List<Reason> reasons}) assess(ParsedRecord r) {
    final isPayment =
        r.sourceType == SourceType.walletPayment ||
        r.sourceType == SourceType.bankTransfer;
    if (!isPayment) {
      return (direction: Direction.outgoing, reasons: const []);
    }
    if (profile.isEmpty) {
      return (
        direction: r.statedDirection ?? Direction.unknown,
        reasons: const [Reason.noOwnerProfile],
      );
    }
    final s = r.sender == null ? 0.0 : matchScore(r.sender!);
    final rc = r.receiver == null ? 0.0 : matchScore(r.receiver!);
    final sMine = s >= weak;
    final rMine = rc >= weak;
    final reasons = [
      if ((sMine && s < strong) || (rMine && rc < strong))
        Reason.weakOwnerMatch,
    ];
    if (sMine && rMine) {
      return (direction: Direction.selfTransfer, reasons: reasons);
    }
    if (sMine) {
      return (direction: Direction.outgoing, reasons: reasons);
    }
    if (rMine) {
      return (direction: Direction.incoming, reasons: reasons);
    }
    final stated = r.statedDirection;
    if (stated == Direction.outgoing && !_named(r.sender)) {
      return (direction: stated!, reasons: reasons);
    }
    if (stated == Direction.incoming && !_named(r.receiver)) {
      return (direction: stated!, reasons: reasons);
    }
    final any = r.sender != null || r.receiver != null;
    return (
      direction: any ? Direction.notMine : Direction.unknown,
      reasons: reasons,
    );
  }

  Direction direction(ParsedRecord r) => assess(r).direction;
}
