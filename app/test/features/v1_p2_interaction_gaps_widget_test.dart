import 'dart:io';

import 'package:cashew_app/app.dart';
import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/storage/local_preferences_repository.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/search/bill_search_screen.dart';
import 'package:cashew_app/features/stats/statistics_screen.dart';
import 'package:cashew_app/features/transactions/bill_home_tab.dart';
import 'package:cashew_app/features/transactions/record_transaction_screen.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// Widget-level coverage for the §3.2 interactions that the round-4 QA
/// report listed as "engine/screenshot level only" (P2 coverage gaps):
/// keyword input, trend four-state switch, statistics drill-down, interest-free
/// ranking banner tap, asset group collapse persistence, asset more-menu and
/// the "再记" (save-and-continue) key.
Future<({CashewDatabase db, CashewAppController ctrl})> _seedController({
  http.Client? httpClient,
}) async {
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
          email: 'gap@example.com',
          nickname: 'Tester',
          userCreatedAt: now,
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: '{{SECRET_mfq6ihla}}',
          refreshToken: '{{SECRET_5xnhq3om}}',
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
  for (final (id, kind, name, parent) in const [
    ('cat_food', 'expense', '餐饮', null),
    ('cat_lunch', 'expense', '午餐', 'cat_food'),
    ('cat_salary', 'income', '工资', null),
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
            icon: 'food',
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
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_cc',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'credit',
          subType: 'credit_card',
          iconKey: 'bank_citic',
          name: '中信信用卡',
          openingBalanceCent: const Value(-100000),
          openingEffectiveDate: const Value('2026-01-01'),
          creditLimitCent: const Value(1000000),
          statementDay: const Value(15),
          dueDayRuleType: const Value('fixed_day'),
          dueDayRuleValue: const Value(23),
          statementDayInclusion: const Value('previous_cycle'),
          createdAt: now,
          updatedAt: now,
          lastSeq: const Value('2'),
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
      httpClient:
          httpClient ?? MockClient((_) async => http.Response('{}', 200)),
    ),
  );
  await ctrl.initialize();
  await ctrl.createLedgerTransactionOffline(
    type: 'expense',
    amountCent: 3800,
    accountId: 'acc_a',
    categoryId: 'cat_lunch',
    bizDate: ctrl.todayBizDate,
    bizTime: '12:10',
    note: '生椰拿铁',
  );
  await ctrl.createLedgerTransactionOffline(
    type: 'income',
    amountCent: 1200000,
    accountId: 'acc_a',
    categoryId: 'cat_salary',
    bizDate: ctrl.todayBizDate,
    bizTime: '09:30',
    note: '12月薪资',
  );
  return (db: db, ctrl: ctrl);
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, devicePixelRatio: 2),
      child: MaterialApp(theme: CashewTheme.light(), home: child),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps the real app shell so the asset tab renders inside its docked
