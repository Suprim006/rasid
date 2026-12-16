import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/ui/design/chart_colors.dart';
import 'package:rasid/ui/design/format.dart';

void main() {
  // 24 categories on 12 colour indexes, two per index (as in assets/categories.json).
  final index = {for (var i = 0; i < 24; i++) 'cat$i': i % 12};
  final keys = [for (var i = 0; i < 24; i++) 'cat$i'];

  test('24 categories: every chart of up to 7 + Other has distinct slots', () {
    for (var start = 0; start < 24; start++) {
      final visible = [for (var i = 0; i < 7; i++) 'cat${(start + i) % 24}'];
      final out = chartColors(
        [...visible, 'Other'],
        index,
        otherKeys: {'Other'},
      );
      expect(out['Other'], otherSlot);
      final real = visible.map((k) => out[k]!).toList();
      expect(real.toSet(), hasLength(7), reason: 'start $start: $real');
      expect(real, isNot(contains(otherSlot)));
    }
  });

  test('a collision takes the first free slot of the fallback order', () {
    final out = chartColors(['cat0', 'cat12', 'cat13'], index);
    expect(out['cat0'], 0);
    expect(out['cat12'], 2); // slot 0 taken -> first free of 0,2,5,...
    expect(out['cat13'], 1); // own slot 1 is free
  });

  test('a category on the Other slot and unknown keys never take it', () {
    final out = chartColors(['cat10', 'mystery'], index);
    expect(out['cat10'], isNot(otherSlot));
    expect(out['mystery'], isNot(otherSlot));
    expect(out['cat10'], isNot(out['mystery']));
  });

  test('deterministic', () {
    expect(
      chartColors(keys.take(7).toList(), index),
      chartColors(keys.take(7).toList(), index),
    );
  });

  test('plural and money', () {
    expect(plural(1, 'bill'), '1 bill');
    expect(plural(0, 'bill'), '0 bills');
    expect(plural(3, 'bill'), '3 bills');
    expect(plural(2, 'shop', many: 'shops'), '2 shops');
    expect(Money.format(565120), 'Rs 5,651');
    expect(Money.format(565150), 'Rs 5,652');
    expect(Money.format(15000000), 'Rs 1,50,000');
    expect(Money.format(-250), '-Rs 3');
    expect(Money.format(565120, exact: true), 'Rs 5,651.20');
    expect(Money.compact(15000000), '1.5L');
  });
}
