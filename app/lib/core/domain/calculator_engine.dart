import 'money_format.dart';

enum CalculatorError { amountMustBePositive, amountOverflow, invalidExpression }

class CalculatorEvaluation {
  const CalculatorEvaluation({this.amountCent, this.error});

  final int? amountCent;
  final CalculatorError? error;

  bool get isValid => error == null && amountCent != null;
}

/// Exact integer-cent `+` / `−` calculator engine backing `QianjiKeypad`.
///
/// Uses `BigInt` internally during expression evaluation so intermediate or
/// boundary values never suffer IEEE-754 floating-point drift or 64-bit wrap.
class CalculatorEngine {
  CalculatorEngine({
    String initialText = '',
    this.allowZero = false,
    this.allowNegative = false,
  }) : _expression = initialText;

  static const String minusSymbol =
      '−'; // U+2212 MINUS SIGN (matches Figma 3:7)
  static const String plusSymbol = '+';
  static const String backspaceSymbol = '⌫';
  static const String toggleSignSymbol = '±';

  final bool allowZero;
  final bool allowNegative;
  String _expression;

  String get rawExpression => _expression;

  String get displayText => _expression.isEmpty ? '0.00' : _expression;

  bool get hasPendingExpression {
    final trimmed = _expression.trim();
    if (trimmed.isEmpty) return false;
    // Ignore leading minus if it ever existed; check for infix + or −
    for (var i = 1; i < trimmed.length; i++) {
      final ch = trimmed[i];
      if (ch == plusSymbol || ch == minusSymbol || ch == '-') {
        return true;
      }
    }
    return false;
  }

  void clear() {
    _expression = '';
  }

  void setFromCents(int cents) {
    if (cents == 0) {
      _expression = '';
      return;
    }
    if (cents < 0) {
      if (!allowNegative) {
        _expression = '';
        return;
      }
      _expression = CashewMoneyFormat.formatCents(
        cents,
        includeCurrencySymbol: false,
        useGrouping: false,
      );
      return;
    }
    _expression = CashewMoneyFormat.formatCents(
      cents,
      includeCurrencySymbol: false,
      useGrouping: false,
    );
  }

  /// Toggles the sign of the current value when [allowNegative] is enabled.
  void toggleSign() {
    if (!allowNegative) return;
    if (hasPendingExpression) {
      final eval = evaluateInPlace();
      if (!eval.isValid) return;
    }
    if (_expression.isEmpty || _expression == '0' || _expression == '0.00') {
      _expression = '-';
      return;
    }
    if (_expression.startsWith('-') || _expression.startsWith(minusSymbol)) {
      _expression = _expression.substring(1);
    } else {
      _expression = '-$_expression';
    }
  }

  void pressKey(String key) {
    if (key == toggleSignSymbol) {
      toggleSign();
      return;
    }
    if (key == backspaceSymbol) {
      if (_expression.isNotEmpty) {
        _expression = _expression.substring(0, _expression.length - 1);
      }
      return;
    }
    if (key == '-') {
      _pressOperator(minusSymbol);
      return;
    }
    if (key == plusSymbol || key == minusSymbol) {
      _pressOperator(key);
      return;
    }
    if (key == '.') {
      _pressDecimalPoint();
      return;
    }
    if (key.length == 1 && key.codeUnitAt(0) >= 48 && key.codeUnitAt(0) <= 57) {
      _pressDigit(key);
    }
  }

  void _pressOperator(String op) {
    if (_expression.isEmpty) {
      return;
    }
    if (_expression.length == 1 &&
        (_expression == '-' || _expression == minusSymbol)) {
      return;
    }
    final last = _expression[_expression.length - 1];
    if (last == plusSymbol || last == minusSymbol || last == '-') {
      _expression = '${_expression.substring(0, _expression.length - 1)}$op';
      return;
    }
    if (last == '.') {
      _expression = '${_expression.substring(0, _expression.length - 1)}$op';
      return;
    }
    _expression = '$_expression$op';
  }

  void _pressDecimalPoint() {
    final current = _currentOperand();
    if (current.contains('.')) return;
    if (current.isEmpty) {
      _expression = '${_expression}0.';
    } else {
      _expression = '$_expression.';
    }
  }

  void _pressDigit(String digit) {
    final current = _currentOperand();
    final dotIndex = current.indexOf('.');
    if (dotIndex != -1) {
      // Max 2 decimal places per operand.
      final decimals = current.length - dotIndex - 1;
      if (decimals >= 2) return;
      _expression = '$_expression$digit';
      return;
    }

    // Limit integer part to 10 digits (max single amount is 9 digits: 999,999,999.99)
    // Allow 10 digits so user can enter 1000000000 and see explicit overflow feedback.
    if (current.length >= 10) return;

    if (current == '0') {
      _expression = '${_expression.substring(0, _expression.length - 1)}$digit';
    } else {
      _expression = '$_expression$digit';
    }
  }

