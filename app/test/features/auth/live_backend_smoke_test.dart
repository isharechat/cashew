import 'dart:io';

import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Opt-in live backend E2E smoke test.
///
/// Runs when `CASHEW_LIVE_SERVER_URL` (and optionally `CASHEW_LIVE_INVITE_CODE`)
/// are set in the environment, exercising real `/api/v1/meta`,
/// `/api/v1/auth/register`, `/api/v1/auth/login`, `/api/v1/ledgers`, and
/// `/api/v1/ledgers/{id}/categories` with real file SQLite persistence.
void main() {
  final liveUrl = Platform.environment['CASHEW_LIVE_SERVER_URL'];
  final inviteCode = Platform.environment['CASHEW_LIVE_INVITE_CODE'];

  test(
    'live backend smoke: meta -> register -> SQLite restart -> login',
    () async {
      // flutter_test installs a blocking HttpOverrides by default; bypass it for live smoke.
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = previousOverrides);

      final tempDir = Directory.systemTemp.createTempSync('cashew_live_smoke_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final dbFile = File(p.join(tempDir.path, 'live_smoke.sqlite'));
      final email =
          'smoke_${DateTime.now().millisecondsSinceEpoch}@example.com';
      const password = 'SmokePassword123!';

      final api = CashewApiClient();
      addTearDown(api.close);

      // 1. Connect & register against real backend
      final db1 = CashewDatabase.openFile(dbFile);
      final ctrl1 = CashewAppController(database: db1, apiClient: api);
      await ctrl1.initialize();

      final connected = await ctrl1.testServerConnection(liveUrl!);
      expect(
        connected,
        true,
        reason: 'connectionError=${ctrl1.connectionError}',
      );
      expect(ctrl1.verifiedMeta, isNotNull);

      final registered = await ctrl1.register(
        email: email,
        password: password,
        nickname: '冒烟测试',
        inviteCode: inviteCode,
      );
      expect(registered, true, reason: 'authError=${ctrl1.authError}');
      expect(ctrl1.isAuthenticated, true);
      expect(ctrl1.ledgers, isNotEmpty);
      expect(ctrl1.categories, isNotEmpty);

      final persistedInstanceId = ctrl1.activeSession!.instanceId;
      await ctrl1.setThemePreference(AppThemePreference.dark);
      await db1.close();

      // 2. Reopen SQLite file and verify restart persistence + FK integrity
      final db2 = CashewDatabase.openFile(dbFile);
      addTearDown(db2.close);
      final fkViolations = await db2
          .customSelect('PRAGMA foreign_key_check')
          .get();
      expect(fkViolations, isEmpty);

      final ctrl2 = CashewAppController(database: db2, apiClient: api);
      await ctrl2.initialize();
      expect(ctrl2.isAuthenticated, true);
      expect(ctrl2.activeSession!.instanceId, persistedInstanceId);
      expect(ctrl2.themePreference, AppThemePreference.dark);
      expect(ctrl2.ledgers, isNotEmpty);
      expect(ctrl2.categories, isNotEmpty);

      // 3. Logout & re-login against real backend
      await ctrl2.logout();
      expect(ctrl2.isAuthenticated, false);
      expect(await ctrl2.testServerConnection(liveUrl), true);
      final loggedIn = await ctrl2.login(email: email, password: password);
      expect(loggedIn, true, reason: 'authError=${ctrl2.authError}');
      expect(ctrl2.isAuthenticated, true);
      expect(ctrl2.ledgers, isNotEmpty);
      expect(ctrl2.categories, isNotEmpty);
    },
    skip: liveUrl == null || liveUrl.isEmpty
        ? 'Set CASHEW_LIVE_SERVER_URL to run live backend smoke test'
        : false,
  );
}
