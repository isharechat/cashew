import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group('CashewDatabase real temp-file SQLite & isolation', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('cashew_db_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('persists session, tokens, initial ledger, 2-level categories, and local preferences across real file SQLite restart with zero FK violations', () async {
      final dbFile = File(p.join(tempDir.path, 'cashew_restart.sqlite'));
      final db1 = CashewDatabase.openFile(dbFile);
      final prefs1 = LocalPreferencesRepository(db1);
      final sessions1 = SessionStorageRepository(db1);

      expect(await db1.isForeignKeysEnabled(), isTrue);

      const instanceId = '00000000-0000-4000-8000-000000000001';
      const userId = '11111111-1111-4111-8111-111111111111';
      const ledgerId = '22222222-2222-4222-8222-222222222222';
      const rootCatId = '99999999-9999-4999-8999-999999999901';
      const childCatId = '99999999-9999-4999-8999-999999999902';

      await prefs1.setThemeMode(AppThemePreference.dark);
      await prefs1.setBillViewMode(BillViewMode.month);
      await prefs1.setSelectedLedgerId(ledgerId);
      await prefs1.setPrivacyMasked(true);
      await prefs1.setAssetGroupCollapsed('credit', true);
      await prefs1.setLastServerUrl('https://cashew.example.com');

      await sessions1.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://cashew.example.com',
          email: 'alice@example.com',
          nickname: '钱小满用户',
          isAdmin: false,
          userCreatedAt: '2026-03-01T08:00:00+08:00',
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'jwt_access_token_value',
          refreshToken: 'opaque_refresh_token_value',
        ),
        ledgers: [
          _sampleLedgerSummary(
            ledgerId: ledgerId,
            userId: userId,
            name: '日常账本',
          ),
        ],
        categoriesByLedger: {
          ledgerId: [
            // Deliberately pass child BEFORE parent to verify topological insert order!
            _sampleCategory(
              id: childCatId,
              ledgerId: ledgerId,
              parentId: rootCatId,
              name: '咖啡',
              icon: 'food_coffee',
              sort: 1,
              lastSeq: '2',
            ),
            _sampleCategory(
              id: rootCatId,
              ledgerId: ledgerId,
              parentId: null,
              name: '餐饮',
              icon: 'food_dining',
              sort: 1,
              lastSeq: '1',
            ),
          ],
        },
      );

      expect(await db1.runForeignKeyCheck(), isEmpty);
      await db1.close();

      // Simulate full app restart by opening a brand new CashewDatabase on the same file.
      final db2 = CashewDatabase.openFile(dbFile);
      final prefs2 = LocalPreferencesRepository(db2);
      final sessions2 = SessionStorageRepository(db2);

      expect(await db2.isForeignKeysEnabled(), isTrue);
      expect(await db2.runForeignKeyCheck(), isEmpty);

      expect(await prefs2.getThemeMode(), AppThemePreference.dark);
      expect(await prefs2.getBillViewMode(), BillViewMode.month);
      expect(await prefs2.getSelectedLedgerId(), ledgerId);
      expect(await prefs2.getPrivacyMasked(), isTrue);
      expect(await prefs2.getAssetGroupCollapsed('credit'), isTrue);
      expect(await prefs2.getAssetGroupCollapsed('fund'), isFalse);
      expect(await prefs2.getLastServerUrl(), 'https://cashew.example.com');

      final restoredSession = await sessions2.getActiveSession();
      expect(restoredSession, isNotNull);
      expect(restoredSession!.instanceId, instanceId);
      expect(restoredSession.userId, userId);
      expect(restoredSession.accessToken, 'jwt_access_token_value');
      expect(restoredSession.refreshToken, 'opaque_refresh_token_value');
      expect(restoredSession.nickname, '钱小满用户');

      final ledgers = await sessions2.listLedgersForSession(instanceId, userId);
      expect(ledgers, hasLength(1));
      expect(ledgers.single.name, '日常账本');
      expect(ledgers.single.isInitial, isTrue);

      final categories = await sessions2.listCategoriesForLedger(
        instanceId,
        userId,
        ledgerId,
      );
      expect(categories, hasLength(2));
      expect(categories.map((c) => c.name), containsAll(['餐饮', '咖啡']));

      final cursors = await sessions2.listSyncCursorsForSession(
        instanceId,
        userId,
      );
      expect(cursors.map((c) => c.scopeKey), containsAll(['user', ledgerId]));

      await db2.close();
    });

    test('enforces PRAGMA foreign_keys = ON and blocks dangling ledger/category references and duplicate level-1 names', () async {
      final dbFile = File(p.join(tempDir.path, 'cashew_fk.sqlite'));
      final db = CashewDatabase.openFile(dbFile);
      final sessions = SessionStorageRepository(db);

      const instanceId = '00000000-0000-4000-8000-000000000001';
      const userId = '11111111-1111-4111-8111-111111111111';
      const ledgerId = '22222222-2222-4222-8222-222222222222';

      // Inserting a category for a non-existent ledger must fail due to FK constraint.
      await expectLater(
        db
            .into(db.localCategories)
            .insert(
              LocalCategoriesCompanion.insert(
                id: '99999999-9999-4999-8999-999999999999',
                instanceId: instanceId,
                userId: userId,
                ledgerId: ledgerId,
                kind: 'expense',
                name: '孤儿分类',
                icon: 'food',
                sort: const Value(1),
                createdAt: '2026-03-01T08:00:00+08:00',
                updatedAt: '2026-03-01T08:00:00+08:00',
                lastSeq: '1',
              ),
            ),
        throwsA(isA<Exception>()),
      );

      // Seed valid session & ledger, then verify duplicate level-1 category name (parent_id IS NULL) is rejected.
      await sessions.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://cashew.example.com',
          email: 'alice@example.com',
          nickname: 'Alice',
          isAdmin: false,
          userCreatedAt: '2026-03-01T08:00:00+08:00',
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 't1',
          refreshToken: 'r1',
        ),
        ledgers: [
          _sampleLedgerSummary(
            ledgerId: ledgerId,
            userId: userId,
            name: '日常账本',
          ),
        ],
        categoriesByLedger: {
          ledgerId: [
            _sampleCategory(
              id: '99999999-9999-4999-8999-999999999901',
              ledgerId: ledgerId,
              parentId: null,
              name: '餐饮',
              icon: 'food',
              sort: 1,
              lastSeq: '1',
            ),
          ],
        },
      );

      await expectLater(
        db
            .into(db.localCategories)
            .insert(
              LocalCategoriesCompanion.insert(
                id: '99999999-9999-4999-8999-999999999909',
                instanceId: instanceId,
                userId: userId,
                ledgerId: ledgerId,
                kind: 'expense',
                name: '餐饮',
                icon: 'food',
                sort: const Value(2),
                createdAt: '2026-03-01T08:00:00+08:00',
                updatedAt: '2026-03-01T08:00:00+08:00',
                lastSeq: '2',
              ),
            ),
        throwsA(isA<Exception>()),
      );

      expect(await db.runForeignKeyCheck(), isEmpty);
      await db.close();
    });

    test('isolates sessions, ledgers, categories, and cursors strictly by (instance_id, user_id)', () async {
      final dbFile = File(p.join(tempDir.path, 'cashew_isolation.sqlite'));
      final db = CashewDatabase.openFile(dbFile);
      final sessions = SessionStorageRepository(db);

      const instanceA = '00000000-0000-4000-8000-000000000001';
      const instanceB = '00000000-0000-4000-8000-000000000002';
      const userA = '11111111-1111-4111-8111-111111111111';
      const ledgerSameId = '22222222-2222-4222-8222-222222222222';

      // Same domain rebuilt with new instance_id (instanceB) AND same ledger UUID must stay completely isolated!
      await sessions.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceA,
          userId: userA,
          serverUrl: 'https://cashew.example.com',
          email: 'alice@example.com',
          nickname: '实例A用户',
          isAdmin: false,
          userCreatedAt: '2026-03-01T08:00:00+08:00',
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'tok_a',
          refreshToken: 'ref_a',
        ),
        ledgers: [
          _sampleLedgerSummary(
            ledgerId: ledgerSameId,
            userId: userA,
            name: '实例A日常账本',
          ),
        ],
        categoriesByLedger: {
          ledgerSameId: [
            _sampleCategory(
              id: '99999999-9999-4999-8999-999999999901',
              ledgerId: ledgerSameId,
              parentId: null,
              name: '餐饮A',
              icon: 'food',
              sort: 1,
              lastSeq: '1',
            ),
          ],
        },
      );

      await sessions.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceB,
          userId: userA,
          serverUrl: 'https://cashew.example.com',
          email: 'alice@example.com',
          nickname: '实例B用户',
          isAdmin: false,
          userCreatedAt: '2026-03-02T08:00:00+08:00',
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'tok_b',
          refreshToken: 'ref_b',
        ),
        ledgers: [
          _sampleLedgerSummary(
            ledgerId: ledgerSameId,
            userId: userA,
            name: '实例B日常账本',
          ),
        ],
        categoriesByLedger: {
          ledgerSameId: [
            _sampleCategory(
              id: '99999999-9999-4999-8999-999999999901',
              ledgerId: ledgerSameId,
              parentId: null,
              name: '餐饮B',
              icon: 'food',
              sort: 1,
              lastSeq: '1',
            ),
          ],
        },
      );

      final active = await sessions.getActiveSession();
      expect(active?.instanceId, instanceB);

      final ledgersA = await sessions.listLedgersForSession(instanceA, userA);
      final ledgersB = await sessions.listLedgersForSession(instanceB, userA);
      expect(ledgersA.single.name, '实例A日常账本');
      expect(ledgersB.single.name, '实例B日常账本');

      final catsA = await sessions.listCategoriesForLedger(
        instanceA,
        userA,
        ledgerSameId,
      );
      final catsB = await sessions.listCategoriesForLedger(
        instanceB,
        userA,
        ledgerSameId,
      );
      expect(catsA.single.name, '餐饮A');
      expect(catsB.single.name, '餐饮B');

      // Clearing instanceB must cascade delete instanceB data while leaving instanceA untouched.
      await sessions.clearSession(instanceB, userA);
      expect(await sessions.getActiveSession(), isNull);
      expect(await sessions.listLedgersForSession(instanceB, userA), isEmpty);
      expect(
        await sessions.listLedgersForSession(instanceA, userA),
        hasLength(1),
      );
      expect(await db.runForeignKeyCheck(), isEmpty);

      await db.close();
    });

    test(
      'v4 file gains task storage without losing local preferences',
      () async {
        final file = File(p.join(tempDir.path, 'tasks.sqlite'));
        final db = CashewDatabase.openFile(file);
        await LocalPreferencesRepository(db)
            .setThemeMode(AppThemePreference.light);
        await db.close();
        final old = raw_sqlite.sqlite3.open(file.path);
        old.execute('DROP TABLE local_recurring_tasks');
        old.execute('PRAGMA user_version = 4');
        old.close();
        final upgraded = CashewDatabase.openFile(file);
        addTearDown(upgraded.close);
        expect(
          await upgraded.select(upgraded.localRecurringTasks).get(),
          isEmpty,
        );
        expect(
          await upgraded.select(upgraded.localPreferences).get(),
          isNotEmpty,
        );
        expect(
          await upgraded.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
      },
    );

    test('supports real temp-file SQLite schema migration verification without data loss or FK corruption', () async {
      final dbFile = File(p.join(tempDir.path, 'cashew_migrate.sqlite'));
      final db1 = CashewDatabase.openFile(dbFile);
      final prefs1 = LocalPreferencesRepository(db1);
      await prefs1.setThemeMode(AppThemePreference.light);
      await db1.close();

      // Inspect raw SQLite file user_version to confirm v1 persisted.
      final rawDb = raw_sqlite.sqlite3.open(dbFile.path);
      final versionRows = rawDb.select('PRAGMA user_version');
      expect(
        versionRows.first.values.first,
        CashewDatabase.currentSchemaVersion,
      );
      rawDb.close();

      // Exercise migration hook framework on a simulated schema bump (v1 -> v2).
      var upgradedFrom = -1;
      var upgradedTo = -1;
      final migratedDb = CashewDatabase.openFileForMigrationTest(
        dbFile,
        overrideSchemaVersion: CashewDatabase.currentSchemaVersion + 1,
        onTestUpgrade: (m, from, to) async {
          upgradedFrom = from;
          upgradedTo = to;
          await m.database.customStatement(
            'CREATE INDEX IF NOT EXISTS idx_local_preferences_updated_at '
            'ON local_preferences (updated_at)',
          );
        },
      );

      final restoredTheme = await LocalPreferencesRepository(migratedDb)
          .getThemeMode();
      expect(restoredTheme, AppThemePreference.light);
      expect(upgradedFrom, CashewDatabase.currentSchemaVersion);
      expect(upgradedTo, CashewDatabase.currentSchemaVersion + 1);
      expect(await migratedDb.runForeignKeyCheck(), isEmpty);
      await migratedDb.close();
    });

    test('v8 -> v9 real SQLite migration remaps removed prepaid/sub_types and enforces 2-group CHECK', () async {
      final dbFile = File(p.join(tempDir.path, 'cashew_v8_to_v9.sqlite'));
      final initialDb = CashewDatabase.openFile(dbFile);
      final sessions = SessionStorageRepository(initialDb);
      await sessions.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: 'inst_v8',
          userId: 'user_v8',
          serverUrl: 'https://v8.example.com',
          email: 'v8@example.com',
          nickname: 'V8',
          isAdmin: false,
          userCreatedAt: '2026-03-01T00:00:00+08:00',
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
      await initialDb.close();

      // Simulate a v8 SQLite table still allowing 'prepaid' and removed sub_types
      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('''
          PRAGMA foreign_keys = OFF;
          DROP TABLE local_accounts;
          CREATE TABLE local_accounts (
            id TEXT NOT NULL,
            instance_id TEXT NOT NULL,
            user_id TEXT NOT NULL,
            account_group TEXT NOT NULL,
            sub_type TEXT NOT NULL,
            icon_key TEXT NOT NULL,
            name TEXT NOT NULL,
            note TEXT,
            include_in_net_worth INTEGER NOT NULL DEFAULT 1,
            opening_balance_cent INTEGER NOT NULL DEFAULT 0,
            opening_effective_date TEXT,
            account_balance_version TEXT NOT NULL DEFAULT '1',
            sort INTEGER NOT NULL DEFAULT 0,
            credit_limit_cent INTEGER,
            statement_day INTEGER,
            due_day_rule_type TEXT,
            due_day_rule_value INTEGER,
            statement_day_inclusion TEXT,
            debt_baseline_state TEXT,
            baseline_statement_date TEXT,
            opening_billed_debt_cent INTEGER,
            archived_at TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            last_seq TEXT NOT NULL DEFAULT '0',
            PRIMARY KEY (instance_id, user_id, id),
            CHECK (account_group IN ('fund', 'credit', 'prepaid')),
            FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE
          );
          INSERT INTO local_accounts (id, instance_id, user_id, account_group, sub_type, icon_key, name, created_at, updated_at)
          VALUES
            ('acc_prepaid', 'inst_v8', 'user_v8', 'prepaid', 'transit_card', 'transit_card', '公交卡', '2026-03-01T00:00:00+08:00', '2026-03-01T00:00:00+08:00'),
            ('acc_yuebao', 'inst_v8', 'user_v8', 'fund', 'yuebao', 'yuebao', '余额宝', '2026-03-01T00:00:00+08:00', '2026-03-01T00:00:00+08:00'),
            ('acc_other_credit', 'inst_v8', 'user_v8', 'credit', 'other_credit', 'other_credit', '其他信用', '2026-03-01T00:00:00+08:00', '2026-03-01T00:00:00+08:00');
          PRAGMA user_version = 8;
        ''');
      raw.close();

      final upgraded = CashewDatabase.openFile(dbFile);
      addTearDown(upgraded.close);

      final accounts = await upgraded.select(upgraded.localAccounts).get();
      final byId = {for (final a in accounts) a.id: a};
      expect(byId['acc_prepaid']?.accountGroup, 'fund');
      expect(byId['acc_prepaid']?.subType, 'cash');
      expect(byId['acc_yuebao']?.accountGroup, 'fund');
      expect(byId['acc_yuebao']?.subType, 'cash');
      expect(byId['acc_other_credit']?.accountGroup, 'credit');
      expect(byId['acc_other_credit']?.subType, 'credit_card');
      expect(await upgraded.runForeignKeyCheck(), isEmpty);

      // New CHECK constraint rejects 'prepaid'
      await expectLater(
        upgraded.customStatement(
          "INSERT INTO local_accounts (id, instance_id, user_id, account_group, sub_type, icon_key, name, created_at, updated_at) "
          "VALUES ('bad_prepaid', 'inst_v8', 'user_v8', 'prepaid', 'transit_card', 'transit_card', '非法', '2026-03-01T00:00:00+08:00', '2026-03-01T00:00:00+08:00')",
        ),
        throwsA(anything),
      );
    });

    test('clearSession removes saving plans and account adjustments before local accounts with zero FK violations', () async {
      final db = CashewDatabase.openFile(
        File(p.join(tempDir.path, 'clear_session_fk.sqlite')),
      );
      addTearDown(db.close);
      final sessions = SessionStorageRepository(db);
      const inst = 'inst_clear';
      const user = 'user_clear';
      const now = '2026-12-29T00:00:00+08:00';
      await sessions.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: inst,
          userId: user,
          serverUrl: 'http://127.0.0.1:8080',
          email: 'clear@example.com',
          nickname: 'Clear',
          isAdmin: false,
          userCreatedAt: now,
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'a',
          refreshToken: 'r',
        ),
        ledgers: [
          _sampleLedgerSummary(
            ledgerId: 'l_clear',
            userId: user,
            name: '日常账本',
          ),
        ],
        categoriesByLedger: const {'l_clear': []},
      );
      await db
          .into(db.localAccounts)
          .insert(
            LocalAccountsCompanion.insert(
              id: 'acc_clear',
              instanceId: inst,
              userId: user,
              accountGroup: 'fund',
              subType: 'bank_card',
              iconKey: 'bank_cmb',
              name: '招行',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.localSavingPlans)
          .insert(
            LocalSavingPlansCompanion.insert(
              id: 'plan_clear',
              instanceId: inst,
              userId: user,
              name: '计划',
              targetAmountCent: 10000,
              accountId: const Value('acc_clear'),
              startDate: '2026-12-01',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.localAccountAdjustments)
          .insert(
            LocalAccountAdjustmentsCompanion.insert(
              id: 'adj_clear',
              instanceId: inst,
              userId: user,
              accountId: 'acc_clear',
              deltaCent: 500,
              targetBalanceCent: 500,
              effectiveDate: '2026-12-01',
              baselineAccountVersion: const Value('1'),
              createdAt: now,
              updatedAt: now,
            ),
          );

      await sessions.clearSession(inst, user);
      expect(await db.select(db.localSavingPlans).get(), isEmpty);
      expect(await db.select(db.localAccountAdjustments).get(), isEmpty);
      expect(await db.select(db.localAccounts).get(), isEmpty);
      expect(await db.select(db.serverSessions).get(), isEmpty);
      expect(await db.runForeignKeyCheck(), isEmpty);
    });
  });
}

