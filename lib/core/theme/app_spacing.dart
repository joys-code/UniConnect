import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// 8dp spacing grid tokens used across padding, gaps, and layout margins.
class AppSpacing {
  AppSpacing._();

  /// 4dp — half-grid step for tight icon-to-label and compact badge gaps.
  static const double xs = 4;

  /// 8dp — base grid unit for compact spacing and vertical rhythm.
  static const double sm = 8;

  /// 16dp — standard padding inside cards, screens, and form fields.
  static const double md = 16;

  /// 24dp — section spacing and generous breathing room.
  static const double lg = 24;

  /// 32dp — empty/error state padding and major layout breaks.
  static const double xl = 32;

  /// 48dp — standard minimum touch target / primary button height.
  static const double xxl = 48;

  /// Standard screen body padding (16dp all around).
  static const EdgeInsets screenPadding = EdgeInsets.all(md);

  /// Standard horizontal screen padding (16dp left & right).
  static const EdgeInsets screenHorizontal = EdgeInsets.symmetric(
    horizontal: md,
  );

  /// Standard inner card padding (16dp all around).
  static const EdgeInsets cardPadding = EdgeInsets.all(md);

  /// Compact card/row padding (16dp horizontal, 12dp vertical).
  static const EdgeInsets compactCardPadding = EdgeInsets.symmetric(
    horizontal: md,
    vertical: 12,
  );

  /// Standard 8dp vertical gap.
  static const SizedBox gapSm = SizedBox(height: sm, width: sm);

  /// Standard 16dp vertical/horizontal gap.
  static const SizedBox gapMd = SizedBox(height: md, width: md);

  /// Standard 24dp vertical/horizontal gap.
  static const SizedBox gapLg = SizedBox(height: lg, width: lg);
}

/// Consistent corner radius tokens centered on 12dp.
class AppRadii {
  AppRadii._();

  /// Primary 12dp corner radius used across cards, inputs, buttons, and dialogs.
  static const double standard = 12;

  /// Compact 8dp radius reserved for small inline status pills.
  static const double compact = 8;

  static const BorderRadius card = BorderRadius.all(Radius.circular(standard));
  static const BorderRadius input = BorderRadius.all(Radius.circular(standard));
  static const BorderRadius button = BorderRadius.all(
    Radius.circular(standard),
  );
  static const BorderRadius chip = BorderRadius.all(Radius.circular(standard));
  static const BorderRadius badge = BorderRadius.all(Radius.circular(compact));
  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(standard),
  );
}

/// Border and elevation tokens: flat Material 3 surfaces with subtle 1dp borders.
class AppBorders {
  AppBorders._();

  static const double width = 1.0;
  static const double focusedWidth = 1.5;
  static const double elevation = 0.0;

  static const BorderSide subtle = BorderSide(
    color: AppColors.border,
    width: width,
  );

  static const RoundedRectangleBorder cardShape = RoundedRectangleBorder(
    borderRadius: AppRadii.card,
    side: subtle,
  );
}
