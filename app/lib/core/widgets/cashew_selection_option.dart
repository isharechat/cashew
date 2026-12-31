import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Geometric single-selection radio indicator used in option picker sheets.
///
/// Renders a crisp hollow ring when unselected and a tinted ring with a solid
/// centered dot when selected (no bare checkmark glyph), matching Figma
/// `Comp/Select/OptionItem` (`Light / Dark AA`).
class CashewRadioIndicator extends StatelessWidget {
  const CashewRadioIndicator({
    super.key,
    required this.selected,
    this.size = 20,
  });

  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unselectedBorder = isDark
        ? colors.borderSubtle
        : const Color(0xFFCBD5E1);
    final accent = colors.brandText;
    final dotSize = size * 0.5;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.transparent,
        border: Border.all(
          color: selected ? accent : unselectedBorder,
          width: selected ? 2 : 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: AnimatedScale(
        scale: selected ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: Container(
          width: dotSize,
          height: dotSize,
          decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
        ),
      ),
    );
  }
}

/// Unified single-select option card row matching Figma
/// `Comp/Select/OptionItem` (`Light / Dark AA`).
///
/// Unselected options use `surfaceCard` + hairline border + hollow ring;
/// selected options highlight with `brandSoftBg` + `1.5px` brand border +
/// `w600` brand label + [CashewRadioIndicator] solid dot.
class CashewSelectOptionTile extends StatelessWidget {
  const CashewSelectOptionTile({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.borderRadius = 14,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool selected;
  final VoidCallback onTap;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final radius = BorderRadius.circular(borderRadius);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: selected ? colors.brandSoftBg : colors.surfaceCard,
              borderRadius: radius,
              border: Border.all(
                color: selected ? colors.brandText : colors.borderHairline,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CashewTypography.cjk(
                          fontSize: 14.5,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: selected ? colors.brandText : colors.ink,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                CashewRadioIndicator(selected: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
