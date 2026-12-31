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
  group('Minimal account management flow (Ticket 04)', () {
    late CashewDatabase db;
    late CashewAppController controller;

    setUp(() async {
      db = CashewDatabase.inMemory();
      final sessions = SessionStorageRepository(db);
      await sessions.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: '00000000-0000-4000-8000-000000000001',
          userId: '11111111-1111-4111-8111-111111111111',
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
              id: '22222222-2222-4222-8222-222222222222',
              name: '日常账本',
              ledgerType: 'daily',
              coverKey: 'night_meadow',
              isInitial: true,
              ledgerVersion: '1',
              contentEpoch: '1',
              createdAt: '2026-03-01T08:00:00+08:00',
              updatedAt: '2026-03-01T08:00:00+08:00',
              deletedAt: null,
            ),
            membership: LedgerMemberDto(
              ledgerId: '22222222-2222-4222-8222-222222222222',
              userId: '11111111-1111-4111-8111-111111111111',
              nickname: 'Alice',
              role: 'owner',
              status: 'active',
              membershipEpoch: '1',
              hiddenAt: null,
              joinedAt: '2026-03-01T08:00:00+08:00',
            ),
          ),
        ],
        categoriesByLedger: const {},
      );

      final apiClient = CashewApiClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      controller = CashewAppController(database: db, apiClient: apiClient);
      await controller.initialize();
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
      'creates accounts, rejects duplicates, opens monthly detail and edits with the shared form',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(CashewApp(controller: controller));
        await tester.pumpAndSettle();

        // Switch to 资产 tab on FloatingDock
        await tester.tap(find.text('资产'));
        await tester.pumpAndSettle();

        expect(find.text('净资产'), findsOneWidget);
        expect(
          find.byKey(const Key('asset_add_account_button')),
          findsOneWidget,
        );

        // 1. Add included fund account via 3-step flow (`20` -> `21` -> `22`): 招行储蓄卡 ¥5,000.00
        await tester.tap(find.byKey(const Key('asset_add_account_button')));
        await tester.pumpAndSettle();

        // Ensure v1 exclusion: 添加分期 must NOT exist
        expect(find.text('添加分期'), findsNothing);

        await tester.tap(find.byKey(const Key('asset_type_bank_card')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('bank_option_bank_cmb')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('account_form_name_input')),
          '招行储蓄卡',
        );
        await tester.tap(find.byKey(const Key('account_form_balance_input')));
        await tester.pumpAndSettle();
        for (final ch in '5000.00'.split('')) {
          await tester.tap(find.byKey(Key('keypad_key_$ch')));
        }
        await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account_form_save_button')));
        await tester.pumpAndSettle();

        expect(find.text('招行储蓄卡'), findsOneWidget);
        expect(find.byKey(const Key('asset_net_worth_value')), findsOneWidget);
        expect(
          (tester.widget(
            find.byKey(const Key('asset_net_worth_value')),
          ) as Text).data,
          '¥5,000.00',
        );

        // 2. Add excluded fund account: 代管父母卡 ¥9,000.00 (include_in_net_worth = false)
        await tester.tap(find.byKey(const Key('asset_add_account_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('asset_type_bank_card')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('bank_option_bank_boc')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('account_form_name_input')),
          '代管父母卡',
        );
        await tester.tap(find.byKey(const Key('account_form_balance_input')));
        await tester.pumpAndSettle();
        for (final ch in '9000.00'.split('')) {
          await tester.tap(find.byKey(Key('keypad_key_$ch')));
        }
        await tester.tap(find.byKey(const Key('balance_keypad_confirm_btn')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('account_form_include_net_worth_switch')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account_form_save_button')));
        await tester.pumpAndSettle();

        // Net worth MUST remain ¥5,000.00 while 代管父母卡 is listed with ¥9,000.00
        expect(find.text('代管父母卡'), findsOneWidget);
        expect(
          (tester.widget(
            find.byKey(const Key('asset_net_worth_value')),
          ) as Text).data,
          '¥5,000.00',
        );

        // 3. Duplicate name is rejected with inline error
        await tester.tap(find.byKey(const Key('asset_add_account_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('asset_type_cash')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('account_form_name_input')),
          '招行储蓄卡',
        );
        await tester.tap(find.byKey(const Key('account_form_save_button')));
        await tester.pumpAndSettle();
        expect(find.textContaining('已存在同名账户'), findsOneWidget);

        // Navigate back to asset overview
        await tester.tap(find.byKey(const Key('account_form_back_btn')));
        await tester.pumpAndSettle();

        // Account details now expose only statistics, edit and monthly history.
        await tester.tap(find.text('招行储蓄卡'));
        await tester.pumpAndSettle();
        expect(find.text('暂无账户流水'), findsOneWidget);
        expect(find.byKey(const Key('asset_detail_stats_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('asset_detail_edit_btn')));
        await tester.pumpAndSettle();
        expect(find.text('编辑资产-银行卡'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('account_form_balance_value')))
              .data,
          '¥5,000.00',
        );
        await tester.enterText(
          find.byKey(const Key('account_form_name_input')),
          '招行工资卡',
        );
        await tester.tap(find.byKey(const Key('account_form_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('招行工资卡'), findsOneWidget);
        expect(find.text('¥5,000.00'), findsOneWidget);
        await tester.tap(find.byKey(const Key('asset_detail_back_btn')));
        await tester.pumpAndSettle();
        expect(find.text('招行工资卡'), findsOneWidget);
        expect(
          (tester.widget(
            find.byKey(const Key('asset_net_worth_value')),
          ) as Text).data,
          '¥5,000.00',
        );
      },
    );
  });
}
