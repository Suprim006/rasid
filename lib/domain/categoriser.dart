import 'dart:convert';

import 'enums.dart';
import 'keyword.dart';
import 'keyword_layer.dart';
import 'models.dart';

Map<String, String> parseSeed(String json) => {
  for (final e in (jsonDecode(json) as Map<String, dynamic>).entries)
    e.key.toLowerCase(): e.value as String,
};

List<Category> parseCategories(String json) => [
  for (final c in jsonDecode(json) as List)
    Category(
      key: c['key'] as String,
      name: c['name'] as String,
      kind: enumFromKey(CategoryKind.values, c['kind'] as String)!,
      colorIndex: c['color_index'] as int,
      icon: c['icon'] as String,
      sortOrder: c['sort_order'] as int,
    ),
];

class CategoryPick {
  const CategoryPick(this.categoryKey, this.source, {this.ambiguous = false});
  final String categoryKey;

  /// rule | keyword | remark | name_keyword | seed | weak_keyword | default | none
  final String source;

  /// A guess from a word with more than one meaning: shown, but the bill is flagged.
  final bool ambiguous;
}

/// Precedence: the owner's own rules (counterparty, then keyword), built-in keywords on the
/// remarks, built-in keywords on the merchant name, the seed dictionary, a word that can mean
/// more than one thing (suggested and flagged), source default, uncategorised. Built-in
/// keywords never turn money coming in or a move between own accounts into an expense.
class Categoriser {
  Categoriser({required List<Rule> rules, required Map<String, String> seed})
    : _counterpartyRules = {
        for (final r in rules)
          if (r.kind == RuleKind.counterparty) r.matchValue: r.categoryKey,
      },
      _keywordRules = [
        for (final r in rules)
          if (r.kind == RuleKind.keyword) r,
      ]..sort(_longestFirst),
      _seed = seed.entries.toList()
        ..sort((a, b) => b.key.length.compareTo(a.key.length));

  final Map<String, String> _counterpartyRules;
  final List<Rule> _keywordRules;
  final List<MapEntry<String, String>> _seed;

  static int _longestFirst(Rule a, Rule b) =>
      b.matchValue.length.compareTo(a.matchValue.length);

  CategoryPick categorise(
    ParsedRecord r,
    Direction d, {
    int? counterpartyId,
    String? counterpartyName,
  }) {
    final byCounterparty = counterpartyId == null
        ? null
        : _counterpartyRules['$counterpartyId'];
    if (byCounterparty != null) {
      return CategoryPick(byCounterparty, 'rule');
    }
    final names = [
      counterpartyName,
      r.merchantName?.value,
    ].whereType<String>().toList();
    final text = [...names, ?r.note];
    for (final rule in _keywordRules) {
      if (text.any((t) => containsWord(t, rule.matchValue))) {
        return CategoryPick(rule.categoryKey, 'keyword');
      }
    }
    final spending = d != Direction.incoming && d != Direction.selfTransfer;
    final byRemark = spending && r.note != null
        ? KeywordLayer.match(r.note!)
        : null;
    if (byRemark != null && !byRemark.weakOnly) {
      return CategoryPick(
        byRemark.categoryKey,
        'remark',
        ambiguous: byRemark.ambiguous,
      );
    }
    final byName = spending && names.isNotEmpty
        ? KeywordLayer.match(names.join(' | '))
        : null;
    if (byName != null && !byName.weakOnly) {
      return CategoryPick(
        byName.categoryKey,
        'name_keyword',
        ambiguous: byName.ambiguous,
      );
    }
    for (final e in _seed) {
      if (names.any((t) => containsWord(t, e.key))) {
        return CategoryPick(e.value, 'seed');
      }
    }
    final weak = byRemark ?? byName;
    if (weak != null) {
      return CategoryPick(weak.categoryKey, 'weak_keyword', ambiguous: true);
    }
    if (d == Direction.selfTransfer) {
      return const CategoryPick('between_accounts', 'default');
    }
    if (d == Direction.incoming && !r.isRefund) {
      return const CategoryPick('other_income', 'default');
    }
    return const CategoryPick('uncategorised', 'none');
  }
}
