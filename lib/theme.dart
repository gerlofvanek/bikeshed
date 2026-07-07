import 'package:flutter/material.dart';

/// Each accent clears WCAG AA (4.5:1) as text on bg, surface and card, and
/// under onAccent; textFaint clears it on each tint.
enum AppAccent {
  blue('Blue', Color(0xFF8AB4F8), Color(0xFF1E3A5F)),
  violet('Violet', Color(0xFFC4B5FD), Color(0xFF3B2A63)),
  pink('Pink', Color(0xFFF9A8D4), Color(0xFF5B2141)),
  orange('Orange', Color(0xFFFB923C), Color(0xFF5A2E12)),
  yellow('Yellow', Color(0xFFFDE047), Color(0xFF453D12)),
  green('Green', Color(0xFF62C25E), Color(0xFF1E4426));

  const AppAccent(this.label, this.color, this.tint);

  final String label;
  final Color color;
  final Color tint;
}

/// Text colours clear WCAG AA on all three surfaces.
abstract final class AppColors {
  static AppAccent selected = AppAccent.blue;

  static const bg = Color(0xFF111827);
  static const surface = Color(0xFF1F2937);
  static const card = Color(0xFF374151);

  /// Outlines and dividers only — never text.
  static const border = Color(0xFF8A93A1);

  static const text = Color(0xFFFFFFFF);
  static const textMuted = Color(0xFFD1D5DB);
  static const textFaint = Color(0xFFAAB2BD);

  static Color get accent => selected.color;
  static const success = Color(0xFF34D399);
  static const danger = Color(0xFFFCA5A5);
  static const warning = Color(0xFFFBBF24);

  static const onAccent = Color(0xFF0B1220);

  static const dangerSurface = Color(0xFF4C1D1D);
  static Color get infoSurface => selected.tint;
}

const cardDecoration = BoxDecoration(
  color: AppColors.card,
  borderRadius: BorderRadius.all(Radius.circular(12)),
);

BoxDecoration get heroDecoration => BoxDecoration(
      gradient: LinearGradient(
        colors: [AppColors.infoSurface, AppColors.surface],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(12),
    );

ThemeData buildAppTheme() {
  const border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
    borderSide: BorderSide(color: AppColors.border),
  );

  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: Brightness.dark,
      surface: AppColors.surface,
      primary: AppColors.accent,
      onPrimary: AppColors.onAccent,
      error: AppColors.danger,
      onError: AppColors.onAccent,
    ),
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.bg,
    cardColor: AppColors.card,
    dialogTheme: const DialogThemeData(backgroundColor: AppColors.surface),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.text,
      elevation: 0,
      actionsPadding: EdgeInsets.only(right: 8),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: AppColors.surface,
      selectedItemColor: AppColors.accent,
      unselectedItemColor: AppColors.textFaint,
    ),
    dividerColor: AppColors.border,
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.accent,
      unselectedLabelColor: AppColors.textMuted,
      indicatorColor: AppColors.accent,
    ),
    snackBarTheme: const SnackBarThemeData(
      contentTextStyle: TextStyle(color: AppColors.onAccent),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        disabledBackgroundColor: AppColors.card,
        disabledForegroundColor: AppColors.textFaint,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.accent),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textMuted,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(color: AppColors.accent),
      ),
      labelStyle: const TextStyle(color: AppColors.textMuted),
      hintStyle: const TextStyle(color: AppColors.textFaint),
    ),
  );
}
