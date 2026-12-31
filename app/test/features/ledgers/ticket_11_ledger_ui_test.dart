import 'dart:convert';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/ledgers/category_manage_screen.dart';
import 'package:cashew_app/features/ledgers/ledger_cover_art.dart';
import 'package:cashew_app/features/ledgers/ledger_detail_screen.dart';
import 'package:cashew_app/features/ledgers/ledger_edit_screen.dart';
import 'package:cashew_app/features/ledgers/ledgers_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/cover_images.dart';
import '../../helpers/golden_fonts.dart';

void main() {
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const dailyLedgerId = 'cccccccc-0000-4000-8000-000000000001';
  const travelLedgerId = 'cccccccc-0000-4000-8000-000000000002';
  const hiddenLedgerId = 'cccccccc-0000-4000-8000-000000000003';
  const catFoodId = '33333333-3333-4333-8333-333333333333';
  const catDineInId = '44444444-4444-4444-8444-444444444444';
  const serverUrl = 'https://sync.example.com';

  setUpAll(() async {
    await loadGoldenFonts();
  });

  http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  LedgerDto ledger(
    String id,
    String name, {
    String ledgerType = 'daily',
    String coverKey = 'cover_electric_blue',
    String? hiddenAt,
  }) => LedgerDto(
    id: id,
    name: name,
    ledgerType: ledgerType,
    coverKey: coverKey,
    isInitial: id == dailyLedgerId,
    ledgerVersion: '1',
    contentEpoch: '1',
    createdAt: '2026-02-23T15:42:00+08:00',
    updatedAt: '2026-02-23T15:42:00+08:00',
    deletedAt: null,
  );

  LedgerMemberDto membership(String ledgerId, {String? hiddenAt}) =>
      LedgerMemberDto(
        ledgerId: ledgerId,
        userId: userId,
        nickname: '钱小满',
        role: 'owner',
        status: 'active',
        membershipEpoch: '1',
        hiddenAt: hiddenAt,
        joinedAt: '2026-01-01T00:00:00+08:00',
      );

  Future<CashewAppController> createController({
    required MockClient httpClient,
    bool zeroLedgers = false,
    bool includeHidden = true,
  }) async {
    final db = CashewDatabase.inMemory();
    final sessionRepo = SessionStorageRepository(db);
    final ledgers = zeroLedgers
        ? const <LedgerSummaryDto>[]
        : [
            LedgerSummaryDto(
              ledger: ledger(dailyLedgerId, '日常账本'),
              membership: membership(dailyLedgerId),
            ),
            LedgerSummaryDto(
              ledger: ledger(
                travelLedgerId,
                '旅行账本',
                ledgerType: 'travel',
                coverKey: 'cover_ocean_wave',
              ),
              membership: membership(travelLedgerId),
            ),
            if (includeHidden)
              LedgerSummaryDto(
                ledger: ledger(
                  hiddenLedgerId,
                  '副业账本',
                  ledgerType: 'side_hustle',
                  coverKey: 'cover_sunset_glass',
                  hiddenAt: '2026-03-01T00:00:00+08:00',
                ),
                membership: membership(
                  hiddenLedgerId,
                  hiddenAt: '2026-03-01T00:00:00+08:00',
                ),
              ),
          ];
    await sessionRepo.saveAuthenticatedBootstrap(
      session: const PersistedSessionInput(
        instanceId: instanceId,
        userId: userId,
        serverUrl: serverUrl,
        email: 'owner@example.com',
        nickname: '钱小满',
        isAdmin: true,
        userCreatedAt: '2026-01-01T00:00:00+08:00',
        syncEpoch: '1',
        authEpoch: '1',
        protocolVersion: 1,
        minimumClientVersion: '1.0.0',
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
      ),
      ledgers: ledgers,
      categoriesByLedger: {
        dailyLedgerId: const [
          CategoryDto(
            id: catFoodId,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: null,
            name: '餐饮',
            icon: 'food_dining',
            sort: 0,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00+08:00',
            updatedAt: '2026-01-01T00:00:00+08:00',
            deletedAt: null,
            lastSeq: '1',
          ),
          CategoryDto(
            id: catDineInId,
            ledgerId: dailyLedgerId,
            kind: 'expense',
            parentId: catFoodId,
            name: '堂食',
            icon: 'food_dine_in',
            sort: 0,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00+08:00',
            updatedAt: '2026-01-01T00:00:00+08:00',
            deletedAt: null,
            lastSeq: '2',
          ),
        ],
      },
    );

    final ctrl = CashewAppController(
      database: db,
      apiClient: CashewApiClient(httpClient: httpClient),
    );
    await ctrl.initialize();
    addTearDown(db.close);
    return ctrl;
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    required Widget screen,
    required ThemeData theme,
    Size size = const Size(390, 844),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size * 2.0;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          devicePixelRatio: 2.0,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: screen,
        ),
      ),
    );
    await loadCoverImages(tester);
  }

  group('Ticket 11 多账本 4 屏 Fidelity', () {
    testWidgets('23 多账本 renders 390x844 Light golden', (tester) async {
      final ctrl = await createController(
        httpClient: MockClient((_) async => jsonResponse({'members': []})),
      );
      await pumpScreen(
        tester,
        screen: CashewLedgersScreen(controller: ctrl),
        theme: CashewTheme.light(),
      );

      expect(find.text('多账本'), findsOneWidget);
      expect(find.text('日常账本'), findsOneWidget);
      expect(find.text('旅行账本'), findsOneWidget);
      // Hidden ledger folded out of the visible list.
      expect(find.text('副业账本'), findsNothing);
      expect(find.byKey(const Key('ledger_active_check')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_ledgers_light.png'),
      );
    });

    testWidgets('23 多账本 renders 390x844 Dark golden', (tester) async {
      final ctrl = await createController(
        httpClient: MockClient((_) async => jsonResponse({'members': []})),
      );
      await pumpScreen(
        tester,
        screen: CashewLedgersScreen(controller: ctrl),
        theme: CashewTheme.dark(),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_ledgers_dark.png'),
      );
    });

    testWidgets('24 账本详情 renders Light + Dark goldens with owner rows', (
      tester,
    ) async {
      final ctrl = await createController(
        httpClient: MockClient(
          (_) async => jsonResponse({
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
                'joined_at': '2026-01-01T00:00:00+08:00',
              },
            ],
          }),
        ),
      );

      await pumpScreen(
        tester,
        screen: LedgerDetailScreen(controller: ctrl, ledgerId: dailyLedgerId),
        theme: CashewTheme.light(),
      );
      expect(find.text('修改'), findsOneWidget);
      expect(find.text('分类管理'), findsOneWidget);
      expect(find.text('隐藏账本'), findsOneWidget);
      expect(find.text('迁移账本'), findsOneWidget);
      expect(find.text('清除账单'), findsOneWidget);
      expect(find.text('删除账本'), findsOneWidget);
      expect(find.text('账本成员'), findsOneWidget);
      expect(find.text('创建者'), findsOneWidget);
      expect(find.text('邀请成员'), findsOneWidget);
      expect(find.text('2026-02-23 15:42'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_ledger_detail_light.png'),
      );

      await pumpScreen(
        tester,
        screen: LedgerDetailScreen(controller: ctrl, ledgerId: dailyLedgerId),
        theme: CashewTheme.dark(),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_ledger_detail_dark.png'),
      );
    });

    testWidgets('25 新建账本 renders Light + Dark goldens', (tester) async {
      final ctrl = await createController(
        httpClient: MockClient((_) async => jsonResponse({}, 500)),
      );
      await pumpScreen(
        tester,
        screen: LedgerFormScreen(controller: ctrl),
        theme: CashewTheme.light(),
      );
      expect(find.text('新建账本'), findsOneWidget);
      expect(find.text('封面图'), findsOneWidget);
      expect(find.text('类型'), findsOneWidget);
      expect(find.text('名称'), findsOneWidget);
      expect(find.text('保存'), findsOneWidget);
      expect(find.text('点此输入...'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_new_ledger_light.png'),
      );

      await pumpScreen(
        tester,
        screen: LedgerFormScreen(controller: ctrl),
        theme: CashewTheme.dark(),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_new_ledger_dark.png'),
      );
    });

    testWidgets('26 修改账本 renders Light golden prefilled', (tester) async {
      final ctrl = await createController(
        httpClient: MockClient((_) async => jsonResponse({}, 500)),
      );
      await pumpScreen(
        tester,
        screen: LedgerFormScreen(controller: ctrl, ledgerId: dailyLedgerId),
        theme: CashewTheme.light(),
      );
      expect(find.text('修改账本'), findsOneWidget);
      // Type row + name field both display the ledger name (cover art has no overlaid text per Figma 26).
      expect(find.text('日常账本'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_edit_ledger_light.png'),
      );
    });

    testWidgets('分类管理 renders expense/income segments and two-level rows', (
      tester,
    ) async {
      final ctrl = await createController(
        httpClient: MockClient((_) async => jsonResponse({}, 500)),
      );
      await pumpScreen(
        tester,
        screen: CashewCategoryManageScreen(
          controller: ctrl,
          ledgerId: dailyLedgerId,
        ),
        theme: CashewTheme.light(),
      );
      expect(find.text('支出'), findsOneWidget);
      expect(find.text('收入'), findsOneWidget);
      expect(find.text('餐饮'), findsOneWidget);
      // First root is expanded by default per Figma `28 分类管理 · 支出展开`.
      expect(find.text('堂食'), findsOneWidget);
      expect(find.text('添加子类'), findsOneWidget);
      expect(find.text('添加分类'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('0 账本空态 shows create + join entry points', (tester) async {
      final ctrl = await createController(
        httpClient: MockClient((_) async => jsonResponse({}, 500)),
        zeroLedgers: true,
      );
      await pumpScreen(
        tester,
        screen: CashewLedgersScreen(controller: ctrl),
        theme: CashewTheme.light(),
      );
      expect(find.text('还没有任何账本'), findsOneWidget);
      expect(
        find.byKey(const Key('ledgers_empty_create_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('ledgers_empty_join_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_11_zero_ledger_light.png'),
      );
    });

    testWidgets(
      'handles 360x800 narrow, 430x932 wide, 1.35 text scaling and long names with zero overflow',
      (tester) async {
        final configs = <(Size, double)>[
          (const Size(360, 800), 1.0),
          (const Size(390, 844), 1.35),
          (const Size(430, 932), 1.0),
        ];
        for (final (size, textScale) in configs) {
          await pumpScreen(
            tester,
            screen: const _LongNameLedgersProbe(),
            theme: CashewTheme.light(),
            size: size,
            textScale: textScale,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}

/// Probe screen reusing the real cover card layout with an extreme ledger name
/// to prove ellipsis + no overflow at all breakpoints.
class _LongNameLedgersProbe extends StatelessWidget {
  const _LongNameLedgersProbe();

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final cover in kCashewCoverPresets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CashewCoverArt(
                    coverKey: cover.key,
                    child: Text(
                      '这是一个非常非常长的家庭日常共享开销账本名称测试',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CashewTypography.cjk(
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
