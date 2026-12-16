/// Whole-word, case-insensitive match (so `nea` does not match `neat`). A word edge is any
/// character that is not a letter, mark or digit of any script, so Devanagari works too.
bool containsWord(String text, String keyword) => RegExp(
  '(?<![\\p{L}\\p{M}\\p{N}])${RegExp.escape(keyword.toLowerCase())}(?![\\p{L}\\p{M}\\p{N}])',
  unicode: true,
).hasMatch(text.toLowerCase());
