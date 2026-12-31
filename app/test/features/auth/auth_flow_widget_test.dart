import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/app.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  group('Pre-login server setup -> auth -> persistent shell flow', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('cashew_auth_flow_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
      'blocks login with explicit error when server is unreachable or minimum_client_version is higher',
      (tester) async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);

        var mode = 'unreachable';
        final mockHttp = MockClient((request) async {
          if (mode == 'unreachable') {
            throw const SocketException('Connection refused');
          }
          return http.Response(
            jsonEncode({
              'instance_id': 'inst-999',
              'protocol_version': 1,
              'minimum_client_version': '2.0.0',
              'sync_epoch': '1',
              'health': 'ok',
              'timezone': 'Asia/Shanghai',
              'currency': 'CNY',
              'open_registration': false,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final controller = CashewAppController(
          database: db,
          apiClient: CashewApiClient(
            httpClient: mockHttp,
            clientVersion: '1.0.0',
          ),
        );
        await controller.initialize();

        await tester.pumpWidget(CashewApp(controller: controller));
        await tester.pumpAndSettle();

        // Main login screen focuses on Logo, Account, Password, Login button,
        // and bottom Server Settings entry (URL editor lives in the drawer).
        expect(find.byKey(const Key('login_brand_logo')), findsOneWidget);
        expect(find.byKey(const Key('auth_email_input')), findsOneWidget);
        expect(find.byKey(const Key('auth_password_input')), findsOneWidget);
        expect(find.byKey(const Key('auth_submit_button')), findsOneWidget);
        expect(
          find.byKey(const Key('login_server_settings_button')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('server_url_input')), findsNothing);

        // Submitting without server configured guides user to Server Settings.
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('auth_error_banner')), findsOneWidget);
        expect(find.textContaining('服务器设置'), findsWidgets);

        final serverBtn = find.byKey(const Key('login_server_settings_button'));
        await tester.ensureVisible(serverBtn);
        await tester.pumpAndSettle();
        await tester.tap(serverBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('prelogin_server_settings_sheet')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('server_url_input')),
          'http://127.0.0.1:8080',
        );
        await tester.tap(find.byKey(const Key('test_connection_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('connection_error_banner')),
          findsOneWidget,
        );
        expect(find.textContaining('无法连接服务器'), findsOneWidget);
        expect(controller.verifiedMeta, isNull);

        // Now simulate incompatible minimum_client_version
        mode = 'upgrade';
        await tester.tap(find.byKey(const Key('test_connection_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('connection_error_banner')),
          findsOneWidget,
        );
        expect(find.textContaining('最低版本为 v2.0.0'), findsOneWidget);
        expect(controller.verifiedMeta, isNull);
      },
    );

    testWidgets(
      'connects, registers with invite code, persists to real file SQLite, hides URL editor, and preserves theme across restart',
      (tester) async {
        final dbFile = File(p.join(tempDir.path, 'cashew_e2e.sqlite'));
        final mockHttp = _buildHappyPathServerMock();

        // Session 1: pre-login -> register -> switch theme to Dark
        final db1 = CashewDatabase.openFile(dbFile);
        final ctrl1 = CashewAppController(
          database: db1,
          apiClient: CashewApiClient(httpClient: mockHttp),
        );
        await ctrl1.initialize();

        await tester.pumpWidget(CashewApp(controller: ctrl1));
        await tester.pumpAndSettle();

        // Open bottom Server Settings drawer, verify & save server URL
        final serverBtn = find.byKey(const Key('login_server_settings_button'));
        await tester.ensureVisible(serverBtn);
        await tester.pumpAndSettle();
        await tester.tap(serverBtn);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('server_url_input')),
          'http://127.0.0.1:8080',
        );
        await tester.tap(find.byKey(const Key('test_connection_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('connection_success_banner')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('save_server_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('prelogin_server_settings_sheet')),
          findsNothing,
        );
        expect(find.text('127.0.0.1:8080'), findsOneWidget);

        // Switch to Register mode via bottom link
        await tester.tap(find.byKey(const Key('auth_toggle_mode_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('auth_email_input')),
          'xiaoman@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_input')),
          'SecretPass123!',
        );
        await tester.enterText(
          find.byKey(const Key('auth_nickname_input')),
          '钱小满',
        );
        await tester.enterText(
          find.byKey(const Key('auth_invite_input')),
          'CASHEW-2026',
        );

        final submitBtn = find.byKey(const Key('auth_submit_button'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        // Now inside authenticated 1:1 Figma Bill Home shell:
        expect(find.text('日常账本'), findsOneWidget);
        expect(find.byKey(const Key('bill_date_pill')), findsOneWidget);
        expect(find.byKey(const Key('bill_profile_button')), findsOneWidget);
        // Strict invariant: pre-login server URL editor is no longer exposed
        expect(find.byKey(const Key('server_url_input')), findsNothing);

        // Open `08 我的` (`3:1055`), verify nickname & switch theme to Dark
        await tester.tap(find.byKey(const Key('bill_profile_button')));
        await tester.pumpAndSettle();
        expect(find.text('钱小满'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('profile_row_theme')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('profile_row_theme')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('theme_option_dark')));
        await tester.pumpAndSettle();
        expect(ctrl1.themePreference, AppThemePreference.dark);

        // Return to Bill Home
        await tester.tap(find.byKey(const Key('profile_back_btn')));
        await tester.pumpAndSettle();

        // Exercise FloatingDock + FAB (`02 记一笔`) and QianjiKeypad (12.5 + 7.5 = 20.00)
        await tester.tap(find.byKey(const Key('dock_fab_add')));
        await tester.pumpAndSettle();
        expect(find.text('餐饮'), findsOneWidget);
        for (final k in ['1', '2', '.', '5', '+', '7', '.', '5']) {
          await tester.tap(find.byKey(Key('keypad_key_$k')));
          await tester.pump();
        }
        await tester.tap(find.byKey(const Key('keypad_key_save')));
        await tester.pumpAndSettle();
        expect(find.text('20.00'), findsOneWidget);

        // Unmount and close real SQLite file (simulating full app restart)
        await tester.pumpWidget(const SizedBox.shrink());
        await db1.close();

        // Session 2: reopen real SQLite file and verify restored session, ledger, categories & Dark theme
        final db2 = CashewDatabase.openFile(dbFile);
        addTearDown(db2.close);
        final ctrl2 = CashewAppController(
          database: db2,
          apiClient: CashewApiClient(httpClient: mockHttp),
        );
        await ctrl2.initialize();

        expect(ctrl2.isAuthenticated, true);
        expect(ctrl2.themePreference, AppThemePreference.dark);
        expect(ctrl2.ledgers, hasLength(1));
        expect(ctrl2.categories, hasLength(2));

        await tester.pumpWidget(CashewApp(controller: ctrl2));
        await tester.pumpAndSettle();

        expect(find.text('日常账本'), findsOneWidget);
        expect(find.byKey(const Key('server_url_input')), findsNothing);
        await tester.tap(find.byKey(const Key('bill_profile_button')));
        await tester.pumpAndSettle();
        expect(find.text('钱小满'), findsOneWidget);
      },
    );
  });
}

MockClient _buildHappyPathServerMock() {
  const ledgerId = '00000000-0000-4000-8000-000000000001';
  const userId = '00000000-0000-4000-8000-000000000002';
  const instanceId = 'inst-abc12345';

  return MockClient((request) async {
    if (request.url.path == '/api/v1/meta') {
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
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.url.path == '/api/v1/auth/register') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['invite_code'], 'CASHEW-2026');
      return http.Response(
        jsonEncode({
          'access_token': 'acc-token-1',
          'refresh_token': 'ref-token-1',
          'token_type': 'Bearer',
          'expires_in_seconds': 3600,
          'instance_id': instanceId,
          'sync_epoch': '1',
          'auth_epoch': '1',
          'user': {
            'id': userId,
            'email': 'xiaoman@example.com',
            'nickname': '钱小满',
            'is_admin': false,
            'created_at': '2026-12-26T10:00:00+08:00',
          },
          'initial_ledger': {
            'ledger': {
              'id': ledgerId,
              'name': '日常账本',
              'ledger_type': 'personal',
              'cover_key': 'electric_blue',
              'is_initial': true,
              'ledger_version': '1',
              'content_epoch': '1',
              'created_at': '2026-12-26T10:00:00+08:00',
              'updated_at': '2026-12-26T10:00:00+08:00',
              'deleted_at': null,
            },
            'membership': {
              'ledger_id': ledgerId,
              'user_id': userId,
              'nickname': '钱小满',
              'role': 'owner',
              'status': 'active',
              'membership_epoch': '1',
              'hidden_at': null,
              'joined_at': '2026-12-26T10:00:00+08:00',
            },
          },
        }),
        201,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.url.path == '/api/v1/ledgers') {
      return http.Response(
        jsonEncode({
          'ledgers': [
            {
              'ledger': {
                'id': ledgerId,
                'name': '日常账本',
                'ledger_type': 'personal',
                'cover_key': 'electric_blue',
                'is_initial': true,
                'ledger_version': '1',
                'content_epoch': '1',
                'created_at': '2026-12-26T10:00:00+08:00',
                'updated_at': '2026-12-26T10:00:00+08:00',
                'deleted_at': null,
              },
              'membership': {
                'ledger_id': ledgerId,
                'user_id': userId,
                'nickname': '钱小满',
                'role': 'owner',
                'status': 'active',
                'membership_epoch': '1',
                'hidden_at': null,
                'joined_at': '2026-12-26T10:00:00+08:00',
              },
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.url.path == '/api/v1/ledgers/$ledgerId/categories') {
      return http.Response(
        jsonEncode({
          'categories': [
            {
              'id': '00000000-0000-4000-8000-000000000010',
              'ledger_id': ledgerId,
              'kind': 'expense',
              'parent_id': null,
              'name': '餐饮',
              'icon': 'utensils',
              'sort': 1,
              'archived_at': null,
              'created_at': '2026-12-26T10:00:00+08:00',
              'updated_at': '2026-12-26T10:00:00+08:00',
              'deleted_at': null,
              'last_seq': '1',
            },
            {
              'id': '00000000-0000-4000-8000-000000000020',
              'ledger_id': ledgerId,
              'kind': 'income',
              'parent_id': null,
              'name': '工资',
              'icon': 'wallet',
              'sort': 1,
              'archived_at': null,
              'created_at': '2026-12-26T10:00:00+08:00',
              'updated_at': '2026-12-26T10:00:00+08:00',
              'deleted_at': null,
              'last_seq': '2',
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    return http.Response('not found', 404);
  });
}
