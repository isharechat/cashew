import 'package:material_ui/material_ui.dart';

import '../domain/calculator_engine.dart';
import '../theme/theme.dart';

/// 1:1 restoration of `Comp/QianjiKeypad` (`3:80`) & `QianjiKeypadDock` (`3:414`).
///
/// 4×4 grid (`1 2 3 ⌫`, `4 5 6 −`, `7 8 9 +`, `再记 0 . 保存/=`) backed by
/// exact integer-cent [CalculatorEngine].
class CashewQianjiKeypad extends StatelessWidget {
  const CashewQianjiKeypad({
    super.key,
    required this.onKeyTap,
    required this.onSave,
    this.onSaveAndContinue,
    this.hasPendingExpression = false,
    this.docked = false,
    this.keyHeight = 46,
    this.digitFontSize = 21,
    this.saveLabel = '保存',
    this.saveKey,
    this.secondaryLabel = '再记',
    this.secondaryKey,
    this.onSecondaryTap,
  });

  final ValueChanged<String> onKeyTap;
  final VoidCallback onSave;
  final VoidCallback? onSaveAndContinue;
  final bool hasPendingExpression;
  final bool docked;
  final double keyHeight;
  final double digitFontSize;
  final String saveLabel;
  final Key? saveKey;
  final String secondaryLabel;
  final Key? secondaryKey;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final bottomInset = docked
        ? (MediaQuery.paddingOf(context).bottom + 8).clamp(16.0, 44.0)
        : 12.0;

    return Container(
      decoration: BoxDecoration(
        color: colors.keypadDock,
        borderRadius: docked
            ? const BorderRadius.vertical(
                top: Radius.circular(CashewRadius.keypadDockTop),
              )
            : BorderRadius.circular(CashewRadius.card),
      ),
      padding: EdgeInsets.fromLTRB(
        docked ? 14 : 12,
        docked ? 14 : 12,
        docked ? 14 : 12,
        bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildRow([
            _digitKey(context, '1'),
            _digitKey(context, '2'),
            _digitKey(context, '3'),
            _backspaceKey(context),
          ]),
          const SizedBox(height: CashewSpacing.s2),
          _buildRow([
            _digitKey(context, '4'),
            _digitKey(context, '5'),
            _digitKey(context, '6'),
            _digitKey(context, CalculatorEngine.minusSymbol),
          ]),
          const SizedBox(height: CashewSpacing.s2),
          _buildRow([
            _digitKey(context, '7'),
            _digitKey(context, '8'),
            _digitKey(context, '9'),
            _digitKey(context, CalculatorEngine.plusSymbol),
          ]),
          const SizedBox(height: CashewSpacing.s2),
          _buildRow([
            _secondaryTextKey(
              context,
              label: secondaryLabel,
              key: secondaryKey,
              onTap: onSecondaryTap ?? onSaveAndContinue ?? onSave,
            ),
            _digitKey(context, '0'),
            _digitKey(context, '.'),
            _saveKey(context),
          ]),
        ],
      ),
    );
  }

  Widget _buildRow(List<Widget> children) {
    return Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: CashewSpacing.s2),
          Expanded(child: children[i]),
        ],
      ],
    );
  }

  Widget _digitKey(BuildContext context, String label) {
    final colors = context.cashewColors;
    return _KeypadTile(
      key: Key('keypad_key_$label'),
      height: keyHeight,
      backgroundColor: colors.keypadKeyFill,
      onTap: () => onKeyTap(label),
      child: Text(
        label,
        style: CashewTypography.keypadDigit(
          color: colors.ink,
          fontSize: digitFontSize,
        ),
      ),
    );
  }

  Widget _backspaceKey(BuildContext context) {
    final colors = context.cashewColors;
    return _KeypadTile(
      key: const Key('keypad_key_backspace'),
      height: keyHeight,
      backgroundColor: colors.keypadKeyFill,
      onTap: () => onKeyTap(CalculatorEngine.backspaceSymbol),
      child: Icon(Icons.backspace_outlined, size: 20, color: colors.ink),
    );
  }

  Widget _secondaryTextKey(
    BuildContext context, {
    required String label,
    required VoidCallback onTap,
    Key? key,
  }) {
    final colors = context.cashewColors;
    final isSymbol = label.length == 1;
    return _KeypadTile(
      key: key ?? const Key('keypad_key_save_continue'),
      height: keyHeight,
      backgroundColor: colors.keypadKeyFill,
      onTap: onTap,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: isSymbol
            ? CashewTypography.keypadDigit(
                color: colors.ink,
                fontSize: digitFontSize,
              )
            : CashewTypography.cjk(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: colors.ink,
              ),
      ),
    );
  }

  Widget _saveKey(BuildContext context) {
    final colors = context.cashewColors;
    final label = hasPendingExpression ? '=' : saveLabel;
    return _KeypadTile(
      key: saveKey ?? const Key('keypad_key_save'),
      height: keyHeight,
      gradient: colors.primaryGradient,
      shadowColor: colors.shadowHeroBlue,
      onTap: onSave,
      child: Text(
        label,
        maxLines: 1,
        style: hasPendingExpression
            ? CashewTypography.keypadDigit(
                color: Colors.white,
                fontSize: digitFontSize,
              )
            : CashewTypography.cjk(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
      ),
    );
  }
}

class _KeypadTile extends StatelessWidget {
  const _KeypadTile({
    super.key,
    required this.height,
    required this.onTap,
    required this.child,
    this.backgroundColor,
    this.gradient,
    this.shadowColor,
  });

  final double height;
  final VoidCallback onTap;
  final Widget child;
  final Color? backgroundColor;
  final Gradient? gradient;
  final Color? shadowColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    const radius = BorderRadius.all(Radius.circular(CashewRadius.keypadKey));

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: gradient == null ? backgroundColor : null,
        gradient: gradient,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: shadowColor ?? colors.shadowAmbient,
            offset: const Offset(0, 2),
            blurRadius: gradient != null ? 10 : 3,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Center(child: child),
        ),
      ),
    );
  }
}
