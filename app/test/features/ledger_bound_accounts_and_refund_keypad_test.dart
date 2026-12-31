import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/core/widgets/cashew_header_icon_button.dart';
import 'package:cashew_app/core/widgets/cashew_help_sheet.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/ledgers/ledger_bound_accounts_screen.dart';
import 'package:cashew_app/features/search/bill_search_screen.dart';
import 'package:cashew_app/features/transactions/bill_detail_sheet.dart';
import 'package:cashew_app/features/transactions/record_transaction_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const instanceId = 'inst-bound-test';
  const userId = 'user-a';
  const memberBId = 'user-b';
  const ledgerId = 'ledger-shared';
  const emptyLedgerId = 'ledger-empty';
  const ownBoundAccId = 'acc-a-bound';
  const ownUnboundAccId = 'acc-a-unbound';
  const memberBoundAccId = 'acc-b-bound';
  const expCatId = 'cat-exp-food';
  const incCatId = 'cat-inc-salary';
  const expenseTxId = 'tx-exp-1';
  const nowIso = '2026-12-29T10:00:00+08:00';

  Future<(CashewDatabase, CashewAppController)> seedController() async {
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
            email: 'a@example.com',
            nickname: '金小满A',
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
            name: '家庭共享账本',
            ledgerType: 'family',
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
        .into(db.localLedgers)
        .insert(
          LocalLedgersCompanion.insert(
            id: emptyLedgerId,
            instanceId: instanceId,
            userId: userId,
            name: '未绑账户账本',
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
            id: ownBoundAccId,
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank_cmb',
            name: 'A招行储蓄',
            openingBalanceCent: const Value(100000),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: ownUnboundAccId,
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'cash',
            iconKey: 'cash',
            name: 'A私密现金',
            openingBalanceCent: const Value(50000),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );

    // Bind ownBoundAccId and memberBoundAccId (owned by memberBId) to ledgerId
    await db
        .into(db.localLedgerBoundAccounts)
        .insert(
          LocalLedgerBoundAccountsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            accountId: ownBoundAccId,
            ownerUserId: userId,
            ownerNickname: '金小满A',
            boundByUserId: userId,
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank_cmb',
            name: 'A招行储蓄',
            currentBalanceCent: const Value(100000),
            createdAt: nowIso,
          ),
        );
    await db
        .into(db.localLedgerBoundAccounts)
        .insert(
          LocalLedgerBoundAccountsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            accountId: memberBoundAccId,
            ownerUserId: memberBId,
            ownerNickname: '林小满B',
            boundByUserId: memberBId,
            accountGroup: 'credit',
            subType: 'credit_card',
            iconKey: 'bank_cmb',
            name: 'B招行信用卡',
            currentBalanceCent: const Value(-12000),
            creditLimitCent: const Value(500000),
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
            amountCent: 18000,
            accountId: const Value(ownBoundAccId),
            categoryId: const Value(expCatId),
            note: const Value('聚餐'),
            bizDate: '2026-12-28',
            createdBy: userId,
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );

    await ctrl.initialize();
    return (db, ctrl);
  }

  testWidgets('账本搜索只列本账本已绑定的个人账户', (tester) async {
    final (db, ctrl) = await seedController();
    addTearDown(db.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: CashewTheme.light(),
        home: BillSearchScreen(controller: ctrl, initialLedgerId: ledgerId),
      ),
    );
    await tester.tap(find.byKey(const Key('search_tab_filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('search_filter_asset_row')));
    await tester.pumpAndSettle();
    expect(find.text('A招行储蓄'), findsWidgets);
    expect(find.text('A私密现金'), findsNothing);
    expect(find.text('B招行信用卡'), findsNothing);
  });

  testWidgets(
    'refund sheet uses custom CashewQianjiKeypad and allows refunding to member bound account',
    (tester) async {
      final (db, ctrl) = await seedController();
      addTearDown(db.close);

      final tx = ctrl.allTransactions.firstWhere((t) => t.id == expenseTxId);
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
                    transaction: tx,
                  ),
                  child: const Text('OPEN_DETAIL'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN_DETAIL'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('bill_detail_refund_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('聚餐（2026-12-28）'), findsOneWidget);
      // Custom keypad present, no native DropdownButtonFormField
      expect(find.byKey(const Key('refund_custom_keypad')), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);

      // Switch destination account to member's bound account
      await tester.tap(find.byKey(const Key('refund_account_pill')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('pick_account_$ownBoundAccId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('pick_account_$memberBoundAccId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('pick_account_$ownUnboundAccId')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('pick_account_$memberBoundAccId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_account_confirm_btn')));
      await tester.pumpAndSettle();

      // Default amount starts at 0; tap 「填入剩余」 before submitting.
      await tester.tap(find.byKey(const Key('refund_fill_remaining_btn')));
      await tester.pumpAndSettle();

      // Submit via custom keypad save button
      await tester.tap(find.byKey(const Key('refund_submit_btn')));
      await tester.pumpAndSettle();

      final refunds = ctrl.allTransactions
          .where((t) => t.type == 'refund' && t.deletedAt == null)
          .toList();
      expect(refunds, hasLength(1));
      expect(refunds.first.accountId, memberBoundAccId);
      expect(refunds.first.amountCent, 18000);
      expect(refunds.first.bizTime, isNotNull);
      expect(refunds.first.bizTime, matches(RegExp(r'^\d{2}:\d{2}$')));
    },
  );

  testWidgets(
    'RecordTransactionScreen enforces bound accounts and routes cross-user transfer to ledger scope',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final (db, ctrl) = await seedController();
      addTearDown(db.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: RecordTransactionScreen(
            controller: ctrl,
            initialType: 'expense',
            initialLedgerId: ledgerId,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Expense picker only shows own bound account (excludes unbound & member)
      await tester.tap(find.byKey(const Key('record_account_pill')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('pick_account_$ownBoundAccId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('pick_account_$ownUnboundAccId')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('pick_account_$memberBoundAccId')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('record_account_confirm_btn')));
      await tester.pumpAndSettle();

      // Switch to transfer -> destination picker includes member bound account
      await tester.tap(find.text('转账'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transfer_to_account_card')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('pick_account_$memberBoundAccId')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('pick_account_$memberBoundAccId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_account_confirm_btn')));
      await tester.pumpAndSettle();

      // Enter 50 via keypad and save -> Form 5 ledger transfer
      await tester.tap(find.byKey(const Key('keypad_key_5')));
      await tester.tap(find.byKey(const Key('keypad_key_0')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('keypad_key_save')));
      await tester.pumpAndSettle();

      final transfers = ctrl.allTransactions
          .where((t) => t.type == 'transfer' && t.deletedAt == null)
          .toList();
      expect(transfers, hasLength(1));
      expect(transfers.first.scope, 'ledger');
      expect(transfers.first.accountId, ownBoundAccId);
      expect(transfers.first.toAccountId, memberBoundAccId);
      expect(transfers.first.amountCent, 5000);
    },
  );

  testWidgets(
    'LedgerBoundAccountsScreen & MemberBoundAccountDetailScreen show read-only real balance and empty CTA',
    (tester) async {
      final (db, ctrl) = await seedController();
      addTearDown(db.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: LedgerBoundAccountsScreen(controller: ctrl, ledgerId: ledgerId),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('我的绑定账户（1）'), findsOneWidget);
      expect(find.text('成员绑定账户（1）'), findsOneWidget);
      expect(find.textContaining('仅可选以下绑定账户'), findsNothing);
      final bindBtn = find.byKey(const Key('ledger_bind_account_btn'));
      expect(tester.widget(bindBtn), isA<CashewHeaderIconButton>());
      expect(
        find.descendant(of: bindBtn, matching: find.byType(Text)),
        findsNothing,
      );
      expect(find.text('B招行信用卡'), findsOneWidget);
      expect(find.text('-¥120.00'), findsOneWidget);
      expect(
        find.byKey(const Key('unbind_account_btn_$ownBoundAccId')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('unbind_account_btn_$memberBoundAccId')),
        findsNothing,
      );

      // Left swipe reveals own unbind button, then swiping another row closes it
      await tester.drag(
        find.byKey(const Key('bound_account_row_$ownBoundAccId')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('unbind_account_btn_$ownBoundAccId')),
        findsOneWidget,
      );

      await tester.drag(
        find.byKey(const Key('bound_account_row_$memberBoundAccId')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('unbind_account_btn_$ownBoundAccId')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('unbind_account_btn_$memberBoundAccId')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('unbind_account_btn_$memberBoundAccId')),
      );
      await tester.pumpAndSettle();
      expect(find.text('移除成员绑定账户'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('unbind_account_btn_$memberBoundAccId')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('ledger_bound_accounts_help_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(CashewHelpSheet), findsOneWidget);
      expect(find.text('绑定账户说明'), findsOneWidget);
      expect(find.textContaining('一个账户可绑定多个账本'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      expect(find.byType(CashewHelpSheet), findsNothing);

      await tester.tap(
        find.byKey(const Key('bound_account_row_$memberBoundAccId')),
      );
      await tester.pumpAndSettle();

      expect(find.text('仅查看'), findsOneWidget);
      expect(find.text('账户当前真实余额（不计入我的净资产）'), findsOneWidget);
      expect(
        find.byKey(const Key('member_account_transfer_in_btn')),
        findsOneWidget,
      );
    },
  );

  testWidgets('ledger with zero bound accounts prompts user to bind accounts', (
    tester,
  ) async {
    final (db, ctrl) = await seedController();
    addTearDown(db.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: CashewTheme.light(),
        home: RecordTransactionScreen(
          controller: ctrl,
          initialType: 'expense',
          initialLedgerId: emptyLedgerId,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('record_account_pill')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('picker_goto_bind_accounts_btn')),
      findsOneWidget,
    );
  });
}
