import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/storage/account_repository.dart';
import 'package:cashew_app/features/shell/automatic_sync.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/core/widgets/widgets.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/profile/recurring_tasks_screen.dart';
import 'package:cashew_app/features/saving_plans/saving_plans_screen.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/golden_fonts.dart';

Future<({CashewDatabase db, CashewAppController ctrl})> _seedController({
  http.Client? httpClient,
  int extraAccounts = 0,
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
          email: 'v1@example.com',
          nickname: 'Tester',
          userCreatedAt: now,
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'test-access',
          refreshToken: 'test-refresh',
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
  await db
      .into(db.localLedgers)
      .insert(
        LocalLedgersCompanion.insert(
          id: 'l_target',
          instanceId: instanceId,
          userId: userId,
          name: '目标账本',
          ledgerType: 'travel',
          coverKey: 'cover_ocean_wave',
          role: 'owner',
          membershipStatus: 'active',
          membershipEpoch: '1',
          contentEpoch: '1',
          ledgerVersion: '1',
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
          ledgerId: 'l_main',
          kind: 'expense',
          name: '餐饮',
          icon: 'food',
          lastSeq: '1',
          createdAt: now,
          updatedAt: now,
        ),
      );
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
          openingBalanceCent: const Value(10000), // ¥100.00
          openingEffectiveDate: const Value('2026-12-10'),
          createdAt: now,
          updatedAt: now,
          lastSeq: const Value('1'),
        ),
      );
  await db
      .into(db.localAccounts)
      .insert(
        LocalAccountsCompanion.insert(
          id: 'acc_b',
          instanceId: instanceId,
          userId: userId,
          accountGroup: 'fund',
          subType: 'alipay',
          iconKey: 'alipay',
          name: '支付宝',
          openingBalanceCent: const Value(5000), // ¥50.00
          openingEffectiveDate: const Value('2026-12-12'),
          createdAt: now,
          updatedAt: now,
          lastSeq: const Value('2'),
        ),
      );

  for (var i = 0; i < extraAccounts; i++) {
    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: 'acc_extra_$i',
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank_cmb',
            name: '额外账户 ${i + 1}',
            openingBalanceCent: Value(1000 + i),
            openingEffectiveDate: const Value('2026-12-10'),
            createdAt: now,
            updatedAt: now,
            lastSeq: Value('${10 + i}'),
          ),
        );
  }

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
  return (db: db, ctrl: ctrl);
}

