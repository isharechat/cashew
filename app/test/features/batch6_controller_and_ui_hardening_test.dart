import 'dart:async';
import 'dart:convert';

import 'package:cashew_app/core/domain/cashew_clock.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/core/widgets/widgets.dart';
import 'package:cashew_app/features/accounts/asset_detail_screen.dart';
import 'package:cashew_app/features/accounts/asset_overview_tab.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/profile/recurring_tasks_screen.dart';
import 'package:cashew_app/features/stats/category_donut_chart.dart';
import 'package:cashew_app/features/transactions/record_transaction_screen.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Future<({CashewDatabase db, CashewAppController ctrl})> _seedController({
  http.Client? httpClient,
  String userCreatedAt = '2026-12-30T17:00:00Z',
}) async {
  final db = CashewDatabase.inMemory();
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const ledgerId = 'l_main';
  const now = '2026-12-27T10:00:00Z';

  await db
      .into(db.serverSessions)
      .insert(
        ServerSessionsCompanion.insert(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://sync.example.com',
          email: 'batch6@example.com',
          nickname: 'Batch6User',
          userCreatedAt: userCreatedAt,
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'tok_initial',
          refreshToken: 'ref_initial',
          isActive: const Value(true),
          updatedAt: now,
        ),
      );
  await db
      .into(db.localLedgers)
      .insert(
        LocalLedgersCompanion.insert(
          id: ledgerId,
          instanceId: instanceId,
          userId: userId,
          name: '日常账本',
          ledgerType: 'daily',
          coverKey: 'cover_electric_blue',
          role: 'owner',
          membershipStatus: 'active',
          membershipEpoch: '1',
          contentEpoch: '1',
          ledgerVersion: '1',
          isInitial: const Value(true),
          joinedAt: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localCategories)
      .insert(
        LocalCategoriesCompanion.insert(
          id: 'cat_food',
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          kind: 'expense',
          name: '餐饮',
          icon: 'food_dining',
          lastSeq: '1',
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_bank',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '招行储蓄卡',
          openingBalanceCent: const Value(100000),
          openingEffectiveDate: const Value('2026-01-01'),
          accountBalanceVersion: const Value('1'),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localLedgerBoundAccounts)
      .insert(
        LocalLedgerBoundAccountsCompanion.insert(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          accountId: 'acc_bank',
          ownerUserId: userId,
          ownerNickname: 'Batch6User',
          boundByUserId: userId,
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '招行储蓄卡',
          currentBalanceCent: const Value(100000),
          createdAt: now,
        ),
      );

  final ctrl = CashewAppController(
    database: db,
    tokenStore: InMemoryTokenSecureStore(),
    apiClient: CashewApiClient(
      httpClient: httpClient ?? MockClient((_) async => http.Response('{}', 200)),
    ),
  );
  await ctrl.initialize();
  return (db: db, ctrl: ctrl);
}

void main() {
  tearDown(() {
    CashewClock.debugNowOverride = null;
  });

  group('Batch 6 controller hardening', () {
    test(
      'periodSummary follows Qianji refund rollback & over-refund income across months',
      () async {
        CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        final orig = await ctrl.createLedgerTransactionOffline(
          type: 'expense',
          amountCent: 10000,
          accountId: 'acc_bank',
          categoryId: 'cat_food',
          bizDate: '2026-11-28',
          note: '跨月退货原单',
        );
        await ctrl.createRefundOffline(
          originalTransactionId: orig.id,
          amountCent: 12500,
          accountId: 'acc_bank',
          bizDate: '2026-12-03',
          note: '超额退款',
        );

        await ctrl.setBillViewPeriod(
          mode: BillViewMode.month,
          year: 2026,
          month: 11,
        );
        final novSummary = ctrl.periodSummary(ctrl.filteredLedgerTransactions);
        expect(novSummary.expenseCent, 0);
        expect(novSummary.incomeCent, 2500);
        expect(novSummary.balanceCent, 2500);

        await ctrl.setBillViewPeriod(
          mode: BillViewMode.month,
          year: 2026,
          month: 12,
        );
        final decSummary = ctrl.periodSummary(ctrl.filteredLedgerTransactions);
        expect(decSummary.expenseCent, 0);
        expect(decSummary.incomeCent, 0);
        expect(decSummary.balanceCent, 0);
      },
    );

    test('usedDaysCount uses Asia/Shanghai calendar day boundaries', () async {
      // 2026-12-30T17:00:00Z == 2026-12-31 01:00 +08:00
      CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 31, 15, 0);
      final (:db, :ctrl) = await _seedController(
        userCreatedAt: '2026-12-30T17:00:00Z',
      );
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });
      // Still 2026-12-31 23:00 +08:00 -> day 1
      expect(ctrl.usedDaysCount, 1);

      // 2026-12-31T16:30:00Z == 2027-01-01 00:30 +08:00 -> day 2
      CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 31, 16, 30);
      expect(ctrl.usedDaysCount, 2);
    });

    test(
      'lazy derived caches return identical objects until dataRevision changes',
      () async {
        CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        final rev1 = ctrl.dataRevision;
        final nw1 = ctrl.netWorthOverview;
        final cc1 = ctrl.creditCardMetricsById;
        final sp1 = ctrl.savingPlansOverview;
        final tx1 = ctrl.filteredLedgerTransactions;
        final rf1 = ctrl.refundStatsByOriginalId;

        expect(identical(nw1, ctrl.netWorthOverview), isTrue);
        expect(identical(cc1, ctrl.creditCardMetricsById), isTrue);
        expect(identical(sp1, ctrl.savingPlansOverview), isTrue);
        expect(identical(tx1, ctrl.filteredLedgerTransactions), isTrue);
        expect(identical(rf1, ctrl.refundStatsByOriginalId), isTrue);

        await ctrl.createLedgerTransactionOffline(
          type: 'expense',
          amountCent: 500,
          accountId: 'acc_bank',
          categoryId: 'cat_food',
          bizDate: '2026-12-27',
        );

        expect(ctrl.dataRevision, greaterThan(rev1));
        expect(identical(nw1, ctrl.netWorthOverview), isFalse);
        expect(identical(tx1, ctrl.filteredLedgerTransactions), isFalse);
      },
    );

    test(
      'testServerConnection ignores stale out-of-order responses',
      () async {
        final firstCompleter = Completer<http.Response>();
        var callCount = 0;
        final mockHttp = MockClient((req) async {
          callCount++;
          if (callCount == 1) {
            return firstCompleter.future;
          }
          return http.Response(
            jsonEncode({
              'instance_id': '22222222-2222-4222-8222-222222222222',
              'protocol_version': 1,
              'minimum_client_version': '1.0.0',
              'sync_epoch': '1',
              'health': 'ok',
              'timezone': 'Asia/Shanghai',
              'currency': 'CNY',
              'open_registration': true,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        final slowFuture = ctrl.testServerConnection('https://slow.example.com');
        final fastOk = await ctrl.testServerConnection(
          'https://fast.example.com',
        );
        expect(fastOk, isTrue);
        expect(ctrl.verifiedServerUrl, 'https://fast.example.com');

        // Resolve the slower first call with a 500 error; must NOT overwrite state!
        firstCompleter.complete(http.Response('error', 500));
        final slowOk = await slowFuture;
        expect(slowOk, isFalse);
        expect(ctrl.verifiedServerUrl, 'https://fast.example.com');
        expect(ctrl.connectionError, isNull);
      },
    );

    test(
      'createAccountAdjustment detects pending outbox on soft-deleted tx and conflict serverRecordJson',
      () async {
        CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        // 1. Soft-deleted local transaction referencing acc_bank + pending delete outbox with minimal payload `{}`
        await db
            .into(db.localTransactions)
            .insert(
              LocalTransactionsCompanion.insert(
                id: 'tx_deleted_ref',
                instanceId: '11111111-1111-4111-8111-111111111111',
                userId: '22222222-2222-4222-8222-222222222222',
                scope: 'ledger',
                ownerUserId: '22222222-2222-4222-8222-222222222222',
                ledgerId: const Value('l_main'),
                type: 'expense',
                amountCent: 1000,
                accountId: const Value('acc_bank'),
                categoryId: const Value('cat_food'),
                bizDate: '2026-12-20',
                createdBy: '22222222-2222-4222-8222-222222222222',
                createdAt: '2026-12-20T10:00:00Z',
                updatedAt: '2026-12-20T10:00:00Z',
                deletedAt: const Value('2026-12-21T10:00:00Z'),
                lastSeq: const Value('77'),
              ),
            );
        await db
            .into(db.outboxMutations)
            .insert(
              OutboxMutationsCompanion.insert(
                mutationId: 'mut_del_tx',
                instanceId: '11111111-1111-4111-8111-111111111111',
                userId: '22222222-2222-4222-8222-222222222222',
                scope: 'ledger',
                ledgerId: const Value('l_main'),
                entityType: 'transaction',
                entityId: 'tx_deleted_ref',
                operation: 'delete',
                payloadJson: '{}',
                createdAt: '2026-12-21T10:00:00Z',
                updatedAt: '2026-12-21T10:00:00Z',
              ),
            );

        await expectLater(
          ctrl.createAccountAdjustment(
            accountId: 'acc_bank',
            targetBalanceCent: 105000,
            effectiveDate: '2026-12-27',
            reason: '平账',
          ),
          throwsA(
            isA<AccountStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'ACCOUNT_PENDING_OUTBOX',
            ),
          ),
        );

        // 2. Replace outbox with an open conflict draft whose serverRecordJson references acc_bank
        await (db.delete(db.outboxMutations)).go();
        await db
            .into(db.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft_srv_ref',
                instanceId: '11111111-1111-4111-8111-111111111111',
                userId: '22222222-2222-4222-8222-222222222222',
                category: 'business_conflict',
                entityType: 'transaction',
                entityId: 'tx_unknown',
                operation: 'update',
                scope: 'ledger',
                errorCode: 'BASE_SEQ_CONFLICT',
                errorMessage: 'conflict',
                localPayloadJson: '{"note":"only note"}',
                serverRecordJson: const Value('{"account_id":"acc_bank"}'),
                createdAt: '2026-12-21T10:00:00Z',
                updatedAt: '2026-12-21T10:00:00Z',
              ),
            );
        await ctrl.initialize();

        await expectLater(
          ctrl.createAccountAdjustment(
            accountId: 'acc_bank',
            targetBalanceCent: 105000,
            effectiveDate: '2026-12-27',
            reason: '平账',
          ),
          throwsA(
            isA<AccountStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'ACCOUNT_PENDING_CONFLICT',
            ),
          ),
        );
      },
    );
  });

  group('Batch 6 UI hardening', () {
    testWidgets(
      'CashewSwipeActionRow does not rebuild child during swipe drag/animation',
      (tester) async {
        var childBuilds = 0;
        var isOpen = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: CashewSwipeActionRow(
                  isOpen: isOpen,
                  onOpenChanged: (v) => setState(() => isOpen = v),
                  actions: [
                    CashewSwipeAction(
                      key: const Key('swipe_act_del'),
                      icon: Icons.delete,
                      label: '删除',
                      backgroundColor: Colors.red,
                      onTap: () {},
                    ),
                  ],
                  child: Builder(
                    builder: (_) {
                      childBuilds++;
                      return const SizedBox(
                        height: 60,
                        width: double.infinity,
                        child: Text('Row Content'),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        expect(childBuilds, 1);

        // Drag row left incrementally without changing parent state.
        final gesture = await tester.startGesture(const Offset(300, 30));
        await gesture.moveBy(const Offset(-20, 0));
        await tester.pump();
        await gesture.moveBy(const Offset(-30, 0));
        await tester.pump();
        expect(childBuilds, 1);
        expect(find.byKey(const Key('swipe_act_del')), findsOneWidget);
        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'CategoryDonutChart safely truncates multi-code-unit emoji names',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: const Scaffold(
              body: CategoryDonutChart(
                slices: [
                  CategoryDonutSlice(
                    name: '🍔🍕🍜🍣🍰🍩',
                    ratio: 1.0,
                    color: Colors.blue,
                  ),
                ],
                centerLabel: '总支出',
                centerValue: '¥100.00',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RecordTransactionScreen editing a refund keeps refund mode, locks ledger, and replaces 再记 with 清零',
      (tester) async {
        CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        final orig = await ctrl.createLedgerTransactionOffline(
          type: 'expense',
          amountCent: 5000,
          accountId: 'acc_bank',
          categoryId: 'cat_food',
          bizDate: '2026-12-20',
          note: '原餐饮支出',
        );
        final refund = await ctrl.createRefundOffline(
          originalTransactionId: orig.id,
          amountCent: 1500,
          accountId: 'acc_bank',
          bizDate: '2026-12-22',
          note: '部分退款',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: RecordTransactionScreen(
              controller: ctrl,
              editingTransaction: refund,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('record_type_refund')), findsOneWidget);
        expect(
          find.byKey(const Key('record_refund_origin_card')),
          findsOneWidget,
        );
        expect(find.text('清零'), findsOneWidget);
        expect(find.text('再记'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('RecurringTasksScreen renders account_unbound pause reason', (
      tester,
    ) async {
      CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await db
          .into(db.localRecurringTasks)
          .insert(
            LocalRecurringTasksCompanion.insert(
              id: 'rt_unbound',
              instanceId: '11111111-1111-4111-8111-111111111111',
              userId: '22222222-2222-4222-8222-222222222222',
              ledgerId: const Value('l_main'),
              categoryId: const Value('cat_food'),
              accountId: 'acc_bank',
              recordJson: jsonEncode({
                'id': 'rt_unbound',
                'user_id': '22222222-2222-4222-8222-222222222222',
                'name': '解绑测试任务',
                'ledger_id': 'l_main',
                'enabled': false,
                'paused_reason': 'account_unbound',
                'start_date': '2026-12-01',
                'rule': {'frequency': 'monthly', 'day_of_month': 1},
                'txn_template': {
                  'type': 'expense',
                  'amount_cent': 2000,
                  'account_id': 'acc_bank',
                  'category_id': 'cat_food',
                },
                'created_at': '2026-12-01T00:00:00Z',
                'updated_at': '2026-12-01T00:00:00Z',
                'last_seq': '1',
              }),
            ),
          );
      await ctrl.initialize();

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: RecurringTasksScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('已自动暂停：账户已解绑'), findsOneWidget);
    });

    testWidgets(
      'AssetOverviewTabView prompts cascade archive when account has active bound saving plan',
      (tester) async {
        CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await ctrl.createSavingPlan(
          name: '买房首付',
          icon: 'home',
          targetAmountCent: 500000,
          accountId: 'acc_bank',
          startDate: '2026-01-01',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: AssetOverviewTabView(controller: ctrl),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.drag(
          find.byKey(const Key('asset_row_acc_bank')),
          const Offset(-160, 0),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('asset_swipe_delete_acc_bank')));
        await tester.pumpAndSettle();

        expect(find.text('同时归档'), findsOneWidget);
        await tester.tap(find.text('同时归档'));
        await tester.pumpAndSettle();

        final acc = ctrl.accounts.firstWhere((a) => a.id == 'acc_bank');
        expect(acc.archivedAt, isNotNull);
        expect(
          ctrl.savingPlans.firstWhere((p) => p.name == '买房首付').status,
          'archived',
        );
      },
    );

    testWidgets(
      'AssetDetailScreen shows credit opening split action and submits billed debt',
      (tester) async {
        CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
        Map<String, dynamic>? sentSplitBody;
        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/credit-card-split')) {
            sentSplitBody = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'id': 'acc_cc',
                'user_id': '22222222-2222-4222-8222-222222222222',
                'account_group': 'credit',
                'sub_type': 'credit_card',
                'icon_key': 'bank_cmb',
                'name': '招行信用卡',
                'include_in_net_worth': true,
                'opening_balance_cent': -30000,
                'opening_effective_date': '2026-12-20',
                'credit_limit_cent': 500000,
                'statement_day': 10,
                'due_day_rule': {'rule_type': 'fixed_day', 'value': 28},
                'statement_day_inclusion': 'previous_cycle',
                'debt_baseline_state': 'confirmed',
                'baseline_statement_date': '2026-12-10',
                'opening_billed_debt_cent': 12000,
                'sort': 1,
                'account_balance_version': '2',
                'created_at': '2026-12-20T00:00:00Z',
                'updated_at': '2026-12-27T10:00:00Z',
                'last_seq': '2',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        });

        final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await db
            .into(db.localAccounts)
            .insert(
              LocalAccountsCompanion.insert(
                id: 'acc_cc',
                instanceId: '11111111-1111-4111-8111-111111111111',
                userId: '22222222-2222-4222-8222-222222222222',
                accountGroup: 'credit',
                subType: 'credit_card',
                iconKey: 'bank_cmb',
                name: '招行信用卡',
                openingBalanceCent: const Value(-30000),
                openingEffectiveDate: const Value('2026-12-20'),
                creditLimitCent: const Value(500000),
                statementDay: const Value(10),
                dueDayRuleType: const Value('fixed_day'),
                dueDayRuleValue: const Value(28),
                statementDayInclusion: const Value('previous_cycle'),
                debtBaselineState: const Value('pending_split'),
                lastSeq: const Value('1'),
                createdAt: '2026-12-20T00:00:00Z',
                updatedAt: '2026-12-20T00:00:00Z',
              ),
            );
        // Already-booked card: confirming the billed debt is no longer an initialization edit,
        // so it must go through the online split command.
        await db
            .into(db.localTransactions)
            .insert(
              LocalTransactionsCompanion.insert(
                id: 'tx_booked',
                instanceId: '11111111-1111-4111-8111-111111111111',
                userId: '22222222-2222-4222-8222-222222222222',
                scope: 'ledger',
                ownerUserId: '22222222-2222-4222-8222-222222222222',
                ledgerId: const Value('l_main'),
                type: 'expense',
                amountCent: 1000,
                accountId: const Value('acc_cc'),
                categoryId: const Value('cat_food'),
                bizDate: '2026-12-21',
                createdBy: '22222222-2222-4222-8222-222222222222',
                createdAt: '2026-12-21T10:00:00Z',
                updatedAt: '2026-12-21T10:00:00Z',
              ),
            );
        await ctrl.initialize();

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: AssetDetailScreen(controller: ctrl, accountId: 'acc_cc'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('asset_detail_statement_pending')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('asset_detail_confirm_split_btn')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('asset_detail_confirm_split_btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('credit_split_billed_input')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('credit_split_keypad_sheet')),
          findsOneWidget,
        );
        for (final digit in ['1', '2', '0']) {
          await tester.tap(find.byKey(Key('keypad_key_$digit')));
          await tester.pump();
        }
        await tester.tap(
          find.byKey(const Key('credit_split_keypad_confirm_btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('credit_split_confirm_btn')));
        await tester.pumpAndSettle();

        expect(sentSplitBody, isNotNull);
        expect(sentSplitBody!['opening_billed_debt_cent'], 12000);
        expect(sentSplitBody!['baseline_statement_date'], '2026-12-10');
        expect(
          find.byKey(const Key('asset_detail_statement_pending')),
          findsNothing,
        );
      },
    );
  });
}
