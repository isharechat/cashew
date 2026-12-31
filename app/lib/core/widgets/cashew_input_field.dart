import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Standard Cashew form input field with WCAG 2.2 AA contrast.
///
/// Uses pure `#FFFFFF` fill in Light mode so `#64748B` placeholder satisfies
/// `CODING_STANDARDS.md` §1.2 (4.76:1), and `#1E2736` fill with `#94A3B8`
/// placeholder in Dark mode.
class CashewInputField extends StatelessWidget {
  const CashewInputField({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.enabled = true,
    this.errorText,
    this.prefixIcon,
    this.suffix,
    this.onSubmitted,
    this.autofillHints,
  });

  final String label;
  final TextEditingController controller;
  final String? hintText;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool enabled;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: CashewTypography.labelMedium(color: colors.ink2)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          enabled: enabled,
          autofillHints: autofillHints,
          onSubmitted: onSubmitted,
          style: CashewTypography.body(color: colors.ink),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: colors.inputFill,
            hintText: hintText,
            hintStyle: CashewTypography.body(
              color: colors.inputPlaceholderOnWhite,
            ),
            prefixIcon: prefixIcon == null
                ? null
                : Icon(prefixIcon, size: 18, color: colors.ink3),
            suffixIcon: suffix,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CashewRadius.field),
              borderSide: BorderSide(
                color: hasError ? colors.expense : colors.borderSubtle,
                width: 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CashewRadius.field),
              borderSide: BorderSide(
                color: hasError ? colors.expense : colors.brandText,
                width: 1.5,
              ),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CashewRadius.field),
              borderSide: BorderSide(color: colors.borderHairline, width: 1),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: CashewTypography.caption(color: colors.expense),
          ),
        ],
      ],
    );
  }
}

/// Pill segmented control matching Figma `SegmentedType` (`3:292` / `3:612`).
class CashewSegmentedControl<T> extends StatelessWidget {
  const CashewSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 36,
    this.selectedColor,
  });

  final Color? selectedColor;
  final List<({T value, String label})> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.segmentedTrack,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Row(
        children: [
          for (final segment in segments)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(segment.value),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: segment.value == selected
                        ? colors.surfaceCard
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular((height - 6) / 2),
                    boxShadow: segment.value == selected
                        ? [
                            BoxShadow(
                              color: colors.shadowAmbient,
                              offset: const Offset(0, 1),
                              blurRadius: 3,
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    segment.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        CashewTypography.labelMedium(
                          color: segment.value == selected
                              ? selectedColor ?? colors.brandText
                              : colors.ink2,
                        ).copyWith(
                          fontWeight: segment.value == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