void main() {
  setUpAll(loadGoldenFonts);

  Future<CashewAppController> controller({
    bool large = false,
    bool empty = false,
  }) async {
    final (:db, :ctrl) = await _seedController();
    addTearDown(() async {
      ctrl.dispose();
      await db.close();
    });
    if (empty) return ctrl;
    final plan = await ctrl.createSavingPlan(
      name: large ? '为全家人的未来旅行准备的一份长期存钱计划' : '旅行基金',
      icon: 'compass',
      targetAmountCent: large ? 99999999999 : 1000000,
      accountId: 'acc_b',
      startDate: '2026-12-12',
    );
    await ctrl.createPersonalTransferOffline(
      amountCent: large ? 99999999999 : 620000,
      fromAccountId: 'acc_a',
      toAccountId: 'acc_b',
      savingPlanId: plan.id,
      bizDate: '2026-12-27',
    );
    await ctrl.createSavingPlan(
      name: '应急储备金',
      accountId: 'acc_a',
      icon: 'sprout',
      targetAmountCent: 1000000,
      startDate: '2026-12-12',
    );
    final archived = await ctrl.createSavingPlan(
      name: '数码基金',
      accountId: 'acc_a',
      icon: 'laptop',
      targetAmountCent: 200000,
      startDate: '2026-12-12',
    );
    await ctrl.setSavingPlanArchived(archived.id, true);
    await ctrl.saveRecurringTask(
      name: large ? '每月为全家人长期准备的住房及生活费用记账任务' : '每月房租',
      type: 'expense',
      amountCent: large ? 99999999999 : 320000,
      accountId: 'acc_a',
      ledgerId: 'l_main',
      categoryId: 'cat_food',
      rule: const RecurringRule(
        frequency: 'monthly',
        dayOfWeek: null,
        dayOfMonth: 1,
        monthOfYear: null,
        dayOfYearMonth: null,
      ),
      startDate: '2026-12-27',
    );
    await ctrl.saveRecurringTask(
      name: '每周储蓄',
      type: 'transfer',
      amountCent: 50000,
      accountId: 'acc_a',
      toAccountId: 'acc_b',
      ledgerId: 'l_main',
      enabled: false,
      rule: const RecurringRule(
        frequency: 'weekly',
        dayOfWeek: 5,
        dayOfMonth: null,
        monthOfYear: null,
        dayOfYearMonth: null,
      ),
      startDate: '2026-12-27',
    );
    return ctrl;
  }

  Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
    if (Platform.environment['CASHEW_CAPTURE_SCREENSHOTS'] != '1') return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory(
        Platform.environment['CASHEW_CAPTURE_DIR'] ??
            '../.scratch/plans-recurring-redesign',
      );
      await dir.create(recursive: true);
      await File('${dir.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'foreground sync debounces edits, shares a round and retries after offline',
    (tester) async {
      var calls = 0;
      final first = Completer<http.Response>();
      final (:db, :ctrl) = await _seedController(
        httpClient: MockClient((request) async {
          if (!request.url.path.endsWith('/sync/handshake')) {
            return http.Response('{}', 200);
          }
          calls++;
          if (calls == 1) return first.future;
          throw http.ClientException('offline');
        }),
      );
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        AutomaticSync(controller: ctrl, child: const SizedBox()),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(calls, 1);
      final manual = ctrl.syncNow();
      expect(identical(manual, ctrl.syncNow()), isTrue);
      first.completeError(http.ClientException('offline'));
      expect((await manual).succeeded, isFalse);
      for (final amount in [100, 200]) {
        await ctrl.createPersonalTransferOffline(
          amountCent: amount,
          fromAccountId: 'acc_a',
          toAccountId: 'acc_b',
          bizDate: '2026-12-27',
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(calls, 2);
      expect(await db.select(db.outboxMutations).get(), hasLength(2));
      await tester.pump(const Duration(minutes: 1));
      expect(calls, 3);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(minutes: 2));
      expect(calls, 3);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 4);
      await ctrl.logout();
      await tester.pump(const Duration(minutes: 2));
      expect(calls, 4);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'invalid or archived accounts cannot create plans or enter the outbox',
    (tester) async {
      final ctrl = await controller(empty: true);
      await ctrl.archiveAccountOffline('acc_a');
      for (final id in ['', 'unknown', 'acc_a']) {
        await expectLater(
          ctrl.createSavingPlan(
            name: '目标',
            icon: 'gift',
            targetAmountCent: 100,
            accountId: id,
            startDate: '2026-12-12',
          ),
          throwsA(isA<AccountStorageException>()),
        );
      }
      expect(ctrl.savingPlans, isEmpty);
      expect(
        (await ctrl.database.select(ctrl.database.outboxMutations).get()).where(
          (m) => m.entityType == 'saving_plan',
        ),
        isEmpty,
      );
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      '29 recurring list, drawers, execution date, transfer and deletion, dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
        tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
        addTearDown(tester.view.reset);
        final ctrl = await controller();
        final key = GlobalKey();
        final mode = dark ? 'dark' : 'light';
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: dark ? CashewTheme.dark() : CashewTheme.light(),
              home: RecurringTasksScreen(controller: ctrl),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> press(String id) => tap(tester, find.byKey(Key(id)));
        await tap(tester, find.text('每月房租'));
        await capture(tester, key, 'recurring-edit-$mode');
        await press('recurring_ledger');
        await capture(tester, key, 'ledger-$mode');
        await press('pick_ledger_l_main');
        await press('record_ledger_confirm_btn');
        await press('recurring_category');
        await capture(tester, key, 'category-$mode');
        await press('recurring_category_cat_food');
        await press('recurring_category_confirm');
        await press('recurring_frequency');
        await capture(tester, key, 'frequency-$mode');
        await press('frequency_yearly');
        await press('frequency_confirm');
        await press('recurring_execution_day');
        final wheels = find.byType(ListWheelScrollView);
        expect(wheels, findsNWidgets(2));
        final month =
            tester.widget<ListWheelScrollView>(wheels.first).controller!
                as FixedExtentScrollController;
        final dayWheelWidget = tester.widget<ListWheelScrollView>(wheels.last);
        expect(dayWheelWidget.childDelegate.estimatedChildCount, 28);
        final day = dayWheelWidget.controller! as FixedExtentScrollController;
        day.jumpToItem(27);
        await tester.pumpAndSettle();
        month.jumpToItem(1);
        await tester.pumpAndSettle();
        await capture(tester, key, 'execution-$mode');
        await press('execution_confirm');
        expect(find.text('2月28日'), findsOneWidget);
        await press('recurring_execution_time');
        final timeWheels = find.byType(ListWheelScrollView);
        expect(timeWheels, findsNWidgets(2));
        final hourWheel =
            tester.widget<ListWheelScrollView>(timeWheels.first).controller!
                as FixedExtentScrollController;
        final minuteWheel =
            tester.widget<ListWheelScrollView>(timeWheels.last).controller!
                as FixedExtentScrollController;
        hourWheel.jumpToItem(9);
        await tester.pumpAndSettle();
        minuteWheel.jumpToItem(30);
        await tester.pumpAndSettle();
        await press('execution_time_confirm');
        expect(find.text('09:30'), findsOneWidget);
        await press('recurring_save_btn');
        final monthly = ctrl.recurringTasks.firstWhere((t) => t.name == '每月房租');
        expect(monthly.rule.dayOfYearMonth, 28);
        expect(monthly.rule.executionTime, '09:30');
        await tap(tester, find.text('每周储蓄'));
        await press('recurring_account');
        await press('pick_account_acc_b');
        await press('record_account_confirm_btn');
        await press('recurring_to_account');
        await press('pick_account_acc_a');
        await press('record_account_confirm_btn');
        await press('recurring_ledger');
        expect(find.text('不挂靠账本'), findsNothing);
        await press('pick_ledger_l_target');
        await press('record_ledger_confirm_btn');
        await press('recurring_save_btn');
        final task = ctrl.recurringTasks.firstWhere((t) => t.name == '每周储蓄');
        expect(task.ledgerId, 'l_target');
        expect(task.txnTemplate.accountId, 'acc_b');
        expect(task.txnTemplate.toAccountId, 'acc_a');
        expect(task.enabled, isFalse);
        await tap(tester, find.text('每周储蓄'));
        await tap(tester, find.text('删除任务'));
        await capture(tester, key, 'delete-$mode');
        await tap(tester, find.text('确定'));
        expect(ctrl.recurringTasks, hasLength(1));
      },
    );
    testWidgets('07A–E account, dates, save and edit, dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);
      final ctrl = await controller(empty: true);
      final key = GlobalKey();
      final mode = dark ? 'dark' : 'light';
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? CashewTheme.dark() : CashewTheme.light(),
            home: SavingPlansScreen(controller: ctrl),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(String id) => tap(tester, find.byKey(Key(id)));
      await press('saving_plans_create_btn');
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('plan_form_name_input')),
        '旅行基金',
      );
      await press('plan_form_target_input');
      expect(
        find.byKey(const Key('plan_amount_keypad_sheet')),
        findsOneWidget,
      );
      for (final key in ['1', '0', '0', '0', '0', '.', '0', '1']) {
        await tester.tap(find.byKey(Key('keypad_key_$key')));
        await tester.pump();
      }
      await press('plan_amount_keypad_confirm_btn');
      expect(find.text('¥10,000.01'), findsOneWidget);
      if (Platform.environment['CASHEW_CAPTURE_SCREENSHOTS'] == '1') {
        final context = tester.element(
          find.byKey(const Key('plan_form_account')),
        );
        await tester.runAsync(() async {
          for (final icon in ['bank_cmb', 'alipay']) {
            await precacheImage(
              AssetImage('assets/accounts/$icon.png'),
              context,
            );
          }
        });
      }
      await press('plan_form_account');
      expect(find.text('选择账户'), findsOneWidget);
      await press('pick_account_acc_b');
      await tap(tester, find.text('取消'));
      expect(find.text('请选择账户'), findsOneWidget);
      await press('plan_form_save_btn');
      expect(find.text('请选择绑定账户'), findsOneWidget);
      expect(ctrl.savingPlans, isEmpty);
      await press('plan_form_account');
      await press('pick_account_acc_a');
      await capture(tester, key, 'account-$mode');
      await press('record_account_confirm_btn');
      expect(find.text('招行储蓄卡'), findsOneWidget);
      await press('plan_form_end_input');
      expect(find.text('选择截止日期'), findsOneWidget);
      await capture(tester, key, 'date-$mode');
      await press('wheel_date_confirm_btn');
      await press('plan_form_start_input');
      expect(find.text('选择开始日期'), findsOneWidget);
      expect(find.text('设为无截止'), findsNothing);
      final year =
          tester
                  .widget<ListWheelScrollView>(
                    find.byType(ListWheelScrollView).first,
                  )
                  .controller!
              as FixedExtentScrollController;
      year.jumpToItem(year.selectedItem + 1);
      await tester.pumpAndSettle();
      await press('wheel_date_confirm_btn');
      expect(find.text('截止日期不能早于开始日期'), findsOneWidget);
      await tap(tester, find.text('取消'));
      await press('plan_form_save_btn');
      final created = ctrl.savingPlans.single;
      expect(created.accountId, 'acc_a');
      expect(created.startDate, ctrl.todayBizDate);
      expect(created.endDate, created.startDate);
      expect(created.targetAmountCent, 1000001);
      await press('saving_plan_card_${created.id}');
      await capture(tester, key, 'edit-$mode');
      expect(find.text('¥10,000.01'), findsOneWidget);
      await press('plan_form_account');
      expect(find.text('不绑定账户'), findsNothing);
      await press('pick_account_acc_b');
      await press('record_account_confirm_btn');
      await press('plan_form_end_input');
      await press('wheel_date_clear_btn');
      expect(find.text('无截止日期'), findsOneWidget);
      await press('plan_form_save_btn');
      expect(ctrl.savingPlans.single.accountId, 'acc_b');
      expect(ctrl.savingPlans.single.endDate, isNull);
      await press('saving_plan_card_${created.id}');
      await tap(tester, find.text('删除计划'));
      await tap(tester, find.text('取消'));
      expect(ctrl.savingPlans, hasLength(1));
      await tap(tester, find.text('归档计划'));
      await capture(tester, key, 'confirm-$mode');
      await tap(tester, find.text('确定'));
      expect(ctrl.savingPlans.single.status, 'archived');
      await tap(tester, find.text('旅行基金'));
      await tap(tester, find.text('恢复计划'));
      await tap(tester, find.text('确定'));
      expect(ctrl.savingPlans.single.status, 'active');
      await press('saving_plan_card_${created.id}');
      await tap(tester, find.text('删除计划'));
      await tap(tester, find.text('确定'));
      expect(ctrl.savingPlans, isEmpty);
    });

    testWidgets('plans and recurring light/dark navigation and forms: $dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);
      final ctrl = await controller();
      final key = GlobalKey();
      final mode = dark ? 'dark' : 'light';
      for (final saving in [true, false]) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: dark ? CashewTheme.dark() : CashewTheme.light(),
              home: saving
                  ? SavingPlansScreen(controller: ctrl)
                  : RecurringTasksScreen(controller: ctrl),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await capture(
          tester,
          key,
          '${saving ? 'saving' : 'recurring'}-flutter-actual-$mode',
        );
        if (saving) {
          expect(find.text('31%'), findsOneWidget);
          await tester.ensureVisible(
            find.byKey(const Key('saving_plans_archived_toggle')),
          );
          await tester.tap(
            find.byKey(const Key('saving_plans_archived_toggle')),
          );
          await tester.pumpAndSettle();
          expect(find.text('数码基金'), findsOneWidget);
        } else {
          expect(find.text('转账 · 每周五 00:00'), findsOneWidget);
          await tester.tap(
            find.byWidgetPredicate(
              (widget) => widget is Switch && widget.value,
            ),
          );
          await tester.pumpAndSettle();
          expect(ctrl.recurringTasks.where((task) => task.enabled), isEmpty);
        }
        final create = find.byKey(
          Key(saving ? 'saving_plans_create_btn' : 'recurring_create_btn'),
        );
        await tester.ensureVisible(create);
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(find.text(saving ? '新建存钱计划' : '新建周期任务'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await capture(
          tester,
          key,
          '${saving ? 'saving' : 'recurring'}-form-$mode',
        );
        if (!saving) {
          await tester.tap(find.text('转账').last);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('转入账户'));
          expect(find.text('转入账户'), findsOneWidget);
        }
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        final save = find.byKey(
          Key(saving ? 'plan_form_save_btn' : 'recurring_save_btn'),
        );
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        expect(save.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    });
  }

  for (final size in [const Size(360, 800), const Size(430, 932)]) {
    testWidgets('long names and maximum amounts at $size with enlarged text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ctrl = await controller(large: true);
      for (final screen in [
        SavingPlansScreen(controller: ctrl),
        RecurringTasksScreen(controller: ctrl),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CashewTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: screen,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (screen is SavingPlansScreen) {
          await tap(tester, find.textContaining('为全家人的未来旅行'));
          await tap(tester, find.byKey(const Key('plan_form_account')));
          await tap(tester, find.byKey(const Key('pick_account_acc_a')));
          await tap(
            tester,
            find.byKey(const Key('record_account_confirm_btn')),
          );
          await tap(tester, find.byKey(const Key('plan_form_save_btn')));
          expect(find.textContaining('已有存入记录到账账户'), findsOneWidget);
          expect(
            ctrl.savingPlans.firstWhere((p) => p.icon == 'compass').accountId,
            'acc_b',
          );
          await tap(tester, find.byKey(const Key('plan_form_end_input')));
          await tap(tester, find.text('取消'));
          await tap(tester, find.byKey(const Key('plan_form_back_btn')));
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, -450));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets(
    'recurring account picker keeps confirm reachable on short screen with keyboard and many accounts',
    (tester) async {
      tester.view.physicalSize = const Size(360, 600);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 40, bottom: 24);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.reset);

      final (:db, :ctrl) = await _seedController(extraAccounts: 12);
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: RecurringTasksScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('recurring_create_btn')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('recurring_account')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('recurring_account')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('record_account_sheet')), findsOneWidget);

      final confirm = find.byKey(const Key('record_account_confirm_btn'));
      expect(confirm, findsOneWidget);
      final confirmRect = tester.getRect(confirm);
      expect(confirmRect.top, greaterThanOrEqualTo(40));
      expect(confirmRect.bottom, lessThanOrEqualTo(600 - 260));
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record_account_sheet')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'editing a month-end plan clamps leap day and preserves linked deposits',
    (tester) async {
      final ctrl = await controller(empty: true);
      final plan = await ctrl.createSavingPlan(
        name: '闰年',
        accountId: 'acc_b',
        icon: 'gift',
        targetAmountCent: 100,
        startDate: '2024-01-31',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: SavingPlansScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('闰年'));
      await tap(tester, find.byKey(const Key('plan_form_start_input')));
      final month =
          tester
                  .widget<ListWheelScrollView>(
                    find.byType(ListWheelScrollView).at(1),
                  )
                  .controller!
              as FixedExtentScrollController;
      month.jumpToItem(1);
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('wheel_date_confirm_btn')));
      expect(find.text('2024年2月29日'), findsOneWidget);
      await tap(tester, find.byKey(const Key('plan_form_save_btn')));
      expect(ctrl.savingPlans.single.startDate, '2024-02-29');
      await ctrl.createPersonalTransferOffline(
        amountCent: 101,
        fromAccountId: 'acc_a',
        toAccountId: 'acc_b',
        savingPlanId: plan.id,
        bizDate: '2026-12-27',
      );
      await tester.pumpAndSettle();
      expect(find.text('已达标'), findsOneWidget);
      await tap(tester, find.text('闰年'));
      await tap(tester, find.text('删除计划'));
      await tap(tester, find.text('确定'));
      expect(find.textContaining('仅支持归档'), findsOneWidget);
      expect(ctrl.savingPlans.single.id, plan.id);
    },
  );

  testWidgets(
    'recurring transfer requires ledger and execution day is capped at 28',
    (tester) async {
      final ctrl = await controller(empty: true);
      await expectLater(
        ctrl.saveRecurringTask(
          name: '缺账本转账',
          type: 'transfer',
          amountCent: 1000,
          accountId: 'acc_a',
          toAccountId: 'acc_b',
          ledgerId: null,
          rule: const RecurringRule(
            frequency: 'monthly',
            dayOfWeek: null,
            dayOfMonth: 10,
            monthOfYear: null,
            dayOfYearMonth: null,
          ),
          startDate: '2026-12-27',
        ),
        throwsA(isA<AccountStorageException>()),
      );
      await expectLater(
        ctrl.saveRecurringTask(
          name: '超期月度',
          type: 'expense',
          amountCent: 1000,
          accountId: 'acc_a',
          ledgerId: 'l_main',
          categoryId: 'cat_food',
          rule: const RecurringRule(
            frequency: 'monthly',
            dayOfWeek: null,
            dayOfMonth: 29,
            monthOfYear: null,
            dayOfYearMonth: null,
          ),
          startDate: '2026-12-27',
        ),
        throwsA(isA<AccountStorageException>()),
      );
      await expectLater(
        ctrl.saveRecurringTask(
          name: '超期年度',
          type: 'expense',
          amountCent: 1000,
          accountId: 'acc_a',
          ledgerId: 'l_main',
          categoryId: 'cat_food',
          rule: const RecurringRule(
            frequency: 'yearly',
            dayOfWeek: null,
            dayOfMonth: null,
            monthOfYear: 2,
            dayOfYearMonth: 29,
          ),
          startDate: '2026-12-27',
        ),
        throwsA(isA<AccountStorageException>()),
      );
      expect(ctrl.recurringTasks, isEmpty);
    },
  );

  testWidgets('empty plans and tasks provide creation entries', (tester) async {
    final ctrl = await controller(empty: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: CashewTheme.light(),
        home: SavingPlansScreen(controller: ctrl),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('还没有进行中的存钱计划'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        theme: CashewTheme.light(),
        home: RecurringTasksScreen(controller: ctrl),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('还没有周期记账任务'), findsOneWidget);
    expect(find.text('+ 新建周期任务'), findsNothing);
    expect(find.text('到期日北京时间 00:00 自动记账'), findsNothing);
    expect(find.text('暂停期间不会记账，重新启用后从下一有效日期继续。'), findsNothing);
    final createBtn = tester.widget<CashewHeaderIconButton>(
      find.byKey(const Key('recurring_create_btn')),
    );
    expect(createBtn.backgroundColor, CashewColors.light.surfaceCard);
    expect(
      find.descendant(
        of: find.byKey(const Key('recurring_create_btn')),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('recurring_create_btn')));
    await tester.pumpAndSettle();
    expect(find.text('新建周期任务'), findsOneWidget);
    expect(find.text('到期日北京时间 00:00 自动记账'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
