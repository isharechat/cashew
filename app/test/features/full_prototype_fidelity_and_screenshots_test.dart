import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;

import 'package:cashew_app/app.dart';
import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/domain/cashew_clock.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/widgets/cashew_header_icon_button.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/profile/profile_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../helpers/cover_images.dart';
import '../helpers/golden_fonts.dart';

/// Exercise the mapped Figma screens and auxiliary routes in both themes.
/// Export rendered screenshots for visual review to
/// `.scratch/cashew-v1/test-screenshots/` when `CASHEW_CAPTURE_SCREENSHOTS=1`.
void main() {
  setUp(() {
    CashewClock.debugNowOverride = () => DateTime.utc(2026, 12, 27, 4, 0);
  });
  tearDown(() {
    CashewClock.debugNowOverride = null;
  });

  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const dailyLedgerId = 'cccccccc-0000-4000-8000-000000000001';
  const travelLedgerId = 'cccccccc-0000-4000-8000-000000000002';

  const catFood = '33333333-3333-4333-8333-333333333301';
  const catBreakfast = '33333333-3333-4333-8333-333333333302';
  const catLunch = '33333333-3333-4333-8333-333333333303';
  const catDinner = '33333333-3333-4333-8333-333333333304';
  const catSnack = '33333333-3333-4333-8333-333333333305';
  const catShop = '33333333-3333-4333-8333-333333333306';
  const catTransport = '33333333-3333-4333-8333-333333333307';
  const catHousing = '33333333-3333-4333-8333-333333333308';
  const catMedical = '33333333-3333-4333-8333-333333333309';
  const catSalary = '33333333-3333-4333-8333-333333333310';

  final captureEnabled =
      Platform.environment['CASHEW_CAPTURE_SCREENSHOTS'] == '1';
  final screenshotDir = Directory(
    p.join(
      Directory.current.parent.path,
      '.scratch',
      'cashew-v1',
      'test-screenshots',
    ),
  );

  setUpAll(() async {
    await loadGoldenFonts();
    if (captureEnabled && !screenshotDir.existsSync()) {
      screenshotDir.createSync(recursive: true);
    }
  });

  Future<void> capturePng(
    WidgetTester tester,
    GlobalKey boundaryKey,
    String filename,
  ) async {
    if (!captureEnabled) return;
    await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      try {
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File(p.join(screenshotDir.path, filename));
        await file.writeAsBytes(byteData!.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }

  Future<CashewAppController> seedFullController() async {
    final db = CashewDatabase.inMemory();
    final sessions = SessionStorageRepository(db);
    await sessions.saveAuthenticatedBootstrap(
      session: const PersistedSessionInput(
        instanceId: instanceId,
        userId: userId,
        serverUrl: 'https://sync.example.com',
        email: 'xiaoman@example.com',
        nickname: '钱小满',
        isAdmin: true,
        userCreatedAt: '2026-08-20T08:00:00+08:00',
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
            id: dailyLedgerId,
            name: '日常账本',
            ledgerType: 'daily',
            coverKey: 'cover_electric_blue',
            isInitial: true,
            ledgerVersion: '1',
            contentEpoch: '1',
            createdAt: '2026-02-23T15:42:00+08:00',
            updatedAt: '2026-02-23T15:42:00+08:00',
            deletedAt: null,
          ),
          membership: LedgerMemberDto(
            ledgerId: dailyLedgerId,
            userId: userId,
            nickname: '钱小满',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: '2026-02-23T15:42:00+08:00',
          ),
        ),
        LedgerSummaryDto(
          ledger: LedgerDto(
            id: travelLedgerId,
            name: '旅行账本',
            ledgerType: 'travel',
            coverKey: 'cover_ocean_wave',
            isInitial: false,
            ledgerVersion: '1',
            contentEpoch: '1',
            createdAt: '2026-03-01T08:00:00+08:00',
            updatedAt: '2026-03-01T08:00:00+08:00',
            deletedAt: null,
          ),
          membership: LedgerMemberDto(
            ledgerId: travelLedgerId,
            userId: userId,
            nickname: '钱小满',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: '2026-03-01T08:00:00+08:00',
          ),
        ),
      ],
      categoriesByLedger: {
        dailyLedgerId: const [
          CategoryDto(
            id: catFood,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: null,
            name: '餐饮',
            icon: 'food',
            sort: 1,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '1',
          ),
          CategoryDto(
            id: catBreakfast,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: catFood,
            name: '早餐',
            icon: 'breakfast',
            sort: 1,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '2',
          ),
          CategoryDto(
            id: catLunch,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: catFood,
            name: '午餐',
            icon: 'food',
            sort: 2,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '3',
          ),
          CategoryDto(
            id: catDinner,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: catFood,
            name: '晚餐',
            icon: 'dinner',
            sort: 3,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '4',
          ),
          CategoryDto(
            id: catSnack,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: catFood,
            name: '零食',
            icon: 'coffee',
            sort: 4,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '5',
          ),
          CategoryDto(
            id: catShop,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: null,
            name: '购物',
            icon: 'shop',
            sort: 2,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '6',
          ),
          CategoryDto(
            id: catTransport,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: null,
            name: '交通',
            icon: 'transport',
            sort: 3,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '7',
          ),
          CategoryDto(
            id: catHousing,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: null,
            name: '住房',
            icon: 'home',
            sort: 4,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '8',
          ),
          CategoryDto(
            id: catMedical,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: null,
            name: '医疗',
            icon: 'med',
            sort: 5,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '9',
          ),
          CategoryDto(
            id: catSalary,
            ledgerId: dailyLedgerId,
            kind: 'income',
            parentId: null,
            name: '工资',
            icon: 'salary',
            sort: 1,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00Z',
            updatedAt: '2026-01-01T00:00:00Z',
            deletedAt: null,
            lastSeq: '10',
          ),
        ],
      },
    );

    final mockHttp = MockClient((req) async {
      if (req.url.path.endsWith('/members')) {
        return http.Response(
          jsonEncode({
            'ledger_id': dailyLedgerId,
            'ledger_version': '1',
            'members': [
              {
                'ledger_id': dailyLedgerId,
                'user_id': userId,
                'nickname': '钱小满',
                'role': 'owner',
                'status': 'active',
                'membership_epoch': '1',
                'hidden_at': null,
                'joined_at': '2026-02-23T15:42:00+08:00',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path == '/api/v1/meta') {
        return http.Response(
          jsonEncode({
            'instance_id': instanceId,
            'protocol_version': 1,
            'minimum_client_version': '1.0.0',
            'sync_epoch': '1',
            'health': 'ok',
            'timezone': 'Asia/Shanghai',
            'currency': 'CNY',
            'open_registration': false,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path.endsWith('/csv/precheck')) {
        final samples =
            jsonDecode(
                  File(
                    '../docs/contracts/fixtures/json-serialization-fixtures.json',
                  ).readAsStringSync(),
                )['samples']
                as List;
        final sample =
            samples.singleWhere(
                  (s) => s['id'] == 'csv_precheck_response_with_errors',
                )['payload']
                as Map<String, dynamic>;
        final csv = req.body;
        final response = csv.contains('invalid-row')
            ? sample
            : CsvPrecheckResponse(
                previewId: 'csv-preview',
                canImport: true,
                totalDataRows: 1,
                insertCount: 1,
                skipDuplicateCount: 0,
                errorCount: 0,
                requiresUnkeyedConfirmation: false,
                unkeyedRowCount: 0,
                openingDateWarnings: csv.contains('2026-02-15')
                    ? CsvPrecheckResponse.fromJson(sample).openingDateWarnings
                    : const [],
                errors: const [],
              ).toJson();
        return http.Response.bytes(
          utf8.encode(jsonEncode(response)),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path.endsWith('/csv/export')) {
        return http.Response.bytes(
          utf8.encode(
            'amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n'
            '68.99,2026-12-25,14:22,支出,招商银行,,,,餐饮/零食,,,生椰拿铁,manual,example-1\n',
          ),
          200,
          headers: {'content-type': 'text/csv; charset=utf-8'},
        );
      }
      if (req.url.path.endsWith('/registration-invites')) {
        return http.Response(
          jsonEncode({'invites': <Object>[]}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    });

    final ctrl = CashewAppController(
      database: db,
      apiClient: CashewApiClient(httpClient: mockHttp),
    );
    await ctrl.initialize();
    await ctrl.setThemePreference(AppThemePreference.light);
    addTearDown(db.close);

    // Seed Accounts matching Figma 03 资产总览
    final cmbCredit = await ctrl.createAccountOffline(
      accountGroup: 'credit',
      subType: 'credit_card',
      iconKey: 'bank_cmb',
      name: '招商银行',
      includeInNetWorth: true,
      openingBalanceCent: -190000,
      clientCreatedBizDate: '2026-01-01',
      creditLimitCent: 2300000,
      statementDay: 5,
      dueDayRule: const CreditCardDueDayRule(ruleType: 'fixed_day', value: 23),
      statementDayInclusion: 'previous_cycle',
    );
    await (db.update(
      db.localAccounts,
    )..where((t) => t.id.equals(cmbCredit.id))).write(
      const LocalAccountsCompanion(
        debtBaselineState: Value('confirmed'),
        baselineStatementDate: Value('2026-12-05'),
        openingBilledDebtCent: Value(190000),
      ),
    );
    await ctrl.initialize();
    await ctrl.createAccountOffline(
      accountGroup: 'credit',
      subType: 'credit_card',
      iconKey: 'bank_spdb',
      name: '浦发银行',
      includeInNetWorth: true,
      openingBalanceCent: 0,
      clientCreatedBizDate: '2026-01-01',
      creditLimitCent: 2300000,
      statementDay: 10,
      dueDayRule: const CreditCardDueDayRule(ruleType: 'fixed_day', value: 28),
    );
    final citicBank = await ctrl.createAccountOffline(
      accountGroup: 'fund',
      subType: 'bank_card',
      iconKey: 'bank_citic',
      name: '中信银行',
      includeInNetWorth: true,
      openingBalanceCent: 2685447,
      clientCreatedBizDate: '2026-01-01',
    );
    final wechat = await ctrl.createAccountOffline(
      accountGroup: 'fund',
      subType: 'wechat',
      iconKey: 'wechat',
      name: '微信',
      includeInNetWorth: true,
      openingBalanceCent: 257066,
      clientCreatedBizDate: '2026-01-01',
    );
    final alipay = await ctrl.createAccountOffline(
      accountGroup: 'fund',
      subType: 'alipay',
      iconKey: 'alipay',
      name: '支付宝',
      includeInNetWorth: true,
      openingBalanceCent: 119792,
      clientCreatedBizDate: '2026-01-01',
    );
    await ctrl.createAccountOffline(
      accountGroup: 'fund',
      subType: 'cash',
      iconKey: 'cash',
      name: '现金钱包',
      includeInNetWorth: true,
      openingBalanceCent: 11781,
      clientCreatedBizDate: '2026-01-01',
    );

    final today = ctrl.todayBizDate;
    final y = int.parse(today.substring(0, 4));
    final m = int.parse(today.substring(5, 7));
    final ym =
        '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}';
    final d1 = '$ym-25';
    final d2 = '$ym-24';
    final d3 = '$ym-23';
    await ctrl.setBillViewPeriod(mode: BillViewMode.all, year: y, month: m);

    // Seed Transactions matching Figma 01 账单首页
    final snackTx = await ctrl.createLedgerTransactionOffline(
      type: 'expense',
      amountCent: 6899,
      accountId: cmbCredit.id,
      categoryId: catSnack,
      bizDate: d1,
      bizTime: '14:22',
      note: '生椰拿铁',
    );
    await ctrl.createLedgerTransactionOffline(
      type: 'expense',
      amountCent: 2471,
      accountId: cmbCredit.id,
      categoryId: catLunch,
      bizDate: d1,
      bizTime: '12:10',
      note: '轻食沙拉',
    );
    await ctrl.createLedgerTransactionOffline(
      type: 'income',
      amountCent: 1200000,
      accountId: citicBank.id,
      categoryId: catSalary,
      bizDate: d2,
      bizTime: '09:30',
      note: '12月薪资',
    );
    await ctrl.createLedgerTransactionOffline(
      type: 'expense',
      amountCent: 4450,
      accountId: cmbCredit.id,
      categoryId: catDinner,
      bizDate: d2,
      bizTime: '19:15',
      note: '日式拉面',
    );
    await ctrl.createRefundOffline(
      originalTransactionId: snackTx.id,
      amountCent: 1940,
      accountId: cmbCredit.id,
      bizDate: d1,
      bizTime: '15:00',
      note: '咖啡饮品',
    );
    await ctrl.createLedgerTransactionOffline(
      type: 'expense',
      amountCent: 1600,
      accountId: alipay.id,
      categoryId: catTransport,
      bizDate: d3,
      bizTime: '08:40',
      note: '地铁出行',
    );

    // Seed Saving Plans matching Figma 07 存钱计划
    final travelPlan = await ctrl.createSavingPlan(
      name: '旅行基金',
      icon: 'compass',
      targetAmountCent: 1000000,
      accountId: citicBank.id,
      startDate: '2026-01-01',
    );
    final emergencyPlan = await ctrl.createSavingPlan(
      name: '应急储备金',
      icon: 'sprout',
      targetAmountCent: 1000000,
      accountId: alipay.id,
      startDate: '2026-01-01',
    );
    await ctrl.createSavingPlan(
      name: '数码基金',
      icon: 'laptop',
      targetAmountCent: 1000000,
      accountId: citicBank.id,
      startDate: '2026-01-01',
    );
    final oldPlan = await ctrl.createSavingPlan(
      name: '2025年度愿望清单',
      accountId: alipay.id,
      icon: 'gift',
      targetAmountCent: 500000,
      startDate: '2025-01-01',
      endDate: '2025-12-31',
    );
    await ctrl.setSavingPlanArchived(oldPlan.id, true);

    await ctrl.createPersonalTransferOffline(
      amountCent: 620000,
      fromAccountId: wechat.id,
      toAccountId: citicBank.id,
      savingPlanId: travelPlan.id,
      bizDate: d3,
      note: '旅行基金存入',
    );
    await ctrl.createPersonalTransferOffline(
      amountCent: 1120000,
      fromAccountId: citicBank.id,
      toAccountId: alipay.id,
      savingPlanId: emergencyPlan.id,
      bizDate: d3,
      note: '应急储备存入',
    );

    // Seed Recurring Task
    await ctrl.saveRecurringTask(
      name: '每月房租',
      type: 'expense',
      amountCent: 320000,
      accountId: citicBank.id,
      ledgerId: dailyLedgerId,
      categoryId: catHousing,
      rule: const RecurringRule(
        frequency: 'monthly',
        dayOfWeek: null,
        dayOfMonth: 1,
        monthOfYear: null,
        dayOfYearMonth: null,
      ),
      startDate: '2026-01-01',
    );

    for (final account in ctrl.accounts) {
      await db
          .into(db.localLedgerBoundAccounts)
          .insertOnConflictUpdate(
            LocalLedgerBoundAccountsCompanion.insert(
              instanceId: instanceId,
              userId: userId,
              ledgerId: dailyLedgerId,
              accountId: account.id,
              ownerUserId: userId,
              ownerNickname: '金小满',
              boundByUserId: userId,
              accountGroup: account.accountGroup,
              subType: account.subType,
              iconKey: account.iconKey,
              name: account.name,
              currentBalanceCent: Value(account.openingBalanceCent),
              createdAt: account.createdAt,
            ),
          );
    }
    // Cached member binding exercises 24A/24B even when refresh is offline.
    const member = '88888888-8888-4888-8888-888888888888';
    await db
        .into(db.localLedgerBoundAccounts)
        .insert(
          LocalLedgerBoundAccountsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            ledgerId: dailyLedgerId,
            accountId: 'member-alipay',
            ownerUserId: member,
            ownerNickname: '林小满',
            boundByUserId: member,
            accountGroup: 'fund',
            subType: 'alipay',
            iconKey: 'alipay',
            name: '支付宝',
            currentBalanceCent: const Value(1248000),
            createdAt: '2026-12-01T00:00:00Z',
          ),
        );
    await ctrl.initialize();
    return ctrl;
  }

  for (final theme in [AppThemePreference.light, AppThemePreference.dark]) {
    testWidgets('Figma screens and auxiliary routes in ${theme.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      const insets = FakeViewPadding(top: 92, bottom: 68);
      tester.view.viewPadding = insets;
      tester.view.padding = insets;
      final ctrl = await seedFullController();
      await ctrl.setThemePreference(theme);
      addTearDown(ctrl.dispose);
      final key = GlobalKey();

      Future<void> pumpApp(Widget child) async {
        await tester.pumpWidget(RepaintBoundary(key: key, child: child));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> capture(String screen) async {
        expect(tester.takeException(), isNull);
        for (final button in find.byType(CashewHeaderIconButton).evaluate()) {
          final size = button.size!;
          expect(size.shortestSide, greaterThanOrEqualTo(40), reason: screen);
          expect(size.width, size.height, reason: screen);
        }
        await capturePng(tester, key, '${screen}_${theme.name}.png');
      }

      Future<void> tap(Finder target) async {
        if (target.hitTestable().evaluate().isEmpty) {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
        }
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      Future<void> visit(
        String openKey,
        String screen, {
        String? closeKey,
      }) async {
        await tap(find.byKey(Key(openKey)));
        if (closeKey != null) expect(find.byKey(Key(closeKey)), findsOneWidget);
        await capture(screen);
        if (closeKey == null) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byKey(Key(closeKey)));
        }
        await tester.pumpAndSettle();
      }

      final loginDb = CashewDatabase.inMemory();
      final login = CashewAppController(
        database: loginDb,
        apiClient: ctrl.apiClient,
      );
      addTearDown(loginDb.close);
      addTearDown(login.dispose);
      await login.initialize();
      await login.setThemePreference(theme);
      await pumpApp(CashewApp(controller: login));
      await loadCoverImages(tester);
      expect(find.byKey(const Key('login_brand_logo')), findsOneWidget);
      expect(
        find.byKey(const Key('login_server_settings_button')),
        findsOneWidget,
      );
      await capture('aux_login');
      await tester.tap(find.byKey(const Key('login_server_settings_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('server_url_input')),
        'https://sync.example.com',
      );
      await tester.tap(find.byKey(const Key('test_connection_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('connection_success_banner')),
        findsOneWidget,
      );
      await capture('aux_login_server_sheet');
      await tester.tap(find.byKey(const Key('save_server_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('auth_toggle_mode_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('auth_invite_input')), findsOneWidget);
      await capture('aux_register');
      await tester.pumpWidget(const SizedBox.shrink());

      // 1. 01 账单首页 (全部)
      await pumpApp(CashewApp(controller: ctrl));
      await loadCoverImages(tester, includeIcons: true);
      expect(find.text('总结余'), findsOneWidget);
      expect(find.text('日常账本'), findsOneWidget);
      expect(find.text('生椰拿铁'), findsOneWidget);
      await capture('01_bill_home_all');

      // 2. 11 选择日期 · 全部 -> 12 按月 -> 01B 按月
      await tester.tap(find.byKey(const Key('bill_date_pill')));
      await tester.pumpAndSettle();
      expect(find.text('选择日期'), findsOneWidget);
      expect(find.text('显示方式'), findsOneWidget);
      final allHeight = tester
          .getSize(find.byKey(const Key('bill_date_picker_sheet')))
          .height;
      await capture('11_date_picker_all');

      await tester.tap(find.byKey(const Key('date_mode_month')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('bill_date_picker_sheet'))).height,
        allHeight,
      );
      await capture('12_date_picker_month');

      await tester.tap(find.byKey(const Key('date_mode_year')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('bill_date_picker_sheet'))).height,
        allHeight,
      );
      await capture('13_date_picker_year');

      await tester.tap(
        find.byKey(Key('date_year_tile_${ctrl.billSelectedYear}')),
      );
      await tester.pumpAndSettle();
      expect(find.text('年结余'), findsOneWidget);
      await capture('01C_bill_home_year');

      // Switch to 01B 按月
      await tester.tap(find.byKey(const Key('bill_date_pill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('date_mode_month')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(Key('date_month_tile_${ctrl.billSelectedMonth}')),
      );
      await tester.pumpAndSettle();
      expect(find.text('月结余'), findsOneWidget);
      await capture('01B_bill_home_month');

      // 3. 09 账单详情 · 底部抽屉
      await tester.tap(find.text('生椰拿铁'));
      await tester.pumpAndSettle();
      expect(find.text('账单详情'), findsOneWidget);
      expect(find.text('手动记账'), findsOneWidget);
      expect(find.byKey(const Key('bill_detail_refund_btn')), findsOneWidget);
      expect(find.byKey(const Key('bill_detail_edit_btn')), findsOneWidget);
      expect(find.byKey(const Key('bill_detail_delete_btn')), findsOneWidget);
      await capture('09_bill_detail_drawer');
      await visit('bill_detail_refund_btn', 'aux_refund');
      expect(find.byKey(const Key('bill_date_pill')), findsOneWidget);

      // 4. 02 记一笔 · 支出 (with sub-category bubble) & 05 转账
      await tester.tap(find.byKey(const Key('dock_fab_add')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('record_subcategory_bubble')),
        findsOneWidget,
      );
      expect(find.text('CNY'), findsOneWidget);
      await capture('02_record_expense');
      await visit('record_account_pill', 'aux_account_picker');
      await visit('record_ledger_pill', 'aux_ledger_picker');
      await tester.tap(find.byKey(const Key('record_time_pill')));
      await tester.pumpAndSettle();
      await capture('aux_time_picker');
      await tester.tap(find.byKey(const Key('record_calendar_month')));
      await tester.pumpAndSettle();
      await capture('aux_record_month_picker');
      await tester.tap(find.text('返回日历'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_calendar_time')));
      await tester.pumpAndSettle();
      await capture('aux_record_time_wheel');
      await tester.tap(find.byKey(const Key('record_datetime_cancel_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_type_income')));
      await tester.pumpAndSettle();
      await capture('aux_record_income');
      await visit('record_saving_plan_pill', 'aux_plan_picker');

      await tester.tap(find.byKey(const Key('record_type_transfer')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('transfer_swap_button')), findsOneWidget);
      await capture('05_record_transfer');

      await tester.tap(find.byKey(const Key('record_close_btn')));
      await tester.pumpAndSettle();

      // 5. 03 资产总览 -> 20 添加资产选择类型 -> 21 选择银行 -> 22 添加银行卡
      await tester.tap(find.byKey(const Key('dock_tab_asset')));
      await tester.pumpAndSettle();
      expect(find.text('净资产'), findsOneWidget);
      expect(
        find.byKey(const Key('asset_interest_free_banner')),
        findsOneWidget,
      );
      await capture('03_asset_overview');
      await visit('asset_interest_free_banner', 'aux_interest_ranking');
      final card = ctrl.accounts.firstWhere((a) => a.name == '招商银行');
      await tester.tap(find.byKey(Key('asset_row_${card.id}')));
      await tester.pumpAndSettle();
      await capture('aux_credit_detail');
      final accountMonth = ctrl.allTransactions
          .firstWhere(
            (t) =>
                t.deletedAt == null &&
                (t.accountId == card.id || t.toAccountId == card.id),
          )
          .bizDate
          .substring(0, 7);
      final monthEntry = find.byKey(Key('asset_month_$accountMonth'));
      await tester.tap(monthEntry);
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('asset_month_detail_$accountMonth')),
        findsOneWidget,
      );
      await capture('aux_account_month');
      await tester.tap(find.byKey(const Key('asset_month_back_btn')));
      await tester.pumpAndSettle();
      await visit('asset_detail_stats_btn', 'aux_account_stats');
      await visit(
        'asset_detail_edit_btn',
        'aux_credit_form',
        closeKey: 'account_form_back_btn',
      );
      await tester.tap(find.byKey(const Key('asset_detail_back_btn')));
      await tester.pumpAndSettle();

      final bank = ctrl.accounts.firstWhere((a) => a.name == '中信银行');
      await tester.tap(find.byKey(Key('asset_row_${bank.id}')));
      await tester.pumpAndSettle();
      await capture('aux_bank_detail');
      await visit(
        'asset_detail_edit_btn',
        'aux_bank_edit',
        closeKey: 'account_form_back_btn',
      );
      await tester.tap(find.byKey(const Key('asset_detail_back_btn')));
      await tester.pumpAndSettle();

      // Privacy mask eye button test
      await tester.tap(find.byKey(const Key('asset_privacy_eye_button')));
      await tester.pumpAndSettle();
      expect(find.text('****'), findsWidgets);
      await tester.tap(find.byKey(const Key('asset_privacy_eye_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('asset_add_account_button')));
      await tester.pumpAndSettle();
      expect(find.text('选择资产类型'), findsOneWidget);
      expect(
        find.text('添加分期'),
        findsNothing,
      ); // v1 exclusion strictly enforced!
      expect(find.text('充值账户'), findsNothing);
      expect(find.text('其它信用卡'), findsNothing);
      expect(find.text('余额宝'), findsNothing);
      await capture('20_add_asset_type');

      await tester.tap(find.byKey(const Key('asset_type_bank_card')));
      await tester.pumpAndSettle();
      expect(find.text('选择资产图标'), findsOneWidget);
      await capture('21_add_asset_bank');

      await tester.tap(find.byKey(const Key('bank_option_bank_boc')));
      await tester.pumpAndSettle();
      expect(find.text('添加资产-银行卡'), findsOneWidget);
      await capture('22_add_asset_bank_card');

      await tester.tap(find.byKey(const Key('account_form_back_btn')));
      await tester.pumpAndSettle();

      // 5B. 22A 添加资产 · 信用卡 -> 22B 选择出账日期 -> 22C 设置还款日期
      await tester.tap(find.byKey(const Key('asset_add_account_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('asset_type_credit_card')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bank_option_bank_boc')));
      await tester.pumpAndSettle();
      expect(find.text('添加资产-信用卡'), findsOneWidget);
      expect(find.text('币种'), findsNothing);
      await capture('22A_add_asset_credit_card');
      await visit(
        'credit_limit_row',
        'aux_credit_limit',
        closeKey: 'credit_limit_close_button',
      );

      await tester.tap(find.byKey(const Key('credit_statement_day_row')));
      await tester.pumpAndSettle();
      expect(find.text('选择出账日期'), findsOneWidget);
      await capture('22B_credit_statement_day');
      await tester.tap(find.byKey(const Key('statement_day_cell_5')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('credit_due_day_row')));
      await tester.pumpAndSettle();
      expect(find.text('请设置还款日期'), findsOneWidget);
      await tester.tap(find.byKey(const Key('due_rule_tab_days_after')));
      await tester.pumpAndSettle();
      await capture('22C_credit_due_day');
      await tester.tap(find.byKey(const Key('due_day_cell_18')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('account_form_back_btn')));
      await tester.pumpAndSettle();

      // 6. Back to Bill Tab -> 10 账单搜索 + 14/15/16/17/18/19
      await tester.tap(find.byKey(const Key('dock_tab_bill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bill_search_button')));
      await tester.pumpAndSettle();
      expect(find.text('搜索账单'), findsOneWidget);
      await capture('10_bill_search');

      await tester.tap(find.byKey(const Key('search_tab_time')));
      await tester.pumpAndSettle();
      await capture('14_search_time');

      await tester.tap(find.byKey(const Key('search_custom_start_btn')));
      await tester.pumpAndSettle();
      await capture('19_filter_date');
      await tester.tap(find.byKey(const Key('wheel_date_confirm_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('search_tab_filter')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('search_bill_type_transfer')),
        findsOneWidget,
      );
      await capture('15_search_filter');

      await tester.tap(find.byKey(const Key('search_filter_asset_row')));
      await tester.pumpAndSettle();
      await capture('16_filter_asset');
      await tester.tap(find.byKey(const Key('filter_asset_confirm_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('search_filter_category_row')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('filter_category_sheet')),
          matching: find.text('转账'),
        ),
        findsNothing,
      ); // Categories only expense/income per §11!
      await capture('17_filter_category');
      await tester.tap(find.byKey(const Key('filter_category_confirm_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('search_tab_ledger')));
      await tester.pumpAndSettle();
      expect(find.text('个人记录'), findsOneWidget);
      await capture('18_search_ledger');
      await tester.tap(find.byKey(const Key('search_ledger_confirm_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('search_back_btn')));
      await tester.pumpAndSettle();

      // 7. 04 统计报表
      await tester.tap(find.byKey(const Key('bill_stats_button')));
      await tester.pumpAndSettle();
      expect(find.text('分类统计'), findsOneWidget);
      expect(find.text('月度收支趋势'), findsOneWidget);
      await capture('04_statistics');
      await visit('stats_period_picker_btn', 'aux_stats_period');
      await tester.tap(find.byKey(const Key('stats_filter_btn')));
      await tester.pumpAndSettle();
      await capture('aux_stats_filter');
      for (final section in ['category', 'account']) {
        final header = find.byKey(Key('stats_filter_${section}_header'));
        await tester.tap(header);
        await tester.pumpAndSettle();
        await capture('aux_stats_filter_$section');
        await tester.tap(header);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('stats_filter_back_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stats_back_btn')));
      await tester.pumpAndSettle();

      // 8. 08 我的 -> 07 存钱计划 -> 周期记账 -> CSV -> 27 服务器设置 -> 23/24/25/26 多账本
      await tester.tap(find.byKey(const Key('bill_profile_button')));
      await tester.pumpAndSettle();
      expect(find.text('钱小满'), findsOneWidget);
      expect(find.text('存钱计划'), findsOneWidget);
      expect(find.text('周期记账'), findsOneWidget);
      expect(find.text('CSV 导入导出'), findsOneWidget);
      await capture('08_profile_me');
      await tester.tap(find.byKey(const Key('profile_entry_categories')));
      await tester.pumpAndSettle();
      await capture('aux_categories');
      await visit('category_actions_餐饮', 'aux_category_actions');
      await tester.tap(find.byKey(const Key('category_add_root_button')));
      await tester.pumpAndSettle();
      await capture('aux_category_builtin');
      await tester.tap(find.byKey(const Key('category_icon_tab_custom')));
      await tester.pumpAndSettle();
      await capture('aux_category_custom');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('categories_back_button')));
      await tester.pumpAndSettle();
      await visit(
        'profile_row_pending_sync',
        'aux_pending_sync',
        closeKey: 'pending_sync_back_btn',
      );
      await visit(
        'profile_row_security',
        'aux_security',
        closeKey: 'security_back_btn',
      );
      final profileScroll = find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('profile_row_registration_invites')),
        180,
        scrollable: profileScroll,
      );
      await visit(
        'profile_row_registration_invites',
        'aux_registration_invites',
        closeKey: 'invites_back_btn',
      );
      await visit('profile_row_theme', 'aux_theme');
      await visit('profile_row_app_update', 'aux_app_update');

      await tester.scrollUntilVisible(
        find.byKey(const Key('profile_entry_saving_plans')),
        -180,
        scrollable: profileScroll,
      );
      await tap(find.byKey(const Key('profile_entry_saving_plans')));
      await tester.pumpAndSettle();
      expect(find.text('旅行基金'), findsOneWidget);
      expect(find.text('已达标'), findsOneWidget);
      await capture('07_saving_plan');
      await visit('saving_plans_create_btn', 'aux_plan_form');
      final plan = ctrl.savingPlans.singleWhere((p) => p.name == '旅行基金');
      await tap(find.byKey(Key('saving_plan_card_${plan.id}')));
      await capture('07B_plan_edit');
      await visit('plan_form_account', '07C_plan_account');
      await visit('plan_form_start_input', '07D_plan_date');
      await tap(find.text('归档计划'));
      await capture('07E_plan_confirm');
      await back();
      await back();
      await tester.tap(find.byKey(const Key('saving_plans_back_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profile_entry_recurring')));
      await tester.pumpAndSettle();
      expect(find.text('每月房租'), findsOneWidget);
      await capture('aux_recurring_tasks');
      await visit('recurring_create_btn', 'aux_recurring_form');
      await tap(
        find.byKey(Key('recurring_task_${ctrl.recurringTasks.single.id}')),
      );
      await capture('29B_recurring_edit');
      await visit('recurring_ledger', '29C_recurring_ledger');
      await visit('recurring_category', '29D_recurring_category');
      await visit('recurring_frequency', '29E_recurring_frequency');
      await visit('recurring_execution_day', '29F_recurring_day');
      await tap(find.text('删除任务'));
      await capture('29G_recurring_delete');
      await back();
      await back();
      await tester.tap(find.byKey(const Key('recurring_back_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profile_row_csv')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('csv_export_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('csv_export_preview')), findsOneWidget);
      expect(find.byKey(const Key('csv_export_offline_warning')), findsNothing);
      await capture('aux_csv_import_export');
      await tap(find.byTooltip('CSV 格式与安全说明'));
      await capture('30F_csv_guide');
      await back();
      await tap(find.byKey(const Key('csv_tab_import')));
      expect(find.textContaining('已导出服务器'), findsNothing);
      await capture('30A_csv_import');
      for (final (date, screen, result) in [
        ('2026-12-25', '30B_csv_precheck', 'csv_precheck_summary_card'),
        ('2026-02-15', '30C_csv_opening', 'csv_opening_warnings_box'),
        ('invalid-row', '30D_csv_errors', 'csv_precheck_errors_card'),
      ]) {
        await tap(find.byKey(const Key('csv_paste_entry')));
        final csv = ctrl.exportLedgerCsv(ledgerId: dailyLedgerId).split('\n');
        await tester.enterText(
          find.byKey(const Key('csv_paste_input')),
          '${csv.first}\n${csv[1].replaceFirst(RegExp(r"\d{4}-\d{2}-\d{2}"), date)}',
        );
        await tester.pumpAndSettle();
        if (screen == '30B_csv_precheck') await capture('30E_csv_paste');
        await tap(find.text('使用此文本并开始预检'));
        expect(find.byKey(Key(result)), findsOneWidget);
        await capture(screen);
        await tap(
          find.text(switch (result) {
            'csv_precheck_errors_card' => '重新选择文件',
            'csv_opening_warnings_box' => '返回',
            _ => '重新选择',
          }),
        );
      }
      await tap(find.byKey(const Key('csv_back_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profile_row_server')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('server_settings_sheet')), findsOneWidget);
      await capture('27_server_settings');
      await tester.tap(find.byKey(const Key('server_settings_close_btn')));
      await tester.pumpAndSettle();

      // 23 多账本 -> tap card actually switches active ledger!
      await tester.tap(find.byKey(const Key('profile_entry_ledgers')));
      await tester.pumpAndSettle();
      await capture('23_ledgers');
      await tap(find.byKey(const Key('ledgers_settings_button')));
      await capture('aux_hidden_ledgers');
      await visit('hidden_ledgers_join_button', '23B_join_ledger');

      await tester.tap(find.byKey(const Key('ledger_more_button')).first);
      await tester.pumpAndSettle();
      expect(find.text('即将上线'), findsNothing);
      await capture('24_ledger_detail');
      await tap(find.byKey(const Key('ledger_detail_bound_accounts')));
      await capture('24A_bound_accounts');
      await visit('bound_account_row_member-alipay', '24B_member_account');
      await back();
      await visit('ledger_detail_permissions_help', 'aux_permissions');

      await tester.tap(find.byKey(const Key('ledger_detail_edit')));
      await tester.pumpAndSettle();
      await capture('26_edit_ledger');
      await tester.tap(find.byKey(const Key('ledger_form_back_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ledger_detail_back_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ledgers_add_button')));
      await tester.pumpAndSettle();
      await capture('25_new_ledger');
      await tester.tap(find.byKey(const Key('ledger_form_back_button')));
      await tester.pumpAndSettle();

      // Verify tapping 旅行账本 card switches active ledger!
      await tester.tap(find.text('旅行账本'));
      await tester.pumpAndSettle();
      expect(ctrl.selectedLedgerId, travelLedgerId);

      if (theme == AppThemePreference.dark) return;
      await ctrl.selectLedger(dailyLedgerId);
      await tester.tap(find.byKey(const Key('profile_back_btn')));
      await tester.pumpAndSettle();

      // 10. Multi-breakpoint overflow & interactive checks with long Chinese name + max amount (¥999,999,999.99)
      await ctrl.createAccountOffline(
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_icbc',
        name: '超长中文账户名称测试专用工商银行储蓄卡主账户',
        includeInNetWorth: true,
        openingBalanceCent: 99999999999,
      );
      await ctrl.setThemePreference(AppThemePreference.light);
      await tester.pumpAndSettle();

      for (final (size, scale) in const [
        (Size(360, 800), 1.0),
        (Size(390, 844), 1.3),
        (Size(430, 932), 1.0),
      ]) {
        tester.view.physicalSize = size * 2;
        await pumpApp(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              devicePixelRatio: 2.0,
              textScaler: TextScaler.linear(scale),
            ),
            child: CashewApp(controller: ctrl),
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('dock_tab_asset')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final addAccount = find.byKey(const Key('asset_add_account_button'));
        await tester.ensureVisible(addAccount);
        await tester.pumpAndSettle();
        await tester.tap(addAccount);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('add_asset_type_close')));
        await tester.pumpAndSettle();
        final longAccount = ctrl.accounts.singleWhere(
          (a) => a.name == '超长中文账户名称测试专用工商银行储蓄卡主账户',
        );
        final accountRow = find.byKey(Key('asset_row_${longAccount.id}'));
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(accountRow);
        await tester.pumpAndSettle();
        await tester.tap(accountRow);
        await tester.pumpAndSettle();
        expect(find.text('暂无账户流水'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('asset_detail_back_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dock_tab_bill')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('dock_fab_add')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('record_time_pill')));
        await tester.pumpAndSettle();
        expect(find.text('周一'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('record_calendar_time')));
        await tester.pumpAndSettle();
        expect(find.text('选择时分'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('record_datetime_cancel_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('record_close_btn')));
        await tester.pumpAndSettle();
      }
    });
  }
}