LedgerSummaryDto _sampleLedgerSummary({
  required String ledgerId,
  required String userId,
  required String name,
}) {
  return LedgerSummaryDto(
    ledger: LedgerDto(
      id: ledgerId,
      name: name,
      ledgerType: 'daily',
      coverKey: 'cover_electric_blue',
      isInitial: true,
      ledgerVersion: '1',
      contentEpoch: '1',
      createdAt: '2026-03-01T08:00:00+08:00',
      updatedAt: '2026-03-01T08:00:00+08:00',
      deletedAt: null,
    ),
    membership: LedgerMemberDto(
      ledgerId: ledgerId,
      userId: userId,
      nickname: '钱小满用户',
      role: 'owner',
      status: 'active',
      membershipEpoch: '1',
      hiddenAt: null,
      joinedAt: '2026-03-01T08:00:00+08:00',
    ),
  );
}

CategoryDto _sampleCategory({
  required String id,
  required String ledgerId,
  required String? parentId,
  required String name,
  required String icon,
  required int sort,
  required String lastSeq,
}) {
  return CategoryDto(
    id: id,
    ledgerId: ledgerId,
    kind: 'expense',
    parentId: parentId,
    name: name,
    icon: icon,
    sort: sort,
    archivedAt: null,
    createdAt: '2026-03-01T08:00:00+08:00',
    updatedAt: '2026-03-01T08:00:00+08:00',
    deletedAt: null,
    lastSeq: lastSeq,
  );
}
