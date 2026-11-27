import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';
import 'app_spacing.dart';

/// Light-only ThemeData matching Ragab Pay web (`color-scheme: light`, Alexandria Arabic + tabular numbers).
class AppTheme {
  AppTheme._();

  static const List<FontFeature> tabularNumbers = [
    FontFeature.liningFigures(),
    FontFeature.tabularFigures(),
  ];

  static ThemeData light({bool isArabic = true}) {
    final baseTextTheme = GoogleFonts.alexandriaTextTheme().apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    );

    TextStyle withTabular(TextStyle? style, {double? size, FontWeight? weight, Color? color, double? height}) {
      return (style ?? const TextStyle()).copyWith(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        fontFeatures: tabularNumbers,
      );
    }

    final textTheme = baseTextTheme.copyWith(
      headlineMedium: withTabular(baseTextTheme.headlineMedium, size: 24, weight: FontWeight.w700, height: 1.3),
      headlineSmall: withTabular(baseTextTheme.headlineSmall, size: 20, weight: FontWeight.w700, height: 1.35),
      titleLarge: withTabular(baseTextTheme.titleLarge, size: 18, weight: FontWeight.w700, height: 1.35),
      titleMedium: withTabular(baseTextTheme.titleMedium, size: 16, weight: FontWeight.w600, height: 1.4),
      titleSmall: withTabular(baseTextTheme.titleSmall, size: 14, weight: FontWeight.w600, height: 1.4),
      bodyLarge: withTabular(baseTextTheme.bodyLarge, size: 15, weight: FontWeight.w400, height: 1.65),
      bodyMedium: withTabular(baseTextTheme.bodyMedium, size: 14, weight: FontWeight.w400, height: 1.55),
      bodySmall: withTabular(baseTextTheme.bodySmall, size: 12.5, weight: FontWeight.w400, color: AppColors.muted, height: 1.45),
      labelLarge: withTabular(baseTextTheme.labelLarge, size: 14, weight: FontWeight.w700),
      labelMedium: withTabular(baseTextTheme.labelMedium, size: 12.5, weight: FontWeight.w600),
      labelSmall: withTabular(baseTextTheme.labelSmall, size: 11, weight: FontWeight.w600, color: AppColors.muted),
    );

    final colorScheme = const ColorScheme.light(
      primary: AppColors.blue,
      onPrimary: Colors.white,
      secondary: AppColors.navy,
      onSecondary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.canvas,
      surfaceContainer: AppColors.surfaceSubtle,
      outline: AppColors.line,
      outlineVariant: AppColors.lineLight,
      error: AppColors.errorText,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.canvas,
      textTheme: textTheme,
      dividerColor: AppColors.line,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.headerMobileBg,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleMedium?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardRadius,
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.blue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.blue.withValues(alpha: 0.45),
          disabledForegroundColor: Colors.white70,
          minimumSize: const Size(0, AppSpacing.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          backgroundColor: AppColors.surface,
          minimumSize: const Size(0, AppSpacing.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: const BorderSide(color: AppColors.line),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.buttonRadius),
          textStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.blue,
          minimumSize: const Size(0, AppSpacing.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        labelStyle: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        border: OutlineInputBorder(
          borderRadius: AppRadius.buttonRadius,
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.buttonRadius,
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.buttonRadius,
          borderSide: const BorderSide(color: AppColors.blue, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.buttonRadius,
          borderSide: const BorderSide(color: AppColors.errorText),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.buttonRadius,
          borderSide: const BorderSide(color: AppColors.errorText, width: 1.8),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sheet)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: AppColors.backdrop,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.blue,
        side: const BorderSide(color: AppColors.filterBorder),
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelMedium?.copyWith(color: AppColors.ink),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(color: Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
