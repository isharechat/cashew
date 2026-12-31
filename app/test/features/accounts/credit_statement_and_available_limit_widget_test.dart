import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/accounts/add_asset_flow.dart';
import 'package:cashew_app/features/accounts/asset_detail_screen.dart';
import 'package:cashew_app/features/accounts/asset_overview_tab.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Future<({CashewDatabase db, CashewAppController ctrl})> _seed() async {
  final db = CashewDatabase.inMemory();
  const now = '2026-12-30T10:00:00+08:00';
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
          email: 'cc@example.com',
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
          name: '餐饮',
          icon: 'food_dining',
          lastSeq: '1',
          createdAt: now,
          updatedAt: now,
        ),
      );

  // Credit card with statement day 7, fixed due day 25, limit 50,000.00, opening debt 2,000.00
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_cc',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'credit',
          subType: 'credit_card',
          iconKey: 'bank_cmb',
          name: '招行信用卡',
          openingBalanceCent: const Value(-200000),
          openingEffectiveDate: const Value('2026-12-01'),
          creditLimitCent: const Value(5000000),
          statementDay: const Value(7),
          dueDayRuleType: const Value('fixed_day'),
          dueDayRuleValue: const Value(25),
          statementDayInclusion: const Value('previous_cycle'),
          debtBaselineState: const Value('confirmed'),
          baselineStatementDate: const Value('2026-12-07'),
          openingBilledDebtCent: const Value(200000),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_cash',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'fund',
          subType: 'cash',
          iconKey: 'cash',
          name: '现金',
          openingBalanceCent: const Value(500000),
          openingEffectiveDate: const Value('2026-12-01'),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  // Repay 800.00 after statement date 2026-12-07 -> paid 800, remaining 1,200
  await db
      .into(db.localTransactions)
      .insert(
        LocalTransactionsCompanion.insert(
          id: 'tx_repay',
          instanceId: instanceId,
          userId: userId,
          scope: 'user',
          ownerUserId: userId,
          type: 'transfer',
          amountCent: 80000,
          accountId: const Value('acc_cash'),
          toAccountId: const Value('acc_cc'),
          bizDate: '2026-12-10',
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
    'AssetOverviewTab shows statement status and AssetDetailScreen shows 3-column 本期账单 card',
    (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final (:db, :ctrl) = await _seed();
      addTearDown(db.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(body: AssetOverviewTabView(controller: ctrl)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('credit_statement_status_acc_cc')),
        findsOneWidget,
      );
      expect(find.textContaining('剩 ¥1,200.00'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: AssetDetailScreen(controller: ctrl, accountId: 'acc_cc'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('asset_detail_statement_card')),
        findsOneWidget,
      );
      expect(find.text('本期账单'), findsOneWidget);
      expect(find.text('本期应还'), findsOneWidget);
      expect(find.text('本期已还'), findsOneWidget);
      expect(find.text('剩余应还'), findsOneWidget);
      expect(find.text('¥2,000.00'), findsOneWidget);
      expect(find.text('¥800.00'), findsOneWidget);
      expect(find.text('¥1,200.00'), findsOneWidget);
    },
  );

  testWidgets('asset overview opens a month-based balance sheet', (
    tester,
  ) async {
    final (:db, :ctrl) = await _seed();
    addTearDown(db.close);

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
    await tester.tap(find.byKey(const Key('asset_balance_sheet_entry')));
    await tester.pumpAndSettle();

    expect(find.text('资产负债表'), findsOneWidget);
    expect(find.text('总资产'), findsOneWidget);
    expect(find.text('总负债'), findsOneWidget);
    expect(find.text('截至 ${ctrl.todayBizDate}'), findsOneWidget);
    final december = ctrl.netWorthOverviewAsOf('2026-12-31');
    expect(december.totalAssetsCent, 420000);
    expect(december.totalLiabilitiesCent, -120000);
    expect(december.netWorthCent, 300000);
    expect(ctrl.netWorthOverviewAsOf('2026-11-30').netWorthCent, 0);

    expect(find.text('期初净资产'), findsOneWidget);
    expect(find.text('期间净变动'), findsOneWidget);
    await tester.tap(find.byKey(const Key('balance_sheet_privacy')));
    await tester.pumpAndSettle();
    final netWorth = find.byKey(const Key('balance_sheet_net_worth'));
    expect(tester.widget<Text>(netWorth).data, '****');

    await tester.tap(find.byKey(const Key('balance_sheet_month')));
    await tester.pumpAndSettle();
    expect(find.text('选择月份'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('balance_sheet_filter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('balance_sheet_start_date')), findsOneWidget);
    await tester.tap(find.byKey(const Key('balance_sheet_end_date')));
    await tester.pumpAndSettle();
    expect(find.text('选择截止日期'), findsOneWidget);
    final dayWheel = tester
        .widgetList<ListWheelScrollView>(find.byType(ListWheelScrollView))
        .last;
    (dayWheel.controller! as FixedExtentScrollController).jumpToItem(0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wheel_date_confirm_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    final firstDay = '${ctrl.todayBizDate.substring(0, 7)}-01';
    expect(find.text('$firstDay 至 $firstDay'), findsOneWidget);
    expect(find.text('截至 $firstDay'), findsOneWidget);
  });

  testWidgets(
    'AddEditAccountScreen reverse-calculates credit debt from available limit and opens help sheet',
    (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final (:db, :ctrl) = await _seed();
      addTearDown(db.close);
      final cc = ctrl.accounts.firstWhere((a) => a.id == 'acc_cc');

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: AddEditAccountScreen(
            controller: ctrl,
            accountGroup: cc.accountGroup,
            subType: cc.subType,
            initialIconKey: cc.iconKey,
            existing: cc,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Current balance is -1,200.00, limit is 50,000.00 -> available 48,800.00
      expect(find.byKey(const Key('credit_available_row')), findsOneWidget);
      expect(find.text('¥48,800.00'), findsOneWidget);

      // Tap help button
      await tester.tap(find.byKey(const Key('credit_balance_help_btn')));
      await tester.pumpAndSettle();
      expect(find.text('信用卡余额说明'), findsOneWidget);
      await tester.tap(find.byKey(const Key('credit_balance_help_ok')));
      await tester.pumpAndSettle();

      // Enter available limit 49,000.00 -> target debt becomes 1,000.00 (delta +200.00)
      await tester.tap(find.byKey(const Key('credit_available_row')));
      await tester.pumpAndSettle();
      expect(find.text('输入可用额度'), findsOneWidget);
      await tester.tap(find.byKey(const Key('balance_keypad_secondary_btn')));
      await tester.pump();
      for (final ch in ['4', '9', '0', '0', '0']) {
        await tester.tap(find.byKey(Key('keypad_key_$ch')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
      await tester.pumpAndSettle();

      expect(find.text('¥49,000.00'), findsOneWidget);
      expect(find.text('¥1,000.00'), findsOneWidget);
      expect(find.text('差额 +¥200.00 · 将记收入'), findsOneWidget);
    },
  );
}
