import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Dropdown with the same label, surface and focus treatment as CashewInputField.
class CashewSelectField<T> extends StatelessWidget {
  const CashewSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: CashewTypography.labelMedium(color: colors.ink2)),
        const SizedBox(height: 6),
        DropdownButtonFormField<T>(
          // A dependent selection (e.g. category after changing type) must reset
          // the FormField's cached value along with the selected option.
          key: ValueKey(value),
          initialValue: value,
          isExpanded: true,
          style: CashewTypography.body(color: colors.ink),
          dropdownColor: colors.surfaceCard,
          icon: Icon(Icons.expand_more_rounded, color: colors.ink3, size: 22),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: colors.inputFill,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CashewRadius.field),
              borderSide: BorderSide(color: colors.borderSubtle),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CashewRadius.field),
              borderSide: BorderSide(color: colors.brandText, width: 1.5),
            ),
          ),
          items: items,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
