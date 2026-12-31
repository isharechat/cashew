import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Electric blue gradient primary button (`Comp/Button/Primary` in Figma `3:7`).
///
/// Supports both pill (`r = 999`, default) and full-width drawer confirm (`r = 14`).
class CashewPrimaryButton extends StatelessWidget {
  const CashewPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.fullWidth = false,
    this.borderRadius = CashewRadius.pill,
    this.minHeight = 45,
    this.horizontalPadding = 24,
    this.leading,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool fullWidth;
  final double borderRadius;
  final double minHeight;
  final double horizontalPadding;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final enabled = onPressed != null && !isLoading;
    final radius = BorderRadius.circular(borderRadius);

    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: Container(
        width: fullWidth ? double.infinity : null,
        constraints: BoxConstraints(minHeight: minHeight, minWidth: 78),
        decoration: BoxDecoration(
          gradient: borderRadius < CashewRadius.pill
              ? colors.primaryHorizontalGradient
              : colors.primaryGradient,
          borderRadius: radius,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: colors.shadowHeroBlue,
                    offset: const Offset(0, 4),
                    blurRadius: 12,
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: radius,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 11,
              ),
              child: Row(
                mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isLoading) ...[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else if (leading != null) ...[
                    leading!,
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CashewTypography.primaryButton(
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft secondary action button (e.g. `+ 存入一笔` / `测试连接` secondary style).
class CashewSecondaryButton extends StatelessWidget {
  const CashewSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.fullWidth = false,
    this.borderRadius = CashewRadius.keypadKey,
    this.minHeight = 40,
    this.destructive = false,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool fullWidth;
  final double borderRadius;
  final double minHeight;
  final bool destructive;

  /// White surface with a 1px brand border (Figma `14`/`15` 重置).
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final enabled = onPressed != null && !isLoading;
    final bg = outlined
        ? colors.surfaceCard
        : (destructive ? colors.expenseSoftBg : colors.brandSoftBg);
    final fg = destructive ? colors.expense : colors.brandText;
    final radius = BorderRadius.circular(borderRadius);

    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: outlined ? BorderSide(color: fg) : BorderSide.none,
        ),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: radius,
          child: Container(
            width: fullWidth ? double.infinity : null,
            constraints: BoxConstraints(minHeight: minHeight),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isLoading) ...[
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(fg),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.labelMedium(color: fg)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
