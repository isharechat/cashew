import 'dart:convert';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/profile/account_security_screen.dart';
import 'package:cashew_app/features/profile/pending_sync_screen.dart';
import 'package:cashew_app/features/profile/profile_screen.dart';
import 'package:cashew_app/features/profile/registration_invites_screen.dart';
import 'package:cashew_app/features/profile/server_settings_sheet.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/golden_fonts.dart';

void main() {
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const ledgerId = 'cccccccc-0000-4000-8000-000000000001';
  const catFoodId = '33333333-3333-4333-8333-333333333333';
  const accAId = 'aaaaaaaa-0000-4000-8000-000000000010';
  const serverUrl = 'https://sync.example.com';

  setUpAll(() async {
    await loadGoldenFonts();
  });

  http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  Future<CashewAppController> createLoggedInController({
    required MockClient httpClient,
    bool isAdmin = true,
  }) async {
    final db = CashewDatabase.inMemory();
    final sessionRepo = SessionStorageRepository(db);
    await sessionRepo.saveAuthenticatedBootstrap(
      session: PersistedSessionInput(
        instanceId: instanceId,
        userId: userId,
        serverUrl: serverUrl,
        email: 'admin@example.com',
        nickname: '钱小满',
        isAdmin: isAdmin,
        userCreatedAt: '2026-01-01T00:00:00+08:00',
        syncEpoch: '1',
        authEpoch: '1',
        protocolVersion: 1,
        minimumClientVersion: '1.0.0',
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
      ),
      ledgers: const [
        LedgerSummaryDto(
          ledger: LedgerDto(
            id: ledgerId,
            name: '日常账本',
            ledgerType: 'daily',
            coverKey: 'night_meadow',
            isInitial: true,
            ledgerVersion: '1',
            contentEpoch: '1',
            createdAt: '2026-01-01T00:00:00+08:00',
            updatedAt: '2026-01-01T00:00:00+08:00',
            deletedAt: null,
          ),
          membership: LedgerMemberDto(
            ledgerId: ledgerId,
            userId: userId,
            nickname: '钱小满',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: '2026-01-01T00:00:00+08:00',
          ),
        ),
      ],
      categoriesByLedger: const {
        ledgerId: [
          CategoryDto(
            id: catFoodId,
            ledgerId: ledgerId,
            kind: 'expense',
            parentId: null,
            name: '餐饮',
            icon: 'food',
            sort: 0,
            archivedAt: null,
            createdAt: '2026-01-01T00:00:00+08:00',
            updatedAt: '2026-01-01T00:00:00+08:00',
            deletedAt: null,
            lastSeq: '1',
          ),
        ],
      },
    );

    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: accAId,
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'cash',
            iconKey: 'cash',
            name: '招商银行',
            openingBalanceCent: const Value(50000),
            openingEffectiveDate: const Value('2026-01-01'),
            createdAt: '2026-01-01T00:00:00+08:00',
            updatedAt: '2026-01-01T00:00:00+08:00',
            lastSeq: const Value('1'),
          ),
        );

    final ctrl = CashewAppController(
      database: db,
      apiClient: CashewApiClient(httpClient: httpClient),
    );
    await ctrl.initialize();
    return ctrl;
  }

  Widget wrapSheetOnCanvas({
    required ThemeData theme,
    required Widget sheet,
    double textScale = 1.0,
  }) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        backgroundColor: theme.brightness == Brightness.dark
            ? const Color(0xFF0F131A)
            : const Color(0xFFF4F7FC),
        body: Stack(
          children: [
            Positioned.fill(
              child: Container(
                color: theme.brightness == Brightness.dark
                    ? const Color(0x99000000)
                    : const Color(0x610F172A),
              ),
            ),
            Align(alignment: Alignment.bottomCenter, child: sheet),
          ],
        ),
      ),
    );
  }

  group('27 服务器设置 · 底部弹窗 (20:4612) Fidelity & Behavior', () {
    testWidgets(
      'renders 390x844 Light golden matching 20:4612 read-only spec',
      (tester) async {
        tester.view.physicalSize = const Size(390 * 2, 844 * 2);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapSheetOnCanvas(
            theme: CashewTheme.light(),
            sheet: ServerSettingsSheet(
              serverUrl: serverUrl,
              initialConnectionResult: (
                ok: true,
                message: '连接正常（协议 v1 · ok）',
                issue: null,
              ),
              onTestConnection: () async =>
                  (ok: true, message: '连接正常（协议 v1 · ok）', issue: null),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify read-only contract: no TextField, no Save button, clear logout hint
        expect(find.byType(TextField), findsNothing);
        expect(find.text('保存'), findsNothing);
        expect(find.text(serverUrl), findsOneWidget);
        expect(find.text('连接正常'), findsWidgets);
        expect(
          find.byKey(const Key('server_settings_switch_hint')),
          findsOneWidget,
        );

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'goldens/ticket_07_server_settings_20_4612_light.png',
          ),
        );
      },
    );

    testWidgets('renders 390x844 Dark golden matching 20:4612 Dark AA spec', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrapSheetOnCanvas(
          theme: CashewTheme.dark(),
          sheet: ServerSettingsSheet(
            serverUrl: serverUrl,
            initialConnectionResult: (
              ok: true,
              message: '连接正常（协议 v1 · ok）',
              issue: null,
            ),
            onTestConnection: () async =>
                (ok: true, message: '连接正常（协议 v1 · ok）', issue: null),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ticket_07_server_settings_20_4612_dark.png'),
      );
    });

    testWidgets(
      'tests connection live and passes 360x800, 430x932, 1.3x scale & long URL with zero overflow',
      (tester) async {
        var tested = false;
        final sizes = <(Size, double)>[
          (const Size(360, 800), 1.0),
          (const Size(390, 844), 1.3),
          (const Size(430, 932), 1.0),
        ];

        for (final (size, scale) in sizes) {
          tester.view.physicalSize = Size(size.width * 2, size.height * 2);
          tester.view.devicePixelRatio = 2.0;
          await tester.pumpWidget(
            wrapSheetOnCanvas(
              theme: CashewTheme.light(),
              textScale: scale,
              sheet: ServerSettingsSheet(
                serverUrl: 'https://cashew-self-hosted-long-domain.example.com:8443/api',
                onTestConnection: () async {
                  tested = true;
                  return (ok: true, message: '连接正常（协议 v1 · ok）', issue: null);
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await tester.tap(find.byKey(const Key('server_settings_test_btn')));
        await tester.pumpAndSettle();
        expect(tested, isTrue);
        expect(
          find.byKey(const Key('server_settings_test_result')),
          findsOneWidget,
        );
        expect(find.text('连接正常（协议 v1 · ok）'), findsOneWidget);
        tester.view.reset();
      },
    );
  });

  group('PendingSyncScreen & AccountSecurityScreen Widget Tests', () {
    testWidgets(
      'PendingSyncScreen shows 3 categories, enforces tombstone actions, and resolves conflicts cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(390 * 2, 844 * 2);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        final ctrl = await createLoggedInController(
          httpClient: MockClient((_) async => jsonResponse({})),
        );
        addTearDown(() => ctrl.database.close());

        // Insert 1 BASE_SEQ_CONFLICT + 1 TOMBSTONE_CONFLICT + 1 AUTH_EPOCH_MISMATCH
        await ctrl.database
            .into(ctrl.database.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft-base-seq',
                instanceId: instanceId,
                userId: userId,
                category: 'business_conflict',
                scope: 'ledger',
                entityType: 'transaction',
                operation: 'update',
                entityId: 'tx-1',
                ledgerId: const Value(ledgerId),
                localPayloadJson: jsonEncode({
                  'amount_cent': 99999999999,
                  'note': '超长中文备注测试：家庭年度大型采购预算分摊明细与发票归档',
                  'biz_date': '2026-12-26',
                }),
                serverRecordJson: Value(
                  jsonEncode({
                    'amount_cent': 6899,
                    'note': '服务端版本备注',
                    'biz_date': '2026-12-25',
                    'last_seq': '14',
                  }),
                ),
                serverLatestSeq: const Value('14'),
                errorCode: 'BASE_SEQ_CONFLICT',
                errorMessage: '版本冲突',
                createdAt: '2026-12-26T10:00:00Z',
                updatedAt: '2026-12-26T10:00:00Z',
              ),
            );
        await ctrl.database
            .into(ctrl.database.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft-tomb',
                instanceId: instanceId,
                userId: userId,
                category: 'business_conflict',
                scope: 'ledger',
                entityType: 'transaction',
                operation: 'update',
                entityId: 'tx-2',
                ledgerId: const Value(ledgerId),
                localPayloadJson: jsonEncode({
                  'type': 'expense',
                  'amount_cent': 4500,
                  'account_id': accAId,
                  'category_id': catFoodId,
                  'biz_date': '2026-12-26',
                  'note': '墓碑冲突测试',
                }),
                serverDeleted: const Value(true),
                errorCode: 'TOMBSTONE_CONFLICT',
                errorMessage: '服务端已软删',
                createdAt: '2026-12-26T10:01:00Z',
                updatedAt: '2026-12-26T10:01:00Z',
              ),
            );
        await ctrl.database
            .into(ctrl.database.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft-epoch',
                instanceId: instanceId,
                userId: userId,
                category: 'auth_or_epoch',
                scope: 'ledger',
                entityType: 'transaction',
                operation: 'create',
                entityId: 'tx-3',
                ledgerId: const Value(ledgerId),
                localPayloadJson: jsonEncode({'note': '代次隔离草稿'}),
                errorCode: 'SYNC_EPOCH_MISMATCH',
                errorMessage: '代次已变化',
                createdAt: '2026-12-26T10:02:00Z',
                updatedAt: '2026-12-26T10:02:00Z',
              ),
            );
        await ctrl.reloadPendingConflicts();

        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CashewTheme.light(),
            home: PendingSyncScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('¥999,999,999.99'), findsOneWidget);
        // Tombstone card must ONLY have Discard & Save as New (no Keep Local)
        expect(
          find.byKey(const Key('conflict_keep_local_draft-tomb')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('conflict_save_new_draft-tomb')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('conflict_discard_draft-tomb')),
          findsOneWidget,
        );

        // Tap Keep Server on base_seq conflict -> card removed cleanly
        await tester.tap(
          find.byKey(const Key('conflict_keep_server_draft-base-seq')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('conflict_card_draft-base-seq')),
          findsNothing,
        );

        // Switch to auth_or_epoch tab
        await tester.tap(find.byKey(const Key('pending_tab_auth_or_epoch')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('conflict_card_draft-epoch')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'AccountSecurityScreen handles change password, admin invite generate/revoke, and unsent-draft logout warning',
      (tester) async {
        tester.view.physicalSize = const Size(390 * 2, 844 * 2);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        var changePasswordCalled = false;
        var inviteRevoked = false;

        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/auth/change-password')) {
            changePasswordCalled = true;
            return jsonResponse({'ok': true, 'revoked_all_sessions': true});
          }
          if (req.url.path.endsWith('/admin/registration-invites') &&
              req.method == 'GET') {
            return jsonResponse({'invites': <Object>[]});
          }
          if (req.url.path.endsWith('/admin/registration-invites') &&
              req.method == 'POST') {
            return jsonResponse({
              'id': 'inv-1',
              'code': 'CASHEW-2026',
              'note': '家人使用',
              'created_by': userId,
              'created_at': '2026-12-26T10:00:00+08:00',
              'expires_at': null,
              'revoked_at': null,
              'used_count': 0,
            }, 201);
          }
          if (req.url.path.endsWith(
            '/admin/registration-invites/inv-1/revoke',
          )) {
            inviteRevoked = true;
            return jsonResponse({
              'id': 'inv-1',
              'code': 'CASHEW-2026',
              'note': '家人使用',
              'created_by': userId,
              'created_at': '2026-12-26T10:00:00+08:00',
              'expires_at': null,
              'revoked_at': '2026-12-26T10:05:00+08:00',
              'used_count': 0,
            });
          }
          if (req.url.path.endsWith('/auth/logout')) {
            return jsonResponse({'ok': true});
          }
          return http.Response('Not found', 404);
        });

        final ctrl = await createLoggedInController(
          httpClient: mockHttp,
          isAdmin: true,
        );
        addTearDown(() => ctrl.database.close());

        // Seed 1 unsent draft to trigger strong logout warning
        await ctrl.database
            .into(ctrl.database.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'unsent-1',
                instanceId: instanceId,
                userId: userId,
                category: 'business_conflict',
                scope: 'ledger',
                entityType: 'transaction',
                operation: 'create',
                entityId: 'tx-unsent',
                ledgerId: const Value(ledgerId),
                localPayloadJson: '{}',
                errorCode: 'CONFLICT',
                errorMessage: 'conflict',
                createdAt: '2026-12-26T10:00:00Z',
                updatedAt: '2026-12-26T10:00:00Z',
              ),
            );
        await ctrl.reloadPendingConflicts();

        // 1. AccountSecurityScreen handles change password only (no invites/logout clutter)
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CashewTheme.light(),
            home: AccountSecurityScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('invite_create_btn')), findsNothing);
        expect(find.byKey(const Key('security_logout_btn')), findsNothing);

        await tester.enterText(
          find.byKey(const Key('security_current_password')),
          'OldPass123!',
        );
        await tester.enterText(
          find.byKey(const Key('security_new_password')),
          'NewPass456!',
        );
        await tester.enterText(
          find.byKey(const Key('security_confirm_password')),
          'NewPass456!',
        );
        await tester.tap(find.byKey(const Key('security_change_password_btn')));
        await tester.pumpAndSettle();
        expect(changePasswordCalled, isTrue);
        expect(find.textContaining('全部设备会话已撤销'), findsOneWidget);

        // 2. RegistrationInvitesScreen handles admin create & revoke
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CashewTheme.light(),
            home: RegistrationInvitesScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('invite_create_btn')));
        await tester.pumpAndSettle();
        expect(find.text('CASHEW-2026'), findsOneWidget);

        await tester.tap(find.byKey(const Key('invite_revoke_inv-1')));
        await tester.pumpAndSettle();
        expect(inviteRevoked, isTrue);
        expect(find.text('家人使用 · 已使用 0 次 · 已撤销'), findsOneWidget);

        // 3. ProfileScreen bottom logout warning with unsent draft count -> confirm -> clears session
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CashewTheme.light(),
            home: ProfileScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('profile_logout_btn')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const Key('profile_unsent_badge')), findsNothing);
        expect(find.textContaining('未发草稿'), findsNothing);
        await tester.tap(find.byKey(const Key('profile_logout_btn')));
        await tester.pumpAndSettle();
        expect(find.text('存在未同步草稿，确认退出？'), findsOneWidget);

        await tester.tap(find.byKey(const Key('logout_confirm_btn')));
        await tester.pumpAndSettle();
        expect(ctrl.isAuthenticated, isFalse);
      },
    );
  });
}
