import 'package:cashew_app/core/domain/credit_card_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CreditCardDerivedMetrics metrics({
    int opening = -10000,
    String today = '2026-06-20',
    bool configured = true,
    List<CreditCardTxEvent> transactions = const [],
  }) => CreditCardEngine.computeMetrics(
    account: CreditCardAccountInput(
      id: 'card',
      name: '信用卡',
      iconKey: 'bank_cmb',
      openingBalanceCent: opening,
      openingEffectiveDate: '2026-06-01',
      creditLimitCent: 100000,
      statementDay: configured ? 7 : null,
      dueDayRuleType: configured ? 'fixed_day' : null,
      dueDayRuleValue: configured ? 25 : null,
    ),
    transactions: transactions,
    adjustments: const [],
    asOfDate: today,
  );
  CreditCardTxEvent event(String id, String type, int cents, String date) =>
      CreditCardTxEvent(
        id: id,
        type: type,
        amountCent: cents,
        accountId: type == 'transfer' ? 'cash' : 'card',
        toAccountId: type == 'transfer' ? 'card' : null,
        bizDate: date,
        createdAt: '${date}T12:00:00+08:00',
      );

  test('statement labels distinguish unpaid, partial, overdue and settled', () {
    expect(metrics().statusBadgeText, '06/25 应还 ¥100.00');
    final partial = [event('pay', 'transfer', 1, '2026-06-08')];
    expect(metrics(transactions: partial).statusBadgeText, '06/25 剩 ¥99.99');
    expect(
      metrics(transactions: partial, today: '2026-06-26').statusBadgeText,
      '已逾期 · 剩 ¥99.99',
    );
    expect(
      metrics(
        transactions: [
          event('pay', 'transfer', 10000, '2026-06-08'),
          event('spend', 'expense', 3000, '2026-06-09'),
        ],
      ).statusBadgeText,
      '本期已还',
    );
    expect(metrics(opening: 0).statusBadgeText, isNull);
    expect(metrics(configured: false).statusBadgeText, isNull);
  });

  test(
    'privacy hides statement amounts and warning starts seven days before due',
    () {
      expect(metrics().statementStatusText(maskAmounts: true), '06/25 应还 ****');
      expect(metrics(today: '2026-06-17').isPaymentUrgent, isFalse);
      expect(metrics(today: '2026-06-18').isPaymentUrgent, isTrue);
      expect(metrics().isPaymentUrgent, isTrue);
      expect(metrics(today: '2026-06-26').isPaymentUrgent, isTrue);
    },
  );

  test(
    'available limit caps at credit limit on overpayment and remains zero above the limit',
    () {
      expect(metrics(opening: 5000).availableCreditCent, 100000);
      expect(metrics(opening: -150000).availableCreditCent, 0);
    },
  );

  test('statement range honors short months and statement-day inclusion', () {
    expect(
      CreditCardEngine.statementPeriod(
        '2026-03-31',
        31,
        inclusion: 'previous_cycle',
      ),
      (startDate: '2026-03-01', endDate: '2026-03-31'),
    );
    expect(
      CreditCardEngine.statementPeriod(
        '2026-03-31',
        31,
        inclusion: 'next_cycle',
      ),
      (startDate: '2026-02-28', endDate: '2026-03-30'),
    );
  });
}
