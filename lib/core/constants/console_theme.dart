import 'package:flutter/material.dart';

import 'app_colors.dart';

const consoleChrome = Color(0xff202124);
const consoleGradient = LinearGradient(
  begin: Alignment(-1, -.58),
  end: Alignment(1, .58),
  colors: [Color(0xff095ae7), Color(0xff0974ff), Color(0xff419cff)],
  stops: [0, .65, 1],
);

ThemeData consoleTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: brightness,
    primary: dark ? const Color(0xff80b5ff) : AppColors.primary,
    surface: dark ? AppColors.darkSurface : Colors.white,
    onSurface: dark ? AppColors.gray100 : AppColors.gray900,
    onSurfaceVariant: dark ? AppColors.gray300 : AppColors.gray500,
    outlineVariant: dark ? AppColors.gray700 : const Color(0xffe4eaf3),
    error: dark ? const Color(0xffff8985) : AppColors.danger,
  );
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(2)),
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(2),
    borderSide: BorderSide(color: scheme.outlineVariant),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? AppColors.darkBackground
        : AppColors.background,
    cardTheme: CardThemeData(
      color: scheme.surface,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      centerTitle: false,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
    ),
    dividerTheme: DividerThemeData(
      space: 1,
      thickness: 1,
      color: scheme.outlineVariant,
    ),
    dialogTheme: DialogThemeData(shape: shape, backgroundColor: scheme.surface),
    popupMenuTheme: PopupMenuThemeData(shape: shape, color: scheme.surface),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      shape: shape,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: shape,
        minimumSize: const Size(64, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: shape,
        minimumSize: const Size(64, 40),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: shape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: scheme.outlineVariant),
        shape: shape,
        minimumSize: const Size(64, 40),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      isDense: true,
      filled: true,
      fillColor: scheme.surface,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: scheme.primary),
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      activeTrackColor: scheme.primary,
      inactiveTrackColor: scheme.outlineVariant,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      thumbColor: scheme.primary,
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
    ),
    chipTheme: ChipThemeData(
      shape: shape,
      selectedColor: scheme.primaryContainer,
      side: BorderSide(color: scheme.outlineVariant),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorColor: scheme.primary,
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: consoleChrome,
      selectedIconTheme: const IconThemeData(color: Colors.white),
      unselectedIconTheme: const IconThemeData(color: Colors.white70),
      indicatorColor: AppColors.primary,
      selectedLabelTextStyle: const TextStyle(color: Colors.white),
      unselectedLabelTextStyle: const TextStyle(color: Colors.white70),
    ),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}
