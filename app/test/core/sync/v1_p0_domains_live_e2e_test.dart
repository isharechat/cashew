import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

/// Live E2E verification of ALL v1 P0 domains against real Spring Boot + PostgreSQL 16:
/// - Clear & Migrate ledger commands (preview -> commit -> sync -> balance conservation)
/// - CSV export -> authoritative online precheckCsv -> online importCsv roundtrip
/// - Account reconciliation adjustment & Credit Card opening split
/// - Saving plans CRUD, deposit progress sync & atomic account+bound plans archive across 2 devices
/// - Recurring tasks (yearly with month_of_year/day_of_year_month + endDate) synced across 2 devices
void main() {
  final liveServerUrl = Platform.environment['CASHEW_LIVE_SERVER_URL'];
  final inviteCode = Platform.environment['CASHEW_LIVE_INVITE_CODE'];

  test(
    'Live E2E: clear/migrate, CSV roundtrip, reconciliation, credit split, saving plans atomic archive, recurring yearly sync',
    () async {
      final serverUrl = liveServerUrl!;
      final tempDir = await Directory.systemTemp.createTemp(
        'cashew_v1_p0_live_e2e_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final db1 = CashewDatabase.openFile(File('${tempDir.path}/dev1.sqlite'));
      final db2 = CashewDatabase.openFile(File('${tempDir.path}/dev2.sqlite'));
      final api1 = CashewApiClient();
      final api2 = CashewApiClient();
      final ctrl1 = CashewAppController(database: db1, apiClient: api1);
      final ctrl2 = CashewAppController(database: db2, apiClient: api2);
      addTearDown(() async {
        ctrl1.dispose();
        ctrl2.dispose();
        api1.close();
        api2.close();
        await db1.close();
        await db2.close();
      });

      await ctrl1.initialize();
      await ctrl2.initialize();

      final suffix = const Uuid().v4().substring(0, 8);
      final email = 'p0live_$suffix@example.com';
      const password = 'LiveP0Pass123!';

      expect(await ctrl1.testServerConnection(serverUrl), isTrue);
      expect(
        await ctrl1.register(
          email: email,
          password: password,
          nickname: 'P0全链路测试',
          inviteCode: inviteCode,
        ),
        isTrue,
        reason: ctrl1.authError,
      );
      expect(await ctrl2.testServerConnection(serverUrl), isTrue);
      expect(
        await ctrl2.login(email: email, password: password),
        isTrue,
        reason: ctrl2.authError,
      );

      final srcLedgerId = ctrl1.selectedLedger!.id;
      final expCat = ctrl1.categories.firstWhere(
        (c) => c.kind == 'expense' && c.parentId == null,
      );
      final incCat = ctrl1.categories.firstWhere(
        (c) => c.kind == 'income' && c.parentId == null,
      );

      // 1. Create debit account & credit card, sync both devices
      final debitAcc = await ctrl1.createAccountOffline(
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_cmb',
        name: '招行主卡',
        includeInNetWorth: true,
        openingBalanceCent: 100000, // ¥1,000.00
      );
      final creditAcc = await ctrl1.createAccountOffline(
        accountGroup: 'credit',
        subType: 'credit_card',
        iconKey: 'bank_citic',
        name: '中信信用卡',
        includeInNetWorth: true,
        openingBalanceCent: -50000, // -¥500.00 debt
        creditLimitCent: 2000000,
        statementDay: 15,
        dueDayRule: const CreditCardDueDayRule(
          ruleType: 'days_after_statement',
          value: 20,
        ),
        statementDayInclusion: 'previous_cycle',
      );
      {
        final s = await ctrl1.syncNow();
        expect(
          s.succeeded,
          isTrue,
          reason: 'ctrl1 sync error: ${s.errorMessage}',
        );
      }

      // Use the most recent statement date in the business timezone.
      final today = DateTime.parse(ctrl1.todayBizDate);
      final statement = DateTime.utc(
        today.year,
        today.month - (today.day < 15 ? 1 : 0),
        15,
      );
      await ctrl1.confirmCreditCardOpeningSplit(
        accountId: creditAcc.id,
        baselineStatementDate: statement.toIso8601String().split('T').first,
        openingBilledDebtCent: 30000,
      );
      final refreshedCredit = ctrl1.accounts.firstWhere(
        (a) => a.id == creditAcc.id,
      );
      expect(refreshedCredit.debtBaselineState, 'confirmed');
      expect(refreshedCredit.openingBilledDebtCent, 30000);

      // 3. Target-balance reconciliation adjustment (¥1,000 -> ¥1,250 => delta +¥250)
      final adj = await ctrl1.createAccountAdjustment(
        accountId: debitAcc.id,
        targetBalanceCent: 125000,
        effectiveDate: ctrl1.todayBizDate,
        reason: '实连对账测试',
      );
      expect(adj.deltaCent, 25000);
      expect(
        ctrl1.netWorthOverview.balanceCentByAccountId[debitAcc.id],
        125000,
      );

      // 4. Saving plan + linked income + yearly recurring task with endDate -> sync to Device 2
      final plan = await ctrl1.createSavingPlan(
        name: '实连存钱计划',
        icon: 'compass',
        targetAmountCent: 200000,
        accountId: debitAcc.id,
        startDate: ctrl1.todayBizDate,
        endDate: '${today.year + 1}-12-31',
      );
      await ctrl1.createLedgerTransactionOffline(
        type: 'income',
        amountCent: 50000,
        accountId: debitAcc.id,
        categoryId: incCat.id,
        savingPlanId: plan.id,
        bizDate: ctrl1.todayBizDate,
        note: '实连存入',
      );
      await ctrl1.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 12000,
        accountId: debitAcc.id,
        categoryId: expCat.id,
        bizDate: ctrl1.todayBizDate,
        note: '实连午餐',
      );
      await ctrl1.saveRecurringTask(
        name: '实连年度任务',
        type: 'expense',
        amountCent: 19800,
        accountId: debitAcc.id,
        ledgerId: srcLedgerId,
        categoryId: expCat.id,
        rule: const RecurringRule(
          frequency: 'yearly',
          dayOfWeek: null,
          dayOfMonth: null,
          monthOfYear: 2,
          dayOfYearMonth: 28,
        ),
        startDate: '${today.year + 1}-01-01',
        endDate: '${today.year + 3}-12-31',
      );
      {
        final s = await ctrl1.syncNow();
        expect(
          s.succeeded,
          isTrue,
          reason: 'ctrl1 sync error: ${s.errorMessage}',
        );
      }

      // Device 2 pulls everything cleanly!
      expect((await ctrl2.syncNow()).succeeded, isTrue);
      expect(ctrl2.savingPlans.any((p) => p.id == plan.id), isTrue);
      expect(
        ctrl2.recurringTasks.any(
          (r) =>
              r.name == '实连年度任务' &&
              r.rule.frequency == 'yearly' &&
              r.rule.monthOfYear == 2 &&
              r.rule.dayOfYearMonth == 28 &&
              r.endDate == '${today.year + 3}-12-31',
        ),
        isTrue,
      );
      expect(ctrl2.accountAdjustments.any((a) => a.id == adj.id), isTrue);
      expect(
        ctrl2.netWorthOverview.balanceCentByAccountId[debitAcc.id],
        ctrl1.netWorthOverview.balanceCentByAccountId[debitAcc.id],
      );

      // 5. CSV Export (14-col English header) -> Online precheckCsv -> duplicate skip + new row import!
      // The authoritative SERVER export must be used for the roundtrip (§13):
      // it resolves effective_key even for soft-deleted originals and masks
      // other members' private accounts.
      final exportResult = await ctrl1.exportCsvOnline(ledgerId: srcLedgerId);
      expect(
        exportResult.isServerAuthoritative,
        isTrue,
        reason: 'CSV export must come from the server endpoint',
      );
      final exportedCsv = exportResult.csv;
      final preRoundtrip = await ctrl1.precheckCsvOnline(
        csvText: exportedCsv,
        targetLedgerId: srcLedgerId,
      );
      expect(preRoundtrip.canImport, isTrue);
      expect(preRoundtrip.insertableRows, 0);
      expect(preRoundtrip.skippedDuplicates, greaterThanOrEqualTo(2));

      final newCsv = [
        'amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id',
        '35.50,${ctrl1.todayBizDate},11:20,支出,招行主卡,,,,${expCat.name},,,实连CSV导入,manual,live-csv-$suffix',
      ].join('\n');
      final preNew = await ctrl1.precheckCsvOnline(
        csvText: newCsv,
        targetLedgerId: srcLedgerId,
      );
      expect(preNew.canImport, isTrue);
      expect(preNew.insertableRows, 1);
      final csvOutcome = await ctrl1.commitCsvImport(
        serverPrecheck: preNew,
        targetLedgerId: srcLedgerId,
        rawCsvText: newCsv,
      );
      expect(csvOutcome.serverCommitted, isTrue);
      expect(csvOutcome.localSynced, isTrue);
      expect(csvOutcome.count, 1);

      // 6. Migrate Ledger -> Clear Target Ledger (verifying balance conservation & sync!)
      final balanceBeforeMigrate =
          ctrl1.netWorthOverview.balanceCentByAccountId[debitAcc.id]!;
      final targetLedgerResp = await ctrl1.createLedgerCommand(
        name: '实连目标账本',
        ledgerType: 'travel',
        coverKey: 'cover_ocean_wave',
      );
      final targetLedgerId = targetLedgerResp.ledger.id;
      final migPreview = await ctrl1.previewMigrateLedger(
        sourceLedgerId: srcLedgerId,
        targetLedgerId: targetLedgerId,
      );
      expect(migPreview['can_execute'], isTrue);
      final migOutcome = await ctrl1.migrateLedgerTransactions(
        sourceLedgerId: srcLedgerId,
        targetLedgerId: targetLedgerId,
        previewSnapshot: migPreview,
      );
      expect(migOutcome.serverCommitted, isTrue);
      expect(migOutcome.localSynced, isTrue);
      expect(migOutcome.count, 3);
      // Personal account balance MUST be conserved across ledger migration!
      expect(
        ctrl1.netWorthOverview.balanceCentByAccountId[debitAcc.id],
        balanceBeforeMigrate,
      );

      // Clear migrated transactions from target ledger
      final clearPreview = await ctrl1.previewClearLedger(targetLedgerId);
      expect(clearPreview['can_execute'], isTrue);
      final clearOutcome = await ctrl1.clearLedgerTransactions(
        targetLedgerId,
        previewSnapshot: clearPreview,
      );
      expect(clearOutcome.serverCommitted, isTrue);
      expect(clearOutcome.localSynced, isTrue);
      expect(clearOutcome.count, 3);

      // 7. Atomic Account + Bound Saving Plans Archive -> syncs cleanly to Device 2!
      await ctrl1.archiveAccountWithBoundPlans(
        accountId: debitAcc.id,
        archiveBoundPlans: true,
      );
      {
        final s = await ctrl1.syncNow();
        expect(
          s.succeeded,
          isTrue,
          reason: 'ctrl1 sync error: ${s.errorMessage}',
        );
      }
      expect((await ctrl2.syncNow()).succeeded, isTrue);

      final dev2Acc = ctrl2.accounts.firstWhere((a) => a.id == debitAcc.id);
      final dev2Plan = ctrl2.savingPlans.firstWhere((p) => p.id == plan.id);
      expect(dev2Acc.archivedAt, isNotNull);
      expect(dev2Plan.status, 'archived');
    },
    skip: liveServerUrl == null || liveServerUrl.isEmpty
        ? 'Set CASHEW_LIVE_SERVER_URL to run live v1 P0 domains E2E test'
        : null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
