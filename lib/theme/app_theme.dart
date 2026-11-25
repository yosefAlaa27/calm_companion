import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'colors.dart';

class AppTheme {
  static ThemeData get lightTheme {
    final baseTextTheme = GoogleFonts.cairoTextTheme();
    final headingFont = GoogleFonts.elMessiri();

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: MizanColors.lightBg,
      colorScheme: const ColorScheme.light(
        primary: MizanColors.primaryLavender,
        onPrimary: Colors.white,
        secondary: MizanColors.oliveSagePrimary,
        onSecondary: Colors.white,
        surface: MizanColors.lightBg,
        onSurface: MizanColors.textPrimaryLight,
        outline: MizanColors.borderLight,
      ),
      textTheme: baseTextTheme.copyWith(
        displayLarge: headingFont.copyWith(
          color: MizanColors.textPrimaryLight,
          fontWeight: FontWeight.w700,
        ),
        displayMedium: headingFont.copyWith(
          color: MizanColors.textPrimaryLight,
          fontWeight: FontWeight.w700,
        ),
        displaySmall: headingFont.copyWith(
          color: MizanColors.textPrimaryLight,
          fontWeight: FontWeight.w600,
        ),
        headlineMedium: headingFont.copyWith(
          color: MizanColors.textPrimaryLight,
          fontWeight: FontWeight.w600,
        ),
        titleLarge: headingFont.copyWith(
          color: MizanColors.textPrimaryLight,
          fontWeight: FontWeight.w600,
          fontSize: 19,
        ),
        bodyLarge: baseTextTheme.bodyLarge?.copyWith(
          color: MizanColors.textPrimaryLight,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          color: MizanColors.textSecondaryLight,
        ),
      ),
      cardTheme: CardThemeData(
        color: MizanColors.cardLight,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: MizanColors.borderLight, width: 1),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: MizanColors.lightBg,
        foregroundColor: MizanColors.textPrimaryLight,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: headingFont.copyWith(
          color: MizanColors.textPrimaryLight,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: MizanColors.primaryLavender,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: GoogleFonts.cairo(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MizanColors.textPrimaryLight,
          side: const BorderSide(color: MizanColors.borderLight, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: GoogleFonts.cairo(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: MizanColors.primaryLavender,
          textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: MizanColors.cardLight,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: MizanColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: MizanColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: MizanColors.primaryLavender, width: 1.6),
        ),
        labelStyle: TextStyle(color: MizanColors.textSecondaryLight),
        hintStyle: TextStyle(color: MizanColors.textMutedLight),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: MizanColors.lightSurface,
        selectedColor: MizanColors.lavenderLight,
        disabledColor: MizanColors.borderLight,
        labelStyle: GoogleFonts.cairo(
          color: MizanColors.textPrimaryLight,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: const BorderSide(color: MizanColors.borderLight),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: MizanColors.primaryLavender,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: CircleBorder(),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: MizanColors.cardLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: MizanColors.borderLight,
        thickness: 1,
      ),
    );
  }

  static ThemeData get darkTheme {
    final baseTextTheme = GoogleFonts.cairoTextTheme(ThemeData.dark().textTheme);
    final headingFont = GoogleFonts.elMessiri();

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: MizanColors.darkBg,
      colorScheme: const ColorScheme.dark(
        primary: MizanColors.primaryLavenderDark,
        onPrimary: MizanColors.darkBg,
        secondary: MizanColors.oliveSageDark,
        onSecondary: MizanColors.darkBg,
        surface: MizanColors.darkBg,
        onSurface: MizanColors.textPrimaryDark,
        outline: MizanColors.borderDark,
      ),
      textTheme: baseTextTheme.copyWith(
        displayLarge: headingFont.copyWith(
          color: MizanColors.textPrimaryDark,
          fontWeight: FontWeight.w700,
        ),
        displayMedium: headingFont.copyWith(
          color: MizanColors.textPrimaryDark,
          fontWeight: FontWeight.w700,
        ),
        displaySmall: headingFont.copyWith(
          color: MizanColors.textPrimaryDark,
          fontWeight: FontWeight.w600,
        ),
        headlineMedium: headingFont.copyWith(
          color: MizanColors.textPrimaryDark,
          fontWeight: FontWeight.w600,
        ),
        titleLarge: headingFont.copyWith(
          color: MizanColors.textPrimaryDark,
          fontWeight: FontWeight.w600,
          fontSize: 19,
        ),
        bodyLarge: baseTextTheme.bodyLarge?.copyWith(
          color: MizanColors.textPrimaryDark,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          color: MizanColors.textSecondaryDark,
        ),
      ),
      cardTheme: CardThemeData(
        color: MizanColors.cardDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: MizanColors.borderDark, width: 1),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: MizanColors.darkBg,
        foregroundColor: MizanColors.textPrimaryDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: headingFont.copyWith(
          color: MizanColors.textPrimaryDark,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: MizanColors.primaryLavenderDark,
          foregroundColor: MizanColors.darkBg,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: GoogleFonts.cairo(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MizanColors.textPrimaryDark,
          side: const BorderSide(color: MizanColors.borderDark, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: GoogleFonts.cairo(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: MizanColors.primaryLavenderDark,
          textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: MizanColors.cardDark,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: MizanColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: MizanColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: MizanColors.primaryLavenderDark, width: 1.6),
        ),
        labelStyle: TextStyle(color: MizanColors.textSecondaryDark),
        hintStyle: TextStyle(color: MizanColors.textMutedDark),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: MizanColors.darkSurface,
        selectedColor: MizanColors.primaryLavenderDark.withValues(alpha: 0.25),
        disabledColor: MizanColors.borderDark,
        labelStyle: GoogleFonts.cairo(
          color: MizanColors.textPrimaryDark,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: const BorderSide(color: MizanColors.borderDark),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: MizanColors.primaryLavenderDark,
        foregroundColor: MizanColors.darkBg,
        elevation: 3,
        shape: CircleBorder(),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: MizanColors.cardDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: MizanColors.borderDark,
        thickness: 1,
      ),
    );
  }
}
