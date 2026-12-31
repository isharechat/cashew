import 'package:cashew_app/core/domain/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalculatorEngine zero & signed support', () {
    test('defaults reject zero and negative values (unchanged)', () {
      final eng = CalculatorEngine();
      expect(eng.evaluateForSave().error, CalculatorError.amountMustBePositive);

      eng.toggleSign();
      expect(eng.rawExpression, isEmpty);

      eng.setFromCents(-500);
      expect(eng.rawExpression, isEmpty);
    });

    test('allowZero permits empty, 0, and expression evaluating to 0', () {
      final eng = CalculatorEngine(allowZero: true);
      expect(eng.evaluateForSave().amountCent, 0);

      eng.pressKey('5');
      eng.pressKey(CalculatorEngine.minusSymbol);
      eng.pressKey('5');
      expect(eng.evaluateForSave().amountCent, 0);
    });

    test(
      'allowNegative supports sign toggle, negative input, and expressions',
      () {
        final eng = CalculatorEngine(allowZero: true, allowNegative: true);

        // Toggle on empty -> leading minus, then digits
        eng.toggleSign();
        eng.pressKey('5');
        eng.pressKey('0');
        expect(eng.evaluateForSave().amountCent, -5000);

        // Toggle back to positive
        eng.toggleSign();
        expect(eng.evaluateForSave().amountCent, 5000);

        // Toggle on pending expression evaluates first then flips sign
        eng.pressKey(CalculatorEngine.plusSymbol);
        eng.pressKey('2');
        eng.pressKey('5');
        eng.toggleSign();
        expect(eng.rawExpression, '-75.00');
        expect(eng.evaluateForSave().amountCent, -7500);

        // setFromCents preserves negative sign
        eng.setFromCents(-123456);
        expect(eng.rawExpression, '-1234.56');
        expect(eng.evaluateForSave().amountCent, -123456);

        // Dangling sign with allowZero evaluates to 0
        eng.clear();
        eng.toggleSign();
        expect(eng.evaluateForSave().amountCent, 0);
      },
    );

    test('allowNegative enforces absolute max amount bound', () {
      final eng = CalculatorEngine(allowZero: true, allowNegative: true);
      eng.toggleSign();
      for (final ch in '1000000000'.split('')) {
        eng.pressKey(ch);
      }
      expect(eng.evaluateForSave().error, CalculatorError.amountOverflow);
    });
  });
}
