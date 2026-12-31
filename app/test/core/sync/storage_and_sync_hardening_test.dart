import 'dart:convert';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/sync/sync.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

LedgerSummaryDto _ledgerSummary(
  String id, {
  String contentEpoch = '1',
  String membershipEpoch = '1',
}) {
  return LedgerSummaryDto(
    ledger: LedgerDto(
      id: id,
      name: '默认账本',
      ledgerType: 'daily',
      coverKey: 'cover_electric_blue',
      isInitial: true,
      ledgerVersion: '1',
      contentEpoch: contentEpoch,
      createdAt: '2026-01-01T00:00:00Z',
      updatedAt: '2026-01-01T00:00:00Z',
      deletedAt: null,
    ),
    membership: LedgerMemberDto(
      ledgerId: id,
      userId: 'u1',
      nickname: 'u1',
      role: 'owner',
      status: 'active',
      membershipEpoch: membershipEpoch,
      hiddenAt: null,
      joinedAt: '2026-01-01T00:00:00Z',
    ),
  );
}

PersistedSessionInput _sessionInput({
  String userId = 'u1',
  String syncEpoch = '1',
  String accessToken = 'jwt-access-1',
  String refreshToken = 'ref-tok-1',
}) {
  return PersistedSessionInput(
    instanceId: 'inst-1',
    userId: userId,
    serverUrl: 'https://cashew.example.com',
    email: '$userId@example.com',
    nickname: userId,
    isAdmin: false,
    userCreatedAt: '2026-01-01T00:00:00Z',
    syncEpoch: syncEpoch,
    authEpoch: '1',
    protocolVersion: 1,
    minimumClientVersion: '1.0.0',
    accessToken: accessToken,
    refreshToken: refreshToken,
  );
}

