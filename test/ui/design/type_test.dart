import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/ui/design/type.dart';

void main() {
  final t = RasidText.theme();
  final slots = {
    'displayLarge': t.displayLarge!,
    'displayMedium': t.displayMedium!,
    'displaySmall': t.displaySmall!,
    'headlineLarge': t.headlineLarge!,
    'headlineMedium': t.headlineMedium!,
    'headlineSmall': t.headlineSmall!,
    'titleLarge': t.titleLarge!,
    'titleMedium': t.titleMedium!,
    'titleSmall': t.titleSmall!,
    'bodyLarge': t.bodyLarge!,
    'bodyMedium': t.bodyMedium!,
    'bodySmall': t.bodySmall!,
    'labelLarge': t.labelLarge!,
    'labelMedium': t.labelMedium!,
    'labelSmall': t.labelSmall!,
  };

  test('every slot is Manrope with the bundled Devanagari fallback', () {
    for (final e in slots.entries) {
      expect(e.value.fontFamily, 'Manrope', reason: e.key);
      expect(e.value.fontFamilyFallback, ['NotoSansDevanagari'], reason: e.key);
    }
    for (final s in [
      RasidText.heroPrefix,
      RasidText.amountRow,
      RasidText.amountSmall,
    ]) {
      expect(s.fontFamily, 'Manrope');
      expect(s.fontFamilyFallback, ['NotoSansDevanagari']);
    }
  });

  test('sizes, weights and line heights follow the b2 table', () {
    const table = {
      'displayLarge': (44.0, 800.0, 1.05),
      'displaySmall': (32.0, 700.0, 1.1),
      'headlineMedium': (26.0, 700.0, 1.2),
      'titleLarge': (20.0, 700.0, 1.25),
      'titleMedium': (17.0, 700.0, 1.3),
      'titleSmall': (15.0, 600.0, 1.3),
      'bodyLarge': (16.0, 500.0, 1.5),
      'bodyMedium': (14.0, 500.0, 1.45),
      'bodySmall': (13.0, 500.0, 1.4),
      'labelLarge': (15.0, 700.0, 1.2),
      'labelMedium': (13.0, 700.0, 1.2),
      'labelSmall': (12.0, 600.0, 1.2),
    };
    for (final e in table.entries) {
      final s = slots[e.key]!;
      expect(s.fontSize, e.value.$1, reason: e.key);
      expect(s.height, e.value.$3, reason: e.key);
      expect(s.fontVariations!.single, FontVariation('wght', e.value.$2));
    }
    expect(RasidText.heroPrefix.fontSize, 22);
    expect(RasidText.amountRow.fontSize, 16);
    expect(RasidText.amountSmall.fontSize, 14);
  });

  test('nothing is smaller than 12 sp', () {
    for (final e in slots.entries) {
      expect(e.value.fontSize, greaterThanOrEqualTo(12), reason: e.key);
    }
  });

  test('amount styles use tabular figures; prose does not', () {
    const tnum = FontFeature.tabularFigures();
    for (final s in [
      t.displayLarge!,
      t.displaySmall!,
      t.labelSmall!,
      RasidText.amountRow,
      RasidText.amountSmall,
    ]) {
      expect(s.fontFeatures, contains(tnum));
    }
    expect(t.bodyLarge!.fontFeatures, isNull);
  });

  test('rs keeps the static weight next to the variable axis', () {
    final s = rs(16, 800);
    expect(s.fontWeight, FontWeight.w800);
    expect(s.fontVariations, [const FontVariation('wght', 800)]);
    expect(rs(16, 450).fontWeight, FontWeight.w500);
  });
}
