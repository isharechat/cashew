import 'package:material_ui/material_ui.dart';

import 'cashew_colors.dart';
import 'cashew_typography.dart';

final class CashewTheme {
  CashewTheme._();

  static ThemeData light() => _build(Brightness.light, CashewColors.light);

  static ThemeData dark() => _build(Brightness.dark, CashewColors.dark);

  static ThemeData _build(Brightness brightness, CashewColors colors) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.brandGradientStart,
      onPrimary: Colors.white,
      primaryContainer: colors.brandSoftBg,
      onPrimaryContainer: colors.brandText,
      secondary: colors.brandText,
      onSecondary: Colors.white,
      // M3 ChoiceChip/FilterChip selected fill uses secondaryContainer/onSecondaryContainer.
      // Using brandGradientStart + white guarantees >= 5.72:1 (Light) and >= 6.70:1 (Dark) AA.
      secondaryContainer: colors.brandGradientStart,
      onSecondaryContainer: Colors.white,
      error: colors.expense,
      onError: Colors.white,
      surface: colors.surfaceCard,
      onSurface: colors.ink,
      surfaceContainerHighest: colors.surfaceSubtle,
      outline: colors.borderHairline,
    );

    return ThemeData(
      useMaterial3: true,
      // Keep taps consistent on Skia and Impeller without a platform shader.
      splashFactory: InkRipple.splashFactory,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.canvas,
      fontFamily: CashewTypography.cjkFontFamily,
      fontFamilyFallback: CashewTypography.cjkFallback,
      dividerColor: colors.divider,
      extensions: <ThemeExtension<dynamic>>[colors],
      textTheme: TextTheme(
        headlineMedium: CashewTypography.pageTitle(color: colors.ink),
        titleLarge: CashewTypography.sectionTitle(color: colors.ink),
        titleMedium: CashewTypography.drawerTitle(color: colors.ink),
        bodyLarge: CashewTypography.detailRow(color: colors.ink),
        bodyMedium: CashewTypography.body(color: colors.ink),
        bodySmall: CashewTypography.caption(color: colors.ink2),
        labelLarge: CashewTypography.primaryButton(color: Colors.white),
        labelMedium: CashewTypography.labelMedium(color: colors.ink),
        labelSmall: CashewTypography.meta(color: colors.ink3),
      ),
      // M3 TextButton defaults to colorScheme.primary (#1D4ED8 in dark = 2.38:1 on #1A2230).
      // colors.brandText guarantees 5.05:1 (Light) and 6.28:1 (Dark) WCAG AA contrast.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: colors.brandText),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: colors.ink,
        titleTextStyle: CashewTypography.navTitle(color: colors.ink),
        centerTitle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? colors.surfaceSubtle : colors.ink,
        contentTextStyle: CashewTypography.body(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

extension CashewThemeContext on BuildContext {
  CashewColors get cashewColors =>
      Theme.of(this).extension<CashewColors>() ?? CashewColors.light;
}
