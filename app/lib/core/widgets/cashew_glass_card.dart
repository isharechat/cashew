import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Standard frosted glass card matching Figma `3:7` / `3:120` glass surface tier.
class CashewGlassCard extends StatelessWidget {
  const CashewGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(CashewSpacing.s4),
    this.borderRadius = CashewRadius.card,
    this.enableBackdropBlur = false,
    this.blurSigma = 12,
    this.backgroundColor,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool enableBackdropBlur;
  final double blurSigma;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: backgroundColor ?? colors.glassCardFill,
      borderRadius: radius,
      border: Border.all(
        color: borderColor ?? colors.glassCardBorder,
        width: 1,
      ),
      boxShadow: [
        BoxShadow(
          color: colors.shadowAmbient,
          offset: const Offset(0, 6),
          blurRadius: 18,
          spreadRadius: 0,
        ),
      ],
    );

    final content = Container(
      decoration: decoration,
      padding: padding,
      child: Material(type: MaterialType.transparency, child: child),
    );

    if (!enableBackdropBlur) {
      return content;
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: content,
      ),
    );
  }
}

/// Electric blue hero summary card (`#005CE6 -> #0F70EB` Light, `#1D4ED8 -> #2563EB` Dark).
class CashewHeroCard extends StatelessWidget {
  const CashewHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = CashewRadius.card,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      decoration: BoxDecoration(
        gradient: colors.primaryGradient,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: colors.shadowHeroBlue,
            offset: const Offset(0, 10),
            blurRadius: 22,
            spreadRadius: 0,
          ),
        ],
      ),
      padding: padding,
      child: child,
    );
  }
}
