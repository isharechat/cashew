import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group(
    'TransactionRepository + Entity-Dependency Outbox (real temp-file SQLite)',
    () {
      late Directory tempDir;

      const instanceId = '00000000-0000-4000-8000-000000000001';
      const userId = '11111111-1111-4111-8111-111111111111';
      const ledgerDailyId = 'cccccccc-0000-4000-8000-000000000001';
      const ledgerTravelId = 'cccccccc-0000-4000-8000-000000000002';
      const catDiningId = 'dddddddd-0000-4000-8000-000000000001';
      const catSalaryId = 'dddddddd-0000-4000-8000-000000000002';
      const catTravelExpId = 'dddddddd-0000-4000-8000-000000000003';

      setUp(() {
        tempDir = Directory.systemTemp.createTempSync('cashew_tx_outbox_test_');
      });

      tearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      Future<void> seedSessionAndLedgers(CashewDatabase db) async {
        final sessions = SessionStorageRepository(db);
        const ledgerDaily = LedgerSummaryDto(
          ledger: LedgerDto(
            id: ledgerDailyId,
            name: '日常账本',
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
            ledgerId: ledgerDailyId,
            userId: userId,
            nickname: 'Alice',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: '2026-03-01T08:00:00+08:00',
          ),
        );
        const ledgerTravel = LedgerSummaryDto(
          ledger: LedgerDto(
            id: ledgerTravelId,
            name: '旅行账本',
            ledgerType: 'travel',
            coverKey: 'cover_coral',
            isInitial: false,
            ledgerVersion: '1',
            contentEpoch: '2',
            createdAt: '2026-03-01T08:00:00+08:00',
            updatedAt: '2026-03-01T08:00:00+08:00',
            deletedAt: null,
          ),
          membership: LedgerMemberDto(
            ledgerId: ledgerTravelId,
            userId: userId,
            nickname: 'Alice',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: '2026-03-01T08:00:00+08:00',
          ),
        );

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
            accessToken: 'at',
            refreshToken: 'rt',
          ),
          ledgers: [ledgerDaily, ledgerTravel],
          categoriesByLedger: {
            ledgerDailyId: const [
              CategoryDto(
                id: catDiningId,
                ledgerId: ledgerDailyId,
                kind: 'expense',
                parentId: null,
                name: '餐饮',
                icon: 'food',
                sort: 1,
                archivedAt: null,
                createdAt: '2026-03-01T08:00:00+08:00',
                updatedAt: '2026-03-01T08:00:00+08:00',
                deletedAt: null,
                lastSeq: '1',
              ),
              CategoryDto(
                id: catSalaryId,
                ledgerId: ledgerDailyId,
                kind: 'income',
                parentId: null,
                name: '工资',
                icon: 'salary',
                sort: 1,
                archivedAt: null,
                createdAt: '2026-03-01T08:00:00+08:00',
                updatedAt: '2026-03-01T08:00:00+08:00',
                deletedAt: null,
                lastSeq: '2',
              ),
            ],
            ledgerTravelId: const [
              CategoryDto(
                id: catTravelExpId,
                ledgerId: ledgerTravelId,
                kind: 'expense',
                parentId: null,
                name: '交通',
                icon: 'transport',
                sort: 1,
                archivedAt: null,
                createdAt: '2026-03-01T08:00:00+08:00',
                updatedAt: '2026-03-01T08:00:00+08:00',
                deletedAt: null,
                lastSeq: '1',
              ),
            ],
          },
        );
      }

      test('migrates real SQLite file from v2 to v3 creating local_transactions and enhanced outbox columns without data loss', () async {
        final dbFile = File(p.join(tempDir.path, 'cashew_v2_to_v3.sqlite'));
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
          '$instanceId', '$userId', 'https://cashew.example.com', 'alice@example.com', 'Alice', 0,
          '2026-03-01T08:00:00+08:00', '1', '1', 1, '1.0.0', 'at', 'rt', 1, '2026-03-01T08:00:00+08:00'
        );
        INSERT INTO local_accounts (
          id, instance_id, user_id, account_group, sub_type, icon_key, name,
          opening_balance_cent, opening_effective_date, created_at, updated_at
        ) VALUES (
          'acc_v2', '$instanceId', '$userId', 'fund', 'bank_card', 'bank_cmb', '招行储蓄卡',
          500000, '2026-03-01', '2026-03-01T08:00:00+08:00', '2026-03-01T08:00:00+08:00'
        );
        PRAGMA user_version = 2;
      ''');
        raw.close();

        // Open with drift v3 -> upgrades v2 -> v3
        final db = CashewDatabase.openFile(dbFile);
        expect(await db.isForeignKeysEnabled(), isTrue);
        final accounts = await AccountRepository(db)
            .listAccounts(instanceId, userId);
        expect(accounts, hasLength(1));
        expect(accounts.first.name, '招行储蓄卡');

        // Verify local_transactions table & new outbox columns exist and pass FK check
        final txList = await TransactionRepository(db)
            .listAllActiveTransactions(instanceId, userId);
        expect(txList, isEmpty);
        expect(await db.runForeignKeyCheck(), isEmpty);
        await db.close();
      });

      test('offline create account A -> ledger expense with A -> archive A builds exact depends_on DAG and survives restart', () async {
        final dbFile = File(p.join(tempDir.path, 'cashew_dag.sqlite'));
        final db1 = CashewDatabase.openFile(dbFile);
        await seedSessionAndLedgers(db1);

        final accRepo = AccountRepository(db1);
        final txRepo = TransactionRepository(db1);

        const accAId = 'aaaaaaaa-0000-4000-8000-000000000001';
        const mut1CreateAcc = '10000000-0000-4000-8000-000000000001';
        const txId = 'bbbbbbbb-0000-4000-8000-000000000002';
        const mut2Spend = '10000000-0000-4000-8000-000000000002';
        const mut3ArchiveAcc = '10000000-0000-4000-8000-000000000003';

        // Step 1: Create Account A
        await accRepo.createAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: accAId,
          mutationId: mut1CreateAcc,
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '招行卡A',
          includeInNetWorth: true,
          openingBalanceCent: 500000,
          clientCreatedBizDate: '2026-03-01',
          nowIso: '2026-03-10T09:00:00+08:00',
        );

        // Step 2: Ledger expense using Account A
        await txRepo.createLedgerTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: txId,
          mutationId: mut2Spend,
          ledgerId: ledgerDailyId,
          type: 'expense',
          amountCent: 3500,
          accountId: accAId,
          categoryId: catDiningId,
          bizDate: '2026-03-10',
          bizTime: '12:00',
          note: '午饭',
          nowIso: '2026-03-10T09:01:00+08:00',
        );

        // Step 3: Archive Account A
        await accRepo.archiveAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: accAId,
          mutationId: mut3ArchiveAcc,
          nowIso: '2026-03-10T09:02:00+08:00',
        );

        // Subsequent expense on archived Account A MUST be rejected locally
        await expectLater(
          txRepo.createLedgerTransactionOffline(
            instanceId: instanceId,
            userId: userId,
            transactionId: 'bbbbbbbb-0000-4000-8000-000000000099',
            mutationId: '10000000-0000-4000-8000-000000000099',
            ledgerId: ledgerDailyId,
            type: 'expense',
            amountCent: 1000,
            accountId: accAId,
            categoryId: catDiningId,
            bizDate: '2026-03-10',
          ),
          throwsA(
            isA<TransactionStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'ACCOUNT_ARCHIVED',
            ),
          ),
        );

        // Referenced account cannot be soft-deleted locally
        await expectLater(
          accRepo.deleteAccountOffline(
            instanceId: instanceId,
            userId: userId,
            accountId: accAId,
            mutationId: '10000000-0000-4000-8000-000000000098',
            hasReferences: false,
          ),
          throwsA(
            isA<AccountStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'ENTITY_REFERENCED_ARCHIVE_ONLY',
            ),
          ),
        );

        expect(await db1.runForeignKeyCheck(), isEmpty);
        await db1.close();

        // Reopen real file SQLite & verify exact depends_on DAG and topological push order
        final db2 = CashewDatabase.openFile(dbFile);
        final engine = OutboxDependencyEngine(db2);
        final topo = await engine.computeTopologicalOrder(instanceId, userId);
        expect(topo.map((m) => m.mutationId).toList(), [
          mut1CreateAcc,
          mut2Spend,
          mut3ArchiveAcc,
        ]);

        final m1 = topo[0];
        final m2 = topo[1];
        final m3 = topo[2];

        expect(OutboxDependencyEngine.parseDependsOn(m1), isEmpty);
        expect(OutboxDependencyEngine.parseDependsOn(m2), [mut1CreateAcc]);
        expect(
          OutboxDependencyEngine.parseDependsOn(m3),
          containsAll([mut1CreateAcc, mut2Spend]),
        );
        expect(m2.membershipEpoch, '1');
        expect(m2.contentEpoch, '1');
        expect(m1.payloadHash, hasLength(64));
        expect(m2.payloadHash, hasLength(64));
        expect(m3.payloadHash, hasLength(64));

        // Only m1 is initially ready to push
        final ready = await engine.listReadyToPush(instanceId, userId);
        expect(ready.map((m) => m.mutationId).toList(), [mut1CreateAcc]);

        expect(await db2.runForeignKeyCheck(), isEmpty);
        await db2.close();
      });

      test('single drift transaction crash midway rolls back BOTH business table and outbox with zero orphans', () async {
        final dbFile = File(
          p.join(tempDir.path, 'cashew_crash_atomicity.sqlite'),
        );
        final db1 = CashewDatabase.openFile(dbFile);
        await seedSessionAndLedgers(db1);

        final accRepo = AccountRepository(db1);
        final txRepo = TransactionRepository(db1);

        const accId = 'aaaaaaaa-0000-4000-8000-000000000010';
        await accRepo.createAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: accId,
          mutationId: 'mut-acc-1',
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '原子测试卡',
          includeInNetWorth: true,
          openingBalanceCent: 100000,
          clientCreatedBizDate: '2026-03-01',
        );

        // Simulate crash right before commit (after both local_transactions and outbox_mutations inserts ran)
        await expectLater(
          txRepo.createLedgerTransactionOffline(
            instanceId: instanceId,
            userId: userId,
            transactionId: 'tx-crash-1',
            mutationId: 'mut-tx-crash-1',
            ledgerId: ledgerDailyId,
            type: 'expense',
            amountCent: 4200,
            accountId: accId,
            categoryId: catDiningId,
            bizDate: '2026-03-10',
            onBeforeCommitForTest: () async {
              throw StateError('Simulated process crash mid-transaction');
            },
          ),
          throwsStateError,
        );

        await db1.close();

        // Reopen SQLite file: ZERO orphan transaction, ZERO orphan outbox, account balance version still '1'
        final db2 = CashewDatabase.openFile(dbFile);
        final txns = await TransactionRepository(db2)
            .listAllActiveTransactions(instanceId, userId);
        expect(txns, isEmpty);

        final outbox = await OutboxDependencyEngine(db2)
            .listActiveMutations(instanceId, userId);
        expect(outbox.map((m) => m.mutationId).toList(), ['mut-acc-1']);

        final acc = await AccountRepository(db2)
            .findAccount(instanceId, userId, accId);
        expect(acc?.accountBalanceVersion, '1');
        expect(await db2.runForeignKeyCheck(), isEmpty);
        await db2.close();
      });

      test('canonical payload hash is order-independent, pre-push edits coalesce, in_flight never mutates, and pull never enqueues', () async {
        // 1. Canonical hash determinism
        final hashA = CanonicalJsonHasher.sha256Hex({
          'b': 2,
          'a': {
            'y': true,
            'x': [1, 2],
          },
        });
        final hashB = CanonicalJsonHasher.sha256Hex({
          'a': {
            'x': [1, 2],
            'y': true,
          },
          'b': 2,
        });
        expect(hashA, equals(hashB));
        expect(hashA, hasLength(64));

        // 2. Pre-push edit coalescing vs in_flight preservation
        final db = CashewDatabase.inMemory();
        await seedSessionAndLedgers(db);
        final accRepo = AccountRepository(db);
        final txRepo = TransactionRepository(db);
        final outbox = OutboxDependencyEngine(db);

        const accId = 'acc-coalesce-1';
        await accRepo.createAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: accId,
          mutationId: 'mut-create-1',
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '原卡名',
          includeInNetWorth: true,
          openingBalanceCent: 10000,
          clientCreatedBizDate: '2026-03-01',
          nowIso: '2026-03-10T10:00:00+08:00',
        );

        // Edit while still pending with coalescePending: true -> merges into mut-create-1!
        await accRepo.updateAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: accId,
          mutationId: 'mut-update-coalesced',
          name: '新卡名',
          iconKey: 'bank_cmb',
          includeInNetWorth: true,
          openingBalanceCent: 15000,
          openingEffectiveDate: '2026-03-01',
          sort: 0,
          nowIso: '2026-03-10T10:01:00+08:00',
          coalescePending: true,
        );

        var active = await outbox.listActiveMutations(instanceId, userId);
        expect(active, hasLength(1));
        expect(active.first.mutationId, 'mut-create-1');
        expect(active.first.operation, 'create');
        final mergedPayload =
            jsonDecode(active.first.payloadJson) as Map<String, dynamic>;
        expect(mergedPayload['name'], '新卡名');
        expect(mergedPayload['opening_balance_cent'], 15000);
        expect(mergedPayload.containsKey('base_seq'), isFalse);

        // Mark mut-create-1 as in_flight -> subsequent edit MUST NOT mutate it, creates child with depends_on
        await (db.update(db.outboxMutations)
              ..where((t) => t.mutationId.equals('mut-create-1')))
            .write(const OutboxMutationsCompanion(status: Value('in_flight')));

        await accRepo.updateAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: accId,
          mutationId: 'mut-update-after-inflight',
          name: '飞行中修改卡名',
          iconKey: 'bank_cmb',
          includeInNetWorth: true,
          openingBalanceCent: 15000,
          openingEffectiveDate: '2026-03-01',
          sort: 0,
          nowIso: '2026-03-10T10:02:00+08:00',
          coalescePending: true,
        );

        active = await outbox.listActiveMutations(instanceId, userId);
        expect(active, hasLength(2));
        expect(active[0].mutationId, 'mut-create-1');
        expect(active[0].status, 'in_flight');
        expect(active[1].mutationId, 'mut-update-after-inflight');
        expect(active[1].status, 'pending');

        // 3. Sync pull upsert NEVER writes to outbox_mutations
        final beforeCount = (await outbox.listActiveMutations(
          instanceId,
          userId,
        )).length;
        await txRepo.upsertSyncedTransactions(
          instanceId: instanceId,
          userId: userId,
          transactions: const [
            TransactionDto(
              id: 'tx-pulled-1',
              scope: 'ledger',
              ownerUserId: userId,
              ledgerId: ledgerDailyId,
              authorDetached: false,
              accountMasked: false,
              type: 'expense',
              amountCent: 2500,
              accountId: accId,
              toAccountId: null,
              categoryId: catDiningId,
              originalTransactionId: null,
              recurringTaskId: null,
              plannedOccurrence: null,
              savingPlanId: null,
              originLedgerId: null,
              originTransactionId: null,
              detachedLedgerName: null,
              detachedCategoryName: null,
              detachedAt: null,
              note: '远端拉取',
              source: 'manual',
              importSourceId: null,
              bizDate: '2026-03-11',
              bizTime: '11:30',
              createdBy: userId,
              createdAt: '2026-03-11T11:30:00+08:00',
              updatedAt: '2026-03-11T11:30:00+08:00',
              deletedAt: null,
              lastSeq: '5',
            ),
          ],
        );
        final afterCount = (await outbox.listActiveMutations(
          instanceId,
          userId,
        )).length;
        expect(afterCount, equals(beforeCount));

        await db.close();
      });
    },
  );
}
