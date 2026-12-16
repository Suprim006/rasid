import 'package:flutter/material.dart';

FontWeight _nearest(double weight) =>
    FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)];

/// The one way to make a text style: Manrope with the bundled Devanagari fallback. The static
/// [FontWeight] keeps bold-text accessibility working; the `wght` variation draws the exact weight.
TextStyle rs(
  double size,
  double weight, {
  double height = 1.4,
  double tracking = 0,
  bool numbers = false,
  Color? color,
}) => TextStyle(
  fontFamily: 'Manrope',
  fontFamilyFallback: const ['NotoSansDevanagari'],
  fontSize: size,
  height: height,
  letterSpacing: tracking,
  color: color,
  fontWeight: _nearest(weight),
  fontVariations: [FontVariation('wght', weight)],
  fontFeatures: numbers ? const [FontFeature.tabularFigures()] : null,
);

/// The type scale of DESIGN_SPEC b2.
abstract final class RasidText {
  static final heroPrefix = rs(22, 600, height: 1);
  static final amountRow = rs(16, 700, height: 1.3, numbers: true);
  static final amountSmall = rs(14, 600, height: 1.3, numbers: true);

  static TextTheme theme() => TextTheme(
    displayLarge: rs(44, 800, height: 1.05, tracking: -1, numbers: true),
    displayMedium: rs(36, 700, height: 1.1, tracking: -0.6, numbers: true),
    displaySmall: rs(32, 700, height: 1.1, tracking: -0.5, numbers: true),
    headlineLarge: rs(30, 700, height: 1.2, tracking: -0.4),
    headlineMedium: rs(26, 700, height: 1.2, tracking: -0.3),
    headlineSmall: rs(22, 700, height: 1.25, tracking: -0.2),
    titleLarge: rs(20, 700, height: 1.25, tracking: -0.2),
    titleMedium: rs(17, 700, height: 1.3),
    titleSmall: rs(15, 600, height: 1.3),
    bodyLarge: rs(16, 500, height: 1.5),
    bodyMedium: rs(14, 500, height: 1.45),
    bodySmall: rs(13, 500, height: 1.4, tracking: 0.1),
    labelLarge: rs(15, 700, height: 1.2, tracking: 0.1),
    labelMedium: rs(13, 700, height: 1.2, tracking: 0.2),
    labelSmall: rs(12, 600, height: 1.2, tracking: 0.3, numbers: true),
  );
}
