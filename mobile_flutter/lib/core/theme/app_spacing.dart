import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Spacing, Radius, Shadows, Breakpoints & Motion tokens matching `src/styles.css`.
class AppSpacing {
  AppSpacing._();

  static const double s1 = 4.0;
  static const double s2 = 8.0;
  static const double s3 = 12.0;
  static const double s4 = 16.0;
  static const double s5 = 20.0;
  static const double s6 = 24.0;
  static const double s8 = 32.0;

  /// Minimum interactive tap target height (`min-block-size: 44px`).
  static const double minTapTarget = 44.0;
}

class AppRadius {
  AppRadius._();

  static const double button = 10.0;
  static const double action = 11.0;
  static const double menu = 13.0;
  static const double tile = 16.0;
  static const double bookingCardMobile = 17.0;
  static const double card = 20.0;
  static const double cardLarge = 22.0;
  static const double sheetMobile = 23.0;
  static const double sheet = 26.0;
  static const double pill = 999.0;

  static const BorderRadius buttonRadius = BorderRadius.all(Radius.circular(button));
  static const BorderRadius cardRadius = BorderRadius.all(Radius.circular(card));
  static const BorderRadius sheetTopRadius = BorderRadius.vertical(
    top: Radius.circular(sheetMobile),
  );
  static const BorderRadius pillRadius = BorderRadius.all(Radius.circular(pill));
}

class AppShadows {
  AppShadows._();

  static const List<BoxShadow> card = [
    BoxShadow(
      color: AppColors.cardShadow,
      blurRadius: 30,
      offset: Offset(0, 10),
    ),
  ];

  static const List<BoxShadow> sheet = [
    BoxShadow(
      color: AppColors.sheetShadow,
      blurRadius: 84,
      offset: Offset(0, 18),
    ),
  ];

  static const List<BoxShadow> mapPin = [
    BoxShadow(
      color: Color(0x59172F4E),
      blurRadius: 7,
      offset: Offset(0, 2),
    ),
  ];
}

class AppMotion {
  AppMotion._();

  /// `--motion-fast: 160ms`
  static const Duration fast = Duration(milliseconds: 160);

  /// `--motion-standard: 240ms`
  static const Duration standard = Duration(milliseconds: 240);

  /// Card/experience hover & zoom (`250ms`)
  static const Duration mediaZoom = Duration(milliseconds: 250);

  /// Skeleton shimmer cycle (`1.35s ease-in-out infinite`)
  static const Duration shimmer = Duration(milliseconds: 1350);

  /// ListingSheet drag snap-back curve (`cubic-bezier(.2, .75, .25, 1)`)
  static const Curve sheetSpring = Cubic(0.2, 0.75, 0.25, 1.0);
  static const Curve standardEase = Curves.ease;
  static const Curve shimmerEase = Curves.easeInOut;

  /// Bottom-nav scroll hysteresis thresholds from `App` (`y > 112`, `y < 28`)
  static const double navCompactEnterOffset = 112.0;
  static const double navCompactExitOffset = 28.0;

  /// ListingSheet drag-to-dismiss thresholds (`deltaY >= 90` or `deltaY >= 24 && velocity >= 550 px/s`)
  static const double sheetDismissDistance = 90.0;
  static const double sheetDismissMinFlickDistance = 24.0;
  static const double sheetDismissVelocityPxPerSec = 550.0;
}

class AppBreakpoints {
  AppBreakpoints._();

  static const double compactPhone = 360.0;
  static const double mobile = 560.0;
  static const double sheetMobile = 600.0;
  static const double largePhone = 650.0;
  static const double tablet = 900.0;
  static const double desktop = 1200.0;
}
