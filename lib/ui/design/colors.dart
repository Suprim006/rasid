import 'package:flutter/material.dart';

/// Colours that Material's [ColorScheme] has no slot for (DESIGN_SPEC b3, b4). Read with
/// `Theme.of(context).extension<RasidColors>()!`, or the shorthand `context.rasid`.
@immutable
class RasidColors extends ThemeExtension<RasidColors> {
  const RasidColors({
    required this.hero,
    required this.onHero,
    required this.onHeroMuted,
    required this.accent,
    required this.income,
    required this.warning,
    required this.warningContainer,
    required this.info,
    required this.chart,
    required this.heat,
  });

  final Color hero, onHero, onHeroMuted;
  final Color accent, income, warning, warningContainer, info;

  /// 12 categorical slots; slot 11 (index 10) is "Other" / "Uncategorised".
  final List<Color> chart;

  /// 5-step sequential ramp for the calendar heatmap; step 0 = no spend.
  final List<Color> heat;

  static const light = RasidColors(
    hero: Color(0xFF0B5F52),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFCFEDE4),
    accent: Color(0xFFF2B84B),
    income: Color(0xFF12744A),
    warning: Color(0xFF8A5A00),
    warningContainer: Color(0xFFFDF1D8),
    info: Color(0xFF1F5FA8),
    chart: [
      Color(0xFF1F5FA8),
      Color(0xFFD2561A),
      Color(0xFF0E8A66),
      Color(0xFF9C7400),
      Color(0xFFB8407F),
      Color(0xFF5A57C9),
      Color(0xFF7A5A3C),
      Color(0xFF00859B),
      Color(0xFF6C8F1F),
      Color(0xFF8F2D2D),
      Color(0xFF5E6B78),
      Color(0xFF2B2F36),
    ],
    heat: [
      Color(0xFFEEEBE3),
      Color(0xFFCDE7DE),
      Color(0xFF8FCBB9),
      Color(0xFF3F9A85),
      Color(0xFF0B5F52),
    ],
  );

  static const dark = RasidColors(
    hero: Color(0xFF0E4A41),
    onHero: Color(0xFFE6F7F2),
    onHeroMuted: Color(0xFF9FE3D2),
    accent: Color(0xFFF2B84B),
    income: Color(0xFF5FD08F),
    warning: Color(0xFFF2B84B),
    warningContainer: Color(0xFF3A2E14),
    info: Color(0xFF7DB1F2),
    chart: [
      Color(0xFF7DB1F2),
      Color(0xFFF28B5A),
      Color(0xFF4FD1A5),
      Color(0xFFE3B341),
      Color(0xFFF08BBE),
      Color(0xFFA5A3FF),
      Color(0xFFC9A27E),
      Color(0xFF4DD0E1),
      Color(0xFFB9CC4A),
      Color(0xFFF27C86),
      Color(0xFFA9B6C3),
      Color(0xFFD7DCE0),
    ],
    heat: [
      Color(0xFF242B28),
      Color(0xFF1E3F38),
      Color(0xFF24695B),
      Color(0xFF3E9F88),
      Color(0xFF5FD1B8),
    ],
  );

  @override
  RasidColors copyWith() => this;

  @override
  RasidColors lerp(RasidColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> l(List<Color> a, List<Color> b) => [
      for (var i = 0; i < a.length; i++) c(a[i], b[i]),
    ];
    return RasidColors(
      hero: c(hero, other.hero),
      onHero: c(onHero, other.onHero),
      onHeroMuted: c(onHeroMuted, other.onHeroMuted),
      accent: c(accent, other.accent),
      income: c(income, other.income),
      warning: c(warning, other.warning),
      warningContainer: c(warningContainer, other.warningContainer),
      info: c(info, other.info),
      chart: l(chart, other.chart),
      heat: l(heat, other.heat),
    );
  }
}

extension RasidColorsContext on BuildContext {
  RasidColors get rasid => Theme.of(this).extension<RasidColors>()!;
}
