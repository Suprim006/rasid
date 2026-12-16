/// Built-in words, English, Roman Nepali and Devanagari, that say what a payment was for.
/// Used on the remarks text and on the merchant name, below the owner's own rules.
class KeywordHit {
  const KeywordHit(
    this.categoryKey, {
    required this.ambiguous,
    required this.weakOnly,
  });
  final String categoryKey;

  /// Only words that often mean something else matched; the categoriser tries the seed first.
  final bool weakOnly;

  /// A word with more than one meaning, or words from different categories in one text:
  /// the category is only a suggestion and the bill is flagged for a look.
  final bool ambiguous;
}

class _Entry {
  _Entry(this.categoryKey, String word, {required this.weak})
    : pattern = _compile(word);
  final String categoryKey;
  final bool weak;
  final RegExp pattern;

  /// Spaces and hyphens in a phrase match any run of them; Devanagari words also take the
  /// common endings (plural, `को`, `मा`).
  static RegExp _compile(String word) {
    final body = word
        .split(RegExp(r'\s+'))
        .map(RegExp.escape)
        .join(r'[\s\-_]+');
    final devanagari = RegExp(r'[\u0900-\u097F]').hasMatch(word);
    final ending = devanagari ? '(?:हरू|हरु|को|का|की|मा|ले|लाई)?' : '';
    return RegExp(
      '(?<![\\p{L}\\p{M}\\p{N}])$body$ending(?![\\p{L}\\p{M}\\p{N}])',
      unicode: true,
    );
  }
}

// `hotel` is deliberately absent: a hotel is dining only with a food word beside it, and the
// food word matches by itself. `bar` is absent too: only `bar and grill` is dining.
const _dining = [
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
  'chaumin',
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
  'restro',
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
  'खाजा',
  'खाना',
  'नास्ता',
  'मोमो',
  'चिया',
  'भात',
  'दालभात',
  'चाउमिन',
  'थुक्पा',
  'सेकुवा',
  'समोसा',
  'पिज्जा',
  'बर्गर',
  'कफी',
  'क्याफे',
  'रेस्टुरेन्ट',
  'मिठाई',
  'बेकरी',
  'केक',
  'लस्सी',
  'जुस',
  'पानीपुरी',
  'चटामरी',
  'टिफिन',
];
const _diningWeak = ['bhat', 'kitchen', 'grill'];
const _groceries = [
  'tarkari',
  'sabji',
  'sabzi',
  'fruit',
  'fruits',
  'vegetable',
  'vegetables',
  'kirana',
  'grocery',
  'groceries',
  'supermarket',
  'milk',
  'dudh',
  'तरकारी',
  'सब्जी',
  'फलफूल',
  'किराना',
  'दूध',
];
const _groceriesWeak = ['pasal', 'mart', 'पसल'];
const _transport = [
  'taxi',
  'pathao',
  'indrive',
  'tootle',
  'bus',
  'microbus',
  'micro bus',
  'tempo',
  'yatayat',
  'parking',
  'ट्याक्सी',
  'बस',
  'यातायात',
];
const _transportWeak = ['micro'];
const _fuel = ['fuel', 'petrol', 'diesel', 'पेट्रोल', 'डिजल', 'इन्धन'];
const _phone = [
  'recharge',
  'topup',
  'top up',
  'data pack',
  'datapack',
  'internet',
  'wifi',
  'broadband',
  'prepaid',
  'postpaid',
  'रिचार्ज',
  'इन्टरनेट',
];
const _electricity = ['electricity', 'bijuli', 'बिजुली'];
const _health = [
  'pharmacy',
  'medical',
  'clinic',
  'hospital',
  'medicine',
  'medicines',
  'dentist',
  'dental',
  'aushadhi',
  'फार्मेसी',
  'क्लिनिक',
  'अस्पताल',
  'औषधि',
];
const _rent = [
  'rent',
  'house rent',
  'room rent',
  'flat rent',
  'कोठा भाडा',
  'घर भाडा',
];
const _education = [
  'tuition',
  'tution',
  'school',
  'college',
  'campus',
  'exam',
  'admission',
  'university',
  'coaching',
  'स्कूल',
  'कलेज',
  'ट्युसन',
  'परीक्षा',
];
const _personalCare = [
  'barber',
  'barbershop',
  'barber shop',
  'salon',
  'haircut',
  'parlour',
  'parlor',
];
const _entertainment = ['cinema', 'movie', 'netflix', 'qfx'];
const _religious = ['donation', 'dakshina', 'puja'];

final List<_Entry> _entries = [
  for (final (key, strong, weak) in const [
    ('dining', _dining, _diningWeak),
    ('groceries', _groceries, _groceriesWeak),
    ('transport', _transport, _transportWeak),
    ('fuel', _fuel, <String>[]),
    ('phone_internet', _phone, <String>[]),
    ('electricity', _electricity, <String>[]),
    ('health', _health, <String>[]),
    ('rent', _rent, <String>[]),
    ('education', _education, <String>[]),
    ('personal_care', _personalCare, <String>[]),
    ('entertainment', _entertainment, <String>[]),
    ('religious_donations', _religious, <String>[]),
  ]) ...[
    for (final w in strong) _Entry(key, w, weak: false),
    for (final w in weak) _Entry(key, w, weak: true),
  ],
];

class KeywordLayer {
  /// The category a text points to, or null. Each category scores its matched words; the
  /// highest wins, ties go to the earlier family. Ambiguous when only weak words matched or
  /// when more than one category has a strong word.
  static KeywordHit? match(String text) {
    final t = text.toLowerCase().replaceAll('&', ' and ');
    final strong = <String, int>{};
    final weak = <String, int>{};
    for (final e in _entries) {
      if (!e.pattern.hasMatch(t)) continue;
      final into = e.weak ? weak : strong;
      into[e.categoryKey] = (into[e.categoryKey] ?? 0) + 1;
    }
    if (strong.isEmpty && weak.isEmpty) return null;
    // Weak words only count when nothing stronger matched.
    final pool = strong.isNotEmpty ? strong : weak;
    var best = pool.keys.first;
    for (final k in pool.keys) {
      if (pool[k]! > pool[best]!) best = k;
    }
    return KeywordHit(
      best,
      ambiguous: strong.isEmpty || strong.length > 1,
      weakOnly: strong.isEmpty,
    );
  }
}
