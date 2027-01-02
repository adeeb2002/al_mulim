import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_constants.dart';

/// السمة البيضاء النقية بخط النسخ العربي (Noto Naskh Arabic) في جميع الواجهات
abstract final class AppTheme {
  static TextStyle _baseStyle({
    required double size,
    FontWeight weight = FontWeight.w400,
    Color color = AppConstants.inkColor,
    double height = 1.6,
  }) {
    // عدم تعيين letterSpacing مطلقاً للحفاظ على اتصال الحروف العربية والتشكيل
    return TextStyle(
      fontFamily: AppConstants.fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  static ThemeData buildLightTheme() {
    final textTheme = TextTheme(
      displayLarge: _baseStyle(size: 32, weight: FontWeight.w700, height: 1.5),
      displayMedium: _baseStyle(size: 26, weight: FontWeight.w700, height: 1.5),
      displaySmall: _baseStyle(size: 22, weight: FontWeight.w700, height: 1.55),
      headlineMedium: _baseStyle(size: 20, weight: FontWeight.w700, height: 1.55),
      headlineSmall: _baseStyle(size: 18, weight: FontWeight.w700, height: 1.55),
      titleLarge: _baseStyle(size: 18, weight: FontWeight.w700, height: 1.55),
      titleMedium: _baseStyle(size: 16, weight: FontWeight.w600, height: 1.55),
      titleSmall: _baseStyle(size: 14, weight: FontWeight.w600, height: 1.55),
      bodyLarge: _baseStyle(size: 16, weight: FontWeight.w400, height: 1.75),
      bodyMedium: _baseStyle(size: 14.5, weight: FontWeight.w400, height: 1.7),
      bodySmall: _baseStyle(
        size: 12.5,
        weight: FontWeight.w400,
        color: AppConstants.mutedInkColor,
        height: 1.6,
      ),
      labelLarge: _baseStyle(size: 14.5, weight: FontWeight.w600, height: 1.45),
      labelMedium: _baseStyle(size: 12.5, weight: FontWeight.w600, height: 1.45),
      labelSmall: _baseStyle(
        size: 11.5,
        weight: FontWeight.w500,
        color: AppConstants.mutedInkColor,
        height: 1.45,
      ),
    );

    const colorScheme = ColorScheme.light(
      primary: AppConstants.primaryColor,
      onPrimary: Colors.white,
      primaryContainer: AppConstants.primaryLight,
      onPrimaryContainer: AppConstants.primaryDark,
      secondary: AppConstants.goldAccent,
      onSecondary: Colors.white,
      surface: AppConstants.pureWhite,
      onSurface: AppConstants.inkColor,
      error: AppConstants.dangerColor,
      onError: Colors.white,
      outline: AppConstants.borderColor,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: AppConstants.fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppConstants.pureWhite,
      canvasColor: AppConstants.pureWhite,
      cardColor: AppConstants.pureWhite,
      dividerColor: AppConstants.borderColor,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppConstants.pureWhite,
        foregroundColor: AppConstants.inkColor,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: _baseStyle(
          size: 19,
          weight: FontWeight.w700,
          color: AppConstants.inkColor,
          height: 1.55,
        ),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: AppConstants.pureWhite,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppConstants.pureWhite,
        selectedItemColor: AppConstants.primaryColor,
        unselectedItemColor: AppConstants.mutedInkColor,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: _baseStyle(
          size: 11.5,
          weight: FontWeight.w700,
          color: AppConstants.primaryColor,
          height: 1.4,
        ),
        unselectedLabelStyle: _baseStyle(
          size: 11,
          weight: FontWeight.w500,
          color: AppConstants.mutedInkColor,
          height: 1.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppConstants.pureWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppConstants.borderColor),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppConstants.pureWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titleTextStyle: _baseStyle(size: 18, weight: FontWeight.w700),
        contentTextStyle: _baseStyle(size: 15, height: 1.7),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppConstants.pureWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppConstants.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppConstants.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppConstants.borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppConstants.primaryColor,
            width: 1.4,
          ),
        ),
        labelStyle: _baseStyle(
          size: 14,
          color: AppConstants.mutedInkColor,
          height: 1.5,
        ),
        hintStyle: _baseStyle(
          size: 14,
          color: AppConstants.mutedInkColor.withValues(alpha: 0.75),
          height: 1.5,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppConstants.primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: _baseStyle(
            size: 15,
            weight: FontWeight.w600,
            color: Colors.white,
            height: 1.4,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppConstants.primaryColor,
          side: const BorderSide(color: AppConstants.primaryColor),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: _baseStyle(
            size: 14.5,
            weight: FontWeight.w600,
            color: AppConstants.primaryColor,
            height: 1.4,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppConstants.primaryColor,
          textStyle: _baseStyle(
            size: 14.5,
            weight: FontWeight.w600,
            color: AppConstants.primaryColor,
            height: 1.4,
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppConstants.primaryColor,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppConstants.surfaceSubtle,
        selectedColor: AppConstants.primaryLight,
        side: const BorderSide(color: AppConstants.borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: _baseStyle(size: 13.5, weight: FontWeight.w500, height: 1.45),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppConstants.inkColor,
        contentTextStyle: _baseStyle(
          size: 14,
          color: Colors.white,
          height: 1.6,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      sliderTheme: SliderThemeData(
        inactiveTrackColor: AppConstants.mutedInkColor.withValues(alpha: 0.3),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
    );
  }
}
