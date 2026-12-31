import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BalanceAccountInput acc({
    String id = 'a1',
    int opening = 100000,
    String? effectiveDate,
    bool includeInNetWorth = true,
    String? archivedAt,
    String? deletedAt,
  }) => BalanceAccountInput(
    id: id,
    accountGroup: 'fund',
    includeInNetWorth: includeInNetWorth,
    openingBalanceCent: opening,
    openingEffectiveDate: effectiveDate,
    archivedAt: archivedAt,
    deletedAt: deletedAt,
  );

  group('AccountBalanceEngine.computePeriodBalanceSummary', () {
    test(
      'returns null when accounts empty, all deleted, or reversed range',
      () {
        expect(
          AccountBalanceEngine.computePeriodBalanceSummary(
            accounts: const [],
            transactions: const [],
            adjustments: const [],
            todayBizDate: '2026-12-30',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
          ),
          isNull,
        );
        expect(
          AccountBalanceEngine.computePeriodBalanceSummary(
            accounts: [acc(deletedAt: '2026-12-01T00:00:00Z')],
            transactions: const [],
            adjustments: const [],
            todayBizDate: '2026-12-30',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
          ),
          isNull,
        );
        expect(
          AccountBalanceEngine.computePeriodBalanceSummary(
            accounts: [acc()],
            transactions: const [],
            adjustments: const [],
            todayBizDate: '2026-12-30',
            startDate: '2026-12-20',
            endDate: '2026-12-10',
          ),
          isNull,
        );
      },
    );

    test('computes month opening/closing/delta with transfer, adjustment, and actual-date refund', () {
      final a1 = acc(id: 'a1', opening: 100000, includeInNetWorth: false);
      final a2 = acc(
        id: 'a2',
        opening: 50000,
        archivedAt: '2026-11-20T00:00:00Z',
      );
      final txns = [
        // Nov expense on a1: -200.00 -> end of Nov a1=800.00, a2=500.00 (total 1300.00)
        const BalanceTransactionInput(
          id: 't1',
          type: 'expense',
          amountCent: 20000,
          bizDate: '2026-11-25',
          accountId: 'a1',
        ),
        // Cross-month refund arriving in Dec on a1: +50.00 (hits Dec, NOT Nov!)
        const BalanceTransactionInput(
          id: 't2',
          type: 'refund',
          amountCent: 5000,
          bizDate: '2026-12-05',
          accountId: 'a1',
          originalTransactionId: 't1',
        ),
        // Transfer between a1 and a2 in Dec: net 0 across both accounts
        const BalanceTransactionInput(
          id: 't3',
          type: 'transfer',
          amountCent: 10000,
          bizDate: '2026-12-10',
          scope: 'user',
          accountId: 'a1',
          toAccountId: 'a2',
        ),
        // Income in Dec on a2: +300.00
        const BalanceTransactionInput(
          id: 't4',
          type: 'income',
          amountCent: 30000,
          bizDate: '2026-12-15',
          accountId: 'a2',
        ),
        // Detached / masked ignored
        const BalanceTransactionInput(
          id: 't5',
          type: 'expense',
          amountCent: 99999,
          bizDate: '2026-12-16',
          accountId: 'a1',
          authorDetached: true,
        ),
        const BalanceTransactionInput(
          id: 't6',
          type: 'expense',
          amountCent: 88888,
          bizDate: '2026-12-16',
          accountId: 'a1',
          accountMasked: true,
        ),
      ];
      final adjs = [
        // Dec reconciliation adjustment on a1: -25.00
        const BalanceAdjustmentInput(
          id: 'adj1',
          accountId: 'a1',
          deltaCent: -2500,
          effectiveDate: '2026-12-20',
        ),
      ];

      final dec = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: [a1, a2],
        transactions: txns,
        adjustments: adjs,
        todayBizDate: '2026-12-30',
        startDate: '2026-12-01',
        endDate: '2026-12-31',
      )!;
      expect(dec.openingBalanceCent, 130000);
      // Dec delta: +50 (refund) + 300 (income) - 25 (adj) = +325.00
      expect(dec.deltaCent, 32500);
      expect(dec.closingBalanceCent, 162500);
      expect(dec.hasFutureRecords, isFalse);

      // Single account a1 sees transfer out (-100)
      final decA1 = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: [a1],
        transactions: txns,
        adjustments: adjs,
        todayBizDate: '2026-12-30',
        startDate: '2026-12-01',
        endDate: '2026-12-31',
      )!;
      expect(decA1.openingBalanceCent, 80000);
      expect(decA1.closingBalanceCent, 72500); // 800 + 50 - 100 - 25
      expect(decA1.deltaCent, -7500);
    });

    test('handles leap-year and year boundary previous-day opening', () {
      final a = acc(opening: 0);
      final txns = [
        const BalanceTransactionInput(
          id: 'leap',
          type: 'income',
          amountCent: 1200,
          bizDate: '2024-02-29',
          accountId: 'a1',
        ),
        const BalanceTransactionInput(
          id: 'nye',
          type: 'income',
          amountCent: 3400,
          bizDate: '2025-12-31',
          accountId: 'a1',
        ),
      ];

      final mar2024 = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: [a],
        transactions: txns,
        adjustments: const [],
        todayBizDate: '2026-12-30',
        startDate: '2024-03-01',
        endDate: '2024-03-31',
      )!;
      expect(mar2024.openingBalanceCent, 1200);
      expect(mar2024.closingBalanceCent, 1200);

      final jan2026 = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: [a],
        transactions: txns,
        adjustments: const [],
        todayBizDate: '2026-12-30',
        startDate: '2026-01-01',
        endDate: '2026-01-31',
      )!;
      expect(jan2026.openingBalanceCent, 4600);
      expect(jan2026.closingBalanceCent, 4600);
    });

    test('handles open-ended, single-sided, and future record badge rules', () {
      final a = acc(opening: 10000, effectiveDate: '2026-12-10');
      final txns = [
        // Before openingEffectiveDate -> ignored by engine
        const BalanceTransactionInput(
          id: 'pre',
          type: 'expense',
          amountCent: 5000,
          bizDate: '2026-12-01',
          accountId: 'a1',
        ),
        const BalanceTransactionInput(
          id: 'cur',
          type: 'expense',
          amountCent: 2000,
          bizDate: '2026-12-20',
          accountId: 'a1',
        ),
        const BalanceTransactionInput(
          id: 'fut',
          type: 'expense',
          amountCent: 3000,
          bizDate: '2026-12-31',
          accountId: 'a1',
        ),
      ];

      // All range: opening = openingBalanceCent, closing includes future 12-31
      final all = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: [a],
        transactions: txns,
        adjustments: const [],
        todayBizDate: '2026-12-30',
      )!;
      expect(all.openingBalanceCent, 10000);
      expect(all.closingBalanceCent, 5000);
      expect(all.deltaCent, -5000);
      expect(all.hasFutureRecords, isTrue);

      // Start-only: end defaults to todayBizDate (excludes 12-31)
      final startOnly = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: [a],
        transactions: txns,
        adjustments: const [],
        todayBizDate: '2026-12-30',
        startDate: '2026-12-01',
      )!;
      expect(startOnly.openingBalanceCent, 0);
      expect(startOnly.closingBalanceCent, 8000);
      expect(startOnly.deltaCent, 8000);
      expect(startOnly.effectiveEndDate, '2026-12-30');
      expect(startOnly.hasFutureRecords, isFalse);

      // End-only: opening = openingBalanceCent, end = 2026-12-25 (no future)
      final endOnly = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: [a],
        transactions: txns,
        adjustments: const [],
        todayBizDate: '2026-12-30',
        endDate: '2026-12-25',
      )!;
      expect(endOnly.openingBalanceCent, 10000);
      expect(endOnly.closingBalanceCent, 8000);
      expect(endOnly.hasFutureRecords, isFalse);
    });
  });
}
