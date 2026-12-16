import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/keyword_layer.dart';

String? key(String text) => KeywordLayer.match(text)?.categoryKey;

void main() {
  void family(String category, List<String> words) {
    test('family $category: ${words.length} words', () {
      for (final w in words) {
        expect(key(w), category, reason: w);
        expect(key('  ${w.toUpperCase()}  '), category, reason: 'upper $w');
        expect(key('paid for $w today'), category, reason: 'in a sentence: $w');
        expect(key('x${w}y'), isNull, reason: 'no word boundary: $w');
      }
    });
  }

  family('dining', [
    'khaja',
    'khana',
    'nasta',
    'tiffin',
    'lunch',
    'dinner',
    'breakfast',
    'food',
    'foods',
    'snack',
    'snacks',
    'momo',
    'momos',
    'chowmein',
    'chow mein',
    'thukpa',
    'sekuwa',
    'choila',
    'thakali',
    'dal bhat',
    'dalbhat',
    'samosa',
    'sel roti',
    'chatamari',
    'pani puri',
    'panipuri',
    'puchka',
    'chaat',
    'pizza',
    'burger',
    'sandwich',
    'fries',
    'noodles',
    'pasta',
    'biryani',
    'fried rice',
    'bakery',
    'cake',
    'pastry',
    'bread',
    'sweets',
    'mithai',
    'jalebi',
    'lassi',
    'juice',
    'chiya',
    'tea',
    'coffee',
    'cafe',
    'kafe',
    'restaurant',
    'resto',
    'bistro',
    'dine',
    'dining',
    'canteen',
    'bhojanalaya',
    'bbq',
    'baking',
    'bar and grill',
    'ice cream',
    'kulfi',
    'dhaba',
    'sizzler',
  ]);

  family('groceries', [
    'tarkari',
    'sabji',
    'sabzi',
    'fruits',
    'kirana',
    'grocery',
    'vegetables',
    'supermarket',
    'milk',
  ]);
  family('transport', [
    'taxi',
    'pathao',
    'indrive',
    'bus',
    'microbus',
    'micro bus',
    'tempo',
    'parking',
  ]);
  family('fuel', ['petrol', 'diesel', 'fuel']);
  family('phone_internet', [
    'recharge',
    'topup',
    'top up',
    'data pack',
    'internet',
    'wifi',
  ]);
  family('electricity', ['electricity', 'bijuli']);
  family('health', [
    'pharmacy',
    'medical',
    'clinic',
    'hospital',
    'medicine',
    'dentist',
  ]);
  family('rent', ['rent', 'room rent', 'house rent']);
  family('education', ['tuition', 'school', 'college', 'campus', 'exam']);

  test('Devanagari words, with common endings', () {
    const dining = [
      'खाजा',
      'खाना',
      'नास्ता',
      'मोमो',
      'चिया',
      'भात',
      'दालभात',
      'चाउमिन',
      'समोसा',
      'पिज्जा',
      'बर्गर',
      'कफी',
      'मिठाई',
      'बेकरी',
      'केक',
    ];
    for (final w in dining) {
      expect(key(w), 'dining', reason: w);
      expect(key('आज $w किनेँ'), 'dining', reason: 'sentence $w');
    }
    expect(key('मोमोहरू'), 'dining');
    expect(key('खानाको पैसा'), 'dining');
    expect(key('तरकारी'), 'groceries');
    expect(key('पेट्रोल'), 'fuel');
    expect(key('रिचार्ज'), 'phone_internet');
    expect(key('अस्पताल'), 'health');
    expect(key('खानाघर'), isNull, reason: 'no boundary inside a longer word');
  });

  test('word boundaries and false positives', () {
    expect(key('barbershop'), isNot('dining'));
    expect(key('Barbershop Thamel'), 'personal_care');
    expect(key('bar'), isNull);
    expect(key('Bar & Grill'), 'dining');
    expect(key('bar and grill'), 'dining');
    expect(key('hotel booking'), isNull);
    expect(key('Hotel Ocean View'), isNull);
    expect(key('hotel momo centre'), 'dining');
    expect(key('Foodmandu'), isNull, reason: 'the seed covers Foodmandu');
    expect(key('food mandu'), 'dining');
    expect(key('breadwinner'), isNull);
    expect(key('Teacher training'), isNull);
    expect(key('rental car'), isNull);
    expect(key('MOMO-house'), 'dining');
    expect(key('chow  mein'), 'dining');
    expect(key('chow-mein'), 'dining');
    expect(key('1 plate momo'), 'dining');
    expect(key(''), isNull);
    expect(key('   '), isNull);
  });

  test('a word that can mean two things is suggested but flagged', () {
    for (final w in [
      'micro',
      'Micro Finance',
      'pasal',
      'Ram Bhat',
      'kitchen',
      'grill',
    ]) {
      final hit = KeywordLayer.match(w);
      expect(hit, isNotNull, reason: w);
      expect(hit!.ambiguous, isTrue, reason: w);
    }
    expect(KeywordLayer.match('momo')!.ambiguous, isFalse);
    expect(KeywordLayer.match('bhat khana')!.ambiguous, isFalse);
  });

  test('two categories in one text: the more specific wins, flagged', () {
    final hit = KeywordLayer.match('petrol and momo')!;
    expect(hit.ambiguous, isTrue);
    expect(['fuel', 'dining'], contains(hit.categoryKey));
    final two = KeywordLayer.match('momo chiya petrol')!;
    expect([two.categoryKey, two.ambiguous], ['dining', true]);
    final same = KeywordLayer.match('momo and chiya')!;
    expect([same.categoryKey, same.ambiguous], ['dining', false]);
  });
}
