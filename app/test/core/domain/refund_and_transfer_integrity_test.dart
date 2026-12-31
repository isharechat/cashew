import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, dynamic> cases;

  setUpAll(() {
    final file = File(
      '../docs/contracts/fixtures/financial-truth-fixtures.json',
    );
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    cases = decoded['cases'] as Map<String, dynamic>;
  });

  group('Refund category attribution, account crediting, and transfer delete restoration', () {
    test('refund folds into original expense month (Qianji mode) and credits destination account', () {
      final accounts = [
        const BalanceAccountInput(
          id: 'acc_cc',
          accountGroup: 'credit',
          includeInNetWorth: true,
          openingBalanceCent: 0,
        ),
        const BalanceAccountInput(
          id: 'acc_debit',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: 50000,
          openingEffectiveDate: '2026-02-01',
        ),
      ];

      final txns = [
        const BalanceTransactionInput(
          id: 'exp_orig_1',
          scope: 'ledger',
          ledgerId: 'ledger_daily',
          type: 'expense',
          amountCent: 10000,
          accountId: 'acc_cc',
          categoryId: 'cat_dining',
          bizDate: '2026-02-26',
        ),
        const BalanceTransactionInput(
          id: 'ref_1',
          scope: 'ledger',
          ledgerId: 'ledger_daily',
          type: 'refund',
          amountCent: 4000,
          accountId: 'acc_debit',
          categoryId: null,
          originalTransactionId: 'exp_orig_1',
          bizDate: '2026-02-28',
        ),
        const BalanceTransactionInput(
          id: 'ref_2',
          scope: 'ledger',
          ledgerId: 'ledger_daily',
          type: 'refund',
          amountCent: 6000,
          accountId: 'acc_cc',
          categoryId: null,
          originalTransactionId: 'exp_orig_1',
          bizDate: '2026-03-02',
        ),
      ];

      // 1. Category net expenses by month: both refunds offset original Feb expense to 0 (hidden).
      final febByCat = AccountBalanceEngine.computeLedgerCategoryNetExpenses(
        ledgerId: 'ledger_daily',
        yearMonth: '2026-02',
        transactions: txns,
      );
      expect(febByCat['cat_dining'], isNull);

      final marByCat = AccountBalanceEngine.computeLedgerCategoryNetExpenses(
        ledgerId: 'ledger_daily',
        yearMonth: '2026-03',
        transactions: txns,
      );
      expect(marByCat['cat_dining'], isNull);

      // 2. Account balances: refund still credits its ACTUAL destination account.
      final overview = AccountBalanceEngine.computeNetWorthOverview(
        accounts: accounts,
        transactions: txns,
        adjustments: const [],
        asOfDate: '2026-03-15',
      );
      expect(overview.balanceCentByAccountId['acc_cc'], -4000); // -10000 + 6000
      expect(
        overview.balanceCentByAccountId['acc_debit'],
        54000,
      ); // 50000 + 4000

      // 3. Reclassify original expense from cat_dining -> cat_shopping with partial refund.
      final partialTxns = [
        const BalanceTransactionInput(
          id: 'exp_orig_1',
          scope: 'ledger',
          ledgerId: 'ledger_daily',
          type: 'expense',
          amountCent: 10000,
          accountId: 'acc_cc',
          categoryId: 'cat_shopping',
          bizDate: '2026-02-26',
        ),
        txns[1],
      ];
      final febAfter = AccountBalanceEngine.computeLedgerCategoryNetExpenses(
        ledgerId: 'ledger_daily',
        yearMonth: '2026-02',
        transactions: partialTxns,
      );
      expect(febAfter['cat_dining'], isNull);
      expect(febAfter['cat_shopping'], 6000);
    });

    test('soft-deleting a 100 yuan transfer restores both accounts with zero monthly income/expense impact', () {
      final accounts = [
        const BalanceAccountInput(
          id: 'acc_cmb_debit',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: 500000,
          openingEffectiveDate: '2026-03-01',
        ),
        const BalanceAccountInput(
          id: 'acc_alipay',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: 100000,
          openingEffectiveDate: '2026-03-01',
        ),
      ];

      final txExpense = const BalanceTransactionInput(
        id: 'tx1',
        scope: 'ledger',
        ledgerId: 'ledger_daily',
        type: 'expense',
        amountCent: 3500,
        accountId: 'acc_cmb_debit',
        categoryId: 'cat_dining',
        bizDate: '2026-03-05',
      );
      final txTransferActive = const BalanceTransactionInput(
        id: 'tx3',
        scope: 'user',
        ledgerId: 'ledger_daily',
        type: 'transfer',
        amountCent: 10000,
        accountId: 'acc_cmb_debit',
        toAccountId: 'acc_alipay',
        bizDate: '2026-03-10',
      );
      final txTransferDeleted = const BalanceTransactionInput(
        id: 'tx3',
        scope: 'user',
        ledgerId: 'ledger_daily',
        type: 'transfer',
        amountCent: 10000,
        accountId: 'acc_cmb_debit',
        toAccountId: 'acc_alipay',
        bizDate: '2026-03-10',
        deletedAt: '2026-03-12T10:00:00+08:00',
      );

      final beforeOverview = AccountBalanceEngine.computeNetWorthOverview(
        accounts: accounts,
        transactions: [txExpense, txTransferActive],
        adjustments: const [],
        asOfDate: '2026-03-15',
      );
      final beforeSummary = AccountBalanceEngine.computeLedgerMonthlySummary(
        ledgerId: 'ledger_daily',
        yearMonth: '2026-03',
        transactions: [txExpense, txTransferActive],
      );

      final afterOverview = AccountBalanceEngine.computeNetWorthOverview(
        accounts: accounts,
        transactions: [txExpense, txTransferDeleted],
        adjustments: const [],
        asOfDate: '2026-03-15',
      );
      final afterSummary = AccountBalanceEngine.computeLedgerMonthlySummary(
        ledgerId: 'ledger_daily',
        yearMonth: '2026-03',
        transactions: [txExpense, txTransferDeleted],
      );

      expect(beforeOverview.balanceCentByAccountId['acc_cmb_debit'], 486500);
      expect(beforeOverview.balanceCentByAccountId['acc_alipay'], 110000);
      expect(afterOverview.balanceCentByAccountId['acc_cmb_debit'], 496500);
      expect(afterOverview.balanceCentByAccountId['acc_alipay'], 100000);
      expect(afterOverview.netWorthCent, beforeOverview.netWorthCent);

      expect(beforeSummary.incomeCent, 0);
      expect(beforeSummary.expenseCent, 3500);
      expect(afterSummary.incomeCent, 0);
      expect(afterSummary.expenseCent, 3500);
    });
  });
}
