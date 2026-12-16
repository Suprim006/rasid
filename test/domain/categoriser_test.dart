import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/categoriser.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/keyword.dart';
import 'package:rasid/domain/models.dart';

import '../support/records.dart';

void main() {
  final seed = parseSeed(File('assets/merchant_seed.json').readAsStringSync());
  final categories = parseCategories(
    File('assets/categories.json').readAsStringSync(),
  );
  const nea = 'Nepal Electricity Authority';

  Categoriser cat([List<Rule> rules = const []]) =>
      Categoriser(rules: rules, seed: seed);
  ParsedRecord retail(String merchant, {bool refund = false}) => rec(
    source: SourceType.retailReceipt,
    merchant: Field(merchant, 0.95, 'm'),
    refund: refund,
  );

  test('assets: every seed value is a real category, every key unique, one colour per index 0-11', () {
    final keys = categories.map((c) => c.key).toList();
    expect(keys.toSet().length, keys.length);
    for (final v in seed.values) {
      expect(keys, contains(v));
    }
    expect(categories.length, 24);
    expect(categories.where((c) => c.kind == CategoryKind.income).length, 2);
    expect(
      categories.singleWhere((c) => c.key == 'uncategorised').colorIndex,
      11,
    );
    expect(
      categories.every((c) => c.colorIndex >= 0 && c.colorIndex <= 11),
      isTrue,
    );
    expect(
      categories.map((c) => c.sortOrder).toList(),
      List.generate(categories.length, (i) => i),
    );
  });

  test('precedence 1: a counterparty rule beats everything', () {
    final c = cat([
      const Rule(RuleKind.counterparty, '7', 'shopping'),
      const Rule(RuleKind.keyword, 'bhatbhateni', 'dining'),
    ]);
    final p = c.categorise(
      retail('Bhatbhateni'),
      Direction.outgoing,
      counterpartyId: 7,
      counterpartyName: 'Bhatbhateni',
    );
    expect([p.categoryKey, p.source], ['shopping', 'rule']);
  });

  test('precedence 2: a keyword rule beats the seed', () {
    final c = cat([const Rule(RuleKind.keyword, 'bhatbhateni', 'dining')]);
    final p = c.categorise(
      retail('Bhatbhateni Outlet'),
      Direction.outgoing,
      counterpartyId: 3,
      counterpartyName: 'Bhatbhateni Outlet',
    );
    expect([p.categoryKey, p.source], ['dining', 'keyword']);
  });

  test('precedence 3: seed on the counterparty or merchant name', () {
    final p = cat().categorise(
      retail('Foodmandu Kitchen'),
      Direction.outgoing,
      counterpartyName: 'Foodmandu Kitchen',
    );
    expect([p.categoryKey, p.source], ['dining', 'seed']);
    final byMerchantOnly = cat().categorise(retail(nea), Direction.outgoing);
    expect(byMerchantOnly.categoryKey, 'electricity');
  });

  test('precedence 4: source defaults', () {
    final self = cat().categorise(
      rec(),
      Direction.selfTransfer,
      counterpartyName: 'My wallet',
    );
    expect([self.categoryKey, self.source], ['between_accounts', 'default']);
    final income = cat().categorise(
      rec(),
      Direction.incoming,
      counterpartyName: 'Sita Gurung',
    );
    expect([income.categoryKey, income.source], ['other_income', 'default']);
  });

  test('a refund is not income', () {
    final p = cat().categorise(
      rec(refund: true),
      Direction.incoming,
      counterpartyName: 'Demo Cafe',
    );
    expect([p.categoryKey, p.source], ['uncategorised', 'none']);
    final seeded = cat().categorise(
      retail('Foodmandu', refund: true),
      Direction.incoming,
      counterpartyName: 'Foodmandu',
    );
    expect(seeded.categoryKey, 'dining');
  });

  test('precedence 5: uncategorised, which is not an error', () {
    final p = cat().categorise(
      rec(),
      Direction.outgoing,
      counterpartyName: 'Sita Gurung',
    );
    expect([p.categoryKey, p.source], ['uncategorised', 'none']);
  });

  test('a rule for another counterparty does not apply', () {
    final p = cat([const Rule(RuleKind.counterparty, '7', 'shopping')])
        .categorise(
          rec(),
          Direction.outgoing,
          counterpartyId: 8,
          counterpartyName: 'x',
        );
    expect(p.categoryKey, 'uncategorised');
  });

  test('keywords match whole words only; the longest keyword wins', () {
    expect(containsWord('Neat Tailors', 'nea'), isFalse);
    expect(containsWord('NEA Online Payment', 'nea'), isTrue);
    expect(
      cat()
          .categorise(
            retail('Neat Tailors'),
            Direction.outgoing,
            counterpartyName: 'Neat Tailors',
          )
          .categoryKey,
      'uncategorised',
    );
    final p = cat().categorise(
      retail('Nepal Telecom Insurance'),
      Direction.outgoing,
      counterpartyName: 'Nepal Telecom Insurance',
    );
    expect(p.categoryKey, 'phone_internet');
  });

  test('keyword rules also look at the note', () {
    final r = rec(source: SourceType.manual);
    final withNote = ParsedRecord(
      sourceType: r.sourceType,
      parserId: 't',
      parserVersion: 1,
      dateSource: DateSource.user,
      note: 'monthly rent flat',
    );
    final p = cat([const Rule(RuleKind.keyword, 'rent', 'rent')])
        .categorise(withNote, Direction.outgoing);
    expect([p.categoryKey, p.source], ['rent', 'keyword']);
  });
}
