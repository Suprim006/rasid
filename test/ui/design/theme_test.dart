import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/ui/design/colors.dart';
import 'package:rasid/ui/theme.dart';

void main() {
  Color c(int v) => Color(0xFF000000 | v);

  test('light scheme carries the b3 tokens', () {
    final t = rasidTheme(Brightness.light);
    final s = t.colorScheme, x = t.extension<RasidColors>()!;
    expect(s.surface, c(0xF6F4EE));
    expect(s.surfaceContainerLow, c(0xFFFFFF));
    expect(s.surfaceContainerHighest, c(0xEEEBE3));
    expect(s.onSurface, c(0x16201C));
    expect(s.onSurfaceVariant, c(0x56625C));
    expect(s.outlineVariant, c(0xE3DFD5));
    expect(s.outline, c(0x8C948F));
    expect(s.primary, c(0x0B5F52));
    expect(s.onPrimary, c(0xFFFFFF));
    expect(s.primaryContainer, c(0xD3EEE6));
    expect(s.onPrimaryContainer, c(0x0B5F52));
    expect(s.error, c(0xB3261E));
    expect(x.hero, c(0x0B5F52));
    expect(x.accent, c(0xF2B84B));
    expect(x.income, c(0x12744A));
    expect(x.warning, c(0x8A5A00));
    expect(x.warningContainer, c(0xFDF1D8));
    expect(x.info, c(0x1F5FA8));
    expect(x.chart, hasLength(12));
    expect(x.chart.first, c(0x1F5FA8));
    expect(x.chart[10], c(0x5E6B78));
    expect(x.heat, hasLength(5));
  });

  test('dark scheme carries the b3 tokens', () {
    final t = rasidTheme(Brightness.dark);
    final s = t.colorScheme, x = t.extension<RasidColors>()!;
    expect(s.surface, c(0x0F1412));
    expect(s.surfaceContainerLow, c(0x1A201D));
    expect(s.surfaceContainerHighest, c(0x242B28));
    expect(s.onSurface, c(0xE6ECE8));
    expect(s.onSurfaceVariant, c(0x9DAAA3));
    expect(s.outlineVariant, c(0x2C3430));
    expect(s.outline, c(0x6B7671));
    expect(s.primary, c(0x5FD1B8));
    expect(s.onPrimary, c(0x00382F));
    expect(s.primaryContainer, c(0x0E4A41));
    expect(s.onPrimaryContainer, c(0xE6F7F2));
    expect(s.error, c(0xFF8A80));
    expect(x.hero, c(0x0E4A41));
    expect(x.income, c(0x5FD08F));
    expect(x.warning, c(0xF2B84B));
    expect(x.warningContainer, c(0x3A2E14));
    expect(x.info, c(0x7DB1F2));
    expect(x.chart.first, c(0x7DB1F2));
    expect(x.heat.last, c(0x5FD1B8));
  });

  test('component themes follow b8', () {
    final t = rasidTheme(Brightness.light);
    expect(t.materialTapTargetSize, MaterialTapTargetSize.padded);
    expect(t.navigationBarTheme.height, 72);
    expect(t.cardTheme.elevation, 0);
    expect(
      t.filledButtonTheme.style!.minimumSize!.resolve({}),
      const Size(64, 52),
    );
    expect(t.appBarTheme.scrolledUnderElevation, 0);
    expect(t.textTheme.bodyLarge!.fontFamily, 'Manrope');
  });

  test('extension lerps between light and dark', () {
    final mid = RasidColors.light.lerp(RasidColors.dark, 0.5);
    expect(
      mid.hero,
      Color.lerp(RasidColors.light.hero, RasidColors.dark.hero, 0.5),
    );
  });
}
