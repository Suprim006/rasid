import 'package:flutter/material.dart';

import 'design/colors.dart';
import 'design/tokens.dart';
import 'design/type.dart';

export 'design/tokens.dart';

const _seed = Color(0xFF0B5F52);

ColorScheme _scheme(Brightness b) {
  final dark = b == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: b,
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  );
  final card = dark ? const Color(0xFF1A201D) : const Color(0xFFFFFFFF);
  return base.copyWith(
    surface: dark ? const Color(0xFF0F1412) : const Color(0xFFF6F4EE),
    surfaceContainerLowest: card,
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: card,
    surfaceContainerHighest: dark
        ? const Color(0xFF242B28)
        : const Color(0xFFEEEBE3),
    onSurface: dark ? const Color(0xFFE6ECE8) : const Color(0xFF16201C),
    onSurfaceVariant: dark ? const Color(0xFF9DAAA3) : const Color(0xFF56625C),
    outlineVariant: dark ? const Color(0xFF2C3430) : const Color(0xFFE3DFD5),
    outline: dark ? const Color(0xFF6B7671) : const Color(0xFF8C948F),
    primary: dark ? const Color(0xFF5FD1B8) : const Color(0xFF0B5F52),
    onPrimary: dark ? const Color(0xFF00382F) : const Color(0xFFFFFFFF),
    primaryContainer: dark ? const Color(0xFF0E4A41) : const Color(0xFFD3EEE6),
    onPrimaryContainer: dark
        ? const Color(0xFFE6F7F2)
        : const Color(0xFF0B5F52),
    error: dark ? const Color(0xFFFF8A80) : const Color(0xFFB3261E),
    onError: dark ? const Color(0xFF0F1412) : const Color(0xFFFFFFFF),
    surfaceTint: Colors.transparent,
  );
}

ThemeData rasidTheme(Brightness brightness) {
  final s = _scheme(brightness);
  final extra = brightness == Brightness.dark
      ? RasidColors.dark
      : RasidColors.light;
  final text = RasidText.theme().apply(
    bodyColor: s.onSurface,
    displayColor: s.onSurface,
  );
  const pill = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    colorScheme: s,
    brightness: brightness,
    textTheme: text,
    primaryTextTheme: text,
    scaffoldBackgroundColor: s.surface,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    extensions: [extra],
    cardTheme: CardThemeData(
      elevation: 0,
      color: s.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardRadius),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: s.surfaceContainerLow,
      selectedColor: s.primaryContainer,
      side: BorderSide(color: s.outline),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(chipRadius),
      ),
      labelStyle: text.labelMedium,
      showCheckmark: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: pill,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: pill,
        side: BorderSide(color: s.outline),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: pill, textStyle: text.labelLarge),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: s.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      indicatorColor: s.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: s.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: s.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 1,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(sheetRadius)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: s.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(sheetRadius),
      ),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 3,
      backgroundColor: s.onSurface,
      contentTextStyle: text.bodyMedium?.copyWith(color: s.surfaceContainerLow),
      actionTextColor: extra.accent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(chipRadius),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded)
            : null,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: s.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(chipRadius),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(chipRadius),
        borderSide: BorderSide(color: s.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(chipRadius),
        borderSide: BorderSide(color: s.primary, width: 2),
      ),
    ),
    dividerTheme: DividerThemeData(color: s.outlineVariant, space: 1),
  );
}
