import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/categoriser.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';

import '../support/records.dart';

/// Precedence: owner rules > remarks keywords > merchant-name keywords > seed > source
/// heuristics > unclassified.
void main() {
  final seed = parseSeed(File('assets/merchant_seed.json').readAsStringSync());
  Categoriser cat([List<Rule> rules = const []]) =>
      Categoriser(rules: rules, seed: seed);

  ParsedRecord bill({String? merchant, String? note, bool refund = false}) =>
      rec(
        merchant: merchant == null ? null : Field(merchant, 0.9, 'm'),
        note: note,
        refund: refund,
      );

  CategoryPick pick(
    ParsedRecord r, {
    Direction d = Direction.outgoing,
    List<Rule> rules = const [],
    int? cpId,
    String? cpName,
  }) => cat(rules).categorise(
    r,
    d,
    counterpartyId: cpId,
    counterpartyName: cpName ?? r.merchantName?.value,
  );

  test('the owner remark "bakery" and the merchant name classify as Dining & snacks', () {
    final p = pick(bill(merchant: 'Demo Bakery House', note: 'bakery'));
    expect([p.categoryKey, p.source, p.ambiguous], ['dining', 'remark', false]);
    expect(pick(bill(merchant: 'Demo Bakery House')).categoryKey, 'dining');
    expect(pick(bill(merchant: 'Demo Bakery House')).source, 'name_keyword');
  });

  test('food remarks win with any merchant: khaja, momo, food, chiya', () {
    for (final w in ['khaja', 'momo', 'food', 'chiya', 'Khaja', 'MOMO']) {
      final p = pick(bill(merchant: 'Ram Shrestha', note: w));
      expect([p.categoryKey, p.source], ['dining', 'remark'], reason: w);
    }
  });

  test('a non-food remark is not dining', () {
    final p = pick(bill(merchant: 'Demo Bakery House', note: 'rent'));
    expect([p.categoryKey, p.source], ['rent', 'remark']);
  });

  test('1 owner counterparty rule beats a remarks keyword', () {
    final p = pick(
      bill(merchant: 'Demo Bakery House', note: 'bakery'),
      rules: const [Rule(RuleKind.counterparty, '7', 'gifts_festivals')],
      cpId: 7,
    );
    expect([p.categoryKey, p.source], ['gifts_festivals', 'rule']);
  });

  test('1b an owner keyword rule beats the built-in remarks keywords', () {
    final p = pick(
      bill(merchant: 'Demo Bakery House', note: 'bakery'),
      rules: const [Rule(RuleKind.keyword, 'bakery', 'gifts_festivals')],
    );
    expect([p.categoryKey, p.source], ['gifts_festivals', 'keyword']);
  });

  test('2 remarks keywords beat merchant-name keywords', () {
    final p = pick(bill(merchant: 'Demo Cafe', note: 'petrol'));
    expect([p.categoryKey, p.source], ['fuel', 'remark']);
  });

  test('3 merchant-name keywords beat the seed dictionary', () {
    expect(seed['bhatbhateni'], 'groceries');
    final p = pick(bill(merchant: 'Bhatbhateni Bakery'));
    expect([p.categoryKey, p.source], ['dining', 'name_keyword']);
  });

  test('4 the seed beats source heuristics', () {
    final p = pick(bill(merchant: 'Nepal Telecom'), d: Direction.incoming);
    expect([p.categoryKey, p.source], ['phone_internet', 'seed']);
  });

  test('5 source heuristics, then unclassified', () {
    expect(
      pick(bill(merchant: 'Ram Shrestha'), d: Direction.incoming).categoryKey,
      'other_income',
    );
    expect(
      pick(
        bill(merchant: 'Ram Shrestha'),
        d: Direction.selfTransfer,
      ).categoryKey,
      'between_accounts',
    );
    final p = pick(bill(merchant: 'Ram Shrestha', note: 'thanks'));
    expect([p.categoryKey, p.source], ['uncategorised', 'none']);
  });

  test('keywords never turn money coming in into an expense category', () {
    final p = pick(
      bill(merchant: 'Ram Shrestha', note: 'momo money'),
      d: Direction.incoming,
    );
    expect(p.categoryKey, 'other_income');
  });

  test(
    'an ambiguous word is suggested and flagged, below a confident seed',
    () {
      final weak = pick(bill(merchant: 'Ram Shrestha', note: 'micro'));
      expect([weak.categoryKey, weak.ambiguous], ['transport', true]);
      final seeded = pick(bill(merchant: 'Big Mart'));
      expect(
        [seeded.categoryKey, seeded.source, seeded.ambiguous],
        ['groceries', 'seed', false],
      );
      final clash = pick(bill(merchant: 'Ram', note: 'petrol momo'));
      expect(clash.ambiguous, isTrue);
    },
  );

  test('hotel alone is not dining; hotel with a food word is', () {
    expect(
      pick(bill(merchant: 'Hotel Ocean', note: 'booking')).categoryKey,
      'uncategorised',
    );
    expect(
      pick(bill(merchant: 'Hotel Ocean', note: 'momo')).categoryKey,
      'dining',
    );
  });

  test('barbershop is not a bar', () {
    expect(
      pick(bill(merchant: 'Demo Barbershop')).categoryKey,
      isNot('dining'),
    );
  });
}
