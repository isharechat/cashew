import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Container shape for single-icon buttons in page and sheet headers.
enum CashewHeaderIconShape { circle, rounded }

/// Enlarged single-icon header button used across all page headers and modal
/// sheets so top navigation/action controls hold clear visual weight against
/// the content cards below.
///
/// Defaults to a `42×42` circle (`BoxShape.circle`) or rounded square
/// (`borderRadius: 13`) with subtle elevation in light mode and a crisp
/// hairline border in dark mode.
class CashewHeaderIconButton extends StatelessWidget {
  const CashewHeaderIconButton({
    super.key,
    required IconData this.icon,
    required this.onTap,
    this.size = 42,
    this.iconSize = 23,
    this.shape = CashewHeaderIconShape.circle,
    this.borderRadius = 13,
    this.backgroundColor,
    this.iconColor,
    this.elevated = true,
    this.tooltip,
  }) : child = null;

  const CashewHeaderIconButton.back({
    super.key,
    required this.onTap,
    this.size = 42,
    this.iconSize = 27,
    this.shape = CashewHeaderIconShape.circle,
    this.borderRadius = 13,
    this.backgroundColor,
    this.iconColor,
    this.elevated = true,
    this.tooltip = '返回',
  }) : icon = Icons.chevron_left_rounded,
       child = null;

  const CashewHeaderIconButton.close({
    super.key,
    required this.onTap,
    this.size = 40,
    this.iconSize = 22,
    this.shape = CashewHeaderIconShape.rounded,
    this.borderRadius = 13,
    this.backgroundColor,
    this.iconColor,
    this.elevated = true,
    this.tooltip = '关闭',
  }) : icon = Icons.close_rounded,
       child = null;

  const CashewHeaderIconButton.custom({
    super.key,
    required Widget this.child,
    required this.onTap,
    this.size = 42,
    this.shape = CashewHeaderIconShape.circle,
    this.borderRadius = 13,
    this.backgroundColor,
    this.elevated = true,
    this.tooltip,
  }) : icon = null,
       iconSize = 23,
       iconColor = null;

  final IconData? icon;
  final Widget? child;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final CashewHeaderIconShape shape;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? iconColor;
  final bool elevated;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = backgroundColor ?? colors.surfaceCard;
    final isCircle = shape == CashewHeaderIconShape.circle;
    final radius = BorderRadius.circular(borderRadius);
    final buttonShape = isCircle
        ? const CircleBorder()
        : RoundedRectangleBorder(borderRadius: radius);

    final glyph =
        child ?? Icon(icon, size: iconSize, color: iconColor ?? colors.ink);

    Widget button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : radius,
        border: elevated && isDark
            ? Border.all(color: colors.borderHairline, width: 1)
            : null,
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: colors.shadowAmbient,
                  offset: const Offset(0, 2),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        shape: buttonShape,
        child: InkWell(
          onTap: onTap,
          customBorder: buttonShape,
          child: Center(child: glyph),
        ),
      ),
    );

    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }

    return Semantics(button: true, enabled: onTap != null, child: button);
  }
}

/// Standard top header row for subpages: circular `42×42` back button, title,
/// and optional trailing action widget.
class CashewBackTitleRow extends StatelessWidget {
  const CashewBackTitleRow({
    super.key,
    this.backKey,
    required this.title,
    required this.onBack,
    this.titleStyle,
    this.backBackgroundColor,
    this.backElevated = true,
    this.trailing,
  });

  final Key? backKey;
  final String title;
  final VoidCallback onBack;
  final TextStyle? titleStyle;
  final Color? backBackgroundColor;
  final bool backElevated;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Row(
      children: [
        CashewHeaderIconButton.back(
          key: backKey,
          onTap: onBack,
          backgroundColor: backBackgroundColor,
          elevated: backElevated,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle ?? CashewTypography.navTitle(color: colors.ink),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}
