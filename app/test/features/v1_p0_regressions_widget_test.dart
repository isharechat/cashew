import 'dart:convert';

import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/storage/local_preferences_repository.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/accounts/add_asset_flow.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/profile/csv_import_export_screen.dart';
import 'package:cashew_app/features/profile/recurring_tasks_screen.dart';
import 'package:cashew_app/features/shell/cashew_main_shell.dart';
import 'package:cashew_app/features/search/bill_search_screen.dart';
import 'package:cashew_app/features/stats/statistics_screen.dart';
import 'package:cashew_app/features/transactions/bill_detail_sheet.dart';
import 'package:cashew_app/features/transactions/date_picker_sheet.dart';
import 'package:cashew_app/features/transactions/record_transaction_screen.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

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
          email: 'v1@example.com',
          nickname: 'Tester',
          userCreatedAt: now,
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'at-token',
          refreshToken: 'rt-token',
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

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _pasteCsv(WidgetTester tester, String csv, {int rows = 1}) async {
  await _tapVisible(tester, find.byKey(const Key('csv_tab_import')));
  await _tapVisible(tester, find.byKey(const Key('csv_paste_entry')));
  await tester.enterText(find.byKey(const Key('csv_paste_input')), csv);
  await tester.pumpAndSettle();
  expect(find.text('已识别 $rows 行 · UTF-8'), findsOneWidget);
  await _tapVisible(tester, find.text('使用此文本并开始预检'));
}

