import 'package:material_ui/material_ui.dart';

import '../domain/calculator_engine.dart';
import '../domain/money_format.dart';
import '../theme/theme.dart';
import 'cashew_header_icon_button.dart';
import 'cashew_qianji_keypad.dart';

/// Outcome of [CashewAmountKeypadSheet.show].
///
/// A `null` future result means the sheet was dismissed without change;
/// `cents == null` means the value was explicitly cleared.
class CashewAmountPick {
  const CashewAmountPick(this.cents);

  final int? cents;
}

/// Shared amount entry sheet backed by [CashewQianjiKeypad] and
/// [CalculatorEngine], so every money input in the app uses the app's custom
/// keypad instead of the platform keyboard.
class CashewAmountKeypadSheet extends StatefulWidget {
  const CashewAmountKeypadSheet({
    super.key,
    this.title = '输入金额',
    this.initialCent,
    this.allowZero = false,
    this.allowClear = false,
    this.clearLabel = '清零',
    this.saveLabel = '确定',
    this.maxCent = CashewMoneyFormat.maxSingleAmountCent,
    this.overflowMessage,
    this.sheetKey,
    this.closeKey,
    this.displayKey,
    this.errorKey,
    this.confirmKey,
    this.clearKey,
  });

  final String title;
  final int? initialCent;
  final bool allowZero;

  /// When true the secondary key pops an explicitly cleared result instead of
  /// clearing the in-progress expression.
  final bool allowClear;
  final String clearLabel;
  final String saveLabel;
  final int maxCent;
  final String? overflowMessage;
  final Key? sheetKey;
  final Key? closeKey;
  final Key? displayKey;
  final Key? errorKey;
  final Key? confirmKey;
  final Key? clearKey;

  static Future<CashewAmountPick?> show(
    BuildContext context, {
    String title = '输入金额',
    int? initialCent,
    bool allowZero = false,
    bool allowClear = false,
    String clearLabel = '清零',
    String saveLabel = '确定',
    int maxCent = CashewMoneyFormat.maxSingleAmountCent,
    String? overflowMessage,
    Key? sheetKey,
    Key? closeKey,
    Key? displayKey,
    Key? errorKey,
    Key? confirmKey,
    Key? clearKey,
  }) {
    return showModalBottomSheet<CashewAmountPick>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => CashewAmountKeypadSheet(
        title: title,
        initialCent: initialCent,
        allowZero: allowZero,
        allowClear: allowClear,
        clearLabel: clearLabel,
        saveLabel: saveLabel,
        maxCent: maxCent,
        overflowMessage: overflowMessage,
        sheetKey: sheetKey,
        closeKey: closeKey,
        displayKey: displayKey,
        errorKey: errorKey,
        confirmKey: confirmKey,
        clearKey: clearKey,
      ),
    );
  }

  @override
  State<CashewAmountKeypadSheet> createState() =>
      _CashewAmountKeypadSheetState();
}

class _CashewAmountKeypadSheetState extends State<CashewAmountKeypadSheet> {
  late final CalculatorEngine _engine = CalculatorEngine(
    allowZero: widget.allowZero,
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialCent != null) _engine.setFromCents(widget.initialCent!);
  }

  void _onKey(String key) {
    setState(() {
      _engine.pressKey(key);
      _error = null;
    });
  }

  void _onSecondary() {
    if (widget.allowClear) {
      Navigator.of(context).pop(const CashewAmountPick(null));
      return;
    }
    setState(() {
      _engine.clear();
      _error = null;
    });
  }

  String _overflowText() =>
      widget.overflowMessage ??
      '单笔金额不可超过 ${CashewMoneyFormat.formatCents(widget.maxCent)}';

  String _errorText(CalculatorError? error) => switch (error) {
    CalculatorError.amountOverflow => _overflowText(),
    CalculatorError.invalidExpression => '表达式无效，请重新输入',
    _ => widget.allowZero ? '请输入有效金额' : '请输入大于 ¥0.00 的金额',
  };

  void _onConfirm() {
    final eval = _engine.evaluateForSave();
    if (!eval.isValid) {
      setState(() => _error = _errorText(eval.error));
      return;
    }
    final cents = eval.amountCent!;
    if (cents > widget.maxCent) {
      setState(() => _error = _overflowText());
      return;
    }
    Navigator.of(context).pop(CashewAmountPick(cents));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      key: widget.sheetKey,
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: CashewTypography.drawerTitle(color: colors.ink),
                  ),
                ),
                CashewHeaderIconButton.close(
                  key: widget.closeKey,
                  backgroundColor: colors.segmentedTrack,
                  elevated: false,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: colors.segmentedTrack,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Text(
                    'CNY',
                    style: CashewTypography.captionMedium(color: colors.ink3),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '¥${_engine.displayText}',
                          key: widget.displayKey,
                          maxLines: 1,
                          style: CashewTypography.numeric(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                _error!,
                key: widget.errorKey,
                style: CashewTypography.captionMedium(color: colors.expense),
              ),
            ),
          CashewQianjiKeypad(
            docked: true,
            saveLabel: widget.saveLabel,
            saveKey: widget.confirmKey,
            secondaryLabel: widget.clearLabel,
            secondaryKey: widget.clearKey,
            onSecondaryTap: _onSecondary,
            hasPendingExpression: _engine.hasPendingExpression,
            onKeyTap: _onKey,
            onSave: _onConfirm,
          ),
        ],
      ),
    );
  }
}