/// layout (the standalone tab view overflows outside the shell).
Future<void> _pumpShell(WidgetTester tester, CashewAppController ctrl) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CashewApp(controller: ctrl));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('全部账单只构建可见日期和缓存区，滚动仍能打开最早一笔', (tester) async {
    final (:db, :ctrl) = await _seedController();
    addTearDown(() async {
      ctrl.dispose();
      await db.close();
    });
    final sample = ctrl.ledgerTransactions.first;
    final today = DateTime.parse('${ctrl.todayBizDate}T00:00:00Z');
    await db.batch((batch) {
      batch.insertAll(db.localTransactions, [
        for (var i = 1; i <= 365; i++)
          sample.copyWith(
            id: 'history-$i',
            bizDate: today
                .subtract(Duration(days: i))
                .toIso8601String()
                .substring(0, 10),
          ),
      ]);
    });
    await ctrl.selectLedger('l_main');
    expect(ctrl.ledgerTransactions, hasLength(367));
    final rss = ProcessInfo.currentRss;
    final clock = Stopwatch()..start();
    await _pumpShell(tester, ctrl);
    clock.stop();
    final count = find.byType(BillDayGroupCard).evaluate().length;
    if (Platform.environment['CASHEW_BENCHMARK'] == '1') {
      debugPrint(
        'days=$count elapsedMs=${clock.elapsedMilliseconds} rssDeltaBytes=${ProcessInfo.currentRss - rss}',
      );
    }
    expect(count, greaterThan(0));
    expect(count, lessThan(20));
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    for (var i = 0; i < 4 && position.extentAfter > 0; i++) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('bill_tx_row_history-365')));
    await tester.pumpAndSettle();
    expect(find.text('账单详情'), findsOneWidget);
  });

  testWidgets('Android lists keep their scale at both scroll edges', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final (:db, :ctrl) = await _seedController();
    addTearDown(() async {
      ctrl.dispose();
      await db.close();
    });

    await _pumpShell(tester, ctrl);
    await tester.tap(find.byKey(const Key('bill_profile_button')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(780, 920);
    await tester.pumpAndSettle();

    final list = find.byType(ListView).last;
    final scrollable = find.descendant(
      of: list,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, greaterThan(position.minScrollExtent));

    final stretchedEdges = <String>[];
    for (final (label, pull) in [
      ('top', const Offset(0, 100)),
      ('bottom', const Offset(0, -100)),
    ]) {
      final atTop = label == 'top';
      for (var attempt = 0; attempt < 4; attempt++) {
        position.jumpTo(
          atTop ? position.minScrollExtent : position.maxScrollExtent,
        );
        await tester.pumpAndSettle();
        if ((atTop ? position.extentBefore : position.extentAfter) == 0) break;
      }
      final edge = atTop ? position.minScrollExtent : position.maxScrollExtent;
      expect(position.pixels, edge);
      final gesture = await tester.startGesture(tester.getCenter(list));
      await gesture.moveBy(pull);
      await gesture.moveBy(pull);
      await tester.pump(const Duration(milliseconds: 50));
      expect(position.pixels, edge);
      final stretching = tester.widgetList<StretchEffect>(
        find.byType(StretchEffect),
      );
      if (stretching.any((effect) => effect.stretchStrength != 0)) {
        stretchedEdges.add(label);
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    expect(stretchedEdges, isEmpty);
    expect(
      find.descendant(
        of: list,
        matching: find.byType(GlowingOverscrollIndicator),
      ),
      findsOneWidget,
    );
  });

  group('§3.2 interaction coverage gaps (round-4 QA P2 list)', () {
    testWidgets('窄屏账单和搜索可展示大额、未来日期和长账户名', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });
      final account = ctrl.accounts.first.copyWith(
        name: '很长的银行名称和个人储蓄账户别名' * 3,
      );
      final bill = ctrl.ledgerTransactions.first.copyWith(
        accountId: Value(account.id),
        amountCent: 99999999999,
        bizDate: '2099-01-01',
      );
      for (final search in [false, true]) {
        await _pump(
          tester,
          Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 800),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: BillTransactionRow(
                  tx: bill,
                  categoryById: const {},
                  accountById: {account.id: account},
                  searchResult: search,
                  isFuture: !search,
                  onTap: () {},
                ),
              ),
            ),
          ),
          size: const Size(360, 800),
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining('999,999,999.99'), findsOneWidget);
        expect(
          find.textContaining(search ? '2099-01-01' : '未来日期'),
          findsOneWidget,
        );
      }
    });

    testWidgets('账单搜索 keyword input filters the result list', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pump(tester, BillSearchScreen(controller: ctrl));
      expect(find.byKey(const Key('search_keyword_input')), findsOneWidget);
      // Both seeded rows are visible before filtering.
      expect(find.textContaining('生椰拿铁'), findsOneWidget);
      expect(find.textContaining('12月薪资'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('search_keyword_input')),
        '拿铁',
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('生椰拿铁'), findsOneWidget);
      expect(find.textContaining('12月薪资'), findsNothing);
    });

    testWidgets('统计趋势四态切换 (支出/收入/结余/全部) 改变图表状态', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pump(tester, StatisticsScreen(controller: ctrl));
      for (final mode in const ['expense', 'income', 'balance', 'all']) {
        final button = find.byKey(Key('stats_trend_$mode'));
        expect(button, findsOneWidget, reason: 'missing trend mode $mode');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // The selected pill is the ONLY one painted on the card surface, so
        // the active mode must be observable through the pill styles.
        final selected = tester.widgetList<Container>(
          find.descendant(of: button, matching: find.byType(Container)),
        );
        final surfaceCard = CashewTheme.light()
            .extension<CashewColors>()!
            .surfaceCard;
        expect(
          selected.any(
            (c) => (c.decoration as BoxDecoration?)?.color == surfaceCard,
          ),
          isTrue,
          reason: 'trend mode $mode must render as the selected pill',
        );
      }
    });

    testWidgets('统计分类下钻二级与明细可点击进入', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pump(tester, StatisticsScreen(controller: ctrl));
      expect(find.text('分类统计'), findsOneWidget);

      // Drilling down requires tapping a rank bar first; the sub-category
      // rows only exist inside the drill-down sheet.
      final drillTarget = find.text('餐饮');
      expect(drillTarget, findsOneWidget);
      await tester.ensureVisible(drillTarget);
      await tester.tap(drillTarget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The drill-down sheet exposes the secondary categories.
      final subRow = find.byKey(const Key('stats_sub_row_cat_lunch'));
      expect(
        subRow,
        findsOneWidget,
        reason: 'drill-down must list the secondary category',
      );
      await tester.tap(subRow);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Tapping a sub-category pops up the home-style day-grouped bill list.
      expect(
        find.byKey(const Key('stats_subcategory_bills_list')),
        findsOneWidget,
      );
      expect(find.textContaining('生椰拿铁'), findsOneWidget);

      // Close both bottom sheets before driving the ring chart toggle.
      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The 支出/收入 switch of the ring chart must be tappable.
      final kindToggle = find.byKey(const Key('stats_kind_income'));
      await tester.ensureVisible(kindToggle);
      await tester.tap(kindToggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('总收入'), findsWidgets);
    });

    testWidgets('统计页不展示最早同步时间且无警告时隐藏状态行', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });
      final session = ctrl.activeSession!;
      for (final (scope, time) in [
        ('user', '2026-01-01T04:00:00Z'),
        ('l_main', '2026-01-01T11:00:00+08:00'),
      ]) {
        await db
            .into(db.syncCursors)
            .insertOnConflictUpdate(
              SyncCursorsCompanion.insert(
                instanceId: session.instanceId,
                userId: session.userId,
                syncEpoch: session.syncEpoch,
                scopeKey: scope,
                scope: scope == 'user' ? 'user' : 'ledger',
                ledgerId: Value(scope == 'user' ? null : scope),
                membershipEpoch: Value(scope == 'user' ? '0' : '1'),
                contentEpoch: Value(scope == 'user' ? '0' : '1'),
                lastSyncedAt: Value(time),
                lastSyncStatus: const Value('ok'),
              ),
            );
      }
      await ctrl.initialize();
      await _pump(tester, StatisticsScreen(controller: ctrl));
      expect(find.textContaining('最早同步时间'), findsNothing);
      expect(find.textContaining('2026-01-01 11:00'), findsNothing);
      expect(find.textContaining('数据同步于'), findsNothing);
      expect(find.byKey(const Key('stats_sync_timestamp')), findsNothing);
      expect(find.byKey(const Key('stats_sync_freshness')), findsNothing);
    });

    testWidgets('统计自定义筛选支持分类下拉多选、通用三列滚轮日期且移除账本成员', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pump(tester, StatisticsScreen(controller: ctrl));
      expect(find.byKey(const Key('stats_prev_period')), findsOneWidget);
      expect(find.byKey(const Key('stats_next_period')), findsOneWidget);
      expect(find.textContaining('同步未完成'), findsOneWidget);
      final initialLabel = tester
          .widget<Text>(find.byKey(const Key('stats_period_label')))
          .data!;
      expect(initialLabel, matches(RegExp(r'^\d{4}-\d{2}$')));

      // Verify period label and [月 | 年] pill are horizontally centered.
      final periodCenterX = tester
          .getCenter(find.byKey(const Key('stats_period_picker_btn')))
          .dx;
      final segCenterX =
          (tester.getTopLeft(find.byKey(const Key('stats_period_month'))).dx +
              tester
                  .getTopRight(find.byKey(const Key('stats_period_year')))
                  .dx) /
          2;
      expect((segCenterX - 195.0).abs(), lessThan(1.0));
      expect((periodCenterX - 195.0).abs(), lessThan(1.0));

      // Prev/next chevrons step month cleanly.
      await tester.tap(find.byKey(const Key('stats_prev_period')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('stats_period_label'))).data,
        isNot(initialLabel),
      );
      await tester.tap(find.byKey(const Key('stats_next_period')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('stats_period_label'))).data,
        initialLabel,
      );

      // Year mode shows YYYY without suffix.
      await tester.tap(find.byKey(const Key('stats_period_year')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('stats_period_label'))).data,
        matches(RegExp(r'^\d{4}$')),
      );
      await tester.tap(find.byKey(const Key('stats_period_month')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('stats_filter_btn')));
      await tester.pumpAndSettle();
      expect(find.text('自定义筛选'), findsOneWidget);
      expect(find.text('日期范围'), findsOneWidget);
      expect(find.text('自定义日期'), findsOneWidget);
      expect(find.text('账本成员'), findsNothing);
      expect(find.text('选择账本'), findsOneWidget);
      expect(find.text('初始账本'), findsOneWidget);

      // Expand 分类 dropdown inline and multi-select checkboxes
      expect(
        find.byKey(const Key('stats_filter_category_cb_cat_food')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('stats_filter_category_header')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('stats_filter_category_cb_cat_food')),
      );
      await tester.tap(
        find.byKey(const Key('stats_filter_category_cb_cat_salary')),
      );
      await tester.pumpAndSettle();
      expect(find.text('已选 2 项'), findsOneWidget);

      // Custom start date opens shared 3-column wheel picker (`19 筛选 · 选择日期`)
      await tester.tap(find.byKey(const Key('stats_filter_custom_start_btn')));
      await tester.pumpAndSettle();
      expect(find.text('选择日期'), findsOneWidget);
      expect(find.byKey(const Key('wheel_date_confirm_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('wheel_date_confirm_btn')));
      await tester.pumpAndSettle();

      // Confirm applies filter back to StatisticsScreen
      await tester.tap(find.byKey(const Key('stats_filter_confirm_btn')));
      await tester.pumpAndSettle();
      expect(find.text('自定义筛选'), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('stats_period_label'))).data,
        contains('起'),
      );
    });

    testWidgets('统计筛选一级分类联动全选二级、部分勾选显示半选且二级展示图标', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });
      // Add a second subcategory under 餐饮 so partial selection is testable.
      const now = '2026-12-27T10:00:00+08:00';
      await db
          .into(db.localCategories)
          .insert(
            LocalCategoriesCompanion.insert(
              id: 'cat_dinner',
              instanceId: '11111111-1111-4111-8111-111111111111',
              userId: '22222222-2222-4222-8222-222222222222',
              ledgerId: 'l_main',
              kind: 'expense',
              name: '晚餐',
              icon: 'food',
              parentId: const Value('cat_food'),
              lastSeq: '2',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await ctrl.initialize();
      await ctrl.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 6200,
        accountId: 'acc_a',
        categoryId: 'cat_dinner',
        bizDate: ctrl.todayBizDate,
        bizTime: '18:30',
        note: '晚饭拉面',
      );

      Checkbox cbValue(String key) => tester.widget<Checkbox>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(Checkbox),
        ),
      );

      await _pump(tester, StatisticsScreen(controller: ctrl));
      await tester.tap(find.byKey(const Key('stats_filter_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('stats_filter_category_header')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('stats_filter_category_expand_cat_food')),
      );
      await tester.pumpAndSettle();

      // Secondary categories show circular icons.
      expect(
        find.byKey(const Key('stats_filter_category_icon_cat_lunch')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('stats_filter_category_icon_cat_dinner')),
        findsOneWidget,
      );

      // Checking root selects all children automatically.
      await tester.tap(
        find.byKey(const Key('stats_filter_category_cb_cat_food')),
      );
      await tester.pumpAndSettle();
      expect(cbValue('stats_filter_category_cb_cat_food').value, isTrue);
      expect(cbValue('stats_filter_category_cb_cat_lunch').value, isTrue);
      expect(cbValue('stats_filter_category_cb_cat_dinner').value, isTrue);
      expect(find.text('已选 1 项'), findsOneWidget);

      // Unchecking one child makes root indeterminate (null = partial icon).
      await tester.tap(
        find.byKey(const Key('stats_filter_category_cb_cat_dinner')),
      );
      await tester.pumpAndSettle();
      expect(cbValue('stats_filter_category_cb_cat_food').value, isNull);
      expect(cbValue('stats_filter_category_cb_cat_lunch').value, isTrue);
      expect(cbValue('stats_filter_category_cb_cat_dinner').value, isFalse);
      expect(find.text('已选 1 项'), findsOneWidget);

      // Confirm applies ONLY 午餐 (¥38.00), excluding 晚餐 (¥62.00).
      await tester.tap(find.byKey(const Key('stats_filter_confirm_btn')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('stats_center_total'))).data,
        '¥38.00',
      );

      // Re-open filter: root stays indeterminate; tapping upgrades to full check; tapping again clears all.
      await tester.tap(find.byKey(const Key('stats_filter_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stats_filter_category_header')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('stats_filter_category_expand_cat_food')),
      );
      await tester.pumpAndSettle();
      expect(cbValue('stats_filter_category_cb_cat_food').value, isNull);

      await tester.tap(
        find.byKey(const Key('stats_filter_category_cb_cat_food')),
      );
      await tester.pumpAndSettle();
      expect(cbValue('stats_filter_category_cb_cat_food').value, isTrue);
      expect(cbValue('stats_filter_category_cb_cat_lunch').value, isTrue);
      expect(cbValue('stats_filter_category_cb_cat_dinner').value, isTrue);

      await tester.tap(
        find.byKey(const Key('stats_filter_category_cb_cat_food')),
      );
      await tester.pumpAndSettle();
      expect(cbValue('stats_filter_category_cb_cat_food').value, isFalse);
      expect(cbValue('stats_filter_category_cb_cat_lunch').value, isFalse);
      expect(cbValue('stats_filter_category_cb_cat_dinner').value, isFalse);
    });

    testWidgets('资产页 今日免息 横幅点击打开免息排行列表', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pumpShell(tester, ctrl);
      await tester.tap(find.byKey(const Key('dock_tab_asset')));
      await tester.pumpAndSettle();
      final banner = find.byKey(const Key('asset_interest_free_banner'));
      expect(banner, findsOneWidget);

      await tester.ensureVisible(banner);
      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The ranking sheet must be open (its title only exists in the sheet).
      expect(find.text('今日免息排行（估算）'), findsOneWidget);
    });

    testWidgets('资产分组折叠状态写入本地偏好并在重启后保持', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pumpShell(tester, ctrl);
      await tester.tap(find.byKey(const Key('dock_tab_asset')));
      await tester.pumpAndSettle();
      final prefs = LocalPreferencesRepository(db);
      expect(await prefs.getAssetGroupCollapsed('fund'), isFalse);
      expect(ctrl.isAssetGroupCollapsed('fund'), isFalse);

      await tester.tap(find.text('资金'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('asset_row_acc_a')), findsNothing);
      await tester.pumpAndSettle();
      expect(await prefs.getAssetGroupCollapsed('fund'), isTrue);
      expect(ctrl.isAssetGroupCollapsed('fund'), isTrue);

      // A fresh controller reading the same store must observe the flag.
      final ctrl2 = CashewAppController(
        database: db,
        apiClient: CashewApiClient(
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
      );
      addTearDown(ctrl2.dispose);
      await ctrl2.initialize();
      expect(ctrl2.isAssetGroupCollapsed('fund'), isTrue);
    });

    testWidgets('资产顶部仅保留添加入口，无更多菜单', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pumpShell(tester, ctrl);
      await tester.tap(find.byKey(const Key('dock_tab_asset')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('asset_more_menu_button')), findsNothing);
      expect(find.byKey(const Key('asset_add_account_button')), findsOneWidget);
    });

    testWidgets('账户详情按月展示全部流水，统计预选当前账户，修改复用表单', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });
      for (var i = 0; i < 25; i++) {
        await ctrl.createLedgerTransactionOffline(
          type: 'expense',
          amountCent: 100,
          accountId: 'acc_a',
          categoryId: 'cat_lunch',
          bizDate: '2026-10-15',
          bizTime: '12:${i.toString().padLeft(2, '0')}',
          note: '月内流水 $i',
        );
      }
      await ctrl.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 90000,
        accountId: 'acc_cc',
        categoryId: 'cat_lunch',
        bizDate: '2026-10-15',
        note: '其他账户流水',
      );
      await _pumpShell(tester, ctrl);
      Future<void> tapKey(String key) async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
      }

      await tapKey('dock_tab_asset');
      await tapKey('asset_row_acc_a');
      expect(find.byKey(const Key('asset_detail_reconcile_btn')), findsNothing);
      expect(find.text('流出: ¥25.00'), findsOneWidget);
      expect(find.byKey(const Key('asset_month_detail_2026-10')), findsNothing);
      expect(find.text('月内流水 0'), findsNothing);
      await tapKey('asset_month_2026-10');
      expect(find.text('招行储蓄卡 · 2026/10'), findsOneWidget);
      expect(find.byKey(const Key('asset_detail_stats_btn')), findsNothing);
      expect(
        find.byKey(const Key('asset_month_detail_2026-10')),
        findsOneWidget,
      );
      expect(find.text('其他账户流水'), findsNothing);
      expect(find.textContaining('2026.10.15 '), findsOneWidget);
      expect(find.text('流出:¥25.00'), findsOneWidget);
      expect(find.text('月内流水 0'), findsOneWidget);
      final oldest = ctrl.allTransactions.singleWhere(
        (t) => t.note == '月内流水 0',
      );
      final row = find.byKey(Key('bill_tx_row_${oldest.id}'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('账单详情'), findsOneWidget);
      expect(find.text('月内流水 0'), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey('asset_month_back_btn');
      expect(find.byKey(const Key('asset_month_detail_2026-10')), findsNothing);
      expect(find.text('月内流水 0'), findsNothing);
      await tapKey('asset_detail_stats_btn');
      expect(find.byKey(const Key('stats_prev_period')), findsOneWidget);
      expect(find.byKey(const Key('stats_next_period')), findsOneWidget);
      expect(find.textContaining('同步未完成'), findsOneWidget);
      await tapKey('stats_filter_btn');
      expect(find.text('自定义筛选'), findsOneWidget);
      expect(find.text('账本成员'), findsNothing);
      final accountSummary = find.byKey(
        const Key('stats_filter_account_summary'),
      );
      expect(accountSummary, findsOneWidget);
      expect(tester.widget<Text>(accountSummary).textAlign, TextAlign.right);
      final accountHeaderBox = tester.getRect(
        find.byKey(const Key('stats_filter_account_header')),
      );
      final accountSummaryBox = tester.getRect(accountSummary);
      // Flush right inside the card (18 right padding + 20 chevron + 4 gap).
      expect(
        (accountHeaderBox.right - accountSummaryBox.right - 42.0).abs(),
        lessThan(1.0),
      );
      await tapKey('stats_filter_account_header');
      final accCheckbox = tester.widget<Checkbox>(
        find.descendant(
          of: find.byKey(const Key('stats_filter_account_cb_acc_a')),
          matching: find.byType(Checkbox),
        ),
      );
      expect(accCheckbox.value, isTrue);
      final ccCheckbox = tester.widget<Checkbox>(
        find.descendant(
          of: find.byKey(const Key('stats_filter_account_cb_acc_cc')),
          matching: find.byType(Checkbox),
        ),
      );
      expect(ccCheckbox.value, isFalse);
      await tapKey('stats_filter_back_btn');
      await tapKey('stats_back_btn');
      await tapKey('asset_detail_edit_btn');
      expect(find.text('编辑资产-银行卡'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('account_form_name_input')))
            .controller!
            .text,
        '招行储蓄卡',
      );
      await tester.enterText(
        find.byKey(const Key('account_form_note_input')),
        '每月工资到账',
      );
      await tapKey('account_form_save_button');
      expect(ctrl.accounts.singleWhere((a) => a.id == 'acc_a').note, '每月工资到账');
      expect(find.byKey(const Key('asset_month_2026-10')), findsOneWidget);
    });

    testWidgets('记一笔「再记」保存后清零金额并保留当前分类', (tester) async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await _pump(tester, RecordTransactionScreen(controller: ctrl));
      final amount = find.byKey(const Key('keypad_display_amount'));
      expect(amount, findsOneWidget);

      await tester.tap(find.text('5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle();
      expect(find.text('50'), findsWidgets);

      await tester.tap(find.text('再记'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Amount resets for the next entry; the previous one is stored.
      final stored = ctrl.ledgerTransactions
          .where((t) => t.amountCent == 5000)
          .toList();
      expect(stored, hasLength(1));
      expect(tester.widget<Text>(amount).data, '0.00');
      await tester.tap(find.text('7'));
      await tester.tap(find.text('再记'));
      await tester.pumpAndSettle();
      expect(
        ctrl.ledgerTransactions
            .singleWhere((t) => t.amountCent == 700)
            .categoryId,
        stored.single.categoryId,
      );
    });

    group('记一笔 账户/账本/时间 选择浮层（16/18/19 原型抽屉）', () {
      Future<CashewAppController> pumpRecord(
        WidgetTester tester, {
        String initialType = 'expense',
      }) async {
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });
        await _pump(
          tester,
          RecordTransactionScreen(controller: ctrl, initialType: initialType),
        );
        return ctrl;
      }

      String pillText(WidgetTester tester, String key) => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(Key(key)),
              matching: find.byType(Text),
            ),
          )
          .data!;

      testWidgets('账户抽屉：资产卡片列表 + 可用额度 + 方形勾选，确定后回填', (tester) async {
        final ctrl = await pumpRecord(tester);
        expect(pillText(tester, 'record_account_pill'), '招行储蓄卡');

        await tester.tap(find.byKey(const Key('record_account_pill')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record_account_sheet')), findsOneWidget);
        expect(find.text('选择账户'), findsOneWidget);
        expect(find.textContaining('可用:'), findsOneWidget);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.byType(ListTile), findsNothing);

        await tester.tap(find.byKey(const Key('pick_account_acc_cc')));
        await tester.pumpAndSettle();
        // Selection is staged until 确定.
        expect(find.byKey(const Key('record_account_sheet')), findsOneWidget);
        await tester.tap(find.byKey(const Key('record_account_confirm_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record_account_sheet')), findsNothing);
        expect(pillText(tester, 'record_account_pill'), '中信信用卡');

        await tester.tap(find.text('5'));
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        expect(
          ctrl.ledgerTransactions
              .singleWhere((t) => t.amountCent == 500)
              .accountId,
          'acc_cc',
        );
      });

      testWidgets('账本抽屉：收支不可脱离账本，转账可选「不挂靠账本」', (tester) async {
        await pumpRecord(tester);
        await tester.tap(find.byKey(const Key('record_ledger_pill')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record_ledger_sheet')), findsOneWidget);
        expect(find.text('初始账本'), findsOneWidget);
        expect(find.byKey(const Key('pick_ledger_l_main')), findsOneWidget);
        expect(find.byKey(const Key('pick_ledger_none')), findsNothing);
        await tester.tap(find.byKey(const Key('record_ledger_confirm_btn')));
        await tester.pumpAndSettle();
        expect(pillText(tester, 'record_ledger_pill'), '日常账本');

        await tester.tap(find.byKey(const Key('record_type_transfer')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('record_ledger_pill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pick_ledger_none')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('record_ledger_confirm_btn')));
        await tester.pumpAndSettle();
        expect(pillText(tester, 'record_ledger_pill'), '不挂靠账本');
      });

      testWidgets('时间抽屉：日历、快捷日期和分钟滚轮，取消不变、确定回填', (tester) async {
        final ctrl = await pumpRecord(tester);
        final before = pillText(tester, 'record_time_pill');
        final today = DateTime.parse('${ctrl.todayBizDate}T00:00:00Z');
        final yesterday = today.subtract(const Duration(days: 1));
        final yesterdayLabel = yesterday.toIso8601String().substring(5, 10);

        Future<void> tapKey(String key) async {
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
        }

        expect(before, startsWith('今天'));
        await tapKey('record_time_pill');
        expect(find.byKey(const Key('record_datetime_sheet')), findsOneWidget);
        expect(find.text('周一'), findsOneWidget);
        expect(find.text('周日'), findsOneWidget);

        await tester.tap(find.byTooltip('上个月'));
        await tester.pumpAndSettle();
        final previousMonth = DateTime.utc(today.year, today.month - 1);
        expect(
          find.text('${previousMonth.year}年${previousMonth.month}月'),
          findsOneWidget,
        );
        await tapKey('record_calendar_month');
        await tester.tap(find.byTooltip('下一年'));
        await tester.pumpAndSettle();
        await tapKey('record_calendar_month_2');
        expect(find.text('${previousMonth.year + 1}年2月'), findsOneWidget);
        await tapKey('record_calendar_day_1');
        await tapKey('record_datetime_cancel_btn');
        expect(pillText(tester, 'record_time_pill'), before);

        await tapKey('record_time_pill');
        await tester.tap(find.text('昨天'));
        await tester.pumpAndSettle();
        await tapKey('record_datetime_confirm_btn');
        final initialTime = before.split(' ').last;
        expect(
          pillText(tester, 'record_time_pill'),
          '$yesterdayLabel $initialTime',
        );

        await tapKey('record_time_pill');
        await tapKey('record_calendar_time');
        expect(find.byKey(const Key('record_wheel_hour')), findsOneWidget);
        final minuteWheel = find.byKey(const Key('record_wheel_minute'));
        final controller =
            tester.widget<ListWheelScrollView>(minuteWheel).controller!
                as FixedExtentScrollController;
        final minute = controller.selectedItem == 30 ? 31 : 30;
        controller.jumpToItem(minute);
        await tester.pumpAndSettle();
        await tester.tap(find.text('完成'));
        await tester.pumpAndSettle();
        await tapKey('record_datetime_confirm_btn');
        expect(
          pillText(tester, 'record_time_pill'),
          '$yesterdayLabel ${initialTime.substring(0, 2)}:$minute',
        );
      });
    });
  });
}
