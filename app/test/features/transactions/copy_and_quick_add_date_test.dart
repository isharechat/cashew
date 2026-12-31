import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/transactions/bill_detail_sheet.dart';
import 'package:cashew_app/features/transactions/bill_home_tab.dart';
import 'package:cashew_app/features/transactions/record_transaction_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const instanceId = 'inst-p01-test';
  const userId = 'user-owner';
  const otherUserId = 'user-other';
  const ledgerId = 'ledger-daily';
  const accId = 'acc-cmb';
  const rootCatId = 'cat-dining';
  const childCatId = 'cat-dining-dinner';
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
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: accId,
            instanceId: instanceId,
            userId: userId,
            name: '招商银行',
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank_cmb',
            openingBalanceCent: const Value(100000),
            lastSeq: const Value('1'),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localCategories)
        .insert(
          LocalCategoriesCompanion.insert(
            id: rootCatId,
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
            id: childCatId,
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            kind: 'expense',
            parentId: const Value(rootCatId),
            name: '聚餐',
            icon: 'food_dining',
            lastSeq: '2',
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: 'tx-exp-hist',
            instanceId: instanceId,
            userId: userId,
            ownerUserId: userId,
            scope: 'ledger',
            ledgerId: const Value(ledgerId),
            type: 'expense',
            amountCent: 45800,
            categoryId: const Value(childCatId),
            accountId: const Value(accId),
            bizDate: '2026-12-20',
            bizTime: const Value('19:24'),
            note: const Value('年底团队聚餐'),
            createdBy: userId,
            lastSeq: const Value('1'),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: 'tx-refund',
            instanceId: instanceId,
            userId: userId,
            ownerUserId: userId,
            scope: 'ledger',
            ledgerId: const Value(ledgerId),
            type: 'refund',
            amountCent: 5800,
            originalTransactionId: const Value('tx-exp-hist'),
            accountId: const Value(accId),
            bizDate: '2026-12-22',
            bizTime: const Value('10:00'),
            createdBy: userId,
            lastSeq: const Value('2'),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: 'tx-other',
            instanceId: instanceId,
            userId: userId,
            ownerUserId: otherUserId,
            scope: 'ledger',
            ledgerId: const Value(ledgerId),
            type: 'expense',
            amountCent: 3000,
            categoryId: const Value(rootCatId),
            accountMasked: const Value(true),
            bizDate: '2026-12-20',
            createdBy: otherUserId,
            lastSeq: const Value('3'),
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await ctrl.initialize();
    return (db, ctrl);
  }

  test(
    'computeActions disables copy for refund and masked transactions',
    () async {
      final (db, ctrl) = await seed();
      addTearDown(db.close);

      final exp = ctrl.allTransactions.firstWhere((t) => t.id == 'tx-exp-hist');
      final refund = ctrl.allTransactions.firstWhere(
        (t) => t.id == 'tx-refund',
      );
      final other = ctrl.allTransactions.firstWhere((t) => t.id == 'tx-other');

      expect(BillDetailSheet.computeActions(ctrl, exp).canCopy, isTrue);
      expect(BillDetailSheet.computeActions(ctrl, refund).canCopy, isFalse);
      expect(BillDetailSheet.computeActions(ctrl, other).canCopy, isFalse);
    },
  );

  testWidgets(
    'copy button opens prefilled RecordTransactionScreen with today date',
    (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final (db, ctrl) = await seed();
      addTearDown(db.close);
      final exp = ctrl.allTransactions.firstWhere((t) => t.id == 'tx-exp-hist');

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => BillDetailSheet.show(
                  context,
                  controller: ctrl,
                  transaction: exp,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('bill_detail_copy_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('bill_detail_copy_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(RecordTransactionScreen), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('keypad_display_amount')))
            .data,
        '458.00',
      );
      expect(find.text('年底团队聚餐'), findsOneWidget);
      expect(find.textContaining('今天'), findsOneWidget);
    },
  );

  testWidgets('home day header shows the date without a quick-add button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (db, ctrl) = await seed();
    addTearDown(db.close);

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

    expect(find.textContaining('2026.12.20'), findsOneWidget);
    expect(
      find.byKey(const Key('bill_day_quick_add_2026-12-20')),
      findsNothing,
    );
  });
}
