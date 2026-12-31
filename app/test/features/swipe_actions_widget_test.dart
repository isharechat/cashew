import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/accounts/add_asset_flow.dart';
import 'package:cashew_app/features/accounts/asset_overview_tab.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/transactions/bill_home_tab.dart';
import 'package:cashew_app/features/transactions/record_transaction_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const instanceId = 'inst-swipe-test';
  const userId = 'user-owner';
  const otherUserId = 'user-other';
  const ledgerId = 'ledger-daily';
  const boundFundAccId = 'acc-fund-ref';
  const freeFundAccId = 'acc-fund-free';
  const creditAccId = 'acc-credit';
  const expCatId = 'cat-exp';
  const incCatId = 'cat-inc';
  const expenseTxId = 'tx-expense';
  const incomeTxId = 'tx-income';
  const maskedTxId = 'tx-masked';
  const nowIso = '2026-12-30T10:00:00+08:00';

  Future<(CashewDatabase, CashewAppController)> seed() async {
    final db = CashewDatabase.inMemory();
    final ctrl = CashewAppController(
      database: db,
      apiClient: CashewApiClient(),
    );

    await db
        .into(db.serverSessions)
        .insert(
          ServerSessionsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            serverUrl: 'http://127.0.0.1:8080',
            email: 'owner@example.com',
            nickname: '测试用户',
            accessToken: 'tok',
            refreshToken: 'ref',
            syncEpoch: '1',
            authEpoch: '1',
            protocolVersion: 1,
            minimumClientVersion: '1.0.0',
            isActive: const Value(true),
            userCreatedAt: nowIso,
            updatedAt: nowIso,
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
            ledgerVersion: '1',
            contentEpoch: '1',
            joinedAt: nowIso,
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localCategories)
        .insert(
          LocalCategoriesCompanion.insert(
            id: expCatId,
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            kind: 'expense',
            name: '餐饮',
            icon: 'food_dining',
            lastSeq: '1',
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localCategories)
        .insert(
          LocalCategoriesCompanion.insert(
            id: incCatId,
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            kind: 'income',
            name: '工资',
            icon: 'salary',
            lastSeq: '2',
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: boundFundAccId,
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank_cmb',
            name: '招商储蓄',
            openingBalanceCent: const Value(100000),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: freeFundAccId,
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'cash',
            iconKey: 'cash',
            name: '闲置现金',
            openingBalanceCent: const Value(0),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: creditAccId,
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'credit',
            subType: 'credit_card',
            iconKey: 'bank_cmb',
            name: '招行信用卡',
            openingBalanceCent: const Value(-20000),
            creditLimitCent: const Value(500000),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localLedgerBoundAccounts)
        .insert(
          LocalLedgerBoundAccountsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            accountId: boundFundAccId,
            ownerUserId: userId,
            ownerNickname: '测试用户',
            boundByUserId: userId,
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank_cmb',
            name: '招商储蓄',
            currentBalanceCent: const Value(100000),
            createdAt: nowIso,
          ),
        );
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: expenseTxId,
            instanceId: instanceId,
            userId: userId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: const Value(ledgerId),
            type: 'expense',
            amountCent: 5000,
            accountId: const Value(boundFundAccId),
            categoryId: const Value(expCatId),
            note: const Value('午餐'),
            bizDate: '2026-12-30',
            createdBy: userId,
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: incomeTxId,
            instanceId: instanceId,
            userId: userId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: const Value(ledgerId),
            type: 'income',
            amountCent: 20000,
            accountId: const Value(boundFundAccId),
            categoryId: const Value(incCatId),
            note: const Value('补贴'),
            bizDate: '2026-12-30',
            createdBy: userId,
            createdAt: '2026-12-30T09:00:00+08:00',
            updatedAt: '2026-12-30T09:00:00+08:00',
          ),
        );
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: maskedTxId,
            instanceId: instanceId,
            userId: userId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: const Value(ledgerId),
            type: 'income',
            amountCent: 1000,
            accountId: const Value(null),
            accountMasked: const Value(true),
            categoryId: const Value(incCatId),
            note: const Value('他人收入'),
            bizDate: '2026-12-30',
            createdBy: otherUserId,
            createdAt: '2026-12-30T08:00:00+08:00',
            updatedAt: '2026-12-30T08:00:00+08:00',
          ),
        );

    await ctrl.initialize();
    return (db, ctrl);
  }

  testWidgets(
    'home bill list left swipe reveals refund/edit/delete per permissions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final (db, ctrl) = await seed();
      addTearDown(db.close);
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                BillHomeTabView(
                  controller: ctrl,
                  onOpenSearch: () {},
                  onOpenStats: () {},
                  onOpenProfile: () {},
                  onOpenLedgers: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default collapsed
      expect(
        find.byKey(const Key('bill_swipe_refund_$expenseTxId')),
        findsNothing,
      );

      // Swipe expense row -> refund, edit, delete
      await tester.drag(
        find.byKey(const Key('bill_tx_row_$expenseTxId')),
        const Offset(-240, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bill_swipe_refund_$expenseTxId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bill_swipe_edit_$expenseTxId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bill_swipe_delete_$expenseTxId')),
        findsOneWidget,
      );

      // Swipe income row -> closes expense, shows only edit & delete
      await tester.drag(
        find.byKey(const Key('bill_tx_row_$incomeTxId')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bill_swipe_refund_$expenseTxId')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('bill_swipe_refund_$incomeTxId')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('bill_swipe_edit_$incomeTxId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bill_swipe_delete_$incomeTxId')),
        findsOneWidget,
      );

      // Masked row by another member has no swipe actions
      await tester.drag(
        find.byKey(const Key('bill_tx_row_$maskedTxId')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bill_swipe_edit_$maskedTxId')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('bill_swipe_delete_$maskedTxId')),
        findsNothing,
      );

      // Trigger refund on expense row
      await tester.drag(
        find.byKey(const Key('bill_tx_row_$expenseTxId')),
        const Offset(-240, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bill_swipe_refund_$expenseTxId')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('refund_custom_keypad')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Trigger edit on income row
      await tester.drag(
        find.byKey(const Key('bill_tx_row_$incomeTxId')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bill_swipe_edit_$incomeTxId')));
      await tester.pumpAndSettle();
      expect(find.byType(RecordTransactionScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Trigger delete confirmation on income row
      await tester.drag(
        find.byKey(const Key('bill_tx_row_$incomeTxId')),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bill_swipe_delete_$incomeTxId')));
      await tester.pumpAndSettle();
      expect(find.text('删除账单'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(
        ctrl.allTransactions.any(
          (t) => t.id == incomeTxId && t.deletedAt == null,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'asset overview list left swipe reveals edit/delete and enforces archive-only for referenced accounts',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final (db, ctrl) = await seed();
      addTearDown(db.close);
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ListenableBuilder(
                listenable: ctrl,
                builder: (_, _) => AssetOverviewTabView(controller: ctrl),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default collapsed
      expect(
        find.byKey(const Key('asset_swipe_edit_$boundFundAccId')),
        findsNothing,
      );

      // Swipe referenced fund account -> edit & delete
      await tester.drag(
        find.byKey(const Key('asset_row_$boundFundAccId')),
        const Offset(-180, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('asset_swipe_edit_$boundFundAccId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('asset_swipe_delete_$boundFundAccId')),
        findsOneWidget,
      );

      // Tap edit -> opens AddEditAccountScreen
      await tester.tap(
        find.byKey(const Key('asset_swipe_edit_$boundFundAccId')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AddEditAccountScreen), findsOneWidget);
      expect(find.textContaining('编辑资产'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Swipe referenced fund account -> delete offers archive instead
      await tester.drag(
        find.byKey(const Key('asset_row_$boundFundAccId')),
        const Offset(-180, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('asset_swipe_delete_$boundFundAccId')),
      );
      await tester.pumpAndSettle();
      expect(find.text('无法删除账户'), findsOneWidget);
      await tester.tap(find.text('归档'));
      await tester.pumpAndSettle();
      expect(
        ctrl.accounts.firstWhere((a) => a.id == boundFundAccId).archivedAt,
        isNotNull,
      );

      // Archived account swipe reveals 恢复 and restores it to the active list
      await tester.drag(
        find.byKey(const Key('asset_row_$boundFundAccId')),
        const Offset(-240, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('asset_swipe_restore_$boundFundAccId')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('asset_swipe_restore_$boundFundAccId')),
      );
      await tester.pumpAndSettle();
      expect(
        ctrl.accounts
            .firstWhere((a) => a.id == boundFundAccId)
            .archivedAt,
        isNull,
      );

      // Swipe unreferenced credit card -> closes when free cash row swiped
      await tester.drag(
        find.byKey(const Key('asset_row_$creditAccId')),
        const Offset(-180, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('asset_swipe_delete_$creditAccId')),
        findsOneWidget,
      );

      await tester.drag(
        find.byKey(const Key('asset_row_$freeFundAccId')),
        const Offset(-180, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('asset_swipe_delete_$creditAccId')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('asset_swipe_delete_$freeFundAccId')),
        findsOneWidget,
      );

      // Confirm delete of unreferenced account
      await tester.tap(
        find.byKey(const Key('asset_swipe_delete_$freeFundAccId')),
      );
      await tester.pumpAndSettle();
      expect(find.text('删除账户'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(ctrl.accounts.any((a) => a.id == freeFundAccId), isFalse);
    },
  );
}
