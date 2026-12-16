import 'package:flutter/material.dart';

/// Palette reprise de la feuille de style du site Next.js (app/globals.css).
class AppColors {
  AppColors._();

  static const teal = Color(0xFF087F8C); // boutons, liens, élément actif
  static const tealDark = Color(0xFF066A75);
  static const tealSoft = Color(0xFFE0F5F3); // fond de l'élément actif
  static const tealMist = Color(0xFFEAF8F7);
  static const background = Color(0xFFF8FAFC);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1E293B);
  static const inkStrong = Color(0xFF172B3A);
  static const muted = Color(0xFF64748B);
  static const subtle = Color(0xFF475569);
  static const border = Color(0xFFE2E8F0);
  static const inputBorder = Color(0xFFCBD5E1);
  static const danger = Color(0xFFB42318);
  static const dangerSoft = Color(0xFFFDE8E8);
  static const cancelButton = Color(0xFF8C0808);
  static const amber = Color(0xFF9A6700);
  static const amberSoft = Color(0xFFFFF4D6);
  static const green = Color(0xFF147D53);
  static const greenSoft = Color(0xFFE3F7ED);
  static const slateSoft = Color(0xFFE8EDF3);
  static const ai = Color(0xFF6D28D9); // réponse de l'IA épinglée
  static const aiSoft = Color(0xFFF4EFFE);
  static const aiBorder = Color(0xFFD9CCFA);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.teal).copyWith(
    primary: AppColors.teal,
    onPrimary: Colors.white,
    primaryContainer: AppColors.tealSoft,
    onPrimaryContainer: AppColors.tealDark,
    secondary: AppColors.teal,
    secondaryContainer: AppColors.tealSoft,
    onSecondaryContainer: AppColors.tealDark,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    outline: AppColors.inputBorder,
    outlineVariant: AppColors.border,
    error: AppColors.danger,
    onError: Colors.white,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
  );

  final text = base.textTheme.apply(
    bodyColor: AppColors.ink,
    displayColor: AppColors.ink,
  );

  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: AppColors.inputBorder),
  );

  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  const buttonPadding = EdgeInsets.symmetric(horizontal: 18, vertical: 12);
  const buttonText = TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5);

  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: AppColors.border)),
      titleTextStyle: TextStyle(
        color: AppColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      disabledBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.teal, width: 2),
      ),
      errorBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      focusedErrorBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: AppColors.danger, width: 2),
      ),
      labelStyle: const TextStyle(color: AppColors.muted),
      floatingLabelStyle: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.teal,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.teal,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.teal,
        minimumSize: const Size(0, 46),
        padding: buttonPadding,
        shape: buttonShape,
        side: const BorderSide(color: AppColors.teal),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.teal,
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.teal,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: AppColors.tealSoft,
      side: const BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      labelStyle: const TextStyle(color: AppColors.subtle, fontWeight: FontWeight.w500),
      secondaryLabelStyle: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w700),
      checkmarkColor: AppColors.teal,
      showCheckmark: false,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: AppColors.subtle,
      selectedColor: AppColors.teal,
      selectedTileColor: AppColors.tealSoft,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.teal),
  );
}
