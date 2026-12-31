import 'package:material_ui/material_ui.dart';

/// Cashew typography scale (`PingFang SC` + Android CJK fallback + bundled
/// `Inter` with `tabular-nums` for all monetary & numeric figures).
final class CashewTypography {
  CashewTypography._();

  static const String cjkFontFamily = 'PingFang SC';
  static const String numericFontFamily = 'Inter';

  /// Android & cross-platform Chinese sans-serif fallback stack.
  static const List<String> cjkFallback = <String>[
    'Noto Sans CJK SC',
    'Source Han Sans SC',
    'Hiragino Sans GB',
    'Droid Sans Fallback',
    'Roboto',
    'sans-serif',
  ];

  static const List<FontFeature> tabularFeatures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextStyle cjk({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: cjkFontFamily,
      fontFamilyFallback: cjkFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle numeric({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: numericFontFamily,
      fontFamilyFallback: const [cjkFontFamily, ...cjkFallback],
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontFeatures: tabularFeatures,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  // Named scale from Figma 3:7 & docs/design.md §3.1
  static TextStyle heroBalance({Color? color}) => numeric(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    color: color,
    height: 1.2,
  );

  static TextStyle displaySpecimen({Color? color}) => numeric(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    color: color,
    height: 1.2,
  );

  static TextStyle recordAmount({Color? color}) => numeric(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: color,
    height: 1.2,
  );

  static TextStyle pageTitle({Color? color}) => cjk(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    color: color,
    height: 1.35,
  );

  static TextStyle keypadDigit({Color? color, double fontSize = 21}) => numeric(
    fontSize: fontSize,
    fontWeight: FontWeight.w500,
    color: color,
    height: 1.2,
  );

  static TextStyle sectionTitle({Color? color}) => cjk(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: color,
    height: 1.35,
  );

  static TextStyle cardAmount({Color? color}) => numeric(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: color,
    height: 1.22,
  );

  static TextStyle navTitle({Color? color}) =>
      cjk(fontSize: 17, fontWeight: FontWeight.w600, color: color, height: 1.3);

  static TextStyle drawerTitle({Color? color}) => cjk(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: color,
    height: 1.35,
  );

  static TextStyle primaryButton({Color? color}) => cjk(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: color,
    height: 1.35,
  );

  static TextStyle detailRow({Color? color}) =>
      cjk(fontSize: 15, fontWeight: FontWeight.w400, color: color, height: 1.4);

  static TextStyle billAmount({Color? color}) => numeric(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: color,
    height: 1.3,
  );

  static TextStyle billTitle({Color? color}) =>
      cjk(fontSize: 14, fontWeight: FontWeight.w500, color: color, height: 1.4);

  static TextStyle body({Color? color}) => cjk(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: color,
    height: 1.45,
  );

  static TextStyle labelMedium({Color? color}) => cjk(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: color,
    height: 1.38,
  );

  static TextStyle caption({Color? color}) =>
      cjk(fontSize: 12, fontWeight: FontWeight.w400, color: color, height: 1.4);

  static TextStyle captionMedium({Color? color}) =>
      cjk(fontSize: 12, fontWeight: FontWeight.w500, color: color, height: 1.4);

  static TextStyle meta({Color? color}) => cjk(
    fontSize: 11.5,
    fontWeight: FontWeight.w400,
    color: color,
    height: 1.35,
  );

  static TextStyle dockTab({Color? color, bool active = false}) => cjk(
    fontSize: 11,
    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
    color: color,
    height: 1.35,
  );

  static TextStyle swatchHex({Color? color}) => numeric(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: color,
    height: 1.2,
  );
}
