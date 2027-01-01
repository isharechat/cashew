import 'dart:convert';

import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/accounts/add_asset_flow.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/transactions/record_transaction_screen.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Future<({CashewDatabase db, CashewAppController ctrl})> _seed() async {
  final db = CashewDatabase.inMemory();
  const now = '2026-12-27T10:00:00+08:00';
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const ledgerId = 'l_main';

  await db
      .into(db.serverSessions)
      .insert(
        ServerSessionsCompanion.insert(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://sync.example.com',
          email: 'rec@example.com',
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
          id: 'cat_exp',
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          kind: 'expense',
          name: '其他支出',
          icon: 'other',
          lastSeq: '1',
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localCategories)
      .insert(
        LocalCategoriesCompanion.insert(
          id: 'cat_inc',
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          kind: 'income',
          name: '其他收入',
          icon: 'other',
          lastSeq: '1',
          createdAt: now,
          updatedAt: now,
        ),
      );

  // Fund account: opening 1,000.00 - expense 200.00 => real balance 800.00
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_fund',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '招行储蓄卡',
          openingBalanceCent: const Value(100000),
          openingEffectiveDate: const Value('2026-12-01'),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  // Credit account: opening -1,000.00 (debt 1,000.00)
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_credit',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'credit',
          subType: 'credit_card',
          iconKey: 'bank_boc',
          name: '中行信用卡',
          openingBalanceCent: const Value(-100000),
          openingEffectiveDate: const Value('2026-12-01'),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  // Archived fund account
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_arch',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'fund',
          subType: 'cash',
          iconKey: 'cash',
          name: '旧钱包',
          openingBalanceCent: const Value(50000),
          openingEffectiveDate: const Value('2026-12-01'),
          archivedAt: const Value('2026-12-20T00:00:00Z'),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  // Bind all active accounts to l_main
  for (final id in ['acc_fund', 'acc_credit']) {
    await db
        .into(db.localLedgerBoundAccounts)
        .insert(
          LocalLedgerBoundAccountsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            accountId: id,
            ownerUserId: userId,
            ownerNickname: 'Tester',
            boundByUserId: userId,
            accountGroup: id == 'acc_credit' ? 'credit' : 'fund',
            subType: id == 'acc_credit' ? 'credit_card' : 'bank_card',
            iconKey: id == 'acc_credit' ? 'bank_boc' : 'bank_cmb',
            name: id == 'acc_credit' ? '中行信用卡' : '招行储蓄卡',
            createdAt: now,
          ),
        );
  }
  // Unbooked credit card: no transactions/adjustments yet, so edits are initialization edits.
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_credit_new',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'credit',
          subType: 'credit_card',
          iconKey: 'bank_boc',
          name: '新信用卡',
          openingBalanceCent: const Value(-100000),
          openingEffectiveDate: const Value('2026-12-01'),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localTransactions)
      .insert(
        LocalTransactionsCompanion.insert(
          id: 'tx_1',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          ownerUserId: userId,
          ledgerId: const Value(ledgerId),
          type: 'expense',
          amountCent: 20000,
          accountId: const Value('acc_fund'),
          categoryId: const Value('cat_exp'),
          bizDate: '2026-12-10',
          bizTime: const Value('12:00'),
          createdBy: userId,
          createdAt: now,
          updatedAt: now,
        ),
      );
  // Net-zero pair makes acc_credit already booked (balance stays -1,000.00).
  await db
      .into(db.localTransactions)
      .insert(
        LocalTransactionsCompanion.insert(
          id: 'tx_credit_exp',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          ownerUserId: userId,
          ledgerId: const Value(ledgerId),
          type: 'expense',
          amountCent: 5000,
          accountId: const Value('acc_credit'),
          categoryId: const Value('cat_exp'),
          bizDate: '2026-12-12',
          bizTime: const Value('12:00'),
          createdBy: userId,
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localTransactions)
      .insert(
        LocalTransactionsCompanion.insert(
          id: 'tx_credit_inc',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          ownerUserId: userId,
          ledgerId: const Value(ledgerId),
          type: 'income',
          amountCent: 5000,
          accountId: const Value('acc_credit'),
          categoryId: const Value('cat_inc'),
          bizDate: '2026-12-13',
          bizTime: const Value('12:00'),
          createdBy: userId,
          createdAt: now,
          updatedAt: now,
        ),
      );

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
    'edit fund account shows real balance, uses custom keypad with ±, shows reconcile switch (default OFF), and opens prefilled RecordTransactionScreen when ON',
    (tester) async {
      final (:db, :ctrl) = await _seed();
      addTearDown(db.close);
      final fund = ctrl.accounts.firstWhere((a) => a.id == 'acc_fund');
      bool? editResult;

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  editResult = await Navigator.of(ctx).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => AddEditAccountScreen(
                        controller: ctrl,
                        accountGroup: fund.accountGroup,
                        subType: fund.subType,
                        initialIconKey: fund.iconKey,
                        existing: fund,
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Displays REAL balance ¥800.00 (opening 1,000 - tx 200), NOT opening ¥1,000.00
      expect(find.text('¥800.00'), findsOneWidget);
      expect(
        find.byKey(const Key('account_form_reconcile_switch')),
        findsNothing,
      );

      // Tap balance row -> custom keypad sheet with ± and 确定
      await tester.tap(find.byKey(const Key('account_form_balance_input')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('account_balance_keypad_sheet')),
        findsOneWidget,
      );
      expect(find.text('±'), findsOneWidget);
      expect(find.text('确定'), findsOneWidget);

      // Modify 800.00 -> 600.00 (delta -200.00)
      await tester.tap(find.byKey(const Key('keypad_key_−')));
      await tester.tap(find.byKey(const Key('keypad_key_2')));
      await tester.tap(find.byKey(const Key('keypad_key_0')));
      await tester.tap(find.byKey(const Key('keypad_key_0')));
      await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
      await tester.pumpAndSettle();
      expect(find.text('¥600.00'), findsOneWidget);
      await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
      await tester.pumpAndSettle();

      // Reconcile switch appears, default OFF, exact delta preview
      final swFinder = find.byKey(const Key('account_form_reconcile_switch'));
      expect(swFinder, findsOneWidget);
      expect(tester.widget<Switch>(swFinder).value, isFalse);
      expect(find.text('差额 -¥200.00 · 将记支出'), findsOneWidget);

      // Turn ON and save -> opens prefilled RecordTransactionScreen
      await tester.tap(swFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account_form_save_button')));
      await tester.pumpAndSettle();

      expect(find.byType(RecordTransactionScreen), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('keypad_display_amount')))
            .data,
        '200.00',
      );
      expect(find.text('平账：余额 ¥800.00 → ¥600.00'), findsOneWidget);

      // Cancel back -> stays on edit screen, openingBalance unchanged
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AddEditAccountScreen), findsOneWidget);
      expect(
        ctrl.accounts.firstWhere((a) => a.id == 'acc_fund').openingBalanceCent,
        100000,
      );

      // Save again -> confirm inside RecordTransactionScreen -> closes both!
      await tester.tap(find.byKey(const Key('account_form_save_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('keypad_key_save')));
      await tester.pumpAndSettle();

      expect(editResult, isTrue);
      expect(ctrl.netWorthOverview.balanceCentByAccountId['acc_fund'], 60000);
      expect(
        ctrl.accounts.firstWhere((a) => a.id == 'acc_fund').openingBalanceCent,
        100000,
      );
    },
  );

  testWidgets(
    'credit card edit uses 欠款/溢缴 toggle + 清零 keypad and archived account is read-only',
    (tester) async {
      final (:db, :ctrl) = await _seed();
      addTearDown(db.close);
      final credit = ctrl.accounts.firstWhere((a) => a.id == 'acc_credit');

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: AddEditAccountScreen(
            controller: ctrl,
            accountGroup: credit.accountGroup,
            subType: credit.subType,
            initialIconKey: credit.iconKey,
            existing: credit,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Credit debt -1,000.00 shows positive ¥1,000.00 with 欠款 selected
      expect(find.text('¥1,000.00'), findsOneWidget);
      expect(find.byKey(const Key('credit_mode_debt')), findsOneWidget);
      expect(find.byKey(const Key('credit_mode_overflow')), findsOneWidget);

      // Open keypad -> has 清零 instead of ±
      await tester.tap(find.byKey(const Key('account_form_balance_input')));
      await tester.pumpAndSettle();
      expect(find.text('清零'), findsOneWidget);
      await tester.tap(find.byKey(const Key('balance_keypad_secondary_btn')));
      await tester.pumpAndSettle();
      for (final ch in '800'.split('')) {
        await tester.tap(find.byKey(Key('keypad_key_$ch')));
      }
      await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
      await tester.pumpAndSettle();

      // Delta from -1000 -> -800 is +200 (将记收入)
      expect(find.text('差额 +¥200.00 · 将记收入'), findsOneWidget);

      // Toggle to 溢缴 -> target becomes +800, delta +1800
      await tester.tap(find.byKey(const Key('credit_mode_overflow')));
      await tester.pumpAndSettle();
      expect(find.text('差额 +¥1,800.00 · 将记收入'), findsOneWidget);

      // Turn ON reconcile switch -> note uses Qianji 欠款/溢缴 wording
      await tester.tap(find.byKey(const Key('account_form_reconcile_switch')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('account_form_save_button')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('account_form_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('平账：欠款 ¥1,000.00 → 溢缴 ¥800.00'), findsOneWidget);
    },
  );

  testWidgets(
    'unbooked account balance edit updates opening facts offline without reconcile or adjustment',
    (tester) async {
      final (:db, :ctrl) = await _seed();
      addTearDown(db.close);
      final credit = ctrl.accounts.firstWhere((a) => a.id == 'acc_credit_new');

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: AddEditAccountScreen(
            controller: ctrl,
            accountGroup: credit.accountGroup,
            subType: credit.subType,
            initialIconKey: credit.iconKey,
            existing: credit,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unbooked credit card exposes the first-statement billed debt row.
      expect(find.byKey(const Key('credit_billed_debt_row')), findsOneWidget);
      expect(find.text('待确认'), findsOneWidget);

      await tester.tap(find.byKey(const Key('credit_billed_debt_row')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('credit_billed_debt_input')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('keypad_key_1')), findsOneWidget);
      for (final ch in '300'.split('')) {
        await tester.tap(find.byKey(Key('keypad_key_$ch')));
        await tester.pump();
      }
      await tester.tap(
        find.byKey(const Key('credit_limit_keypad_confirm_btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('credit_billed_debt_confirm_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('¥300.00'), findsOneWidget);

      // Change debt 1,000.00 -> 800.00 via keypad.
      await tester.tap(find.byKey(const Key('account_form_balance_input')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('balance_keypad_secondary_btn')));
      await tester.pumpAndSettle();
      for (final ch in '800'.split('')) {
        await tester.tap(find.byKey(Key('keypad_key_$ch')));
      }
      await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
      await tester.pumpAndSettle();

      // No reconcile switch; initialization hint instead.
      expect(
        find.byKey(const Key('account_form_reconcile_switch')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('account_form_initialization_hint')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('account_form_save_button')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('account_form_save_button')));
      await tester.pumpAndSettle();

      final updated = ctrl.accounts.firstWhere(
        (a) => a.id == 'acc_credit_new',
      );
      expect(updated.openingBalanceCent, -80000);
      expect(updated.accountBalanceVersion, '2');
      expect(updated.debtBaselineState, 'confirmed');
      expect(updated.openingBilledDebtCent, 30000);
      expect(ctrl.accountAdjustments, isEmpty);

      final outbox = await ctrl.accountRepository.listPendingAccountOutbox(
        '11111111-1111-4111-8111-111111111111',
        '22222222-2222-4222-8222-222222222222',
      );
      final payload =
          jsonDecode(outbox.single.payloadJson) as Map<String, dynamic>;
      expect(payload['initialization_only'], isTrue);
      expect(payload['expected_account_balance_version'], '1');
      expect(payload['opening_billed_debt_cent'], 30000);
      expect(payload['opening_balance_cent'], -80000);
    },
  );

  testWidgets('archived account balance row is read-only', (tester) async {
    final (:db, :ctrl) = await _seed();
    addTearDown(db.close);
    final arch = ctrl.accounts.firstWhere((a) => a.id == 'acc_arch');

    await tester.pumpWidget(
      MaterialApp(
        theme: CashewTheme.light(),
        home: AddEditAccountScreen(
          controller: ctrl,
          accountGroup: arch.accountGroup,
          subType: arch.subType,
          initialIconKey: arch.iconKey,
          existing: arch,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('¥500.00'), findsOneWidget);
    await tester.tap(find.byKey(const Key('account_form_balance_input')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account_balance_keypad_sheet')), findsNothing);
    expect(
      find.byKey(const Key('account_form_reconcile_switch')),
      findsNothing,
    );
  });
}
