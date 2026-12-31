import 'package:material_ui/material_ui.dart';

import '../domain/money_format.dart';
import '../theme/theme.dart';
import 'cashew_wheel_date_picker_sheet.dart';

/// Shared 07/29 page, field groups and inclusive date range.
class CashewTaskPage extends StatelessWidget {
  const CashewTaskPage({
    super.key,
    required this.title,
    required this.child,
    this.onCreate,
    required this.backKey,
    this.createKey,
    this.trailing,
  });
  final Key backKey;
  final Key? createKey;
  final Widget? trailing;

  final String title;
  final Widget child;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final hasAction = trailing != null || onCreate != null;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(14, 5, 16, hasAction ? 10 : 12),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        key: backKey,
                        onTap: () => Navigator.of(context).maybePop(),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Row(
                            children: [
                              Icon(
                                Icons.chevron_left_rounded,
                                color: colors.ink,
                                size: 20,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  title,
                                  style: CashewTypography.cjk(
                                    fontSize: hasAction ? 21 : 19,
                                    fontWeight: FontWeight.w600,
                                    color: colors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (trailing != null)
                      trailing!
                    else if (onCreate != null)
                      Semantics(
                        button: true,
                        child: GestureDetector(
                          key: createKey,
                          behavior: HitTestBehavior.opaque,
                          onTap: onCreate,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 82,
                                minHeight: 34,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                gradient: colors.primaryGradient,
                                borderRadius: BorderRadius.circular(
                                  CashewRadius.pill,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.shadowHeroBlue,
                                    offset: const Offset(0, 4),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Text(
                                  '+ 新建',
                                  style: CashewTypography.labelMedium(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class CashewFormCard extends StatelessWidget {
  const CashewFormCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Material(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            for (final (index, row) in children.indexed) ...[
              if (index > 0)
                Divider(height: 1, thickness: 1, color: colors.divider),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

class CashewFormRow extends StatelessWidget {
  const CashewFormRow({
    super.key,
    required this.label,
    required this.child,
    this.onTap,
  });
  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final name = Text(
      label,
      style: CashewTypography.primaryButton(color: colors.ink),
    );
    final field = Row(
      children: [
        Expanded(
          child: DefaultTextStyle(
            style: CashewTypography.body(color: colors.ink2),
            textAlign: TextAlign.right,
            child: child,
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, size: 16, color: colors.ink3),
        ],
      ],
    );
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <
                MediaQuery.textScalerOf(context).scale(280)) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [name, const SizedBox(height: 6), field],
                ),
              );
            }
            return Row(
              children: [
                name,
                const SizedBox(width: 12),
                Expanded(child: field),
              ],
            );
          },
        ),
      ),
    );
  }
}

class CashewDateRangeFields extends StatelessWidget {
  const CashewDateRangeFields({
    super.key,
    required this.keyPrefix,
    required this.start,
    required this.end,
    required this.onChanged,
  });
  final String keyPrefix;
  final String start;
  final String? end;
  final void Function(String start, String? end) onChanged;
  static String display(String iso) {
    final d = DateTime.parse(iso);
    return '${d.year}年${d.month}月${d.day}日';
  }

  Future<void> _pick(BuildContext context, bool isEnd) async {
    FocusScope.of(context).unfocus();
    final result = await CashewWheelDatePickerSheet.show(
      context,
      title: isEnd ? '选择截止日期' : '选择开始日期',
      initialIso: isEnd ? end ?? start : start,
      validate: (iso) {
        final first = isEnd ? start : iso;
        final last = isEnd ? iso : end;
        return last != null && last.compareTo(first) < 0
            ? '截止日期不能早于开始日期'
            : null;
      },
      onClear: isEnd ? () => onChanged(start, null) : null,
    );
    if (result != null && context.mounted) {
      onChanged(isEnd ? start : result, isEnd ? result : end);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      CashewFormRow(
        key: Key('${keyPrefix}_start_input'),
        label: '开始日期',
        onTap: () => _pick(context, false),
        child: Text(display(start)),
      ),
      Divider(height: 1, thickness: 1, color: context.cashewColors.divider),
      CashewFormRow(
        key: Key('${keyPrefix}_end_input'),
        label: '截止日期（可选）',
        onTap: () => _pick(context, true),
        child: Text(end == null ? '无截止日期' : display(end!)),
      ),
    ],
  );
}

class CashewTaskNameField extends StatelessWidget {
  const CashewTaskNameField({
    super.key,
    required this.controller,
    required this.fieldKey,
    required this.hint,
  });
  final TextEditingController controller;
  final Key fieldKey;
  final String hint;
  @override
  Widget build(BuildContext context) => TextField(
    key: fieldKey,
    controller: controller,
    textAlign: TextAlign.right,
    textInputAction: TextInputAction.next,
    style: CashewTypography.body(color: context.cashewColors.ink2),
    decoration: InputDecoration.collapsed(
      hintText: hint,
      hintStyle: CashewTypography.body(color: context.cashewColors.ink2),
    ),
  );
}

/// Keep the editable decimal text free of currency symbols and grouping.
class CashewTaskAmountField extends StatefulWidget {
  const CashewTaskAmountField({
    super.key,
    required this.controller,
    required this.fieldKey,
  });
  final TextEditingController controller;
  final Key fieldKey;
  @override
  State<CashewTaskAmountField> createState() => _CashewTaskAmountFieldState();
}

class _CashewTaskAmountFieldState extends State<CashewTaskAmountField> {
  final _amountFocus = FocusNode();
  @override
  void initState() {
    super.initState();
    _amountFocus.addListener(_formatAmount);
  }

  @override
  void dispose() {
    _amountFocus.dispose();
    super.dispose();
  }

  void _formatAmount() {
    final cents = CashewMoneyFormat.parseInputCents(widget.controller.text);
    if (cents == null) return;
    final editing = _amountFocus.hasFocus;
    final value = CashewMoneyFormat.formatCents(
      cents,
      includeCurrencySymbol: !editing,
      useGrouping: !editing,
    );
    widget.controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: widget.fieldKey,
    controller: widget.controller,
    focusNode: _amountFocus,
    textAlign: TextAlign.right,
    textInputAction: TextInputAction.done,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    style: CashewTypography.numeric(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: context.cashewColors.ink2,
    ),
    decoration: InputDecoration.collapsed(
      hintText: '请输入金额',
      hintStyle: CashewTypography.body(color: context.cashewColors.ink2),
    ),
  );
}
