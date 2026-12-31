import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, dynamic> fixtures;

  setUpAll(() {
    final file = File(
      '../docs/contracts/fixtures/financial-truth-fixtures.json',
    );
    expect(
      file.existsSync(),
      isTrue,
      reason: 'Shared financial truth fixtures must exist',
    );
    fixtures = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  });

  test('opening takes effect on its business date', () {
    const account = BalanceAccountInput(
      id: 'cash',
      accountGroup: 'fund',
      includeInNetWorth: true,
      openingBalanceCent: 10000,
      openingEffectiveDate: '2027-01-01',
    );
    int balance(String date) => AccountBalanceEngine.computeAccountBalanceAsOf(
      account: account,
      transactions: const [],
      adjustments: const [],
      asOfDate: date,
    );
    expect(balance('2026-12-31'), 0);
    expect(balance('2027-01-01'), 10000);
  });

  test('asset totals above the signed 64-bit limit report overflow', () {
    final overview = AccountBalanceEngine.computeNetWorthOverview(
      accounts: const [
        BalanceAccountInput(
          id: 'a',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: 9223372036854775807,
        ),
        BalanceAccountInput(
          id: 'b',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: 1,
        ),
      ],
      transactions: const [],
      adjustments: const [],
      asOfDate: '2027-01-01',
    );
    expect(() => overview.totalAssetsCent, throwsRangeError);
  });

  group('AccountBalanceEngine against financial-truth-fixtures.json', () {
    test(
      'cross_ledger_same_card_balance matches exact independent truth cents',
      () {
        final cases = fixtures['cases'] as Map<String, dynamic>;
        final tc =
            cases['cross_ledger_same_card_balance'] as Map<String, dynamic>;
        final asOfDate = tc['as_of_date'] as String;

        final accounts = (tc['accounts'] as List<dynamic>).map((raw) {
          final m = raw as Map<String, dynamic>;
          return BalanceAccountInput(
            id: m['id'] as String,
            accountGroup: m['account_group'] as String,
            includeInNetWorth: m['include_in_net_worth'] as bool,
            openingBalanceCent: m['opening_balance_cent'] as int,
            openingEffectiveDate: m['opening_effective_date'] as String?,
          );
        }).toList();

        final txns = (tc['transactions'] as List<dynamic>).map((raw) {
          final m = raw as Map<String, dynamic>;
          return BalanceTransactionInput(
            id: m['id'] as String,
            scope: m['scope'] as String,
            ledgerId: m['ledger_id'] as String?,
            type: m['type'] as String,
            amountCent: m['amount_cent'] as int,
            accountId: m['account_id'] as String?,
            toAccountId: m['to_account_id'] as String?,
            bizDate: m['biz_date'] as String,
          );
        }).toList();

        final expected = tc['expected'] as Map<String, dynamic>;
        final expectedBalances =
            expected['account_balances_today_cent'] as Map<String, dynamic>;

        final overview = AccountBalanceEngine.computeNetWorthOverview(
          accounts: accounts,
          transactions: txns,
          adjustments: const [],
          asOfDate: asOfDate,
        );

        for (final entry in expectedBalances.entries) {
          expect(
            overview.balanceCentByAccountId[entry.key],
            entry.value as int,
            reason: 'Balance mismatch for ${entry.key}',
          );
        }
        expect(overview.totalAssetsCent, expected['total_assets_cent'] as int);
        expect(
          overview.totalLiabilitiesCent,
          expected['total_liabilities_cent'] as int,
        );
        expect(overview.netWorthCent, expected['net_worth_cent'] as int);
        expect(
          overview.futureTransactionIds,
          expected['future_dated_excluded_from_today_balance_ids'],
        );

        // Verify after deleting tx3 transfer: both sides revert, net worth unchanged
        final afterDeleteExpected =
            expected['after_delete_tx3_transfer'] as Map<String, dynamic>;
        final txnsWithoutTx3 = txns.where((t) => t.id != 'tx3').toList();
        final afterDelete = AccountBalanceEngine.computeNetWorthOverview(
          accounts: accounts,
          transactions: txnsWithoutTx3,
          adjustments: const [],
          asOfDate: asOfDate,
        );
        expect(
          afterDelete.balanceCentByAccountId['acc_cmb_debit'],
          afterDeleteExpected['acc_cmb_debit'] as int,
        );
        expect(
          afterDelete.balanceCentByAccountId['acc_alipay'],
          afterDeleteExpected['acc_alipay'] as int,
        );
        expect(
          afterDelete.netWorthCent,
          afterDeleteExpected['net_worth_cent'] as int,
        );

        // Verify ledger_daily monthly report excludes personal transfer and matches exact truth cents
        final reportExpected =
            expected['ledger_daily_month_report'] as Map<String, dynamic>;
        final summary = AccountBalanceEngine.computeLedgerMonthlySummary(
          ledgerId: 'ledger_daily',
          yearMonth: reportExpected['month'] as String,
          transactions: txns,
        );
        expect(summary.incomeCent, reportExpected['income_cent'] as int);
        expect(summary.expenseCent, reportExpected['expense_cent'] as int);
        expect(summary.balanceCent, reportExpected['balance_cent'] as int);
      },
    );

    test(
      'opening_balance_and_effective_date rules & guided backfill shift',
      () {
        final cases = fixtures['cases'] as Map<String, dynamic>;
        final tc =
            cases['opening_balance_and_effective_date'] as Map<String, dynamic>;

        // 1. Zero-balance account allows arbitrary early backfill
        final zeroCase = tc['zero_balance_account'] as Map<String, dynamic>;
        final zeroAcc = BalanceAccountInput(
          id: 'acc_zero',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: zeroCase['opening_balance_cent'] as int,
          openingEffectiveDate: zeroCase['opening_effective_date'] as String?,
        );
        expect(
          AccountBalanceEngine.isDateBeforeOpeningEffectiveDate(
            account: zeroAcc,
            bizDate: zeroCase['backfill_biz_date'] as String,
          ),
          isFalse,
        );

        // 2. Non-zero offline account rejects direct early tx before 2026-03-10
        final nonZeroCase =
            tc['nonzero_offline_account'] as Map<String, dynamic>;
        final nonZeroAcc = BalanceAccountInput(
          id: 'acc_offline',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: nonZeroCase['opening_balance_cent'] as int,
          openingEffectiveDate:
              nonZeroCase['opening_effective_date'] as String?,
        );
        expect(
          AccountBalanceEngine.isDateBeforeOpeningEffectiveDate(
            account: nonZeroAcc,
            bizDate: nonZeroCase['direct_early_tx_biz_date'] as String,
          ),
          isTrue,
        );

        // 3. Guided backfill shift & before/after opening balance review
        final shiftCase = tc['guided_backfill_shift'] as Map<String, dynamic>;
        final shiftAcc = BalanceAccountInput(
          id: 'acc_shift',
          accountGroup: 'fund',
          includeInNetWorth: true,
          openingBalanceCent: shiftCase['original_opening_balance_cent'] as int,
          openingEffectiveDate:
              shiftCase['original_opening_effective_date'] as String,
        );
        final preview = AccountBalanceEngine.buildOpeningDateShiftPreview(
          account: shiftAcc,
          existingTransactions: const [],
          existingAdjustments: const [],
          backfillTransactions: [
            BalanceTransactionInput(
              id: 'tx_backfill',
              type: 'expense',
              amountCent: shiftCase['backfill_expense_cent'] as int,
              accountId: 'acc_shift',
              bizDate: shiftCase['backfill_biz_date'] as String,
            ),
          ],
          proposedOpeningEffectiveDate:
              shiftCase['new_opening_effective_date'] as String,
          asOfDate: '2026-03-15',
        );
        expect(preview.previousOpeningBalanceCent, 100000);
        expect(
          preview.suggestedOpeningBalanceCent,
          shiftCase['new_opening_balance_cent'] as int,
        );
        expect(
          preview.balanceWithSuggestedOpeningCent,
          shiftCase['expected_balance_after_shift_cent'] as int,
        );
        expect(preview.balanceIfKeepOpeningCent, 80000);

        // Illegal forward shift later than earliest existing tx (2026-03-05 -> 2026-03-06) throws
        expect(
          () => AccountBalanceEngine.validateOpeningEffectiveDateChange(
            proposedOpeningEffectiveDate:
                shiftCase['illegal_forward_shift_date'] as String,
            earliestExistingEffectiveDate:
                shiftCase['backfill_biz_date'] as String,
          ),
          throwsA(
            isA<OpeningEffectiveDateViolationException>().having(
              (e) => e.errorCode,
              'errorCode',
              shiftCase['illegal_forward_shift_error_code'] as String,
            ),
          ),
        );
      },
    );

    test('includes archived accounts with remaining balance and excludes detached/masked/deleted records', () {
      const archivedAcc = BalanceAccountInput(
        id: 'acc_archived',
        accountGroup: 'fund',
        includeInNetWorth: true,
        openingBalanceCent: 30000,
        openingEffectiveDate: '2026-03-01',
        archivedAt: '2026-03-10T10:00:00+08:00',
      );
      final overview = AccountBalanceEngine.computeNetWorthOverview(
        accounts: const [archivedAcc],
        transactions: const [
          BalanceTransactionInput(
            id: 'tx_valid',
            type: 'income',
            amountCent: 5000,
            accountId: 'acc_archived',
            bizDate: '2026-03-05',
          ),
          BalanceTransactionInput(
            id: 'tx_detached',
            type: 'expense',
            amountCent: 9999,
            accountId: 'acc_archived',
            bizDate: '2026-03-06',
            authorDetached: true,
          ),
          BalanceTransactionInput(
            id: 'tx_masked',
            type: 'expense',
            amountCent: 8888,
            accountId: 'acc_archived',
            bizDate: '2026-03-06',
            accountMasked: true,
          ),
          BalanceTransactionInput(
            id: 'tx_deleted',
            type: 'expense',
            amountCent: 7777,
            accountId: 'acc_archived',
            bizDate: '2026-03-06',
            deletedAt: '2026-03-07T00:00:00+08:00',
          ),
        ],
        adjustments: const [
          BalanceAdjustmentInput(
            id: 'adj_1',
            accountId: 'acc_archived',
            deltaCent: -2000,
            effectiveDate: '2026-03-08',
          ),
        ],
        asOfDate: '2026-03-15',
      );

      expect(overview.balanceCentByAccountId['acc_archived'], 33000);
      expect(overview.totalAssetsCent, 33000);
      expect(overview.netWorthCent, 33000);
    });
  });
}
