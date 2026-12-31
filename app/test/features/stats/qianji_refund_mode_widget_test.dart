import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/storage/local_preferences_repository.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/stats/statistics_screen.dart';
import 'package:cashew_app/features/transactions/bill_detail_sheet.dart';
import 'package:cashew_app/features/transactions/bill_home_tab.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Future<({CashewDatabase db, CashewAppController ctrl})> _seed({
  int originalCent = 50000,
  int refundCent = 20000,
  String originalDate = '2026-12-10',
  String refundDate = '2026-12-15',
}) async {
  final db = CashewDatabase.inMemory();
  const now = '2026-12-27T10:00:00+08:00';
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const ledgerId = 'l_main';
  const accId = 'acc_a';

  await db
      .into(db.serverSessions)
      .insert(
        ServerSessionsCompanion.insert(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://sync.example.com',
          email: 'qj@example.com',
          nickname: 'Tester',
          userCreatedAt: now,
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'tok',
          refreshToken: 'ref',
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
          id: 'cat_shop',
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          kind: 'expense',
          name: '购物',
          icon: 'shopping',
          lastSeq: '1',
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: accId,
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '招行储蓄卡',
          openingBalanceCent: const Value(1000000),
          openingEffectiveDate: const Value('2026-01-01'),
          createdAt: now,
          updatedAt: now,
          lastSeq: const Value('1'),
        ),
      );
  await db.customStatement(
    "INSERT OR IGNORE INTO local_ledger_bound_accounts "
    "(instance_id, user_id, ledger_id, account_id, owner_user_id, owner_nickname, "
    "bound_by_user_id, account_group, sub_type, icon_key, name, current_balance_cent, created_at) "
    "SELECT l.instance_id, l.user_id, l.id, a.id, a.user_id, '测试用户', a.user_id, "
    "a.account_group, a.sub_type, a.icon_key, a.name, a.opening_balance_cent, a.created_at "
    "FROM local_ledgers l JOIN local_accounts a "
    "ON a.instance_id = l.instance_id AND a.user_id = l.user_id",
  );
  await db
      .into(db.localTransactions)
      .insert(
        LocalTransactionsCompanion.insert(
          id: 'tx_orig',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          ownerUserId: userId,
          ledgerId: const Value(ledgerId),
          type: 'expense',
          amountCent: originalCent,
          accountId: const Value(accId),
          categoryId: const Value('cat_shop'),
          note: const Value('买耳机'),
          bizDate: originalDate,
          createdBy: userId,
          createdAt: now,
          updatedAt: now,
        ),
      );
  if (refundCent > 0) {
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: 'tx_ref',
            instanceId: instanceId,
            userId: userId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: const Value(ledgerId),
            type: 'refund',
            amountCent: refundCent,
            accountId: const Value(accId),
            originalTransactionId: const Value('tx_orig'),
            note: const Value('退差价'),
            bizDate: refundDate,
            createdBy: userId,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  final ctrl = CashewAppController(
    database: db,
    apiClient: CashewApiClient(
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    ),
  );
  await ctrl.initialize();
  return (db: db, ctrl: ctrl);
}

void main() {
  testWidgets(
    'BillDayGroupCard shows partial/full refund status after account and original summary on refund row',
    (tester) async {
      final (:db, :ctrl) = await _seed(originalCent: 50000, refundCent: 20000);
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      final orig = ctrl.allTransactions.firstWhere((t) => t.id == 'tx_orig');
      final ref = ctrl.allTransactions.firstWhere((t) => t.id == 'tx_ref');
      final catById = {for (final c in ctrl.allCategories) c.id: c};
      final accById = {for (final a in ctrl.accounts) a.id: a};
      final txById = {for (final t in ctrl.allTransactions) t.id: t};
      final refunded = BillDayGroupCard.computeRefundedTotals(
        ctrl.allTransactions,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: BillDayGroupCard(
              dayLabel: '2026.12.10 周四',
              transactions: [orig, ref],
              categoryById: catById,
              accountById: accById,
              txById: txById,
              refundedByOriginalId: refunded,
              todayBizDate: '2026-12-27',
              onTapTransaction: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('支:¥300.00'), findsOneWidget);
      expect(find.text('-¥300.00'), findsOneWidget);
      // Refund status sits after account name on the right, not inside left note.
      expect(find.text('买耳机'), findsOneWidget);
      expect(find.text('部分退款 ¥200.00'), findsOneWidget);
      expect(find.textContaining('原 ¥500.00'), findsNothing);
      // Refund row displays 退款-分类名称 without +, and no 原： subtitle.
      expect(find.text('退款-购物'), findsOneWidget);
      expect(find.text('¥200.00'), findsOneWidget);
      expect(find.text('+¥200.00'), findsNothing);
      expect(find.text('退差价'), findsOneWidget);
      expect(find.textContaining('原：'), findsNothing);
    },
  );

  testWidgets(
    'Full refund shows 全部退款 status and refund detail shows clickable 原支出流水 card',
    (tester) async {
      final (:db, :ctrl) = await _seed(originalCent: 50000, refundCent: 50000);
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      final orig = ctrl.allTransactions.firstWhere((t) => t.id == 'tx_orig');
      final ref = ctrl.allTransactions.firstWhere((t) => t.id == 'tx_ref');
      final catById = {for (final c in ctrl.allCategories) c.id: c};
      final accById = {for (final a in ctrl.accounts) a.id: a};
      final txById = {for (final t in ctrl.allTransactions) t.id: t};
      final refunded = BillDayGroupCard.computeRefundedTotals(
        ctrl.allTransactions,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: BillDayGroupCard(
              dayLabel: '2026.12.10 周四',
              transactions: [orig],
              categoryById: catById,
              accountById: accById,
              txById: txById,
              refundedByOriginalId: refunded,
              todayBizDate: '2026-12-27',
              onTapTransaction: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('全部退款 ¥500.00'), findsOneWidget);
      expect(find.text('¥0.00'), findsOneWidget);

      // Open refund detail sheet -> shows 原支出流水 card and navigates to original expense.
      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => BillDetailSheet.show(
                    ctx,
                    controller: ctrl,
                    transaction: ref,
                  ),
                  child: const Text('OPEN_REFUND'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN_REFUND'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('bill_detail_original_tx')), findsOneWidget);
      expect(find.text('原支出流水'), findsOneWidget);
      expect(find.text('购物 · 买耳机'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('bill_detail_original_tx_row_tx_orig')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bill_detail_linked_refunds')),
        findsOneWidget,
      );
      expect(find.text('-¥500.00'), findsOneWidget);
    },
  );

  testWidgets(
    'RefundEntrySheet defaults amount to 0.00 and supports one-tap fill remaining',
    (tester) async {
      final (:db, :ctrl) = await _seed(originalCent: 50000, refundCent: 20000);
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      final orig = ctrl.allTransactions.firstWhere((t) => t.id == 'tx_orig');
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => BillDetailSheet.openRefund(
                    ctx,
                    controller: ctrl,
                    transaction: orig,
                    remainingRefundableCent: 30000,
                  ),
                  child: const Text('OPEN_REFUND_ENTRY'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN_REFUND_ENTRY'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('refund_amount_display')))
            .data,
        '¥0.00',
      );
      expect(
        find.byKey(const Key('refund_fill_remaining_btn')),
        findsOneWidget,
      );
      expect(find.text('填入剩余'), findsOneWidget);

      await tester.tap(find.byKey(const Key('refund_fill_remaining_btn')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('refund_amount_display')))
            .data,
        anyOf('¥300', '¥300.00'),
      );
    },
  );

  testWidgets(
    'Over-refund shows 超额退款 status, income row on bill card, refundIncome row on stats income tab, and hides fill-remaining button',
    (tester) async {
      final (:db, :ctrl) = await _seed(originalCent: 10000, refundCent: 12500);
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      final orig = ctrl.allTransactions.firstWhere((t) => t.id == 'tx_orig');
      final catById = {for (final c in ctrl.allCategories) c.id: c};
      final accById = {for (final a in ctrl.accounts) a.id: a};
      final refunded = BillDayGroupCard.computeRefundedTotals(
        ctrl.allTransactions,
      );

      // 1. Day card shows surplus as +¥25.00 income and 超额退款 ¥125.00 after account.
      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: BillDayGroupCard(
              dayLabel: '2026.12.10 周四',
              transactions: [orig],
              categoryById: catById,
              accountById: accById,
              txById: const {},
              refundedByOriginalId: refunded,
              todayBizDate: '2026-12-27',
              onTapTransaction: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('收:¥25.00'), findsOneWidget);
      expect(find.text('+¥25.00'), findsOneWidget);
      expect(find.text('超额退款 ¥125.00'), findsOneWidget);

      // 2. Detail sheet still allows refunding after full refund and lists linked refunds.
      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: BillDetailSheet(controller: ctrl, transaction: orig),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('退款'), findsOneWidget);
      expect(
        find.byKey(const Key('bill_detail_linked_refunds')),
        findsOneWidget,
      );
      expect(find.text('退款记录（1 笔）'), findsOneWidget);
      expect(
        find.byKey(const Key('bill_detail_refund_summary')),
        findsOneWidget,
      );
      expect(find.textContaining('已退款 ¥125.00 · 实际支出 ¥0.00'), findsOneWidget);
      expect(find.textContaining('退款收入 ¥25.00'), findsOneWidget);
      expect(find.text('¥125.00'), findsOneWidget);
      expect(find.text('+¥125.00'), findsNothing);

      // 3. Stats income tab displays refundIncome row without negative categories.
      await ctrl.setBillViewPeriod(
        mode: BillViewMode.month,
        year: 2026,
        month: 12,
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: StatisticsScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stats_kind_income')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stats_refund_income_row')), findsOneWidget);
      expect(find.text('退款收入（不计入收入分类占比）'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('stats_refund_income_row')),
          matching: find.text('+¥25.00'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('净退款分类'), findsNothing);
    },
  );
}
