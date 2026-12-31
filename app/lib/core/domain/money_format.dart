/// Pure-Dart exact integer-cent monetary formatting (CNY, max ¥999,999,999.99).
final class CashewMoneyFormat {
  CashewMoneyFormat._();

  /// Maximum single-record amount in cents per `docs/design.md` §4.2 (¥999,999,999.99).
  static const int maxSingleAmountCent = 99999999999;

  static int? parseInputCents(String input) {
    final match = RegExp(
      r'^¥?(\d{1,9}|\d{1,3}(?:,\d{3}){1,2})(?:\.(\d{1,2}))?$',
    ).firstMatch(input.trim());
    if (match == null) return null;
    final yuan = int.parse(match[1]!.replaceAll(',', ''));
    return yuan * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  }

  /// Formats integer cents into exact decimal CNY text without floating point.
  static String formatCents(
    int cents, {
    bool includeCurrencySymbol = true,
    bool showPlusSign = false,
    bool useGrouping = true,
  }) {
    final isNegative = cents < 0;
    final yuan = (cents ~/ 100).abs();
    final fen = cents.remainder(100).abs();

    final yuanStr = useGrouping
        ? _addThousandsSeparator(yuan.toString())
        : yuan.toString();
    final fenStr = fen.toString().padLeft(2, '0');
    final prefix = isNegative ? '-' : (showPlusSign && cents > 0 ? '+' : '');
    final symbol = includeCurrencySymbol ? '¥' : '';
    return '$prefix$symbol$yuanStr.$fenStr';
  }

  static String _addThousandsSeparator(String digits) {
    if (digits.length <= 3) return digits;
    final buf = StringBuffer();
    final firstGroupLen = digits.length % 3;
    if (firstGroupLen > 0) {
      buf.write(digits.substring(0, firstGroupLen));
      if (digits.length > firstGroupLen) {
        buf.write(',');
      }
    }
    for (var i = firstGroupLen; i < digits.length; i += 3) {
      buf.write(digits.substring(i, i + 3));
      if (i + 3 < digits.length) {
        buf.write(',');
      }
    }
    return buf.toString();
  }
}
