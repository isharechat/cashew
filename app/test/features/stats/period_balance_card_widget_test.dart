import 'package:cashew_app/core/domain/cashew_clock.dart';
import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/stats/statistics_screen.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Future<({CashewDatabase db, CashewAppController ctrl})> _seed({
  bool bindOwnAccount = true,
  bool includeFutureTx = true,
  bool includeMemberBoundAccount = true,
}) async {
  final db = CashewDatabase.inMemory();
  const now = '2026-12-27T10:00:00+08:00';
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const otherUserId = '33333333-3333-4333-8333-333333333333';
  const ledgerId = 'l_main';

  await db
      .into(db.serverSessions)
      .insert(
        ServerSessionsCompanion.insert(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://sync.example.com',
          email: 'bal@example.com',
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
          id: 'cat_food',
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          kind: 'expense',
          name: '餐饮',
          icon: 'dining',
          lastSeq: '1',
          createdAt: now,
          updatedAt: now,
        ),
      );
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_own',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank',
          name: '我的招行卡',
          openingBalanceCent: const Value(100000),
          openingEffectiveDate: const Value('2026-11-01'),
          includeInNetWorth: const Value(false),
          archivedAt: const Value('2026-12-02T00:00:00Z'),
          accountBalanceVersion: const Value('1'),
          lastSeq: const Value('1'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  if (bindOwnAccount) {
    await db
        .into(db.localLedgerBoundAccounts)
        .insert(
          LocalLedgerBoundAccountsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            accountId: 'acc_own',
            ownerUserId: userId,
            ownerNickname: 'Tester',
            boundByUserId: userId,
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank',
            name: '我的招行卡',
            currentBalanceCent: const Value(0),
            createdAt: now,
          ),
        );
  }
  if (includeMemberBoundAccount) {
    await db
        .into(db.localLedgerBoundAccounts)
        .insert(
          LocalLedgerBoundAccountsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            accountId: 'acc_other',
            ownerUserId: otherUserId,
            ownerNickname: 'Member',
            boundByUserId: otherUserId,
            accountGroup: 'fund',
            subType: 'wechat',
            iconKey: 'wechat',
            name: '他人微信',
            currentBalanceCent: const Value(999999),
            createdAt: now,
          ),
        );
  }

  // Nov expense: -200.00 => Dec opening = 800.00
  await db
      .into(db.localTransactions)
      .insert(
        LocalTransactionsCompanion.insert(
          id: 'tx_nov',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          ownerUserId: userId,
          ledgerId: const Value(ledgerId),
          type: 'expense',
          amountCent: 20000,
          accountId: const Value('acc_own'),
          categoryId: const Value('cat_food'),
          bizDate: '2026-11-20',
          bizTime: const Value('12:00'),
          createdBy: userId,
          createdAt: now,
          updatedAt: now,
        ),
      );
  // Dec expense: -150.00
  await db
      .into(db.localTransactions)
      .insert(
        LocalTransactionsCompanion.insert(
          id: 'tx_dec',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          ownerUserId: userId,
          ledgerId: const Value(ledgerId),
          type: 'expense',
          amountCent: 15000,
          accountId: const Value('acc_own'),
          categoryId: const Value('cat_food'),
          bizDate: '2026-12-10',
          bizTime: const Value('12:30'),
          createdBy: userId,
          createdAt: now,
          updatedAt: now,
        ),
      );
  if (includeFutureTx) {
    // Future expense on 2026-12-31 (> todayBizDate 2026-12-30): -50.00
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: 'tx_future',
            instanceId: instanceId,
            userId: userId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: const Value(ledgerId),
            type: 'expense',
            amountCent: 5000,
            accountId: const Value('acc_own'),
            categoryId: const Value('cat_food'),
            bizDate: '2026-12-31',
            bizTime: const Value('09:00'),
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
  setUp(() {
    CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 30, 4, 0);
  });
  tearDown(() {
    CashewClock.debugNowOverride = null;
  });

  testWidgets(
    'shows opening/closing/delta card with future badge and help sheet (includes archived & non-net-worth own accounts, excludes other members)',
    (tester) async {
      final (:db, :ctrl) = await _seed();
      addTearDown(db.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: StatisticsScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('stats_period_balance_card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('stats_period_balance_future_badge')),
        findsOneWidget,
      );
      expect(find.text('¥800.00'), findsOneWidget); // opening (1000 - 200)
      expect(find.text('¥600.00'), findsOneWidget); // closing (800 - 150 - 50)
      expect(find.text('-¥200.00'), findsOneWidget); // delta

      // Open help sheet
      await tester.tap(find.byKey(const Key('stats_period_balance_help_btn')));
      await tester.pumpAndSettle();
      expect(find.text('账户余额变动说明'), findsOneWidget);
      expect(find.textContaining('跨月退款'), findsOneWidget);
    },
  );

  testWidgets(
    'hides period balance card when ledger has zero own bound accounts (even if other member account bound)',
    (tester) async {
      final (:db, :ctrl) = await _seed(
        bindOwnAccount: false,
        includeMemberBoundAccount: true,
      );
      addTearDown(db.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: StatisticsScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('stats_period_balance_card')), findsNothing);
    },
  );

  testWidgets('hides period balance card when category filter is applied', (
    tester,
  ) async {
    final (:db, :ctrl) = await _seed(includeFutureTx: false);
    addTearDown(db.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: CashewTheme.light(),
        home: StatisticsScreen(controller: ctrl),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stats_period_balance_card')), findsOneWidget);
    expect(
      find.byKey(const Key('stats_period_balance_future_badge')),
      findsNothing,
    );

    // Open filter screen, select 餐饮 category, confirm
    await tester.tap(find.byKey(const Key('stats_filter_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stats_filter_category_header')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('stats_filter_category_row_cat_food')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stats_filter_confirm_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stats_period_balance_card')), findsNothing);
  });
}