void main() {
  group('TokenSecureStore & SessionStorageRepository hardening', () {
    test(
      'keeps tokens out of SQLite, preserves same-epoch cursors, and preserves conflict drafts across sync_epoch change',
      () async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);
        final tokenStore = InMemoryTokenSecureStore();
        final repo = SessionStorageRepository(db, tokenStore: tokenStore);

        await repo.saveAuthenticatedBootstrap(
          session: _sessionInput(),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );

        // Raw SQLite must store empty sentinel tokens, while getActiveSession hydrates from secure store
        final raw = await (db.select(db.serverSessions)).getSingle();
        expect(raw.accessToken, isEmpty);
        expect(raw.refreshToken, isEmpty);

        final active = await repo.getActiveSession();
        expect(active, isNotNull);
        expect(active!.accessToken, 'jwt-access-1');
        expect(active.refreshToken, 'ref-tok-1');

        // Advance cursors to non-zero seq
        await (db.update(db.syncCursors)
              ..where((t) => t.scopeKey.equals('user')))
            .write(const SyncCursorsCompanion(lastSeq: Value('42')));
        await (db.update(db.syncCursors)..where((t) => t.scopeKey.equals('l1')))
            .write(const SyncCursorsCompanion(lastSeq: Value('99')));

        // Re-bootstrap on SAME sync_epoch MUST preserve cursor progress!
        await repo.saveAuthenticatedBootstrap(
          session: _sessionInput(
            accessToken: 'jwt-access-2',
            refreshToken: 'ref-tok-2',
          ),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );
        final cursorsAfterRelogin = await repo.listSyncCursorsForSession(
          'inst-1',
          'u1',
        );
        expect(
          cursorsAfterRelogin.firstWhere((c) => c.scopeKey == 'user').lastSeq,
          '42',
        );
        expect(
          cursorsAfterRelogin.firstWhere((c) => c.scopeKey == 'l1').lastSeq,
          '99',
        );

        // Insert a conflict draft + an account, then re-bootstrap on a NEW sync_epoch ->
        // domain rows wiped, cursors reset to 0, conflict drafts PRESERVED!
        await db.into(db.localAccounts).insert(
              LocalAccountsCompanion.insert(
                id: 'acc-stale',
                instanceId: 'inst-1',
                userId: 'u1',
                accountGroup: 'fund',
                subType: 'cash',
                iconKey: 'cash',
                name: '旧账户',
                createdAt: '2026-01-01T00:00:00Z',
                updatedAt: '2026-01-01T00:00:00Z',
              ),
            );
        await db.into(db.syncConflictDrafts).insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft-keep',
                instanceId: 'inst-1',
                userId: 'u1',
                category: 'auth_or_epoch',
                scope: 'user',
                entityType: 'account',
                operation: 'create',
                entityId: 'acc-draft',
                localPayloadJson: '{}',
                errorCode: 'SYNC_EPOCH_MISMATCH',
                errorMessage: 'epoch changed',
                createdAt: '2026-01-01T00:00:00Z',
                updatedAt: '2026-01-01T00:00:00Z',
              ),
            );

        await repo.saveAuthenticatedBootstrap(
          session: _sessionInput(syncEpoch: '2'),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );
        expect(await db.select(db.localAccounts).get(), isEmpty);
        final drafts = await db.select(db.syncConflictDrafts).get();
        expect(drafts.map((d) => d.draftId), ['draft-keep']);
      },
    );
  });

  group('AuthTokenCoordinator single-flight & sync_epoch safety', () {
    test(
      'deduplicates concurrent 401 refreshes and never overwrites sync_epoch',
      () async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);
        final tokenStore = InMemoryTokenSecureStore();
        final repo = SessionStorageRepository(db, tokenStore: tokenStore);
        await repo.saveAuthenticatedBootstrap(
          session: _sessionInput(syncEpoch: '1'),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );

        var refreshCalls = 0;
        final api = CashewApiClient(
          httpClient: MockClient((req) async {
            if (req.url.path == '/api/v1/auth/refresh') {
              refreshCalls++;
              await Future<void>.delayed(const Duration(milliseconds: 20));
              return http.Response(
                jsonEncode({
                  'instance_id': 'inst-1',
                  'token_type': 'Bearer',
                  'access_token': 'new-access',
                  'refresh_token': 'new-refresh',
                  'expires_in_seconds': 900,
                  'auth_epoch': '2',
                  'sync_epoch': '99', // Server rotated sync_epoch!
                  'user': {
                    'id': 'u1',
                    'email': 'u1@example.com',
                    'nickname': 'u1',
                    'is_admin': false,
                    'created_at': '2026-01-01T00:00:00Z',
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('{}', 404);
          }),
        );
        final coordinator = AuthTokenCoordinator(
          apiClient: api,
          sessionRepository: repo,
        );
        final stale = (await repo.getActiveSession())!;

        // Trigger 3 concurrent refreshes simultaneously -> MUST only hit /auth/refresh ONCE!
        final results = await Future.wait([
          coordinator.refreshOnce(stale),
          coordinator.refreshOnce(stale),
          coordinator.refreshOnce(stale),
        ]);
        expect(refreshCalls, 1);
        for (final s in results) {
          expect(s.accessToken, 'new-access');
          expect(s.refreshToken, 'new-refresh');
        }
        // sync_epoch MUST still be '1' (not overwritten to '99'!) so handshake detects sync_epoch_changed
        final stored = (await repo.getActiveSession())!;
        expect(stored.syncEpoch, '1');
        expect(stored.authEpoch, '2');
      },
    );
  });

  group('Database v11, Outbox cycle prevention, and Account/Tx offline guards', () {
    test(
      'local_recurring_tasks allows foreign bound account_id and all v11 indexes exist',
      () async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);
        final repo = SessionStorageRepository(db);
        await repo.saveAuthenticatedBootstrap(
          session: _sessionInput(),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );
        expect(await db.isForeignKeysEnabled(), isTrue);

        // Insert a recurring task referencing another member's bound account not in local_accounts
        await db.into(db.localRecurringTasks).insert(
              LocalRecurringTasksCompanion.insert(
                instanceId: 'inst-1',
                userId: 'u1',
                id: 'rt-foreign',
                ledgerId: const Value('l1'),
                accountId: 'bob-bound-acc-id',
                recordJson: '{}',
              ),
            );
        expect(await db.runForeignKeyCheck(), isEmpty);

        final indexes = (await db.customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index'",
        ).get()).map((r) => r.read<String>('name')).toSet();
        expect(
          indexes,
          containsAll([
            'idx_local_transactions_active_sort',
            'idx_local_transactions_original',
            'idx_local_transactions_category',
            'idx_outbox_entity_status',
            'idx_local_recurring_tasks_ledger',
          ]),
        );
      },
    );

    test('OutboxDependencyEngine refuses to introduce a cycle on coalesce', () async {
      final db = CashewDatabase.inMemory();
      addTearDown(db.close);
      await SessionStorageRepository(db).saveAuthenticatedBootstrap(
        session: _sessionInput(),
        ledgers: [_ledgerSummary('l1')],
        categoriesByLedger: const {},
      );
      final outbox = OutboxDependencyEngine(db);

      // M1 creates Entity A; M2 creates Entity B depending on M1;
      // M3 updates Entity A depending on M2 -> coalescing M3 into M1 would create M1 <-> M2 cycle!
      await outbox.enqueueOrCoalesce(
        mutationId: 'm1',
        instanceId: 'inst-1',
        userId: 'u1',
        scope: 'user',
        entityType: 'account',
        operation: 'create',
        entityId: 'accA',
        dependsOn: const [],
        payload: const {'name': 'A'},
        timestamp: '2026-04-01T00:00:01Z',
        allowCoalesce: false,
      );
      await outbox.enqueueOrCoalesce(
        mutationId: 'm2',
        instanceId: 'inst-1',
        userId: 'u1',
        scope: 'ledger',
        entityType: 'transaction',
        operation: 'create',
        entityId: 'tx1',
        ledgerId: 'l1',
        dependsOn: const ['m1'],
        payload: const {'account_id': 'accA'},
        timestamp: '2026-04-01T00:00:02Z',
        allowCoalesce: false,
      );
      final effectiveId = await outbox.enqueueOrCoalesce(
        mutationId: 'm3',
        instanceId: 'inst-1',
        userId: 'u1',
        scope: 'user',
        entityType: 'account',
        operation: 'update',
        entityId: 'accA',
        dependsOn: const ['m2'],
        payload: const {'name': 'A-edited'},
        timestamp: '2026-04-01T00:00:03Z',
        allowCoalesce: true,
      );
      expect(effectiveId, 'm3');
      final topo = await outbox.computeTopologicalOrder('inst-1', 'u1');
      expect(topo.map((m) => m.mutationId).toList(), ['m1', 'm2', 'm3']);
    });

    test(
      'AccountRepository guards active saving plans on archive and all ref tables on delete',
      () async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);
        await SessionStorageRepository(db).saveAuthenticatedBootstrap(
          session: _sessionInput(),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );
        final accRepo = AccountRepository(db);
        await accRepo.createAccountOffline(
          instanceId: 'inst-1',
          userId: 'u1',
          accountId: 'a1',
          mutationId: 'ma1',
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '主卡',
          includeInNetWorth: true,
          openingBalanceCent: 0,
          clientCreatedBizDate: '2026-04-01',
        );
        await db.into(db.localSavingPlans).insert(
              LocalSavingPlansCompanion.insert(
                id: 'sp1',
                instanceId: 'inst-1',
                userId: 'u1',
                name: '应急基金',
                targetAmountCent: 100000,
                accountId: const Value('a1'),
                startDate: '2026-01-01',
                createdAt: '2026-01-01T00:00:00Z',
                updatedAt: '2026-01-01T00:00:00Z',
              ),
            );

        // Archiving without archiveBoundSavingPlans=true MUST reject
        await expectLater(
          () => accRepo.archiveAccountOffline(
            instanceId: 'inst-1',
            userId: 'u1',
            accountId: 'a1',
            mutationId: 'ma2',
            archiveBoundSavingPlans: false,
          ),
          throwsA(
            isA<AccountStorageException>().having(
              (e) => e.errorCode,
              'code',
              'ENTITY_REFERENCED_ARCHIVE_ONLY',
            ),
          ),
        );

        // Deleting account referenced only by saving_plan MUST reject
        await expectLater(
          () => accRepo.deleteAccountOffline(
            instanceId: 'inst-1',
            userId: 'u1',
            accountId: 'a1',
            mutationId: 'ma3',
            hasReferences: false,
          ),
          throwsA(
            isA<AccountStorageException>().having(
              (e) => e.errorCode,
              'code',
              'ENTITY_REFERENCED_ARCHIVE_ONLY',
            ),
          ),
        );
      },
    );

    test(
      'TransactionRepository enforces bound accounts on linked personal transfer and supports Form 5 edit',
      () async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);
        await SessionStorageRepository(db).saveAuthenticatedBootstrap(
          session: _sessionInput(),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );
        final accRepo = AccountRepository(db);
        await accRepo.createAccountOffline(
          instanceId: 'inst-1',
          userId: 'u1',
          accountId: 'a1',
          mutationId: 'ma1',
          accountGroup: 'fund',
          subType: 'bank_card',
          iconKey: 'bank_cmb',
          name: '已绑卡',
          includeInNetWorth: true,
          openingBalanceCent: 50000,
          clientCreatedBizDate: '2026-01-01',
        );
        await accRepo.createAccountOffline(
          instanceId: 'inst-1',
          userId: 'u1',
          accountId: 'a2',
          mutationId: 'ma2',
          accountGroup: 'fund',
          subType: 'cash',
          iconKey: 'cash',
          name: '未绑卡',
          includeInNetWorth: true,
          openingBalanceCent: 50000,
          clientCreatedBizDate: '2026-01-01',
        );
        // Bind only a1 and Bob's bound account b1 to l1
        await db.into(db.localLedgerBoundAccounts).insert(
              LocalLedgerBoundAccountsCompanion.insert(
                instanceId: 'inst-1',
                userId: 'u1',
                ledgerId: 'l1',
                accountId: 'a1',
                ownerUserId: 'u1',
                ownerNickname: 'u1',
                boundByUserId: 'u1',
                accountGroup: 'fund',
                subType: 'bank_card',
                iconKey: 'bank_cmb',
                name: '已绑卡',
                createdAt: '2026-01-01T00:00:00Z',
              ),
            );
        await db.into(db.localLedgerBoundAccounts).insert(
              LocalLedgerBoundAccountsCompanion.insert(
                instanceId: 'inst-1',
                userId: 'u1',
                ledgerId: 'l1',
                accountId: 'b1',
                ownerUserId: 'u2',
                ownerNickname: 'Bob',
                boundByUserId: 'u2',
                accountGroup: 'fund',
                subType: 'bank_card',
                iconKey: 'bank_icbc',
                name: 'Bob卡',
                createdAt: '2026-01-01T00:00:00Z',
              ),
            );

        final txRepo = TransactionRepository(db);
        // Personal transfer linked to l1 using unbound a2 MUST reject
        await expectLater(
          () => txRepo.createPersonalTransferOffline(
            instanceId: 'inst-1',
            userId: 'u1',
            transactionId: 'tx-unbound',
            mutationId: 'mtx-u',
            amountCent: 1000,
            fromAccountId: 'a1',
            toAccountId: 'a2',
            ledgerId: 'l1',
            bizDate: '2026-04-01',
          ),
          throwsA(
            isA<TransactionStorageException>().having(
              (e) => e.errorCode,
              'code',
              'ACCOUNT_NOT_BOUND_TO_LEDGER',
            ),
          ),
        );

        // Create & edit Form 5 cross-user transfer (a1 -> b1) cleanly!
        await txRepo.createLedgerTransferOffline(
          instanceId: 'inst-1',
          userId: 'u1',
          transactionId: 'tx-f5',
          mutationId: 'mtx-f5-1',
          ledgerId: 'l1',
          amountCent: 2000,
          fromAccountId: 'a1',
          toAccountId: 'b1',
          bizDate: '2026-04-01',
        );
        final updated = await txRepo.updateTransactionOffline(
          instanceId: 'inst-1',
          userId: 'u1',
          transactionId: 'tx-f5',
          mutationId: 'mtx-f5-2',
          amountCent: 3500,
          accountId: 'a1',
          toAccountId: 'b1',
          bizDate: '2026-04-02',
          note: '给Bob转生活费',
        );
        expect(updated.amountCent, 3500);
        expect(updated.toAccountId, 'b1');
        expect(updated.note, '给Bob转生活费');
      },
    );
  });

  group('SyncEngine 401 refresh mid-sync, incremental since_seq & ConflictResolution rebind', () {
    test(
      'SyncEngine refreshes expired token during openSyncRound and passes since_seq hints',
      () async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);
        final tokenStore = InMemoryTokenSecureStore();
        final repo = SessionStorageRepository(db, tokenStore: tokenStore);
        await repo.saveAuthenticatedBootstrap(
          session: _sessionInput(accessToken: 'tok-v1', refreshToken: 'ref-v1'),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );
        await (db.update(db.syncCursors)
              ..where((t) => t.scopeKey.equals('user')))
            .write(const SyncCursorsCompanion(lastSeq: Value('12')));
        await (db.update(db.syncCursors)..where((t) => t.scopeKey.equals('l1')))
            .write(const SyncCursorsCompanion(lastSeq: Value('25')));

        Map<String, dynamic>? capturedRoundBody;
        var roundCalls = 0;

        final api = CashewApiClient(
          httpClient: MockClient((req) async {
            final auth = req.headers['authorization'];
            if (req.url.path == '/api/v1/sync/handshake') {
              return http.Response(
                jsonEncode({
                  'instance_id': 'inst-1',
                  'protocol_version': 1,
                  'minimum_client_version': '1.0.0',
                  'sync_epoch': '1',
                  'auth_epoch': '1',
                  'server_time': '2026-04-10T10:00:00+08:00',
                  'sync_epoch_changed': false,
                  'user_latest_seq': '12',
                  'ledgers': [
                    {
                      'ledger_id': 'l1',
                      'name': '默认账本',
                      'role': 'owner',
                      'membership_epoch': '1',
                      'ledger_version': '1',
                      'content_epoch': '1',
                      'hidden_at': null,
                      'latest_seq': '25',
                    },
                  ],
                  'revoked_ledger_ids': [],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (req.url.path == '/api/v1/sync/rounds') {
              roundCalls++;
              if (auth == 'Bearer tok-v1') {
                return http.Response(
                  jsonEncode({
                    'error_code': 'AUTH_TOKEN_EXPIRED',
                    'message': 'expired',
                    'retryable': false,
                    'request_id': 'r1',
                    'timestamp': '2026-04-10T10:00:00+08:00',
                  }),
                  401,
                  headers: {'content-type': 'application/json'},
                );
              }
              capturedRoundBody = jsonDecode(req.body) as Map<String, dynamic>;
              return http.Response(
                jsonEncode({
                  'sync_round_id': 'round-1',
                  'instance_id': 'inst-1',
                  'sync_epoch': '1',
                  'user_high_watermark': '12',
                  'ledgers': [
                    {
                      'ledger_id': 'l1',
                      'membership_epoch': '1',
                      'content_epoch': '1',
                      'ledger_version': '1',
                      'high_watermark': '25',
                    },
                  ],
                  'account_balance_versions': {},
                  'expires_at': '2026-04-10T10:30:00+08:00',
                }),
                201,
                headers: {'content-type': 'application/json'},
              );
            }
            if (req.url.path == '/api/v1/auth/refresh') {
              return http.Response(
                jsonEncode({
                  'instance_id': 'inst-1',
                  'token_type': 'Bearer',
                  'access_token': 'tok-v2',
                  'refresh_token': 'ref-v2',
                  'expires_in_seconds': 900,
                  'auth_epoch': '1',
                  'sync_epoch': '1',
                  'user': {
                    'id': 'u1',
                    'email': 'u1@example.com',
                    'nickname': 'u1',
                    'is_admin': false,
                    'created_at': '2026-01-01T00:00:00Z',
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (req.url.path == '/api/v1/sync/pull/user') {
              expect(auth, 'Bearer tok-v2');
              return http.Response(
                jsonEncode({
                  'snapshot_id': 'snap-u',
                  'sync_round_id': 'round-1',
                  'scope': 'user',
                  'sync_epoch': '1',
                  'high_watermark': '12',
                  'latest_seq': '12',
                  'expires_at': '2026-04-10T10:30:00+08:00',
                  'has_more': false,
                  'next_page_token': null,
                  'account_balance_versions': {},
                  'items': [],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (req.url.path == '/api/v1/sync/pull/ledger') {
              expect(auth, 'Bearer tok-v2');
              return http.Response(
                jsonEncode({
                  'snapshot_id': 'snap-l',
                  'sync_round_id': 'round-1',
                  'scope': 'ledger',
                  'ledger_id': 'l1',
                  'sync_epoch': '1',
                  'membership_epoch': '1',
                  'content_epoch': '1',
                  'ledger_version': '1',
                  'high_watermark': '25',
                  'latest_seq': '25',
                  'expires_at': '2026-04-10T10:30:00+08:00',
                  'has_more': false,
                  'next_page_token': null,
                  'items': [],
                  'bound_accounts': [],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('{}', 404);
          }),
        );

        final engine = SyncEngine(
          database: db,
          apiClient: api,
          sessionRepository: repo,
        );
        final res = await engine.syncNow();
        expect(res.succeeded, isTrue, reason: res.errorMessage);
        expect(roundCalls, 2);
        expect(capturedRoundBody?['user_since_seq'], '12');
        expect(capturedRoundBody?['ledger_since_seqs'], {'l1': '25'});
      },
    );

    test(
      'ConflictResolutionService rebinds blocked child category & restores rolled-back child transaction',
      () async {
        final db = CashewDatabase.inMemory();
        addTearDown(db.close);
        await SessionStorageRepository(db).saveAuthenticatedBootstrap(
          session: _sessionInput(),
          ledgers: [_ledgerSummary('l1')],
          categoriesByLedger: const {},
        );
        // Simulate an isolated category create draft + a blocked child transaction whose optimistic row was rolled back
        await db.into(db.outboxMutations).insert(
              OutboxMutationsCompanion.insert(
                mutationId: 'm-cat-old',
                instanceId: 'inst-1',
                userId: 'u1',
                scope: 'ledger',
                entityType: 'category',
                operation: 'create',
                entityId: 'cat-old',
                ledgerId: const Value('l1'),
                payloadJson: jsonEncode({
                  'kind': 'expense',
                  'name': '餐饮',
                  'icon': 'food_dining',
                  'sort': 0,
                }),
                status: const Value('isolated'),
                createdAt: '2026-04-01T00:00:01Z',
                updatedAt: '2026-04-01T00:00:01Z',
              ),
            );
        await db.into(db.outboxMutations).insert(
              OutboxMutationsCompanion.insert(
                mutationId: 'm-tx-child',
                instanceId: 'inst-1',
                userId: 'u1',
                scope: 'ledger',
                entityType: 'transaction',
                operation: 'create',
                entityId: 'tx-child',
                ledgerId: const Value('l1'),
                dependsOnJson: Value(jsonEncode(['m-cat-old'])),
                payloadJson: jsonEncode({
                  'type': 'expense',
                  'amount_cent': 2500,
                  'account_id': 'acc1',
                  'category_id': 'cat-old',
                  'biz_date': '2026-04-01',
                }),
                status: const Value('blocked_by_parent'),
                createdAt: '2026-04-01T00:00:02Z',
                updatedAt: '2026-04-01T00:00:02Z',
              ),
            );
        await db.into(db.syncConflictDrafts).insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft-cat',
                instanceId: 'inst-1',
                userId: 'u1',
                originalMutationId: const Value('m-cat-old'),
                category: 'business_conflict',
                scope: 'ledger',
                entityType: 'category',
                operation: 'create',
                entityId: 'cat-old',
                ledgerId: const Value('l1'),
                localPayloadJson: jsonEncode({
                  'kind': 'expense',
                  'name': '餐饮',
                  'icon': 'food_dining',
                  'sort': 0,
                }),
                errorCode: 'CATEGORY_NAME_CONFLICT',
                errorMessage: 'duplicate',
                createdAt: '2026-04-01T00:00:01Z',
                updatedAt: '2026-04-01T00:00:01Z',
              ),
            );

        final svc = ConflictResolutionService(db);
        final created = await svc.resolveSaveAsNewRecord(
          'draft-cat',
          editedPayload: const {'name': '餐饮2'},
        );

        final childMut = await (db.select(
          db.outboxMutations,
        )..where((t) => t.mutationId.equals('m-tx-child'))).getSingle();
        expect(childMut.status, 'pending');
        expect(jsonDecode(childMut.dependsOnJson), [created.newMutationId]);
        expect(
          (jsonDecode(childMut.payloadJson) as Map)['category_id'],
          created.newEntityId,
        );

        // Rolled-back optimistic child transaction MUST be restored locally with new category_id
        final restoredTx = await (db.select(
          db.localTransactions,
        )..where((t) => t.id.equals('tx-child'))).getSingle();
        expect(restoredTx.categoryId, created.newEntityId);
      },
    );
  });
}
