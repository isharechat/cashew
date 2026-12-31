import 'package:cashew_app/app.dart';
import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'minimal expense, personal transfer, and future-dated transaction update bill stream and asset net balance accurately',
    (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final db = CashewDatabase.inMemory();
      addTearDown(db.close);

      const instanceId = '00000000-0000-4000-8000-000000000001';
      const userId = '11111111-1111-4111-8111-111111111111';
      const ledgerId = '22222222-2222-4222-8222-222222222222';
      const catDiningId = '33333333-3333-4333-8333-333333333301';

      final sessions = SessionStorageRepository(db);
      await sessions.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://cashew.example.com',
          email: 'alice@example.com',
          nickname: 'Alice',
          isAdmin: false,
          userCreatedAt: '2026-03-01T08:00:00+08:00',
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'at',
          refreshToken: 'rt',
        ),
        ledgers: const [
          LedgerSummaryDto(
            ledger: LedgerDto(
              id: ledgerId,
              name: '日常账本',
              ledgerType: 'daily',
              coverKey: 'cover_electric_blue',
              isInitial: true,
              ledgerVersion: '1',
              contentEpoch: '1',
              createdAt: '2026-03-01T08:00:00+08:00',
              updatedAt: '2026-03-01T08:00:00+08:00',
              deletedAt: null,
            ),
            membership: LedgerMemberDto(
              ledgerId: ledgerId,
              userId: userId,
              nickname: 'Alice',
              role: 'owner',
              status: 'active',
              membershipEpoch: '1',
              hiddenAt: null,
              joinedAt: '2026-03-01T08:00:00+08:00',
            ),
          ),
        ],
        categoriesByLedger: const {
          ledgerId: [
            CategoryDto(
              id: catDiningId,
              ledgerId: ledgerId,
              kind: 'expense',
              parentId: null,
              name: '餐饮',
              icon: 'food',
              sort: 1,
              archivedAt: null,
              createdAt: '2026-03-01T08:00:00+08:00',
              updatedAt: '2026-03-01T08:00:00+08:00',
              deletedAt: null,
              lastSeq: '1',
            ),
          ],
        },
      );

      final controller = CashewAppController(
        database: db,
        apiClient: CashewApiClient(
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
      );
      await controller.initialize();

      // Seed two accounts: 招行卡 ¥500.00, 支付宝 ¥100.00 (Net worth = ¥600.00)
      final acc1 = await controller.createAccountOffline(
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_cmb',
        name: '招行卡',
        includeInNetWorth: true,
        openingBalanceCent: 50000,
        clientCreatedBizDate: '2020-01-01',
      );
      final acc2 = await controller.createAccountOffline(
        accountGroup: 'fund',
        subType: 'alipay',
        iconKey: 'alipay',
        name: '支付宝',
        includeInNetWorth: true,
        openingBalanceCent: 10000,
        clientCreatedBizDate: '2020-01-01',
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
      await controller.initialize();

      await tester.pumpWidget(CashewApp(controller: controller));
      await tester.pumpAndSettle();

      // 1. Tap floating '+' to record a ¥35.00 expense today
      await tester.tap(find.byKey(const Key('dock_fab_add')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('keypad_key_3')));
      await tester.tap(find.byKey(const Key('keypad_key_5')));
      await tester.tap(find.byKey(const Key('keypad_key_save')));
      await tester.pumpAndSettle();

      expect(controller.ledgerTransactions, hasLength(1));
      expect(find.text('总支出: ¥35.00'), findsOneWidget);
      // Net worth decreased by ¥35.00 -> ¥565.00
      expect(controller.netWorthOverview.netWorthCent, 56500);
      expect(
        controller.netWorthOverview.balanceCentByAccountId[acc1.id],
        46500,
      );

      // 2. Record personal transfer of ¥100.00 from acc1 -> acc2
      await controller.createPersonalTransferOffline(
        amountCent: 10000,
        fromAccountId: acc1.id,
        toAccountId: acc2.id,
        ledgerId: ledgerId,
        bizDate: controller.todayBizDate,
      );
      await tester.pumpAndSettle();

      // Transfer updates both accounts without changing expense or net worth!
      expect(controller.ledgerTransactions, hasLength(2));
      expect(find.text('总支出: ¥35.00'), findsOneWidget);
      expect(
        controller.netWorthOverview.balanceCentByAccountId[acc1.id],
        36500,
      );
      expect(
        controller.netWorthOverview.balanceCentByAccountId[acc2.id],
        20000,
      );
      expect(controller.netWorthOverview.netWorthCent, 56500);

      // 3. Record a future-dated expense (2099-12-31) of ¥200.00 -> visible with '未来日期' badge, excluded from today's balance
      final futureTx = await controller.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 20000,
        accountId: acc1.id,
        categoryId: catDiningId,
        bizDate: '2099-12-31',
        note: '未来消费',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(Key('bill_tx_row_${futureTx.id}')), findsOneWidget);
      expect(
        find.byKey(Key('bill_tx_future_badge_${futureTx.id}')),
        findsOneWidget,
      );
      expect(find.text('未来日期'), findsOneWidget);
      // Today's balance & net worth MUST exclude the future-dated ¥200.00!
      expect(
        controller.netWorthOverview.balanceCentByAccountId[acc1.id],
        36500,
      );
      expect(controller.netWorthOverview.netWorthCent, 56500);
      expect(
        controller.netWorthOverview.futureTransactionIds,
        contains(futureTx.id),
      );
    },
  );
}
