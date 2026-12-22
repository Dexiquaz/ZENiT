import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTheme {
  static TextStyle _outfit({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );

  static TextStyle _inter({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) => TextStyle(
    fontFamily: 'Inter',
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );

  // Brand Colors used in theme
  static const Color primary = AppColors.primary;
  static const Color background = AppColors.background;
  static const Color surface = AppColors.surface;

  static ThemeData get premiumDark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.dark(
        primary: primary,
        secondary: AppColors.secondary,
        surface: surface,
        error: AppColors.error,
        onPrimary: AppColors.background,
        onSurface: AppColors.textPrimary,
        onSurfaceVariant: AppColors.textSecondary,
        outline: AppColors.border,
      ),

      // Modern Typography
      textTheme: ThemeData.dark().textTheme
          .apply(fontFamily: 'Outfit')
          .copyWith(
            headlineLarge: _outfit(
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              letterSpacing: 0,
            ),
            headlineMedium: _outfit(
              fontSize: 24,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
            titleLarge: _outfit(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
            bodyLarge: _inter(
              fontSize: 16,
              color: AppColors.textPrimary,
              height: 1.5,
            ),
            bodyMedium: _inter(
              fontSize: 14,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
            bodySmall: _inter(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
            labelSmall: _inter(fontSize: 12, color: AppColors.textDim),
            labelLarge: _inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
              letterSpacing: 0,
            ),
          ),

      // Component Styling
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: _outfit(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),

      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.elevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        hintStyle: _inter(color: AppColors.textDim, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: AppColors.background,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: _inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: AppColors.background,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        indicatorColor: primary.withValues(alpha: 0.1),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return _inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: primary,
            );
          }
          return _inter(fontSize: 12, color: AppColors.textSecondary);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: primary);
          }
          return const IconThemeData(color: AppColors.textSecondary);
        }),
      ),

      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: background,
        selectedIconTheme: const IconThemeData(color: primary),
        unselectedIconTheme: const IconThemeData(
          color: AppColors.textSecondary,
        ),
        selectedLabelTextStyle: _inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: primary,
        ),
        unselectedLabelTextStyle: _inter(
          fontSize: 12,
          color: AppColors.textSecondary,
        ),
      ),

      timePickerTheme: TimePickerThemeData(
        backgroundColor: surface,
        dialBackgroundColor: AppColors.elevated,
        dialHandColor: primary.withValues(alpha: 0.7), // More subtle hand
        hourMinuteColor: AppColors.elevated,
        hourMinuteTextColor: AppColors.textPrimary,
        dayPeriodColor: AppColors.elevated,
        dayPeriodTextColor: AppColors.textPrimary,
        helpTextStyle: _inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.textSecondary,
          letterSpacing: 0,
        ),
        hourMinuteTextStyle: _outfit(
          fontSize: 40,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
          height: 1,
        ),
        dialTextStyle: _inter(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        dayPeriodTextStyle: _inter(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
          letterSpacing: 0,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }

  static ThemeData get premiumLight {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.light(
        primary: AppColors.primaryLight,
        secondary: AppColors.secondary,
        surface: Colors.grey.shade50,
        error: AppColors.error,
        onPrimary: Colors.white,
        onSurface: Colors.grey.shade900,
        onSurfaceVariant: Colors.grey.shade600,
        outline: Colors.grey.shade300,
      ),

      textTheme: ThemeData.light().textTheme
          .apply(fontFamily: 'Outfit')
          .copyWith(
            headlineLarge: _outfit(
              fontSize: 32,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade900,
              letterSpacing: 0,
            ),
            headlineMedium: _outfit(
              fontSize: 24,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade900,
            ),
            titleLarge: _outfit(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade900,
            ),
            bodyLarge: _inter(
              fontSize: 16,
              color: Colors.grey.shade900,
              height: 1.5,
            ),
            bodyMedium: _inter(
              fontSize: 14,
              color: Colors.grey.shade600,
              height: 1.4,
            ),
            bodySmall: _inter(
              fontSize: 13,
              color: Colors.grey.shade600,
              height: 1.4,
            ),
            labelSmall: _inter(fontSize: 12, color: Colors.grey.shade600),
            labelLarge: _inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade600,
              letterSpacing: 0,
            ),
          ),

      appBarTheme: AppBarTheme(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: _outfit(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade900,
        ),
        iconTheme: IconThemeData(color: Colors.grey.shade700),
      ),

      cardTheme: CardThemeData(
        color: Colors.grey.shade50,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.grey.shade200, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      dividerTheme: DividerThemeData(
        color: Colors.grey.shade200,
        thickness: 1,
        space: 1,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.grey.shade100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.primaryLight, width: 1.5),
        ),
        hintStyle: _inter(color: Colors.grey.shade500, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryLight,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: _inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primaryLight,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.primaryLight.withValues(alpha: 0.1),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return _inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.primaryLight,
            );
          }
          return _inter(fontSize: 12, color: Colors.grey.shade600);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.primaryLight);
          }
          return IconThemeData(color: Colors.grey.shade600);
        }),
      ),

      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.white,
        selectedIconTheme: const IconThemeData(color: AppColors.primaryLight),
        unselectedIconTheme: IconThemeData(color: Colors.grey.shade600),
        selectedLabelTextStyle: _inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.primaryLight,
        ),
        unselectedLabelTextStyle: _inter(
          fontSize: 12,
          color: Colors.grey.shade600,
        ),
      ),

      timePickerTheme: TimePickerThemeData(
        backgroundColor: Colors.white,
        dialBackgroundColor: Colors.grey.shade100,
        dialHandColor: AppColors.primaryLight.withValues(alpha: 0.7),
        hourMinuteColor: Colors.grey.shade100,
        hourMinuteTextColor: Colors.grey.shade900,
        dayPeriodColor: Colors.grey.shade100,
        dayPeriodTextColor: Colors.grey.shade900,
        helpTextStyle: _inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: Colors.grey.shade600,
          letterSpacing: 0,
        ),
        hourMinuteTextStyle: _outfit(
          fontSize: 40,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade900,
          height: 1,
        ),
        dialTextStyle: _inter(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade900,
        ),
        dayPeriodTextStyle: _inter(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.grey.shade900,
          letterSpacing: 0,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Colors.grey.shade300),
        ),
      ),
    );
  }
}