void main() {
  group('v1 P0/P1 regressions (atomic shifts, archive, idempotency, CSV, recurring, dates, stats)', () {
    test('shiftOpeningDatesAndSaveTransaction shifts BOTH accounts on dual-account transfer atomically and rolls back on failure', () async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      final accA = ctrl.accounts.firstWhere((a) => a.id == 'acc_a');
      final accB = ctrl.accounts.firstWhere((a) => a.id == 'acc_b');

      // 1. Failure rollback: passing same account for transfer must throw AND leave BOTH opening dates untouched!
      await expectLater(
        ctrl.shiftOpeningDatesAndSaveTransaction(
          accountShifts: [
            AccountOpeningShiftMutation(
              account: accA,
              newOpeningBalanceCent: 12000,
              newOpeningEffectiveDate: '2026-12-01',
            ),
            AccountOpeningShiftMutation(
              account: accB,
              newOpeningBalanceCent: 3000,
              newOpeningEffectiveDate: '2026-12-01',
            ),
          ],
          type: 'transfer',
          amountCent: 2000,
          accountId: 'acc_a',
          toAccountId: 'acc_a', // triggers SAME_ACCOUNT_TRANSFER_FORBIDDEN
          bizDate: '2026-12-01',
        ),
        throwsA(anything),
      );
      final accAAfterFail = await (db.select(
        db.localAccounts,
      )..where((t) => t.id.equals('acc_a'))).getSingle();
      final accBAfterFail = await (db.select(
        db.localAccounts,
      )..where((t) => t.id.equals('acc_b'))).getSingle();
      expect(accAAfterFail.openingEffectiveDate, '2026-12-10');
      expect(accBAfterFail.openingEffectiveDate, '2026-12-12');

      // 2. Success: shifts BOTH acc_a and acc_b opening dates AND saves transfer in one atomic tx
      await ctrl.shiftOpeningDatesAndSaveTransaction(
        accountShifts: [
          AccountOpeningShiftMutation(
            account: accA,
            newOpeningBalanceCent: 12000,
            newOpeningEffectiveDate: '2026-12-01',
          ),
          AccountOpeningShiftMutation(
            account: accB,
            newOpeningBalanceCent: 3000,
            newOpeningEffectiveDate: '2026-12-01',
          ),
        ],
        type: 'transfer',
        amountCent: 2000,
        accountId: 'acc_a',
        toAccountId: 'acc_b',
        bizDate: '2026-12-01',
        note: '跨期互转',
      );

      final accAAfterOk = ctrl.accounts.firstWhere((a) => a.id == 'acc_a');
      final accBAfterOk = ctrl.accounts.firstWhere((a) => a.id == 'acc_b');
      expect(accAAfterOk.openingEffectiveDate, '2026-12-01');
      expect(accAAfterOk.openingBalanceCent, 12000);
      expect(accBAfterOk.openingEffectiveDate, '2026-12-01');
      expect(accBAfterOk.openingBalanceCent, 3000);
      // Real balances preserved: acc_a = 120 - 20 = 100; acc_b = 30 + 20 = 50
      expect(ctrl.netWorthOverview.balanceCentByAccountId['acc_a'], 10000);
      expect(ctrl.netWorthOverview.balanceCentByAccountId['acc_b'], 5000);
    });

    test('archiveAccountWithBoundPlans writes ONE atomic account:archive outbox mutation with archive_bound_saving_plans=true', () async {
      final (:db, :ctrl) = await _seedController();
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      final plan = await ctrl.createSavingPlan(
        name: '买电脑',
        icon: 'laptop',
        targetAmountCent: 1000000,
        accountId: 'acc_a',
        startDate: '2026-12-01',
      );
      // Clear initial create outbox to observe ONLY archive mutations
      await db.delete(db.outboxMutations).go();

      await ctrl.archiveAccountWithBoundPlans(
        accountId: 'acc_a',
        archiveBoundPlans: true,
      );

      final muts = await db.select(db.outboxMutations).get();
      expect(muts, hasLength(1));
      expect(muts.first.entityType, 'account');
      expect(muts.first.operation, 'archive');
      final payload =
          jsonDecode(muts.first.payloadJson) as Map<String, dynamic>;
      expect(payload['archive_bound_saving_plans'], isTrue);

      final localPlan = await (db.select(
        db.localSavingPlans,
      )..where((t) => t.id.equals(plan.id))).getSingle();
      expect(localPlan.status, 'archived');
    });

    test('clearLedgerTransactions reuses exact command_id after uncertain 503 failure and reports serverCommitted vs syncFailed', () async {
      final sentCommandIds = <String>[];
      var clearAttempts = 0;

      final mockHttp = MockClient((req) async {
        if (req.url.path.endsWith('/clear-transactions/preview')) {
          return http.Response(
            jsonEncode({
              'can_execute': true,
              'transaction_count': 3,
              'detached_transfer_count': 0,
              'membership_epoch': '1',
              'expected_ledger_version': '5',
              'content_epoch': '1',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.endsWith('/clear-transactions')) {
          clearAttempts++;
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          sentCommandIds.add(body['command_id'].toString());
          if (clearAttempts == 1) {
            // Simulate lost receipt / uncertain 503 network error
            return http.Response(
              jsonEncode({
                'error_code': 'SERVICE_UNAVAILABLE',
                'message': 'Upstream timeout',
              }),
              503,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'cleared_transaction_count': 3}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        // Make subsequent syncNow() fail with 503 so we verify serverCommitted=true, localSynced=false
        return http.Response(
          jsonEncode({
            'error_code': 'SERVICE_UNAVAILABLE',
            'message': 'Sync offline',
          }),
          503,
          headers: {'content-type': 'application/json'},
        );
      });

      final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      // Attempt 1 fails with uncertain 503 -> pending command MUST be preserved
      await expectLater(
        ctrl.clearLedgerTransactions('l_main'),
        throwsA(anything),
      );
      final preserved = ctrl.pendingClearCommand('l_main');
      expect(preserved, isNotNull);
      expect(sentCommandIds, hasLength(1));
      expect(preserved!.commandId, sentCommandIds.first);

      // Attempt 2 retries -> MUST reuse exact same command_id!
      final outcome = await ctrl.clearLedgerTransactions('l_main');
      expect(sentCommandIds, hasLength(2));
      expect(sentCommandIds[1], sentCommandIds[0]);
      expect(outcome.serverCommitted, isTrue);
      expect(outcome.localSynced, isFalse);
      expect(outcome.count, 3);
      expect(ctrl.pendingClearCommand('l_main'), isNull);
    });

    testWidgets(
      'CsvImportExportScreen calls online precheckCsv, shows opening warnings & unkeyed checkbox, and invalidates on edits or mode switch',
      (tester) async {
        final precheckUris = <String>[];
        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/csv/precheck')) {
            precheckUris.add(req.url.path);
            return http.Response(
              jsonEncode({
                'preview_id': 'preview-test',
                'can_import': true,
                'total_data_rows': 1,
                'insert_count': 1,
                'skip_duplicate_count': 0,
                'error_count': 0,
                'requires_unkeyed_confirmation': true,
                'unkeyed_row_count': 1,
                'opening_date_warnings': [
                  {
                    'account_id': 'acc_a',
                    'account_name': '招行储蓄卡',
                    'current_opening_effective_date': '2026-12-10',
                    'earliest_import_biz_date': '2026-12-01',
                    'current_opening_balance_cent': 10000,
                    'affected_line_numbers': [2],
                    'balance_before_shift_cent': '10000',
                    'balance_if_keep_opening_cent': '8000',
                    'suggested_opening_balance_cent': '12000',
                    'csv_rows_delta_cent': '-2000',
                  },
                ],
                'errors': <Object>[],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        });

        final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: CsvImportExportScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        const sampleCsv =
            'amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n'
            '20.00,2026-12-01,10:00,支出,招行储蓄卡,,,,餐饮,,,"跨行备注\r\n第二行",manual,';
        await _pasteCsv(tester, sampleCsv);

        expect(precheckUris, ['/api/v1/ledgers/l_main/csv/precheck']);
        expect(find.textContaining('可导入 1 行'), findsOneWidget);
        expect(find.textContaining('涉及第 2 行'), findsOneWidget);
        expect(find.textContaining('→ 2026-12-01'), findsOneWidget);
        expect(
          find.byKey(const Key('csv_opening_warnings_box')),
          findsOneWidget,
        );
        // §5.3: the before/after balance comparison MUST be shown.
        expect(find.textContaining('当前余额：¥100.00'), findsOneWidget);
        expect(find.textContaining('建议期初：¥120.00'), findsOneWidget);
        expect(find.textContaining('仅前移生效日后余额：¥80.00'), findsOneWidget);
        expect(
          find.byKey(const Key('csv_unkeyed_confirm_checkbox')),
          findsOneWidget,
        );

        // Switching mode to personalTransfersOnly MUST invalidate preflight immediately
        await tester.tap(find.byKey(const Key('csv_mode_personal')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('csv_opening_warnings_box')), findsNothing);
        expect(
          find.byKey(const Key('csv_unkeyed_confirm_checkbox')),
          findsNothing,
        );

        // Running precheck in personalTransfersOnly mode hits personal transfer endpoint!
        await _tapVisible(tester, find.byKey(const Key('csv_preflight_btn')));
        expect(precheckUris.last, '/api/v1/personal/transfers/csv/precheck');
      },
    );

    testWidgets(
      'CsvImportExportScreen exports from the authoritative server endpoint and labels the offline fallback',
      (tester) async {
        final exportUris = <String>[];
        var exportCalls = 0;
        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/csv/export')) {
            exportUris.add(req.url.path);
            exportCalls++;
            return http.Response.bytes(
              utf8.encode(
                'amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n'
                '20.00,2026-12-01,10:00,支出,招行储蓄卡,,,,餐饮,,,服务端导出,manual,server-key-1\n',
              ),
              200,
              headers: {'content-type': 'text/csv; charset=utf-8'},
            );
          }
          return http.Response('{}', 200);
        });

        final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: CsvImportExportScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('csv_export_btn')));
        await tester.pumpAndSettle();

        // The authoritative server export MUST be used.
        expect(exportUris, ['/api/v1/ledgers/l_main/csv/export']);
        expect(exportCalls, 1);
        expect(find.byKey(const Key('csv_export_preview')), findsOneWidget);
        expect(find.textContaining('服务端导出'), findsOneWidget);
        // No offline warning for an authoritative export.
        expect(
          find.byKey(const Key('csv_export_offline_warning')),
          findsNothing,
        );

        // A server refusal must never expose a cached copy of a revoked ledger.
        final failing = MockClient((req) async {
          if (req.url.path.endsWith('/csv/export')) {
            return http.Response(
              jsonEncode({
                'error_code': 'VALIDATION_FAILED',
                'message': '导出失败',
              }),
              403,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        });
        final seeded = await _seedController(httpClient: failing);
        final ctrl2 = seeded.ctrl;
        final db2 = seeded.db;
        addTearDown(() async {
          ctrl2.dispose();
          await db2.close();
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: CsvImportExportScreen(controller: ctrl2),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('csv_export_btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('csv_export_offline_warning')),
          findsNothing,
        );
        expect(find.byKey(const Key('csv_export_preview')), findsNothing);
        expect(find.textContaining('导出失败'), findsOneWidget);
      },
    );

    testWidgets('网络不可达时明确标注离线 CSV 快照', (tester) async {
      final (:db, :ctrl) = await _seedController(
        httpClient: MockClient((_) async {
          throw http.ClientException('offline');
        }),
      );
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: CsvImportExportScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('csv_export_btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('csv_export_offline_warning')),
        findsOneWidget,
      );
    });

    testWidgets('RecurringTasksScreen validates and saves endDate input', (
      tester,
    ) async {
      final (:db, :ctrl) = await _seedController();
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

      await tester.enterText(
        find.byKey(const Key('recurring_name_input')),
        '年度会员',
      );
      await tester.tap(find.byKey(const Key('recurring_amount_input')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('recurring_amount_keypad_sheet')),
        findsOneWidget,
      );
      for (final digit in ['1', '9', '8']) {
        await tester.tap(find.byKey(Key('keypad_key_$digit')));
        await tester.pump();
      }
      await tester.tap(
        find.byKey(const Key('recurring_amount_keypad_confirm_btn')),
      );
      await tester.pumpAndSettle();
      expect(find.text('¥198.00'), findsOneWidget);
      Future<void> setYear(String field, int year) async {
        final row = find.byKey(Key(field));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        final wheel = tester.widget<ListWheelScrollView>(
          find.byType(ListWheelScrollView).first,
        );
        (wheel.controller! as FixedExtentScrollController).jumpToItem(
          year - 1900,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('wheel_date_confirm_btn')));
        await tester.pumpAndSettle();
      }

      await setYear('recurring_start_input', 2026);
      await setYear('recurring_end_input', 2025);
      expect(find.text('截止日期不能早于开始日期'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await setYear('recurring_end_input', 2028);
      await tester.ensureVisible(find.byKey(const Key('recurring_save_btn')));
      await tester.tap(find.byKey(const Key('recurring_save_btn')));
      await tester.pumpAndSettle();

      expect(ctrl.recurringTasks, hasLength(1));
      expect(
        ctrl.recurringTasks.first.endDate,
        '2028${ctrl.recurringTasks.first.startDate.substring(4)}',
      );
    });

    testWidgets(
      'DatePickerSheet & BillSearchScreen wheel preserve historical 1995 dates without clamping to 2000',
      (tester) async {
        BillDateSelection? pickedYear;
        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    pickedYear = await BillDatePickerSheet.show(
                      ctx,
                      initialMode: BillViewMode.year,
                      initialYear: 1995,
                      initialMonth: 6,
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

        expect(find.byKey(const Key('date_year_tile_1995')), findsOneWidget);
        await tester.tap(find.byKey(const Key('date_year_tile_1995')));
        await tester.pumpAndSettle();
        expect(pickedYear?.year, 1995);

        // Also test BillSearchScreen mounts cleanly with personal-only init
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: BillSearchScreen(
              controller: ctrl,
              initialIncludePersonal: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('个人记录'), findsOneWidget);
      },
    );

    testWidgets(
      'StatisticsScreen renders signed negative trend bars below real zero axis',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844) * 2;
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        // Create an expense larger than income -> negative balance in 结余 mode!
        await ctrl.createLedgerTransactionOffline(
          type: 'expense',
          amountCent: 50000,
          accountId: 'acc_a',
          categoryId: 'cat_food',
          bizDate: '2026-12-15',
          note: '大额餐饮',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: StatisticsScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        await tester.drag(find.byType(ListView), const Offset(0, -350));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('stats_trend_balance')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('stats_trend_zero_axis')), findsOneWidget);
        // Negative axis label should appear
        expect(find.text('-500'), findsOneWidget);
      },
    );

    testWidgets(
      'CSV precheck invalidates on text edit and ledger switch, retains command_id on retry, and rejects session swap',
      (tester) async {
        final importedCommandIds = <String>[];
        final importedPreviewIds = <String>[];
        var importAttempt = 0;
        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/csv/precheck')) {
            return http.Response(
              jsonEncode({
                'preview_id': 'prev-${req.url.path}',
                'can_import': true,
                'total_data_rows': 1,
                'insert_count': 1,
                'skip_duplicate_count': 0,
                'error_count': 0,
                'requires_unkeyed_confirmation': false,
                'unkeyed_row_count': 0,
                'opening_date_warnings': <Object>[],
                'errors': <Object>[],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (req.url.path.endsWith('/csv/import')) {
            importAttempt++;
            final body = req.body;
            final cmdMatch = RegExp(r'name="command_id"\r?\n\r?\n([^\r\n]+)')
                .firstMatch(body);
            final prevMatch = RegExp(r'name="preview_id"\r?\n\r?\n([^\r\n]+)')
                .firstMatch(body);
            if (cmdMatch != null) importedCommandIds.add(cmdMatch.group(1)!);
            if (prevMatch != null) importedPreviewIds.add(prevMatch.group(1)!);
            if (importAttempt == 1) {
              return http.Response(
                jsonEncode({
                  'error_code': 'INTERNAL_ERROR',
                  'message': 'transient 503',
                }),
                503,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({
                'command_id': importedCommandIds.last,
                'idempotent_replay': true,
                'inserted_count': 1,
                'skipped_duplicate_count': 0,
                'assigned_seq_start': '10',
                'assigned_seq_end': '10',
                'new_ledger_version': '2',
                'account_balance_versions': <String, String>{},
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        });

        final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: CsvImportExportScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        const csv1 =
            'amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n'
            '20.00,2026-12-15,10:00,支出,招行储蓄卡,,,,餐饮,,,测试,manual,k1';
        await _pasteCsv(tester, csv1);
        expect(find.textContaining('服务端预检通过'), findsOneWidget);
        expect(find.byKey(const Key('csv_commit_btn')), findsOneWidget);

        // Replacing the draft must discard the previous approval.
        await _tapVisible(tester, find.text('重新选择'));
        expect(find.byKey(const Key('csv_commit_btn')), findsNothing);
        await _pasteCsv(tester, '$csv1\n');
        expect(find.textContaining('服务端预检通过'), findsOneWidget);
        await _tapVisible(tester, find.text('日常账本').first);
        await _tapVisible(tester, find.text('目标账本').last);
        expect(find.byKey(const Key('csv_commit_btn')), findsNothing);
        expect(find.byKey(const Key('csv_preflight_btn')), findsOneWidget);
        expect(importedCommandIds, isEmpty);

        // Controller-level retry must reuse exact same command_id + preview_id,
        // and reject a stale precheck after session reload (re-login).
        final pre = await ctrl.precheckCsvOnline(
          csvText: csv1,
          targetLedgerId: 'l_main',
        );
        await expectLater(
          ctrl.commitCsvImport(
            serverPrecheck: pre,
            targetLedgerId: 'l_main',
            rawCsvText: csv1,
          ),
          throwsA(anything),
        );
        final outcome = await ctrl.commitCsvImport(
          serverPrecheck: pre,
          targetLedgerId: 'l_main',
          rawCsvText: csv1,
        );
        expect(outcome.serverCommitted, isTrue);
        expect(importedCommandIds, hasLength(2));
        expect(importedCommandIds[1], importedCommandIds[0]);
        expect(
          importedPreviewIds.last,
          'prev-/api/v1/ledgers/l_main/csv/precheck',
        );

        // Re-initializing creates a fresh ServerSession object (simulating re-login):
        // presenting the old precheck must be rejected!
        await ctrl.initialize();
        await expectLater(
          ctrl.commitCsvImport(
            serverPrecheck: pre,
            targetLedgerId: 'l_main',
            rawCsvText: csv1,
          ),
          throwsA(anything),
        );
      },
    );

    testWidgets(
      'Keyboard insets at 360x800 and 1.3x text scale keep search filter, refund sheet, and record note reachable with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800) * 2;
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });
        final expenseTx = await ctrl.createLedgerTransactionOffline(
          type: 'expense',
          amountCent: 5000,
          accountId: 'acc_a',
          categoryId: 'cat_food',
          bizDate: '2026-12-15',
          note: '窄屏测试支出',
        );

        const keyboardData = MediaQueryData(
          size: Size(360, 800),
          devicePixelRatio: 2.0,
          textScaler: TextScaler.linear(1.3),
          viewInsets: EdgeInsets.only(bottom: 300),
          padding: EdgeInsets.only(top: 44, bottom: 34),
        );

        // 1. Search filter overlay scrolls cleanly to confirm button under keyboard
        await tester.pumpWidget(
          MediaQuery(
            data: keyboardData,
            child: MaterialApp(
              theme: CashewTheme.light(),
              home: BillSearchScreen(controller: ctrl),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('search_tab_filter')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final filterConfirm = find.byKey(
          const Key('search_filter_confirm_btn'),
        );
        await tester.ensureVisible(filterConfirm);
        await tester.tap(filterConfirm);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 2. Refund entry sheet scrolls cleanly to submit button under keyboard
        await tester.pumpWidget(
          MediaQuery(
            data: keyboardData,
            child: MaterialApp(
              theme: CashewTheme.light(),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () => BillDetailSheet.show(
                      ctx,
                      controller: ctrl,
                      transaction: expenseTx,
                    ),
                    child: const Text('open_detail'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open_detail'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('bill_detail_refund_btn')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final refundSubmit = find.byKey(const Key('refund_submit_btn'));
        await tester.ensureVisible(refundSubmit);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 3. Record screen with keyboard open hides fixed calculator keypad and keeps note+save reachable
        await tester.pumpWidget(
          MediaQuery(
            data: keyboardData,
            child: MaterialApp(
              theme: CashewTheme.light(),
              home: RecordTransactionScreen(controller: ctrl),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('record_note_input')), findsOneWidget);
        expect(
          find.byKey(const Key('record_keyboard_save_btn')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'BillDatePickerSheet maintains identical height across 按月 / 按年 / 全部 across screen sizes',
      (tester) async {
        for (final size in const [
          Size(360, 800),
          Size(390, 844),
          Size(430, 932),
        ]) {
          tester.view.physicalSize = size * 2;
          tester.view.devicePixelRatio = 2.0;

          await tester.pumpWidget(
            MaterialApp(
              theme: CashewTheme.light(),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () {
                      BillDatePickerSheet.show(
                        ctx,
                        initialMode: BillViewMode.all,
                        initialYear: 2026,
                        initialMonth: 12,
                      );
                    },
                    child: const Text('open_date_picker'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open_date_picker'));
          await tester.pumpAndSettle();

          final sheetFinder = find.byKey(const Key('bill_date_picker_sheet'));
          final bodyCardFinder = find.byKey(const Key('date_picker_body_card'));

          final allSheetH = tester.getSize(sheetFinder).height;
          final allBodyH = tester.getSize(bodyCardFinder).height;
          expect(tester.takeException(), isNull);

          await tester.tap(find.byKey(const Key('date_mode_month')));
          await tester.pumpAndSettle();
          final monthSheetH = tester.getSize(sheetFinder).height;
          final monthBodyH = tester.getSize(bodyCardFinder).height;
          expect(monthSheetH, allSheetH);
          expect(monthBodyH, allBodyH);
          expect(tester.takeException(), isNull);

          // Change year in month mode, then switch to year mode
          await tester.tap(find.byKey(const Key('date_month_year_2025')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('date_mode_year')));
          await tester.pumpAndSettle();
          final yearSheetH = tester.getSize(sheetFinder).height;
          final yearBodyH = tester.getSize(bodyCardFinder).height;
          expect(yearSheetH, allSheetH);
          expect(yearBodyH, allBodyH);
          expect(find.byKey(const Key('date_year_tile_2025')), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.tap(find.byKey(const Key('date_mode_all')));
          await tester.pumpAndSettle();
          expect(tester.getSize(sheetFinder).height, allSheetH);
          expect(tester.takeException(), isNull);

          await tester.tap(find.byKey(const Key('date_picker_close')));
          await tester.pumpAndSettle();
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'AddAssetSelectTypeSheet displays only the 4 fund types and 7 credit types',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844) * 2;
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => AddAssetSelectTypeSheet.show(ctx),
                  child: const Text('open_asset_types'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open_asset_types'));
        await tester.pumpAndSettle();

        for (final label in const [
          '资金账户',
          '现金',
          '微信',
          '支付宝',
          '银行卡',
          '信用卡账户',
          '信用卡',
          '花呗',
          '借呗',
          '京东白条',
          '美团月付',
          '抖音月付',
          '微信分付',
        ]) {
          expect(find.text(label), findsOneWidget);
        }

        for (final removed in const [
          '添加分期',
          '充值账户',
          '微信零钱通',
          '余额宝',
          '余利宝',
          '小荷包',
          '云闪付',
          'QQ钱包',
          '京东金融',
          '数字人民币',
          '华为钱包',
          '多多钱包',
          'Paypal',
          '其它',
          '其它信用卡',
          '公交卡',
          '饭卡',
          '话费',
          '会员卡',
          '其它充值',
        ]) {
          expect(find.text(removed), findsNothing);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AddEditAccountScreen credit card form matches Figma 22A/22B/22C without currency option',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844) * 2;
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('create_credit_app'),
            theme: CashewTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AddEditAccountScreen(
                          controller: ctrl,
                          accountGroup: 'credit',
                          subType: 'credit_card',
                          initialIconKey: 'bank_boc',
                        ),
                      ),
                    );
                  },
                  child: const Text('open_create_credit'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open_create_credit'));
        await tester.pumpAndSettle();

        // Structure & zero currency row
        expect(find.text('添加资产-信用卡'), findsOneWidget);
        expect(find.text('总额度'), findsOneWidget);
        expect(find.text('未设置'), findsOneWidget);
        expect(find.text('当前余额'), findsOneWidget);
        expect(find.text('欠款'), findsOneWidget);
        expect(find.text('溢缴'), findsOneWidget);
        expect(find.text('出账日'), findsOneWidget);
        expect(find.text('还款日'), findsOneWidget);
        expect(find.text('出账日账单算在上一期'), findsOneWidget);
        expect(find.text('是否计入总资产'), findsOneWidget);
        expect(find.text('币种'), findsNothing);
        expect(find.text('CNY'), findsNothing);

        // Help dialog explains statement day inclusion
        await tester.tap(find.byKey(const Key('statement_inclusion_help_btn')));
        await tester.pumpAndSettle();
        expect(find.text('出账日账单归属说明'), findsOneWidget);
        await tester.tap(find.byKey(const Key('statement_inclusion_help_ok')));
        await tester.pumpAndSettle();

        // Enter name & opening debt (default mode is 欠款, enter positive amount via custom keypad)
        await tester.enterText(
          find.byKey(const Key('account_form_name_input')),
          '中行长城卡',
        );
        await tester.tap(find.byKey(const Key('account_form_balance_input')));
        await tester.pumpAndSettle();
        for (final ch in '1250.50'.split('')) {
          await tester.tap(find.byKey(Key('keypad_key_$ch')));
        }
        await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
        await tester.pumpAndSettle();

        // Set 总额度 via bottom sheet
        await tester.tap(find.byKey(const Key('credit_limit_row')));
        await tester.pumpAndSettle();
        expect(find.text('设置总额度'), findsOneWidget);
        await tester.tap(find.byKey(const Key('credit_limit_input')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('credit_limit_keypad_sheet')),
          findsOneWidget,
        );
        for (final digit in ['3', '0', '0', '0', '0']) {
          await tester.tap(find.byKey(Key('keypad_key_$digit')));
          await tester.pump();
        }
        await tester.tap(
          find.byKey(const Key('credit_limit_keypad_confirm_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('30,000.00'), findsOneWidget);
        await tester.tap(find.byKey(const Key('credit_limit_confirm_button')));
        await tester.pumpAndSettle();
        expect(find.text('30,000.00'), findsOneWidget);

        // Select 出账日 = 5 via 1-31 grid
        await tester.tap(find.byKey(const Key('credit_statement_day_row')));
        await tester.pumpAndSettle();
        expect(find.text('选择出账日期'), findsOneWidget);
        expect(find.byKey(const Key('statement_day_cell_1')), findsOneWidget);
        expect(find.byKey(const Key('statement_day_cell_31')), findsOneWidget);
        await tester.tap(find.byKey(const Key('statement_day_cell_5')));
        await tester.pumpAndSettle();
        expect(find.text('每月5日'), findsOneWidget);

        // Saving with only 出账日 rejects until 还款日 is also configured
        await tester.tap(find.byKey(const Key('account_form_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('请同时设置还款日'), findsOneWidget);

        // Open 还款日 picker: verify identical height across 固定还款日 (1-31) vs 出账日后N天 (1-28)
        await tester.tap(find.byKey(const Key('credit_due_day_row')));
        await tester.pumpAndSettle();
        expect(find.text('请设置还款日期'), findsOneWidget);
        final fixedHeight = tester
            .getSize(find.byKey(const Key('credit_due_day_sheet')))
            .height;
        expect(find.byKey(const Key('due_day_cell_31')), findsOneWidget);

        await tester.tap(find.byKey(const Key('due_rule_tab_days_after')));
        await tester.pumpAndSettle();
        final afterHeight = tester
            .getSize(find.byKey(const Key('credit_due_day_sheet')))
            .height;
        expect(afterHeight, fixedHeight);
        expect(find.byKey(const Key('due_day_cell_28')), findsOneWidget);
        expect(find.byKey(const Key('due_day_cell_29')), findsNothing);

        await tester.tap(find.byKey(const Key('due_day_cell_18')));
        await tester.pumpAndSettle();
        expect(find.text('出账日后18天'), findsOneWidget);

        // Toggle 出账日账单算在上一期 ON -> 'previous_cycle'
        await tester.tap(
          find.byKey(const Key('credit_statement_inclusion_switch')),
        );
        await tester.pumpAndSettle();

        // Save new credit card
        await tester.tap(find.byKey(const Key('account_form_save_button')));
        await tester.pumpAndSettle();

        final created = ctrl.accounts.singleWhere((a) => a.name == '中行长城卡');
        expect(created.accountGroup, 'credit');
        expect(created.subType, 'credit_card');
        expect(created.iconKey, 'bank_boc');
        expect(created.openingBalanceCent, -125050);
        expect(created.creditLimitCent, 3000000);
        expect(created.statementDay, 5);
        expect(created.dueDayRuleType, 'days_after_statement');
        expect(created.dueDayRuleValue, 18);
        expect(created.statementDayInclusion, 'previous_cycle');
        expect(created.includeInNetWorth, isTrue);

        // Re-open in Edit mode: pre-fills all values and updates atomically
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('edit_credit_app'),
            theme: CashewTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AddEditAccountScreen(
                          controller: ctrl,
                          accountGroup: created.accountGroup,
                          subType: created.subType,
                          initialIconKey: created.iconKey,
                          existing: created,
                        ),
                      ),
                    );
                  },
                  child: const Text('open_edit_credit'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open_edit_credit'));
        await tester.pumpAndSettle();
        expect(find.text('编辑资产-信用卡'), findsOneWidget);
        expect(find.text('30,000.00'), findsOneWidget);
        expect(find.text('每月5日'), findsOneWidget);
        expect(find.text('出账日后18天'), findsOneWidget);

        // Switch due day to 固定还款日 23日 & toggle inclusion OFF -> 'next_cycle'
        await tester.tap(find.byKey(const Key('credit_due_day_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('due_rule_tab_fixed_day')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('due_day_cell_23')));
        await tester.pumpAndSettle();
        expect(find.text('每月23日'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('credit_statement_inclusion_switch')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account_form_save_button')));
        await tester.pumpAndSettle();

        final updated = ctrl.accounts.singleWhere((a) => a.id == created.id);
        expect(updated.statementDay, 5);
        expect(updated.dueDayRuleType, 'fixed_day');
        expect(updated.dueDayRuleValue, 23);
        expect(updated.statementDayInclusion, 'next_cycle');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CSV redesign exposes segmented import entry and file actions',
      (tester) async {
        final (:db, :ctrl) = await _seedController();
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: CsvImportExportScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('csv_tab_export')), findsOneWidget);
        expect(find.byKey(const Key('csv_tab_import')), findsOneWidget);
        await tester.tap(find.byKey(const Key('csv_tab_import')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('csv_file_picker')), findsOneWidget);
        expect(find.byKey(const Key('csv_paste_entry')), findsOneWidget);
        expect(find.text('开始联网预检'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('CSV redesign shows a precheck summary before confirmation', (
      tester,
    ) async {
      final mockHttp = MockClient((req) async {
        if (req.url.path.endsWith('/csv/precheck')) {
          return http.Response(
            jsonEncode({
              'preview_id': 'redesign-preview',
              'can_import': true,
              'total_data_rows': 2,
              'insert_count': 2,
              'skip_duplicate_count': 0,
              'error_count': 0,
              'requires_unkeyed_confirmation': false,
              'unkeyed_row_count': 0,
              'opening_date_warnings': <Object>[],
              'errors': <Object>[],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      });
      final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
      addTearDown(() async {
        ctrl.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: CsvImportExportScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      const csv =
          'amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n'
          '20.00,2026-12-15,10:00,支出,招行储蓄卡,,,,餐饮,,,测试,manual,k1\n'
          '30.00,2026-12-16,10:00,支出,招行储蓄卡,,,,餐饮,,,测试,manual,k2';
      await _pasteCsv(tester, csv, rows: 2);

      expect(
        find.byKey(const Key('csv_precheck_summary_card')),
        findsOneWidget,
      );
      expect(find.text('总行数'), findsOneWidget);
      expect(find.text('确认导入 2 笔'), findsOneWidget);
      expect(find.byKey(const Key('csv_commit_btn')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'main shell pull-to-refresh pushes local Outbox and pulls server snapshot',
      (tester) async {
        const serverInstanceId = '11111111-1111-4111-8111-111111111111';
        const serverUserId = '22222222-2222-4222-8222-222222222222';
        const remoteAccountId = 'acc_remote';
        final pushedMutations = <Map<String, dynamic>>[];
        var roundCalls = 0;
        var pullUserCalls = 0;
        var pullLedgerCalls = 0;
        var ledgerSeq = 0;

        http.Response jsonResp(Object body, [int status = 200]) =>
            http.Response(
              jsonEncode(body),
              status,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
              },
            );

        final mockHttp = MockClient((req) async {
          final path = req.url.path;
          final body = req.body.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(req.body) as Map<String, dynamic>;
          if (path == '/api/v1/sync/handshake') {
            return jsonResp({
              'instance_id': serverInstanceId,
              'protocol_version': 1,
              'minimum_client_version': '1.0.0',
              'sync_epoch': '1',
              'auth_epoch': '1',
              'server_time': '2026-12-27T10:00:00+08:00',
              'sync_epoch_changed': false,
              'user_latest_seq': '1',
              'ledgers': [
                {
                  'ledger_id': 'l_main',
                  'name': '日常账本',
                  'role': 'owner',
                  'membership_epoch': '1',
                  'content_epoch': '1',
                  'ledger_version': '1',
                  'hidden_at': null,
                  'latest_seq': '0',
                },
                {
                  'ledger_id': 'l_target',
                  'name': '目标账本',
                  'role': 'owner',
                  'membership_epoch': '1',
                  'content_epoch': '1',
                  'ledger_version': '1',
                  'hidden_at': null,
                  'latest_seq': '0',
                },
              ],
              'revoked_ledger_ids': <String>[],
            });
          }
          if (path == '/api/v1/sync/push') {
            final mutations = body['mutations'] as List<dynamic>;
            for (final raw in mutations) {
              final m = raw as Map<String, dynamic>;
              pushedMutations.add(m);
              ledgerSeq = 3;
            }
            return jsonResp({
              'instance_id': serverInstanceId,
              'sync_epoch': '1',
              'results': [
                for (final raw in mutations)
                  {
                    'mutation_id': (raw as Map<String, dynamic>)['mutation_id'],
                    'entity_type': raw['entity_type'],
                    'entity_id': raw['entity_id'],
                    'status': 'accepted',
                    'assigned_seq': '$ledgerSeq',
                    'account_balance_versions': {'acc_a': '2', 'acc_b': '1'},
                    'error_code': null,
                    'error_message': null,
                    'retryable': false,
                    'server_record': null,
                  },
              ],
            });
          }
          if (path == '/api/v1/sync/rounds') {
            roundCalls++;
            return jsonResp({
              'sync_round_id': 'round-pull-test',
              'instance_id': serverInstanceId,
              'sync_epoch': '1',
              'user_high_watermark': '1',
              'ledgers': [
                {
                  'ledger_id': 'l_main',
                  'membership_epoch': '1',
                  'content_epoch': '1',
                  'ledger_version': '1',
                  'high_watermark': '$ledgerSeq',
                },
                {
                  'ledger_id': 'l_target',
                  'membership_epoch': '1',
                  'content_epoch': '1',
                  'ledger_version': '1',
                  'high_watermark': '0',
                },
              ],
              'account_balance_versions': {
                'acc_a': '2',
                'acc_b': '1',
                remoteAccountId: '1',
              },
              'expires_at': '2026-12-27T11:00:00+08:00',
            }, 201);
          }
          if (path == '/api/v1/sync/pull/user') {
            pullUserCalls++;
            return jsonResp({
              'snapshot_id': 'snap-user-pull-test',
              'sync_round_id': 'round-pull-test',
              'scope': 'user',
              'sync_epoch': '1',
              'high_watermark': '1',
              'latest_seq': '1',
              'expires_at': '2026-12-27T11:00:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'account_balance_versions': {
                'acc_a': '2',
                'acc_b': '1',
                remoteAccountId: '1',
              },
              'items': [
                {
                  'entity_type': 'account',
                  'seq': '1',
                  'deleted': false,
                  'record': {
                    'id': remoteAccountId,
                    'user_id': serverUserId,
                    'account_group': 'fund',
                    'sub_type': 'bank_card',
                    'icon_key': 'bank_cmb',
                    'name': '远端新增银行卡',
                    'note': null,
                    'include_in_net_worth': true,
                    'opening_balance_cent': 88800,
                    'opening_effective_date': '2026-12-27',
                    'account_balance_version': '1',
                    'sort': 5,
                    'credit_limit_cent': null,
                    'statement_day': null,
                    'due_day_rule': null,
                    'statement_day_inclusion': null,
                    'debt_baseline_state': null,
                    'baseline_statement_date': null,
                    'opening_billed_debt_cent': null,
                    'archived_at': null,
                    'created_at': '2026-12-27T09:00:00+08:00',
                    'updated_at': '2026-12-27T09:00:00+08:00',
                    'deleted_at': null,
                    'last_seq': '1',
                  },
                },
              ],
            });
          }
          if (path == '/api/v1/sync/pull/ledger') {
            pullLedgerCalls++;
            final lid = body['ledger_id'] as String;
            final highWatermark = lid == 'l_main' ? '$ledgerSeq' : '0';
            return jsonResp({
              'snapshot_id': 'snap-ledger-$lid',
              'sync_round_id': 'round-pull-test',
              'scope': 'ledger',
              'ledger_id': lid,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '1',
              'high_watermark': highWatermark,
              'latest_seq': highWatermark,
              'has_more': false,
              'next_page_token': null,
              'expires_at': '2026-12-27T11:00:00+08:00',
              'items': <Map<String, dynamic>>[],
            });
          }
          return http.Response('{}', 404);
        });

        final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        // Local outbox mutation to push (bidirectional: local -> server).
        await ctrl.createLedgerTransactionOffline(
          type: 'expense',
          amountCent: 1234,
          accountId: 'acc_a',
          categoryId: 'cat_food',
          ledgerId: 'l_main',
          bizDate: '2026-12-27',
          note: '离线待同步',
        );
        expect(ctrl.accounts.any((a) => a.id == remoteAccountId), isFalse);
        expect(await db.select(db.outboxMutations).get(), isNotEmpty);

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: CashewMainShell(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        // A short pull below the trigger ratio must cancel without syncing,
        // while sliding only the scrollable region below the pinned top bar.
        final headerTopBefore = tester.getTopLeft(
          find.byKey(const Key('bill_date_pill')),
        );
        final shortPull = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('main_pull_to_refresh'))),
        );
        await shortPull.moveBy(const Offset(0, 24));
        await tester.pump();
        await shortPull.moveBy(const Offset(0, 76));
        await tester.pump();
        final slidContent = tester.widget<Transform>(
          find.byKey(const Key('pull_refresh_content')),
        );
        expect(slidContent.transform.storage[13], greaterThan(0));
        expect(
          tester.getTopLeft(find.byKey(const Key('bill_date_pill'))),
          headerTopBefore,
        );
        final headerBottom = tester
            .getBottomLeft(find.byKey(const Key('bill_date_pill')))
            .dy;
        final contentTop = tester
            .getTopLeft(find.byKey(const Key('pull_refresh_content')))
            .dy;
        expect(contentTop, greaterThanOrEqualTo(headerBottom));
        expect(find.text('下拉同步'), findsOneWidget);
        await shortPull.up();
        await tester.pumpAndSettle();
        expect(roundCalls, 0);
        expect(pullUserCalls, 0);
        expect(pushedMutations, isEmpty);
        expect(await db.select(db.outboxMutations).get(), isNotEmpty);
        expect(ctrl.accounts.any((a) => a.id == remoteAccountId), isFalse);
        expect(find.byKey(const Key('pull_refresh_indicator')), findsNothing);

        // Pull past the required ratio to refresh (Outbox push + snapshot pull).
        await tester.fling(
          find.byKey(const Key('main_pull_to_refresh')),
          const Offset(0, 400),
          1000,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(ctrl.lastSyncResult?.succeeded, isTrue);
        expect(roundCalls, greaterThanOrEqualTo(1));
        expect(pullUserCalls, greaterThanOrEqualTo(1));
        expect(pullLedgerCalls, greaterThanOrEqualTo(2));
        expect(
          pushedMutations.any(
            (m) =>
                m['entity_type'] == 'transaction' &&
                m['operation'] == 'create' &&
                (m['payload'] as Map<String, dynamic>)['amount_cent'] == 1234,
          ),
          isTrue,
        );
        expect(await db.select(db.outboxMutations).get(), isEmpty);
        expect(
          ctrl.accounts.any(
            (a) => a.id == remoteAccountId && a.name == '远端新增银行卡',
          ),
          isTrue,
        );
        // Success is shown directly inside the pull indicator, and the page
        // stays slid down until the result state finishes.
        expect(find.byKey(const Key('pull_refresh_indicator')), findsOneWidget);
        expect(find.text('同步完成'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(
          tester
              .widget<Transform>(find.byKey(const Key('pull_refresh_content')))
              .transform
              .storage[13],
          greaterThan(0),
        );

        // After the result hold, the page slides back to normal and the
        // indicator disappears.
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pull_refresh_indicator')), findsNothing);
        expect(
          tester
              .widget<Transform>(find.byKey(const Key('pull_refresh_content')))
              .transform
              .storage[13],
          closeTo(0, 0.01),
        );

        // Remote account is visible on the asset tab after pulling.
        await tester.tap(find.byKey(const Key('dock_tab_asset')));
        await tester.pumpAndSettle();
        expect(find.text('远端新增银行卡'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'pull-to-refresh failure is shown inside the pull indicator and then restores',
      (tester) async {
        final mockHttp = MockClient(
          (req) async => http.Response(
            jsonEncode({
              'error_code': 'SERVICE_UNAVAILABLE',
              'message': 'Sync offline',
            }),
            503,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          ),
        );
        final (:db, :ctrl) = await _seedController(httpClient: mockHttp);
        addTearDown(() async {
          ctrl.dispose();
          await db.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: CashewTheme.light(),
            home: CashewMainShell(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        await tester.fling(
          find.byKey(const Key('main_pull_to_refresh')),
          const Offset(0, 400),
          1000,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('pull_refresh_indicator')), findsOneWidget);
        expect(find.text('同步失败'), findsOneWidget);
        expect(
          tester
              .widget<Transform>(find.byKey(const Key('pull_refresh_content')))
              .transform
              .storage[13],
          greaterThan(0),
        );

        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pull_refresh_indicator')), findsNothing);
        expect(
          tester
              .widget<Transform>(find.byKey(const Key('pull_refresh_content')))
              .transform
              .storage[13],
          closeTo(0, 0.01),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
