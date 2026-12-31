import 'package:cashew_app/core/domain/calculator_engine.dart';
import 'package:cashew_app/core/domain/money_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalculatorEngine exact integer-cent arithmetic', () {
    test('evaluates 0.1 + 0.2 to exact 30 cents with zero float drift', () {
      final engine = CalculatorEngine();
      for (final key in ['0', '.', '1', '+', '0', '.', '2']) {
        engine.pressKey(key);
      }
      expect(engine.hasPendingExpression, isTrue);

      final result = engine.evaluateForSave();
      expect(result.error, isNull);
      expect(result.amountCent, 30);
      expect(engine.displayText, '0.30');
    });

    test('supports chained + and U+2212 subtraction and backspace', () {
      final engine = CalculatorEngine();
      // 68.99 - 20.49 + 1.50 = 50.00 (5000 cents)
      for (final key in [
        '6',
        '8',
        '.',
        '9',
        '9',
        '−',
        '2',
        '0',
        '.',
        '4',
        '9',
        '+',
        '1',
        '.',
        '5',
        '9',
        '⌫',
        '0',
      ]) {
        engine.pressKey(key);
      }
      final result = engine.evaluateForSave();
      expect(result.error, isNull);
      expect(result.amountCent, 5000);
    });

    test('enforces max 2 decimal places per operand', () {
      final engine = CalculatorEngine();
      for (final key in ['1', '2', '.', '3', '4', '5', '6']) {
        engine.pressKey(key);
      }
      final result = engine.evaluateForSave();
      expect(result.error, isNull);
      expect(result.amountCent, 1234);
    });

    test('accepts max single amount ¥999,999,999.99 and rejects overflow', () {
      final maxEngine = CalculatorEngine();
      for (final ch in '999999999.99'.split('')) {
        maxEngine.pressKey(ch);
      }
      final maxResult = maxEngine.evaluateForSave();
      expect(maxResult.error, isNull);
      expect(maxResult.amountCent, CashewMoneyFormat.maxSingleAmountCent);
      expect(maxResult.amountCent, 99999999999);

      final overflowEngine = CalculatorEngine();
      for (final ch in '999999999.99+0.01'.split('')) {
        overflowEngine.pressKey(ch);
      }
      final overflowResult = overflowEngine.evaluateForSave();
      expect(overflowResult.error, CalculatorError.amountOverflow);
      expect(overflowResult.amountCent, isNull);
    });

    test('rejects zero or negative evaluated amounts on save', () {
      final zeroEngine = CalculatorEngine();
      expect(
        zeroEngine.evaluateForSave().error,
        CalculatorError.amountMustBePositive,
      );

      final negEngine = CalculatorEngine();
      for (final ch in '10−25'.split('')) {
        negEngine.pressKey(ch);
      }
      expect(
        negEngine.evaluateForSave().error,
        CalculatorError.amountMustBePositive,
      );
    });
  });

  group('CashewMoneyFormat exact cent formatting', () {
    test('formats standard, signed, and max-boundary amounts accurately', () {
      expect(CashewMoneyFormat.formatCents(0), '¥0.00');
      expect(CashewMoneyFormat.formatCents(5), '¥0.05');
      expect(CashewMoneyFormat.formatCents(6899), '¥68.99');
      expect(CashewMoneyFormat.formatCents(4470993), '¥44,709.93');
      expect(CashewMoneyFormat.formatCents(99999999999), '¥999,999,999.99');
      expect(CashewMoneyFormat.formatCents(-6899), '-¥68.99');
      expect(
        CashewMoneyFormat.formatCents(1200000, showPlusSign: true),
        '+¥12,000.00',
      );
      expect(
        CashewMoneyFormat.formatCents(3850, includeCurrencySymbol: false),
        '38.50',
      );
    });
  });
}