  String _currentOperand() {
    var lastOpIdx = -1;
    for (var i = 0; i < _expression.length; i++) {
      final ch = _expression[i];
      if (ch == plusSymbol || ch == minusSymbol || ch == '-') {
        lastOpIdx = i;
      }
    }
    return _expression.substring(lastOpIdx + 1);
  }

  /// Evaluates the expression in-place when user taps `=` (or before save).
  CalculatorEvaluation evaluateInPlace() {
    final eval = _evaluateInternal();
    if (eval.isValid) {
      _expression = eval.amountCent == 0
          ? ''
          : CashewMoneyFormat.formatCents(
              eval.amountCent!,
              includeCurrencySymbol: false,
              useGrouping: false,
            );
    }
    return eval;
  }

  /// Evaluates the current expression and validates sign & max single-record bounds.
  CalculatorEvaluation evaluateForSave() {
    final eval = evaluateInPlace();
    if (!eval.isValid) return eval;
    final cents = eval.amountCent!;
    if (cents < 0 && !allowNegative) {
      return const CalculatorEvaluation(
        error: CalculatorError.amountMustBePositive,
      );
    }
    if (cents == 0 && !allowZero) {
      return const CalculatorEvaluation(
        error: CalculatorError.amountMustBePositive,
      );
    }
    if (cents.abs() > CashewMoneyFormat.maxSingleAmountCent) {
      return const CalculatorEvaluation(error: CalculatorError.amountOverflow);
    }
    return eval;
  }

  CalculatorEvaluation _evaluateInternal() {
    var expr = _expression.trim();
    if (expr.isEmpty) {
      if (allowZero) {
        return const CalculatorEvaluation(amountCent: 0);
      }
      return const CalculatorEvaluation(
        error: CalculatorError.amountMustBePositive,
      );
    }

    // Strip trailing dangling operator.
    while (expr.isNotEmpty &&
        (expr.endsWith(plusSymbol) ||
            expr.endsWith(minusSymbol) ||
            expr.endsWith('-'))) {
      expr = expr.substring(0, expr.length - 1);
    }
    if (expr.isEmpty) {
      if (allowZero) {
        return const CalculatorEvaluation(amountCent: 0);
      }
      return const CalculatorEvaluation(
        error: CalculatorError.amountMustBePositive,
      );
    }

    var total = BigInt.zero;
    var sign = BigInt.one;
    final tokenBuf = StringBuffer();

    bool flushToken() {
      final token = tokenBuf.toString();
      tokenBuf.clear();
      if (token.isEmpty) return true;
      final cents = _parseDecimalTokenToCents(token);
      if (cents == null) return false;
      total += sign * cents;
      return true;
    }

    for (var i = 0; i < expr.length; i++) {
      final ch = expr[i];
      if (ch == plusSymbol || ch == minusSymbol || ch == '-') {
        if (!flushToken()) {
          return const CalculatorEvaluation(
            error: CalculatorError.invalidExpression,
          );
        }
        sign = ch == plusSymbol ? BigInt.one : -BigInt.one;
      } else {
        tokenBuf.write(ch);
      }
    }

    if (!flushToken()) {
      return const CalculatorEvaluation(
        error: CalculatorError.invalidExpression,
      );
    }

    final maxAllowed = BigInt.from(CashewMoneyFormat.maxSingleAmountCent);
    if (total.abs() > maxAllowed) {
      return const CalculatorEvaluation(error: CalculatorError.amountOverflow);
    }
    if (total < BigInt.zero && !allowNegative) {
      return const CalculatorEvaluation(
        error: CalculatorError.amountMustBePositive,
      );
    }
    if (total == BigInt.zero && !allowZero) {
      return const CalculatorEvaluation(
        error: CalculatorError.amountMustBePositive,
      );
    }

    return CalculatorEvaluation(amountCent: total.toInt());
  }

  static BigInt? _parseDecimalTokenToCents(String token) {
    final normalized = token.endsWith('.')
        ? token.substring(0, token.length - 1)
        : token;
    if (normalized.isEmpty) return BigInt.zero;
    final parts = normalized.split('.');
    if (parts.length > 2) return null;
    final intStr = parts[0].isEmpty ? '0' : parts[0];
    final fracStr = parts.length == 2 ? parts[1] : '';
    if (fracStr.length > 2) return null;
    final intVal = BigInt.tryParse(intStr);
    if (intVal == null) return null;
    final paddedFrac = fracStr.padRight(2, '0');
    final fracVal = BigInt.tryParse(paddedFrac);
    if (fracVal == null) return null;
    return intVal * BigInt.from(100) + fracVal;
  }
}
