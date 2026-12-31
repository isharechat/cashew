import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/storage/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group('AccountRepository + CashewDatabase v2 real temp-file SQLite', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('cashew_acc_db_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<void> seedSession(CashewDatabase db) async {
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
        ledgers: const [],
        categoriesByLedger: const {},
      );
    }

    test('migrates real SQLite file from v1 to v2 creating local_accounts without data loss', () async {
      final dbFile = File(p.join(tempDir.path, 'cashew_v1_to_v2.sqlite'));

      // Construct an authentic v1 SQLite database
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('''
        CREATE TABLE local_preferences (
          pref_key TEXT NOT NULL PRIMARY KEY,
          pref_value TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
        CREATE TABLE server_sessions (
          instance_id TEXT NOT NULL,
          user_id TEXT NOT NULL,
          server_url TEXT NOT NULL,
          email TEXT NOT NULL,
          nickname TEXT NOT NULL,
          is_admin INTEGER NOT NULL DEFAULT 0,
          user_created_at TEXT NOT NULL,
          sync_epoch TEXT NOT NULL,
          auth_epoch TEXT NOT NULL,
          protocol_version INTEGER NOT NULL,
          minimum_client_version TEXT NOT NULL,
          access_token TEXT NOT NULL,
          refresh_token TEXT NOT NULL,
          is_active INTEGER NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL,
          PRIMARY KEY (instance_id, user_id)
        );
        CREATE TABLE sync_cursors (
          instance_id TEXT NOT NULL,
          user_id TEXT NOT NULL,
          scope_key TEXT NOT NULL,
          scope TEXT NOT NULL,
          ledger_id TEXT,
          sync_epoch TEXT NOT NULL,
          membership_epoch TEXT NOT NULL DEFAULT '0',
          content_epoch TEXT NOT NULL DEFAULT '0',
          last_seq TEXT NOT NULL DEFAULT '0',
          last_synced_at TEXT,
          last_sync_status TEXT NOT NULL DEFAULT 'initial',
          PRIMARY KEY (instance_id, user_id, scope_key, sync_epoch, membership_epoch),
          FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE
        );
        CREATE TABLE local_ledgers (
          id TEXT NOT NULL,
          instance_id TEXT NOT NULL,
          user_id TEXT NOT NULL,
          name TEXT NOT NULL,
          ledger_type TEXT NOT NULL,
          cover_key TEXT NOT NULL,
          is_initial INTEGER NOT NULL DEFAULT 0,
          ledger_version TEXT NOT NULL,
          content_epoch TEXT NOT NULL,
          role TEXT NOT NULL,
          membership_status TEXT NOT NULL,
          membership_epoch TEXT NOT NULL,
          hidden_at TEXT,
          joined_at TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          PRIMARY KEY (instance_id, user_id, id),
          FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE
        );
        CREATE TABLE local_categories (
          id TEXT NOT NULL,
          instance_id TEXT NOT NULL,
          user_id TEXT NOT NULL,
          ledger_id TEXT NOT NULL,
          kind TEXT NOT NULL,
          parent_id TEXT,
          name TEXT NOT NULL,
          icon TEXT NOT NULL,
          sort INTEGER NOT NULL DEFAULT 0,
          archived_at TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          last_seq TEXT NOT NULL,
          PRIMARY KEY (instance_id, user_id, id),
          CHECK (parent_id IS NULL OR parent_id <> id),
          FOREIGN KEY (instance_id, user_id, ledger_id) REFERENCES local_ledgers (instance_id, user_id, id) ON DELETE CASCADE,
          FOREIGN KEY (instance_id, user_id, parent_id) REFERENCES local_categories (instance_id, user_id, id)
        );
        CREATE TABLE outbox_mutations (
          mutation_id TEXT NOT NULL PRIMARY KEY,
          instance_id TEXT NOT NULL,
          user_id TEXT NOT NULL,
          scope TEXT NOT NULL,
          entity_type TEXT NOT NULL,
          operation TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          ledger_id TEXT,
          depends_on_json TEXT NOT NULL DEFAULT '[]',
          payload_json TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'pending',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE
        );
        INSERT INTO server_sessions (
          instance_id, user_id, server_url, email, nickname, is_admin, user_created_at,
          sync_epoch, auth_epoch, protocol_version, minimum_client_version,
          access_token, refresh_token, is_active, updated_at
        ) VALUES (
          '00000000-0000-4000-8000-000000000001',
          '11111111-1111-4111-8111-111111111111',
          'https://cashew.example.com', 'alice@example.com', 'Alice', 0,
          '2026-03-01T08:00:00+08:00', '1', '1', 1, '1.0.0', 'at', 'rt', 1,
          '2026-03-01T08:00:00+08:00'
        );
        PRAGMA user_version = 1;
      ''');
      raw.close();

      // Open with drift at v2 -> runs onUpgrade(from: 1, to: 2)
      final db = CashewDatabase.openFile(dbFile);
      expect(await db.isForeignKeysEnabled(), isTrue);
      final session = await SessionStorageRepository(db).getActiveSession();
      expect(session?.email, 'alice@example.com');

      final repo = AccountRepository(db);
      final created = await repo.createAccountOffline(
        instanceId: '00000000-0000-4000-8000-000000000001',
        userId: '11111111-1111-4111-8111-111111111111',
        accountId: '44444444-4444-4444-8444-444444444401',
        mutationId: '33333333-3333-4333-8333-333333333301',
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_cmb',
        name: '招行储蓄卡',
        includeInNetWorth: true,
        openingBalanceCent: 500000,
        clientCreatedBizDate: '2026-03-10',
        nowIso: '2026-03-10T12:00:00+08:00',
      );
      expect(created.openingEffectiveDate, '2026-03-10');
      expect(await db.runForeignKeyCheck(), isEmpty);
      await db.close();
    });

    test('atomic offline CRUD, personal outbox chaining, balance version separation, and restart persistence', () async {
      final dbFile = File(p.join(tempDir.path, 'cashew_acc_restart.sqlite'));
      final db1 = CashewDatabase.openFile(dbFile);
      await seedSession(db1);
      final repo1 = AccountRepository(db1);

      const instanceId = '00000000-0000-4000-8000-000000000001';
      const userId = '11111111-1111-4111-8111-111111111111';

      // 1. Create 0-balance account -> openingEffectiveDate MUST be null
      final zeroAcc = await repo1.createAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: '44444444-4444-4444-8444-444444444401',
        mutationId: '33333333-3333-4333-8333-333333333301',
        accountGroup: 'fund',
        subType: 'cash',
        iconKey: 'cash',
        name: '  零钱现金  ',
        includeInNetWorth: false,
        openingBalanceCent: 0,
        clientCreatedBizDate: '2026-03-10',
        nowIso: '2026-03-10T09:00:00+08:00',
      );
      expect(zeroAcc.name, '零钱现金');
      expect(zeroAcc.openingEffectiveDate, isNull);
      expect(zeroAcc.accountBalanceVersion, '1');

      // 2. Duplicate trimmed name fails locally
      await expectLater(
        repo1.createAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: '44444444-4444-4444-8444-444444444402',
          mutationId: '33333333-3333-4333-8333-333333333302',
          accountGroup: 'fund',
          subType: 'cash',
          iconKey: 'cash',
          name: '零钱现金',
          includeInNetWorth: true,
          openingBalanceCent: 1000,
          clientCreatedBizDate: '2026-03-10',
          nowIso: '2026-03-10T09:01:00+08:00',
        ),
        throwsA(
          isA<AccountStorageException>().having(
            (e) => e.errorCode,
            'errorCode',
            'ACCOUNT_NAME_CONFLICT',
          ),
        ),
      );

      // 3. Create non-zero fund account
      final bankAcc = await repo1.createAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: '44444444-4444-4444-8444-444444444403',
        mutationId: '33333333-3333-4333-8333-333333333303',
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_cmb',
        name: '招行卡',
        note: '工资',
        includeInNetWorth: true,
        openingBalanceCent: 100000,
        clientCreatedBizDate: '2026-03-10',
        nowIso: '2026-03-10T09:02:00+08:00',
      );
      expect(bankAcc.openingEffectiveDate, '2026-03-10');

      // 4. Metadata-only edit does NOT increment accountBalanceVersion, chains depends_on
      final renamed = await repo1.updateAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: bankAcc.id,
        mutationId: '33333333-3333-4333-8333-333333333304',
        name: '招行主卡',
        iconKey: 'bank_cmb',
        note: '主卡备注',
        includeInNetWorth: true,
        openingBalanceCent: 100000,
        openingEffectiveDate: '2026-03-10',
        sort: 1,
        nowIso: '2026-03-10T09:03:00+08:00',
      );
      expect(renamed.accountBalanceVersion, '1');

      // 5. Opening balance edit DOES increment accountBalanceVersion (1 -> 2)
      final rebalanced = await repo1.updateAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: bankAcc.id,
        mutationId: '33333333-3333-4333-8333-333333333305',
        name: '招行主卡',
        iconKey: 'bank_cmb',
        note: '主卡备注',
        includeInNetWorth: true,
        openingBalanceCent: 120000,
        openingEffectiveDate: '2026-03-01',
        sort: 1,
        nowIso: '2026-03-10T09:04:00+08:00',
      );
      expect(rebalanced.accountBalanceVersion, '2');
      expect(rebalanced.openingEffectiveDate, '2026-03-01');

      // 6. Referenced account blocks soft-delete, allows archive
      await expectLater(
        repo1.deleteAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: bankAcc.id,
          mutationId: '33333333-3333-4333-8333-333333333306',
          hasReferences: true,
          nowIso: '2026-03-10T09:05:00+08:00',
        ),
        throwsA(
          isA<AccountStorageException>().having(
            (e) => e.errorCode,
            'errorCode',
            'ENTITY_REFERENCED_ARCHIVE_ONLY',
          ),
        ),
      );

      final archived = await repo1.archiveAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: bankAcc.id,
        mutationId: '33333333-3333-4333-8333-333333333307',
        nowIso: '2026-03-10T09:06:00+08:00',
      );
      expect(archived.archivedAt, isNotNull);

      // 6b. Restore archived account -> clears archivedAt and enqueues unarchive outbox chained to archive
      final restoredAccount = await repo1.restoreAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: bankAcc.id,
        mutationId: '33333333-3333-4333-8333-333333333310',
        nowIso: '2026-03-10T09:06:30+08:00',
      );
      expect(restoredAccount.archivedAt, isNull);

      // 7. Unreferenced zeroAcc can be soft-deleted and its name reused
      await repo1.deleteAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: zeroAcc.id,
        mutationId: '33333333-3333-4333-8333-333333333308',
        hasReferences: false,
        nowIso: '2026-03-10T09:07:00+08:00',
      );
      await repo1.createAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: '44444444-4444-4444-8444-444444444409',
        mutationId: '33333333-3333-4333-8333-333333333309',
        accountGroup: 'fund',
        subType: 'cash',
        iconKey: 'cash',
        name: '零钱现金',
        includeInNetWorth: true,
        openingBalanceCent: 0,
        clientCreatedBizDate: '2026-03-10',
        nowIso: '2026-03-10T09:08:00+08:00',
      );

      expect(await db1.runForeignKeyCheck(), isEmpty);
      await db1.close();

      // Reopen on same real SQLite file to verify restart persistence & outbox integrity
      final db2 = CashewDatabase.openFile(dbFile);
      final repo2 = AccountRepository(db2);
      final restored = await repo2.listAccounts(instanceId, userId);
      expect(restored, hasLength(2));
      expect(restored.map((a) => a.name), containsAll(['招行主卡', '零钱现金']));

      final outbox = await repo2.listPendingAccountOutbox(instanceId, userId);
      expect(outbox, hasLength(8));
      final updateOutbox = outbox.firstWhere(
        (m) => m.mutationId == '33333333-3333-4333-8333-333333333304',
      );
      expect(jsonDecode(updateOutbox.dependsOnJson), [
        '33333333-3333-4333-8333-333333333303',
      ]);
      expect(updateOutbox.scope, 'user');
      expect(updateOutbox.entityType, 'account');

      final restoreOutbox = outbox.firstWhere(
        (m) => m.mutationId == '33333333-3333-4333-8333-333333333310',
      );
      expect(restoreOutbox.operation, 'unarchive');
      expect(jsonDecode(restoreOutbox.dependsOnJson), [
        '33333333-3333-4333-8333-333333333307',
      ]);

      expect(await db2.runForeignKeyCheck(), isEmpty);
      await db2.close();
    });
  });
}
