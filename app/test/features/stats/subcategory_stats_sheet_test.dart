import 'dart:io';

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

Future<({CashewDatabase db, CashewAppController ctrl})> _seed() async {
  final db = CashewDatabase.inMemory();
  const now = '2026-12-27T10:00:00+08:00';
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';

  await db
      .into(db.serverSessions)
      .insert(
        ServerSessionsCompanion.insert(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://sync.example.com',
          email: 'stats@example.com',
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
          id: 'l_main',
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
  for (final (id, kind, name, icon, parent) in const [
    ('cat_food', 'expense', '餐饮', 'food_dining', null),
    ('cat_lunch', 'expense', '午餐', 'food_lunch', 'cat_food'),
    ('cat_dinner', 'expense', '晚餐', 'food_dinner', 'cat_food'),
    ('cat_coffee', 'expense', '咖啡', 'food_coffee', 'cat_food'),
    ('cat_trans', 'expense', '交通', 'transport', null),
    ('cat_taxi', 'expense', '打车', 'transport_taxi', 'cat_trans'),
  ]) {
    await db
        .into(db.localCategories)
        .insert(
          LocalCategoriesCompanion.insert(
            id: id,
            instanceId: instanceId,
            userId: userId,
            ledgerId: 'l_main',
            kind: kind,
            name: name,
            icon: icon,
            parentId: parent == null ? const Value(null) : Value(parent),
            lastSeq: '1',
            createdAt: now,
            updatedAt: now,
          ),
        );
  }
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_a',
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

  final ctrl = CashewAppController(
    database: db,
    apiClient: CashewApiClient(
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    ),
  );
  await ctrl.initialize();
  final d = ctrl.todayBizDate;
  await ctrl.createLedgerTransactionOffline(
    type: 'expense',
    amountCent: 60000,
    accountId: 'acc_a',
    categoryId: 'cat_lunch',
    bizDate: d,
    bizTime: '12:10',
    note: '轻食沙拉',
  );
  await ctrl.createLedgerTransactionOffline(
    type: 'expense',
    amountCent: 36000,
    accountId: 'acc_a',
    categoryId: 'cat_dinner',
    bizDate: d,
    bizTime: '19:10',
    note: '烤肉聚餐',
  );
  await ctrl.createLedgerTransactionOffline(
    type: 'expense',
    amountCent: 19900,
    accountId: 'acc_a',
    categoryId: 'cat_coffee',
    bizDate: d,
    bizTime: '15:20',
    note: '生椰拿铁',
  );
  await ctrl.createLedgerTransactionOffline(
    type: 'expense',
    amountCent: 8000,
    accountId: 'acc_a',
    categoryId: 'cat_taxi',
    bizDate: d,
    bizTime: '21:00',
    note: '夜间打车',
  );
  return (db: db, ctrl: ctrl);
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  ThemeData? theme,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme ?? CashewTheme.light(),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'main card aggregates level-1 and opens level-2 donut sheet on row or slice tap',
    (tester) async {
      final (:db, :ctrl) = await _seed();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pump(tester, StatisticsScreen(controller: ctrl));

      // Level-1 aggregation only on main card.
      expect(find.text('餐饮'), findsOneWidget);
      expect(find.text('交通'), findsOneWidget);
      expect(find.text('午餐'), findsNothing);
      expect(find.text('晚餐'), findsNothing);
      expect(find.text('咖啡'), findsNothing);

      // Tap level-1 rank bar to open subcategory donut sheet.
      await tester.tap(find.text('餐饮'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('餐饮-子类统计'), findsOneWidget);
      expect(find.text('二级分类构成（点按筛选明细）'), findsNothing);
      expect(find.byKey(const Key('stats_subcategory_meta')), findsNothing);
      expect(find.textContaining('流水明细'), findsNothing);
      expect(find.byKey(const Key('stats_subcategory_donut')), findsOneWidget);
      expect(find.byKey(const Key('stats_sub_row_cat_lunch')), findsOneWidget);
      expect(find.byKey(const Key('stats_sub_row_cat_dinner')), findsOneWidget);
      expect(find.byKey(const Key('stats_sub_row_cat_coffee')), findsOneWidget);
      expect(find.text('¥600.00'), findsOneWidget);
      expect(find.text('¥360.00'), findsOneWidget);
      expect(find.text('¥199.00'), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('stats_subcategory_center_total')),
            )
            .data,
        '¥1,159.00',
      );

      // Tap a subcategory row -> pops up home-style day-grouped bill list sheet.
      await tester.tap(find.byKey(const Key('stats_sub_row_cat_lunch')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('stats_subcategory_bills_list')),
        findsOneWidget,
      );
      expect(find.text('轻食沙拉'), findsOneWidget);
      expect(find.text('烤肉聚餐'), findsNothing);
      expect(find.text('招行储蓄卡'), findsOneWidget);

      // Dismiss bills sheet, then close subcategory stats sheet.
      await tester.tapAt(const Offset(195, 30));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('stats_subcategory_bills_list')),
        findsNothing,
      );

      await tester.tapAt(const Offset(195, 30));
      await tester.pumpAndSettle();
      expect(find.text('餐饮-子类统计'), findsNothing);

      final donutCenter = tester.getCenter(
        find.byKey(const Key('stats_category_donut')),
      );
      // Right side of the ring (0 rad) lies squarely inside the dominant 餐饮 slice (~93.5%).
      await tester.tapAt(donutCenter + const Offset(68, 0));
      await tester.pumpAndSettle();
      expect(find.text('餐饮-子类统计'), findsOneWidget);
      expect(find.byKey(const Key('stats_subcategory_donut')), findsOneWidget);
    },
  );

  testWidgets(
    'captures light and dark screenshots of subcategory stats sheet',
    (tester) async {
      final capture = Platform.environment['CASHEW_CAPTURE_SCREENSHOTS'] == '1';
      final (:db, :ctrl) = await _seed();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      for (final (label, theme) in [
        ('light', CashewTheme.light()),
        ('dark', CashewTheme.dark()),
      ]) {
        await _pump(tester, StatisticsScreen(controller: ctrl), theme: theme);
        await tester.tap(find.text('餐饮'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (capture) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              '../../../../.scratch/subcategory-stats/render-$label.png',
            ),
          );
        }
        await tester.tapAt(const Offset(195, 30));
        await tester.pumpAndSettle();
      }
    },
  );
}
