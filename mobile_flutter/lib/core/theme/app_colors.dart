import 'package:flutter/material.dart';

/// Exact color tokens extracted from Ragab Pay web (`src/styles.css` & feature CSS).
class AppColors {
  AppColors._();

  // Brand & Core Palette
  static const Color ink = Color(0xFF142438);          // --ink
  static const Color muted = Color(0xFF526577);        // --muted
  static const Color blue = Color(0xFF124D78);         // --blue (primary action)
  static const Color navy = Color(0xFF102C49);         // --navy (dark emphasis)
  static const Color surface = Color(0xFFFFFFFF);      // --surface
  static const Color canvas = Color(0xFFF6F8FA);       // --canvas
  static const Color headerMobileBg = Color(0xFFF5F7FA);
  static const Color surfaceSubtle = Color(0xFFEDF3F7);// --surface-subtle
  static const Color surfaceTint = Color(0xFFEDF4F8);
  static const Color line = Color(0xFFD7E1E9);         // --line
  static const Color lineLight = Color(0xFFEDF1F4);
  static const Color lineCard = Color(0xFFE5EBF0);
  static const Color filterBorder = Color(0xFFD9E4F0);
  static const Color hoverBorder = Color(0xFF9EB8CA);

  // Semantic Status Colors
  static const Color successBg = Color(0xFFE8F5EE);
  static const Color successText = Color(0xFF267249);
  static const Color warningBg = Color(0xFFFFF3DC);
  static const Color warningText = Color(0xFF815C16);
  static const Color errorBg = Color(0xFFFFF4F4);
  static const Color errorBorder = Color(0xFFECCCCC);
  static const Color errorText = Color(0xFFAA3333);

  // Badges, Ratings & Map Pins
  static const Color verifiedBg = Color(0xFFEAF5FF);
  static const Color verifiedText = Color(0xFF0D4C92);
  static const Color star = Color(0xFFD79400);
  static const Color mapPin = Color(0xFF144B7E);
  static const Color mapPinFocused = Color(0xFF0E4675);
  static const Color mapPinHalo = Color(0x5523659E);
  static const Color mediaPlaceholder = Color(0xFFD8E9F6);

  // Skeleton Shimmer
  static const Color skeletonBase = Color(0xFFE9EEF2);
  static const Color skeletonHighlight = Color(0xFFF5F8FA);

  // Shadows & Overlays
  static const Color backdrop = Color(0x88142438);     // #14243888
  static const Color cardShadow = Color(0x1212395B);   // #12395b12
  static const Color sheetShadow = Color(0x400F172A);  // #0f172a40
  static const Color pillOverlay = Color(0xEDFFFFFF);  // #ffffffed
}
