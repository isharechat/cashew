import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:cashew_app/core/domain/bill_search_engine.dart';
import 'package:cashew_app/core/domain/cashew_clock.dart';
import 'package:cashew_app/core/domain/credit_card_engine.dart';
import 'package:cashew_app/core/domain/csv_codec_engine.dart';
import 'package:cashew_app/core/domain/saving_plan_engine.dart';
import 'package:cashew_app/core/domain/statistics_engine.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/storage/transaction_repository.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CreditCardEngine (§8.1)', () {
    for (final inclusion in ['previous_cycle', 'next_cycle']) {
      test('split, rollover and Jan 31 + 28 days under $inclusion', () {
        final card = CreditCardAccountInput(
          id: 'cc',
          name: '信用卡',
          iconKey: 'bank_cmb',
          openingBalanceCent: -100000,
          openingEffectiveDate: '2026-01-15',
          statementDay: 31,
          dueDayRuleType: 'days_after_statement',
          dueDayRuleValue: 28,
          statementDayInclusion: inclusion,
          debtBaselineState: 'confirmed',
          baselineStatementDate: '2026-01-31',
          openingBilledDebtCent: 30000,
        );
        const income = CreditCardTxEvent(
          id: 'i',
          type: 'income',
          amountCent: 40000,
          bizDate: '2026-02-02',
          createdAt: '2026-02-02T00:00:00Z',
          accountId: 'cc',
        );
        final result = CreditCardEngine.computeMetrics(
          account: card,
          transactions: [income],
          adjustments: const [],
          asOfDate: '2026-02-03',
        );
        expect(result.currentDebtCent, 60000);
        expect(result.remainingDueCent, 30000);
        expect(result.incomeOffsetCent, 0);
        expect(result.dueDate, '2026-02-28');
        const paid = CreditCardTxEvent(
          id: 'p',
          type: 'transfer',
          amountCent: 30000,
          bizDate: '2026-02-28',
          bizTime: '23:59',
          createdAt: '2026-02-28T15:59:00Z',
          accountId: 'cash',
          toAccountId: 'cc',
        );
        const spend = CreditCardTxEvent(
          id: 's',
          type: 'expense',
          amountCent: 5000,
          bizDate: '2026-02-28',
          bizTime: '17:00',
          createdAt: '2026-02-28T09:00:00Z',
          accountId: 'cc',
        );
        final next = CreditCardEngine.computeMetrics(
          account: card,
          transactions: [paid, spend],
          adjustments: const [],
          asOfDate: '2026-03-01',
        );
        expect(next.overdueDays, 0);
        expect(
          next.statementDueCent,
          inclusion == 'previous_cycle' ? 75000 : 70000,
        );
        expect(next.remainingDueCent, next.statementDueCent);
        expect(next.currentDebtCent, 75000);
      });
    }
    test('statement 100 baseline: spend 30, repay 40, refund 10 -> debt 80, due 100, repaid 50, rem 50', () {
      const card = CreditCardAccountInput(
        id: 'cc1',
        name: '招商银行',
        iconKey: 'bank_cmb',
        openingBalanceCent: -10000,
        openingEffectiveDate: '2026-01-01',
        creditLimitCent: 200000,
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 23,
        statementDayInclusion: 'previous_cycle',
        debtBaselineState: 'confirmed',
      );
      final metrics = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [
          CreditCardTxEvent(
            id: 't1',
            type: 'expense',
            amountCent: 3000,
            bizDate: '2026-03-08',
            bizTime: '10:00',
            createdAt: '2026-03-08T10:00:00+08:00',
            accountId: 'cc1',
          ),
          CreditCardTxEvent(
            id: 't2',
            type: 'transfer',
            amountCent: 4000,
            bizDate: '2026-03-10',
            bizTime: '11:00',
            createdAt: '2026-03-10T11:00:00+08:00',
            accountId: 'bank1',
            toAccountId: 'cc1',
          ),
          CreditCardTxEvent(
            id: 't3',
            type: 'refund',
            amountCent: 1000,
            bizDate: '2026-03-12',
            bizTime: '12:00',
            createdAt: '2026-03-12T12:00:00+08:00',
            accountId: 'cc1',
          ),
        ],
        adjustments: const [],
        asOfDate: '2026-03-15',
      );

      expect(metrics.currentDebtCent, 8000);
      expect(metrics.statementDueCent, 10000);
      expect(metrics.cashRepaidCent, 5000);
      expect(metrics.remainingDueCent, 5000);
      expect(metrics.availableCreditCent, 192000);
    });

    test('same-day 09:00 zero adjustment then 12:00 spend 30 keeps rem=0 without false overdue or cashRepaid', () {
      const card = CreditCardAccountInput(
        id: 'cc1',
        name: '招商银行',
        iconKey: 'bank_cmb',
        openingBalanceCent: -10000,
        openingEffectiveDate: '2026-01-01',
        creditLimitCent: 100000,
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 23,
        debtBaselineState: 'confirmed',
      );
      final metrics = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [
          CreditCardTxEvent(
            id: 'spend_noon',
            type: 'expense',
            amountCent: 3000,
            bizDate: '2026-03-10',
            bizTime: '12:00',
            createdAt: '2026-03-10T12:00:00+08:00',
            accountId: 'cc1',
          ),
        ],
        adjustments: const [
          CreditCardAdjEvent(
            id: 'adj_9am',
            accountId: 'cc1',
            deltaCent: 10000,
            effectiveDate: '2026-03-10',
            createdAt: '2026-03-10T09:00:00+08:00',
          ),
        ],
        asOfDate: '2026-03-25',
      );

      expect(metrics.currentDebtCent, 3000);
      expect(metrics.remainingDueCent, 0);
      expect(metrics.cashRepaidCent, 0);
      expect(metrics.adjReducedCent, 10000);
      expect(metrics.overdueDays, 0);
    });

    test(
      'direct income 100 on credit card counts as incomeOffset, NOT cashRepaid',
      () {
        const card = CreditCardAccountInput(
          id: 'cc1',
          name: '招商银行',
          iconKey: 'bank_cmb',
          openingBalanceCent: -10000,
          openingEffectiveDate: '2026-01-01',
          creditLimitCent: 0, // zero limit must NOT divide by zero
          statementDay: 5,
          dueDayRuleType: 'days_after_statement',
          dueDayRuleValue: 20,
          debtBaselineState: 'confirmed',
        );
        final metrics = CreditCardEngine.computeMetrics(
          account: card,
          transactions: const [
            CreditCardTxEvent(
              id: 'inc1',
              type: 'income',
              amountCent: 10000,
              bizDate: '2026-03-08',
              bizTime: '10:00',
              createdAt: '2026-03-08T10:00:00+08:00',
              accountId: 'cc1',
            ),
          ],
          adjustments: const [],
          asOfDate: '2026-03-15',
        );

        expect(metrics.incomeOffsetCent, 10000);
        expect(metrics.cashRepaidCent, 0);
        expect(metrics.remainingDueCent, 0);
        expect(metrics.usageRatio, 0.0);
      },
    );

    test(
      'interest-free ranking breaks ties by creditLimit DESC then name ASC',
      () {
        final ranked = CreditCardEngine.rankInterestFreeToday(
          accounts: const [
            CreditCardAccountInput(
              id: 'a',
              name: '广发银行',
              iconKey: 'bank_cgb',
              openingBalanceCent: 0,
              creditLimitCent: 100000,
              statementDay: 5,
              dueDayRuleType: 'fixed_day',
              dueDayRuleValue: 25,
            ),
            CreditCardAccountInput(
              id: 'b',
              name: '招商银行',
              iconKey: 'bank_cmb',
              openingBalanceCent: 0,
              creditLimitCent: 300000,
              statementDay: 5,
              dueDayRuleType: 'fixed_day',
              dueDayRuleValue: 25,
            ),
            CreditCardAccountInput(
              id: 'c',
              name: '交通银行',
              iconKey: 'bank_bocom',
              openingBalanceCent: 0,
              creditLimitCent: 300000,
              statementDay: 5,
              dueDayRuleType: 'fixed_day',
              dueDayRuleValue: 25,
            ),
          ],
          asOfDate: '2026-03-06',
        );
        expect(ranked.map((r) => r.accountName).toList(), [
          '交通银行',
          '招商银行',
          '广发银行',
        ]);
      },
    );
  });

  group('SavingPlanEngine (§10.2)', () {
    test('overall progress caps each active plan at 100% (15k/10k + 0/10k = 50%) and excludes future deposits', () {
      const plans = [
        SavingPlanInput(
          id: 'p1',
          name: '应急储备金',
          icon: 'sprout',
          targetAmountCent: 1000000,
          startDate: '2026-01-01',
          status: 'active',
        ),
        SavingPlanInput(
          id: 'p2',
          name: '旅行基金',
          icon: 'compass',
          targetAmountCent: 1000000,
          startDate: '2026-01-01',
          status: 'active',
        ),
      ];
      final txns = [
        _tx(
          id: 'd1',
          type: 'transfer',
          amountCent: 1500000,
          bizDate: '2026-03-01',
          savingPlanId: 'p1',
        ),
        _tx(
          id: 'd2',
          type: 'transfer',
          amountCent: 500000,
          bizDate: '2099-01-01',
          savingPlanId: 'p2',
        ),
      ];

      final overview = SavingPlanEngine.compute(
        plans: plans,
        allTransactions: txns,
        todayBizDate: '2026-03-10',
      );

      expect(overview.totalSavedActiveCent, 1500000);
      expect(overview.overallProgressPercent, 50);
      expect(overview.progressByPlanId['p1']!.isAchieved, isTrue);
      expect(overview.progressByPlanId['p2']!.savedAsOfTodayCent, 0);
      expect(overview.progressByPlanId['p2']!.futureSavedCent, 500000);
    });
  });

  group('BillSearchEngine (§11) & StatisticsEngine (§12)', () {
    test('transfer + specific category returns empty; rejoin deduplicates Form 2 vs Form 4', () {
      final cats = [
        _cat('c_food', '餐饮'),
        _cat('c_lunch', '午餐', parentId: 'c_food'),
      ];
      final txns = [
        _tx(
          id: 'orig_1',
          scope: 'ledger',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 5000,
          bizDate: '2026-12-20',
          categoryId: 'c_lunch',
          authorDetached: true,
        ),
        _tx(
          id: 'arch_1',
          scope: 'user',
          ledgerId: null,
          type: 'expense',
          amountCent: 5000,
          bizDate: '2026-12-20',
          originLedgerId: 'l1',
          originTransactionId: 'orig_1',
          detachedCategoryName: '午餐',
        ),
        _tx(
          id: 'tr_1',
          scope: 'user',
          ledgerId: 'l1',
          type: 'transfer',
          amountCent: 10000,
          bizDate: '2026-12-21',
        ),
      ];

      final transferWithCat = BillSearchEngine.search(
        allTransactions: txns,
        allCategories: cats,
        filter: const BillSearchFilter(
          ledgerIds: {'l1'},
          billType: SearchBillType.transfer,
          categoryIds: {'c_food'},
        ),
        todayBizDate: '2026-12-26',
      );
      expect(transferWithCat, isEmpty);

      final dedup = BillSearchEngine.search(
        allTransactions: txns,
        allCategories: cats,
        filter: const BillSearchFilter(
          ledgerIds: {'l1'},
          includePersonalRecords: true,
        ),
        todayBizDate: '2026-12-26',
      );
      expect(dedup, hasLength(1));
      expect(
        dedup.first.transactions.map((t) => t.id),
        containsAll(['arch_1', 'tr_1']),
      );
      expect(
        dedup.first.transactions.map((t) => t.id),
        isNot(contains('orig_1')),
      );
      expect(dedup.first.expenseCent, 5000);
    });

    test('StatisticsEngine folds cross-month refunds onto original expense date and exposes over-refund as refundIncome', () {
      final cats = [_cat('c_food', '餐饮'), _cat('c_shop', '购物')];
      final txns = [
        _tx(
          id: 'e_old',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 10000,
          bizDate: '2026-11-28',
          categoryId: 'c_shop',
        ),
        _tx(
          id: 'r_dec',
          ledgerId: 'l1',
          type: 'refund',
          amountCent: 8000,
          bizDate: '2026-12-02',
          originalTransactionId: 'e_old',
        ),
        _tx(
          id: 'e_dec',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 5000,
          bizDate: '2026-12-10',
          categoryId: 'c_food',
        ),
      ];
      final decReport = StatisticsEngine.compute(
        allTransactions: txns,
        allCategories: cats,
        periodMode: StatisticsPeriodMode.month,
        year: 2026,
        month: 12,
        kind: 'expense',
        ledgerIds: {'l1'},
      );
      expect(decReport.totalExpenseCent, 5000);
      expect(decReport.positiveCategories, hasLength(1));
      expect(decReport.positiveCategories.first.name, '餐饮');
      expect(decReport.positiveCategories.first.ratio, 1.0);
      expect(decReport.negativeCategories, isEmpty);
      expect(decReport.refundIncomeCent, 0);

      // November is reduced retroactively from 10000 -> 2000.
      final novReport = StatisticsEngine.compute(
        allTransactions: txns,
        allCategories: cats,
        periodMode: StatisticsPeriodMode.month,
        year: 2026,
        month: 11,
        kind: 'expense',
        ledgerIds: {'l1'},
      );
      expect(novReport.totalExpenseCent, 2000);
      expect(novReport.positiveCategories.single.netAmountCent, 2000);
      expect(novReport.trendPoints.map((p) => p.yearMonth).toList(), [
        '2026-06',
        '2026-07',
        '2026-08',
        '2026-09',
        '2026-10',
        '2026-11',
      ]);

      // Over-refund turns surplus into refundIncome on original expense month without creating negative categories.
      final overTxns = [
        _tx(
          id: 'e_old',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 10000,
          bizDate: '2026-11-28',
          categoryId: 'c_shop',
        ),
        _tx(
          id: 'r_over',
          ledgerId: 'l1',
          type: 'refund',
          amountCent: 12500,
          bizDate: '2026-12-02',
          originalTransactionId: 'e_old',
        ),
      ];
      final overReport = StatisticsEngine.compute(
        allTransactions: overTxns,
        allCategories: cats,
        periodMode: StatisticsPeriodMode.month,
        year: 2026,
        month: 11,
        kind: 'income',
        ledgerIds: {'l1'},
      );
      expect(overReport.totalExpenseCent, 0);
      expect(overReport.totalIncomeCent, 2500);
      expect(overReport.refundIncomeCent, 2500);
      expect(overReport.positiveCategories, isEmpty);
      expect(overReport.negativeCategories, isEmpty);
    });

    test('StatisticsEngine supports custom date range, all range, and multi-select categories with root expansion', () {
      final cats = [
        _cat('c_food', '餐饮'),
        _cat('c_lunch', '午餐', parentId: 'c_food'),
        _cat('c_shop', '购物'),
        _cat('c_salary', '工资', kind: 'income'),
      ];
      final txns = [
        _tx(
          id: 'e_nov',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 3000,
          bizDate: '2026-11-15',
          categoryId: 'c_lunch',
        ),
        _tx(
          id: 'e_dec_food',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 5000,
          bizDate: '2026-12-05',
          categoryId: 'c_lunch',
        ),
        _tx(
          id: 'r_dec_food',
          ledgerId: 'l1',
          type: 'refund',
          amountCent: 1000,
          bizDate: '2026-12-06',
          originalTransactionId: 'e_dec_food',
        ),
        _tx(
          id: 'e_dec_shop',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 8000,
          bizDate: '2026-12-10',
          categoryId: 'c_shop',
        ),
        _tx(
          id: 'i_dec',
          ledgerId: 'l1',
          type: 'income',
          amountCent: 20000,
          bizDate: '2026-12-12',
          categoryId: 'c_salary',
        ),
      ];

      final filteredByCatAndRange = StatisticsEngine.compute(
        allTransactions: txns,
        allCategories: cats,
        periodMode: StatisticsPeriodMode.month,
        year: 2026,
        month: 12,
        kind: 'expense',
        ledgerIds: {'l1'},
        categoryIds: {'c_food'},
        startDate: '2026-11-01',
        endDate: '2026-12-31',
      );
      // 3000 (Nov) + 5000 (Dec) - 1000 (refund inheriting c_lunch -> c_food) = 7000
      expect(filteredByCatAndRange.totalExpenseCent, 7000);
      expect(filteredByCatAndRange.totalIncomeCent, 0);
      expect(
        filteredByCatAndRange.positiveCategories.map((c) => c.name).toList(),
        ['餐饮'],
      );
      expect(
        filteredByCatAndRange.trendPoints.map((p) => p.yearMonth).toList(),
        ['2026-11', '2026-12'],
      );

      final allRange = StatisticsEngine.compute(
        allTransactions: txns,
        allCategories: cats,
        periodMode: StatisticsPeriodMode.month,
        year: 2026,
        month: 12,
        kind: 'expense',
        ledgerIds: {'l1'},
        isAllRange: true,
      );
      expect(allRange.totalExpenseCent, 15000);
      expect(allRange.totalIncomeCent, 20000);

      final reversed = StatisticsEngine.compute(
        allTransactions: txns,
        allCategories: cats,
        periodMode: StatisticsPeriodMode.month,
        year: 2026,
        month: 12,
        kind: 'expense',
        ledgerIds: {'l1'},
        startDate: '2026-12-31',
        endDate: '2026-11-01',
      );
      expect(reversed.totalExpenseCent, 0);
      expect(reversed.positiveCategories, isEmpty);
    });
  });

  group('CsvCodecEngine (§13)', () {
    test('category path escaping is reversible without collision between a/b and a\\/b', () {
      final p1 = CsvCodecEngine.encodeCategoryPath('a/b');
      final p2 = CsvCodecEngine.encodeCategoryPath('a', 'b');
      final p3 = CsvCodecEngine.encodeCategoryPath(r'a\', 'b');
      expect(p1, isNot(p2));
      expect(p2, isNot(p3));
      expect(CsvCodecEngine.decodeCategoryPath(p1), ('a/b', null));
      expect(CsvCodecEngine.decodeCategoryPath(p2), ('a', 'b'));
      expect(CsvCodecEngine.decodeCategoryPath(p3), (r'a\', 'b'));
    });

    test('formula injection guard and symmetric unguard work cleanly', () {
      final guarded = CsvCodecEngine.guardFormula('=CMD()');
      expect(guarded.startsWith("'"), isTrue);
      expect(CsvCodecEngine.unguardFormula(guarded), '=CMD()');
    });
  });

  group('Codex review regression suite (next_cycle, personal-only search, real dates, FK rebuild)', () {
    test('next_cycle excludes statement-day spend from B(T_s) (¥100 pre-stmt + ¥30 on stmt day -> due ¥100, debt ¥130)', () {
      const card = CreditCardAccountInput(
        id: 'cc_next',
        name: '招行卡',
        iconKey: 'bank_cmb',
        openingBalanceCent: -10000,
        openingEffectiveDate: '2026-01-01',
        creditLimitCent: 100000,
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 23,
        statementDayInclusion: 'next_cycle',
        debtBaselineState: 'confirmed',
      );
      final metrics = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [
          CreditCardTxEvent(
            id: 'stmt_day_spend',
            type: 'expense',
            amountCent: 3000,
            bizDate: '2026-03-05',
            bizTime: '14:00',
            createdAt: '2026-03-05T14:00:00+08:00',
            accountId: 'cc_next',
          ),
        ],
        adjustments: const [],
        asOfDate: '2026-03-10',
      );
      expect(metrics.statementDueCent, 10000);
      expect(metrics.currentDebtCent, 13000);
      expect(metrics.remainingDueCent, 10000);
    });

    test('personal-only search excludes ledger transactions and matches detachedCategoryName', () {
      final cats = [_cat('c_food', '餐饮')];
      final txns = [
        _tx(
          id: 'ledger_tx',
          scope: 'ledger',
          ledgerId: 'l1',
          type: 'expense',
          amountCent: 4000,
          bizDate: '2026-12-20',
          categoryId: 'c_food',
        ),
        _tx(
          id: 'personal_arch',
          scope: 'user',
          ledgerId: null,
          type: 'expense',
          amountCent: 5000,
          bizDate: '2026-12-21',
          originLedgerId: 'l_old',
          originTransactionId: 'old_1',
          detachedCategoryName: '餐饮',
        ),
      ];

      final personalOnly = BillSearchEngine.search(
        allTransactions: txns,
        allCategories: cats,
        filter: const BillSearchFilter(
          ledgerIds: {},
          includePersonalRecords: true,
          categoryIds: {'c_food'},
        ),
        todayBizDate: '2026-12-26',
      );
      expect(personalOnly, hasLength(1));
      expect(personalOnly.first.transactions.map((t) => t.id).toList(), [
        'personal_arch',
      ]);

      final reversedRange = BillSearchEngine.search(
        allTransactions: txns,
        allCategories: cats,
        filter: const BillSearchFilter(
          timePreset: SearchTimePreset.custom,
          customStartDate: '2026-12-25',
          customEndDate: '2026-12-01',
        ),
        todayBizDate: '2026-12-26',
      );
      expect(reversedRange, isEmpty);
    });

    test('CashewClock enforces Asia/Shanghai UTC+8 business date and rejects invalid calendar dates', () {
      // 2026-03-01 18:00 UTC is 2026-03-02 02:00 in Asia/Shanghai!
      expect(
        CashewClock.todayBizDate(DateTime.utc(2026, 3, 1, 18, 0)),
        '2026-03-02',
      );
      expect(CashewClock.isValidRealIsoDate('2026-02-31'), isFalse);
      expect(CashewClock.isValidRealIsoDate('2026-02-29'), isFalse);
      expect(CashewClock.isValidRealIsoDate('2024-02-29'), isTrue);
      expect(CashewClock.isValidRealIsoDate('2026-12-27'), isTrue);
    });

    test('deleting localSavingPlans & localAccountAdjustments before localAccounts leaves zero FK violations', () async {
      final db = CashewDatabase.inMemory();
      addTearDown(db.close);
      const now = '2026-12-26T10:00:00+08:00';
      await db
          .into(db.serverSessions)
          .insert(
            ServerSessionsCompanion.insert(
              instanceId: 'i1',
              userId: 'u1',
              serverUrl: 'https://sync.example.com',
              email: 'a@b.com',
              nickname: 'A',
              userCreatedAt: now,
              syncEpoch: '1',
              authEpoch: '1',
              protocolVersion: 1,
              minimumClientVersion: '1.0.0',
              accessToken: 'at',
              refreshToken: 'rt',
              isActive: const Value(true),
              updatedAt: now,
            ),
          );
      await db
          .into(db.localAccounts)
          .insert(
            LocalAccountsCompanion.insert(
              id: 'acc1',
              instanceId: 'i1',
              userId: 'u1',
              accountGroup: 'fund',
              subType: 'cash',
              iconKey: 'cash',
              name: '现金',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.localSavingPlans)
          .insert(
            LocalSavingPlansCompanion.insert(
              id: 'sp1',
              instanceId: 'i1',
              userId: 'u1',
              name: '计划1',
              targetAmountCent: 10000,
              accountId: const Value('acc1'),
              startDate: '2026-01-01',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.localAccountAdjustments)
          .insert(
            LocalAccountAdjustmentsCompanion.insert(
              id: 'adj1',
              instanceId: 'i1',
              userId: 'u1',
              accountId: 'acc1',
              deltaCent: 500,
              targetBalanceCent: 500,
              effectiveDate: '2026-01-01',
              createdAt: now,
              updatedAt: now,
            ),
          );

      await db.transaction(() async {
        await (db.delete(db.localAccountAdjustments)).go();
        await (db.delete(db.localSavingPlans)).go();
        await (db.delete(db.localAccounts)).go();
      });
      expect(await db.runForeignKeyCheck(), isEmpty);
    });

    test('CreditCardEngine keeps pending_split when opened between statements and carries cross-period overdue (§8.1)', () {
      // 1. Opened on 2026-12-10 with -100000 debt, stmt day 15, evaluated on 2026-12-12
      const pendingAcc = CreditCardAccountInput(
        id: 'cc_pending',
        name: '新开卡',
        iconKey: 'bank_cmb',
        openingBalanceCent: -100000,
        openingEffectiveDate: '2026-12-10',
        creditLimitCent: 1000000,
        statementDay: 15,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 28,
        statementDayInclusion: 'previous_cycle',
        debtBaselineState: 'pending_split',
      );
      final mPending = CreditCardEngine.computeMetrics(
        account: pendingAcc,
        transactions: const [],
        adjustments: const [],
        asOfDate: '2026-12-12',
      );
      expect(mPending.isPendingSplit, isTrue);
      expect(mPending.statementDueCent, isNull);

      // 2. Cross-period overdue: stmt day 10, due day 25. Spend 10000 on Jan 5, unpaid on Feb 12!
      const overdueAcc = CreditCardAccountInput(
        id: 'cc_overdue',
        name: '逾期卡',
        iconKey: 'bank_cmb',
        openingBalanceCent: 0,
        creditLimitCent: 1000000,
        statementDay: 10,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 25,
        statementDayInclusion: 'previous_cycle',
      );
      final mOverdue = CreditCardEngine.computeMetrics(
        account: overdueAcc,
        transactions: const [
          CreditCardTxEvent(
            id: 't1',
            type: 'expense',
            amountCent: 10000,
            accountId: 'cc_overdue',
            bizDate: '2026-01-05',
            createdAt: '2026-01-05T10:00:00+08:00',
          ),
        ],
        adjustments: const [],
        asOfDate: '2026-02-12',
      );
      expect(mOverdue.remainingDueCent, 10000);
      expect(mOverdue.overdueDays, greaterThan(0));
    });

    test('TransactionRepository supports clearLedgerId & savingPlanId update and links savingPlan dependency', () async {
      final db = CashewDatabase.inMemory();
      addTearDown(db.close);
      final now = '2026-03-01T00:00:00+08:00';
      await db
          .into(db.serverSessions)
          .insert(
            ServerSessionsCompanion.insert(
              instanceId: 'i1',
              userId: 'u1',
              serverUrl: 'https://test.local',
              protocolVersion: 1,
              minimumClientVersion: '1.0.0',
              syncEpoch: '1',
              authEpoch: '1',
              email: 'u@test.local',
              nickname: 'U',
              accessToken: 't',
              refreshToken: 'r',
              userCreatedAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.localLedgers)
          .insert(
            LocalLedgersCompanion.insert(
              id: 'l1',
              instanceId: 'i1',
              userId: 'u1',
              name: '日常',
              ledgerType: 'daily',
              coverKey: 'cover_electric_blue',
              ledgerVersion: '1',
              contentEpoch: '1',
              role: 'owner',
              membershipStatus: 'active',
              membershipEpoch: '1',
              joinedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );
      for (final id in ['acc1', 'acc2']) {
        await db
            .into(db.localAccounts)
            .insert(
              LocalAccountsCompanion.insert(
                id: id,
                instanceId: 'i1',
                userId: 'u1',
                accountGroup: 'fund',
                subType: 'cash',
                iconKey: 'cash',
                name: id,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
      await db
          .into(db.localSavingPlans)
          .insert(
            LocalSavingPlansCompanion.insert(
              id: 'plan1',
              instanceId: 'i1',
              userId: 'u1',
              name: '存钱',
              accountId: const Value('acc2'),
              targetAmountCent: 100000,
              startDate: '2026-01-01',
              createdAt: now,
              updatedAt: now,
            ),
          );

      final repo = TransactionRepository(db);
      final tx = await repo.createPersonalTransferOffline(
        instanceId: 'i1',
        userId: 'u1',
        transactionId: 'tx1',
        mutationId: 'm1',
        amountCent: 5000,
        fromAccountId: 'acc1',
        toAccountId: 'acc2',
        ledgerId: 'l1',
        savingPlanId: 'plan1',
        bizDate: '2026-03-05',
      );
      expect(tx.ledgerId, 'l1');
      expect(tx.savingPlanId, 'plan1');

      final updated = await repo.updateTransactionOffline(
        instanceId: 'i1',
        userId: 'u1',
        transactionId: 'tx1',
        mutationId: 'm2',
        amountCent: 5000,
        accountId: 'acc1',
        toAccountId: 'acc2',
        clearLedgerId: true,
        clearSavingPlanId: true,
        bizDate: '2026-03-05',
      );
      expect(updated.ledgerId, isNull);
      expect(updated.savingPlanId, isNull);
    });

    test('Codex R2: empty search scope returns empty; cross-period overdue resists post-spend income; CSV exports canonical 14-col header', () {
      // 1. Empty scope selection (no ledgers & no personal records) must return empty (not leak hidden ledgers)
      final emptyScope = BillSearchEngine.search(
        filter: const BillSearchFilter(
          ledgerIds: {},
          includePersonalRecords: false,
        ),
        allTransactions: [
          _tx(
            id: 't_hidden',
            ledgerId: 'l_hidden',
            type: 'expense',
            amountCent: 5000,
            bizDate: '2026-03-01',
          ),
        ],
        allCategories: const [],
        todayBizDate: '2026-03-10',
      );
      expect(emptyScope, isEmpty);

      // 2. Cross-period overdue: old debt 10000 -> new spend 10000 -> income 10000 -> debt still 10000, overdue persists!
      const cc = CreditCardAccountInput(
        id: 'cc_r2',
        name: '逾期验证卡',
        iconKey: 'bank_cmb',
        openingBalanceCent: 0,
        creditLimitCent: 1000000,
        statementDay: 10,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 25,
        statementDayInclusion: 'previous_cycle',
      );
      final m = CreditCardEngine.computeMetrics(
        account: cc,
        transactions: const [
          CreditCardTxEvent(
            id: 'e1',
            type: 'expense',
            amountCent: 10000,
            accountId: 'cc_r2',
            bizDate: '2026-01-05',
            createdAt: '2026-01-05T10:00:00+08:00',
          ),
          CreditCardTxEvent(
            id: 'e2',
            type: 'expense',
            amountCent: 10000,
            accountId: 'cc_r2',
            bizDate: '2026-01-20',
            createdAt: '2026-01-20T10:00:00+08:00',
          ),
          CreditCardTxEvent(
            id: 'i1',
            type: 'income',
            amountCent: 10000,
            accountId: 'cc_r2',
            bizDate: '2026-01-22',
            createdAt: '2026-01-22T10:00:00+08:00',
          ),
        ],
        adjustments: const [],
        asOfDate: '2026-02-12',
      );
      expect(m.overdueDays, greaterThan(0));

      // 3. Canonical 14-column English CSV header matching server CsvService.EXPECTED_HEADER
      expect(CsvCodecEngine.headers, hasLength(14));
      expect(CsvCodecEngine.headers.first, 'amount');
      expect(CsvCodecEngine.headers[7], 'linked_ledger_id');
      expect(CsvCodecEngine.headers.last, 'import_source_id');
    });

    test('Opening-date shift on edited transaction preserves real balance instead of double-counting (Codex R2 P0)', () {
      // Account: opening ¥100 effective 2026-12-10, existing expense ¥20 on 2026-12-12 -> real balance = ¥80
      const acc = BalanceAccountInput(
        id: 'acc_cash',
        accountGroup: 'fund',
        includeInNetWorth: true,
        openingBalanceCent: 10000,
        openingEffectiveDate: '2026-12-10',
      );
      const origExpense = BalanceTransactionInput(
        id: 'tx_1',
        type: 'expense',
        amountCent: 2000,
        accountId: 'acc_cash',
        bizDate: '2026-12-12',
      );

      // Case 1: Move existing ¥20 expense before openingEffectiveDate (2026-12-05), same amount
      final sameAmountPreview =
          AccountBalanceEngine.buildOpeningDateShiftPreview(
            account: acc,
            existingTransactions: const [origExpense],
            existingAdjustments: const [],
            backfillTransactions: const [
              BalanceTransactionInput(
                id: 'tx_1',
                type: 'expense',
                amountCent: 2000,
                accountId: 'acc_cash',
                bizDate: '2026-12-05',
              ),
            ],
            proposedOpeningEffectiveDate: '2026-12-05',
            asOfDate: '2026-12-27',
            replacingTransactionId: 'tx_1',
          );
      expect(sameAmountPreview.balanceBeforeShiftCent, 8000);
      expect(sameAmountPreview.balanceIfKeepOpeningCent, 8000);
      expect(sameAmountPreview.suggestedOpeningBalanceCent, 10000);
      expect(sameAmountPreview.balanceWithSuggestedOpeningCent, 8000);

      // Case 2: Move existing expense before openingEffectiveDate AND change amount ¥20 -> ¥30
      final editedAmountPreview =
          AccountBalanceEngine.buildOpeningDateShiftPreview(
            account: acc,
            existingTransactions: const [origExpense],
            existingAdjustments: const [],
            backfillTransactions: const [
              BalanceTransactionInput(
                id: 'tx_1',
                type: 'expense',
                amountCent: 3000,
                accountId: 'acc_cash',
                bizDate: '2026-12-05',
              ),
            ],
            proposedOpeningEffectiveDate: '2026-12-05',
            asOfDate: '2026-12-27',
            replacingTransactionId: 'tx_1',
          );
      expect(editedAmountPreview.balanceBeforeShiftCent, 8000);
      expect(editedAmountPreview.balanceIfKeepOpeningCent, 7000);
      expect(editedAmountPreview.suggestedOpeningBalanceCent, 11000);
      expect(editedAmountPreview.balanceWithSuggestedOpeningCent, 8000);

      // Case 3: Pure new backfill ¥20 expense on 2026-12-05 (replacingTransactionId == null)
      final newBackfillPreview =
          AccountBalanceEngine.buildOpeningDateShiftPreview(
            account: acc,
            existingTransactions: const [origExpense],
            existingAdjustments: const [],
            backfillTransactions: const [
              BalanceTransactionInput(
                id: 'tx_new',
                type: 'expense',
                amountCent: 2000,
                accountId: 'acc_cash',
                bizDate: '2026-12-05',
              ),
            ],
            proposedOpeningEffectiveDate: '2026-12-05',
            asOfDate: '2026-12-27',
          );
      expect(newBackfillPreview.balanceBeforeShiftCent, 8000);
      expect(newBackfillPreview.balanceIfKeepOpeningCent, 6000);
      expect(newBackfillPreview.suggestedOpeningBalanceCent, 12000);
      expect(newBackfillPreview.balanceWithSuggestedOpeningCent, 8000);
    });

    test('BillSearchEngine scopes detachedCategoryName matching to originLedgerId (Codex R2 P1-5)', () {
      final catLedgerA = _cat('cat_a_food', '餐饮');
      const catLedgerB = LocalCategory(
        id: 'cat_b_food',
        instanceId: 'i1',
        userId: 'u1',
        ledgerId: 'l2',
        kind: 'expense',
        parentId: null,
        name: '餐饮',
        icon: 'food',
        sort: 0,
        archivedAt: null,
        createdAt: '2026-01-01T00:00:00Z',
        updatedAt: '2026-01-01T00:00:00Z',
        deletedAt: null,
        lastSeq: '1',
      );
      final txns = [
        _tx(
          id: 'det_from_l2',
          scope: 'user',
          ledgerId: null,
          type: 'expense',
          amountCent: 4500,
          bizDate: '2026-12-10',
          originLedgerId: 'l2',
          originTransactionId: 'orig_l2_1',
          detachedCategoryName: '餐饮',
        ),
        _tx(
          id: 'det_from_l1',
          scope: 'user',
          ledgerId: null,
          type: 'expense',
          amountCent: 3000,
          bizDate: '2026-12-11',
          originLedgerId: 'l1',
          originTransactionId: 'orig_l1_1',
          detachedCategoryName: '餐饮',
        ),
      ];

      // Selecting ONLY Ledger l1's 餐饮 must match det_from_l1 and NOT leak det_from_l2
      final hits = BillSearchEngine.search(
        allTransactions: txns,
        allCategories: [catLedgerA, catLedgerB],
        filter: const BillSearchFilter(
          ledgerIds: {'l1'},
          includePersonalRecords: true,
          categoryIds: {'cat_a_food'},
        ),
        todayBizDate: '2026-12-27',
      );
      final hitIds = hits
          .expand((g) => g.transactions)
          .map((t) => t.id)
          .toList();
      expect(hitIds, ['det_from_l1']);
    });
  });
}

LocalCategory _cat(
  String id,
  String name, {
  String? parentId,
  String kind = 'expense',
}) {
  return LocalCategory(
    id: id,
    instanceId: 'i1',
    userId: 'u1',
    ledgerId: 'l1',
    kind: kind,
    parentId: parentId,
    name: name,
    icon: 'food',
    sort: 0,
    archivedAt: null,
    createdAt: '2026-01-01T00:00:00Z',
    updatedAt: '2026-01-01T00:00:00Z',
    deletedAt: null,
    lastSeq: '1',
  );
}

LocalTransaction _tx({
  required String id,
  String scope = 'ledger',
  String? ledgerId,
  required String type,
  required int amountCent,
  required String bizDate,
  String? categoryId,
  String? originalTransactionId,
  String? savingPlanId,
  bool authorDetached = false,
  String? originLedgerId,
  String? originTransactionId,
  String? detachedCategoryName,
}) {
  return LocalTransaction(
    id: id,
    instanceId: 'i1',
    userId: 'u1',
    scope: scope,
    ownerUserId: 'u1',
    ledgerId: ledgerId,
    authorDetached: authorDetached,
    accountMasked: false,
    type: type,
    amountCent: amountCent,
    accountId: 'acc1',
    toAccountId: type == 'transfer' ? 'acc2' : null,
    categoryId: categoryId,
    originalTransactionId: originalTransactionId,
    recurringTaskId: null,
    plannedOccurrence: null,
    savingPlanId: savingPlanId,
    originLedgerId: originLedgerId,
    originTransactionId: originTransactionId,
    detachedLedgerName: null,
    detachedCategoryName: detachedCategoryName,
    detachedAt: null,
    note: null,
    source: 'manual',
    importSourceId: null,
    bizDate: bizDate,
    bizTime: '12:00',
    createdBy: 'u1',
    createdAt: '${bizDate}T12:00:00+08:00',
    updatedAt: '${bizDate}T12:00:00+08:00',
    deletedAt: null,
    lastSeq: '1',
  );
}
