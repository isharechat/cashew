import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/sync/sync.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const ledgerId = 'cccccccc-0000-4000-8000-000000000001';
  const catFoodId = '33333333-3333-4333-8333-333333333333';
  const accAId = 'aaaaaaaa-0000-4000-8000-000000000010';
  const accBId = 'aaaaaaaa-0000-4000-8000-000000000099';
  const txXId = 'dddddddd-0000-4000-8000-000000000001';
  const serverUrl = 'https://sync.example.com';

  http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  Future<CashewDatabase> openTempDb(Directory dir, String name) async {
    final db = CashewDatabase.openFile(File('${dir.path}/$name.sqlite'));
    final sessionRepo = SessionStorageRepository(db);
    await sessionRepo.saveAuthenticatedBootstrap(
      session: const PersistedSessionInput(
        instanceId: instanceId,
        userId: userId,
        serverUrl: serverUrl,
        email: 'user@example.com',
        nickname: '小满',
        isAdmin: true,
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
            nickname: '小满',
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

    // Seed initial synced Account A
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
            name: '账户A',
            openingBalanceCent: const Value(50000),
            openingEffectiveDate: const Value('2026-01-01'),
            createdAt: '2026-01-01T00:00:00+08:00',
            updatedAt: '2026-01-01T00:00:00+08:00',
            lastSeq: const Value('1'),
          ),
        );
    return db;
  }

  Map<String, dynamic> handshakeJson({
    String syncEpoch = '1',
    bool syncEpochChanged = false,
  }) => {
    'instance_id': instanceId,
    'protocol_version': 1,
    'minimum_client_version': '1.0.0',
    'sync_epoch': syncEpoch,
    'auth_epoch': '1',
    'server_time': '2026-12-26T12:00:00+08:00',
    'sync_epoch_changed': syncEpochChanged,
    'user_latest_seq': '2',
    'ledgers': [
      {
        'ledger_id': ledgerId,
        'name': '日常账本',
        'role': 'owner',
        'membership_epoch': '1',
        'ledger_version': '2',
        'content_epoch': '1',
        'hidden_at': null,
        'latest_seq': '12',
      },
    ],
    'revoked_ledger_ids': <String>[],
  };

  Map<String, dynamic> roundJson({String syncEpoch = '1'}) => {
    'sync_round_id': '99999999-9999-4999-8999-999999999999',
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'user_high_watermark': '2',
    'ledgers': [
      {
        'ledger_id': ledgerId,
        'membership_epoch': '1',
        'content_epoch': '1',
        'ledger_version': '2',
        'high_watermark': '12',
      },
    ],
    'account_balance_versions': {accAId: '1'},
    'expires_at': '2026-12-26T12:15:00+08:00',
  };

  group('ConflictResolutionService & SyncEngine (Real temp-file SQLite)', () {
    test('BASE_SEQ_CONFLICT isolates draft without blocking unrelated items, Keep Local uses new mutation_id + new base_seq, Keep Server enqueues zero items', () async {
      final dir = await Directory.systemTemp.createTemp('cashew_t07_c1_');
      final db = await openTempDb(dir, 'c1');
      try {
        // Seed existing synced expense X at seq 11
        await db
            .into(db.localTransactions)
            .insert(
              LocalTransactionsCompanion.insert(
                id: txXId,
                instanceId: instanceId,
                userId: userId,
                scope: 'ledger',
                ownerUserId: userId,
                ledgerId: const Value(ledgerId),
                type: 'expense',
                amountCent: 5000,
                accountId: const Value(accAId),
                categoryId: const Value(catFoodId),
                note: const Value('原始备注'),
                bizDate: '2026-12-25',
                createdBy: userId,
                createdAt: '2026-12-25T10:00:00+08:00',
                updatedAt: '2026-12-25T10:00:00+08:00',
                lastSeq: const Value('11'),
              ),
            );

        // Queue 2 unrelated mutations: (1) conflicting edit to X, (2) unrelated new expense Y
        const mutConflictId = '20000000-0000-4000-8000-000000000001';
        const mutUnrelatedId = '20000000-0000-4000-8000-000000000002';
        final outbox = OutboxDependencyEngine(db);
        await outbox.enqueueOrCoalesce(
          mutationId: mutConflictId,
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'update',
          entityId: txXId,
          ledgerId: ledgerId,
          membershipEpoch: '1',
          contentEpoch: '1',
          baseSeq: '11',
          dependsOn: const [],
          payload: {'note': '设备乙离线备注'},
          timestamp: '2026-12-26T10:00:00Z',
        );
        await outbox.enqueueOrCoalesce(
          mutationId: mutUnrelatedId,
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'create',
          entityId: 'eeeeeeee-0000-4000-8000-000000000099',
          ledgerId: ledgerId,
          membershipEpoch: '1',
          contentEpoch: '1',
          dependsOn: const [],
          payload: {
            'type': 'expense',
            'amount_cent': 1200,
            'account_id': accAId,
            'category_id': catFoodId,
            'biz_date': '2026-12-26',
            'note': '无关记录',
          },
          timestamp: '2026-12-26T10:01:00Z',
        );

        final pushedMutationIds = <String>[];
        final pushedBaseSeqs = <String?>[];

        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/sync/handshake')) {
            return jsonResponse(handshakeJson());
          }
          if (req.url.path.endsWith('/sync/push')) {
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            final muts = (body['mutations'] as List<dynamic>)
                .cast<Map<String, dynamic>>();
            final results = <Map<String, dynamic>>[];
            for (final m in muts) {
              final mid = m['mutation_id'] as String;
              pushedMutationIds.add(mid);
              pushedBaseSeqs.add(m['base_seq'] as String?);
              if (mid == mutConflictId) {
                results.add({
                  'mutation_id': mid,
                  'entity_type': 'transaction',
                  'entity_id': txXId,
                  'status': 'conflict',
                  'error_code': 'BASE_SEQ_CONFLICT',
                  'message': 'base_seq mismatch',
                  'retryable': false,
                  'server_deleted': false,
                  'server_record': {
                    'id': txXId,
                    'scope': 'ledger',
                    'owner_user_id': userId,
                    'ledger_id': ledgerId,
                    'author_detached': false,
                    'account_masked': false,
                    'type': 'expense',
                    'amount_cent': 5000,
                    'account_id': accAId,
                    'category_id': catFoodId,
                    'note': '设备甲服务端备注',
                    'source': 'manual',
                    'biz_date': '2026-12-25',
                    'created_by': userId,
                    'created_at': '2026-12-25T10:00:00+08:00',
                    'updated_at': '2026-12-26T11:00:00+08:00',
                    'deleted_at': null,
                    'last_seq': '12',
                  },
                });
              } else {
                results.add({
                  'mutation_id': mid,
                  'entity_type': m['entity_type'],
                  'entity_id': m['entity_id'],
                  'status': 'accepted',
                  'assigned_seq': '13',
                  'account_balance_versions': {accAId: '2'},
                });
              }
            }
            return jsonResponse({
              'instance_id': instanceId,
              'sync_epoch': '1',
              'results': results,
            });
          }
          if (req.url.path.endsWith('/sync/rounds')) {
            return jsonResponse(roundJson());
          }
          if (req.url.path.endsWith('/sync/pull/user')) {
            return jsonResponse({
              'snapshot_id': 'snap-u',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'user',
              'sync_epoch': '1',
              'high_watermark': '2',
              'latest_seq': '2',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'account_balance_versions': {accAId: '2'},
              'items': <Object>[],
            });
          }
          if (req.url.path.endsWith('/sync/pull/ledger')) {
            return jsonResponse({
              'snapshot_id': 'snap-l',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'ledger',
              'ledger_id': ledgerId,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '2',
              'high_watermark': '12',
              'latest_seq': '12',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'items': <Object>[],
            });
          }
          return http.Response('Not found', 404);
        });

        final api = CashewApiClient(httpClient: mockHttp);
        final engine = SyncEngine(database: db, apiClient: api);
        final conflictService = ConflictResolutionService(db);

        // Sync 1: conflict isolated, unrelated item pushed & accepted!
        final res1 = await engine.syncNow();
        expect(res1.succeeded, isTrue);
        expect(res1.pushedCount, 1);
        expect(res1.isolatedCount, 1);

        final drafts = await conflictService.listOpenDrafts(instanceId, userId);
        expect(drafts.length, 1);
        expect(drafts.first.category, 'business_conflict');
        expect(drafts.first.errorCode, 'BASE_SEQ_CONFLICT');
        expect(drafts.first.serverLatestSeq, '12');

        // Keep Local: MUST generate a NEW mutation_id + base_seq = '12'
        final newMutId = await conflictService.resolveKeepLocal(
          drafts.first.draftId,
        );
        expect(newMutId, isNot(equals(mutConflictId)));
        expect(
          await conflictService.listOpenDrafts(instanceId, userId),
          isEmpty,
        );

        // Sync 2: new mutation_id with base_seq='12' is pushed and accepted
        final res2 = await engine.syncNow();
        expect(res2.succeeded, isTrue);
        expect(pushedMutationIds.last, newMutId);
        expect(pushedBaseSeqs.last, '12');

        // Also verify Keep Server produces ZERO outbox enqueue
        await db
            .into(db.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft-keep-server',
                instanceId: instanceId,
                userId: userId,
                category: 'business_conflict',
                scope: 'ledger',
                entityType: 'transaction',
                operation: 'update',
                entityId: txXId,
                ledgerId: const Value(ledgerId),
                localPayloadJson: '{"note":"discard me"}',
                serverLatestSeq: const Value('14'),
                errorCode: 'BASE_SEQ_CONFLICT',
                errorMessage: 'conflict',
                createdAt: '2026-12-26T12:00:00Z',
                updatedAt: '2026-12-26T12:00:00Z',
              ),
            );
        await conflictService.resolveKeepServer('draft-keep-server');
        expect(await outbox.listActiveMutations(instanceId, userId), isEmpty);
        expect(await db.runForeignKeyCheck(), isEmpty);
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });

    test('Cross-domain conflict server_record referencing unsynced Account B is staged and committed atomically with sync_round_id (0 FK violations)', () async {
      final dir = await Directory.systemTemp.createTemp('cashew_t07_c2_');
      final db = await openTempDb(dir, 'c2');
      try {
        await db
            .into(db.localTransactions)
            .insert(
              LocalTransactionsCompanion.insert(
                id: txXId,
                instanceId: instanceId,
                userId: userId,
                scope: 'ledger',
                ownerUserId: userId,
                ledgerId: const Value(ledgerId),
                type: 'expense',
                amountCent: 5000,
                accountId: const Value(accAId),
                categoryId: const Value(catFoodId),
                note: const Value('原备注'),
                bizDate: '2026-12-25',
                createdBy: userId,
                createdAt: '2026-12-25T10:00:00+08:00',
                updatedAt: '2026-12-25T10:00:00+08:00',
                lastSeq: const Value('11'),
              ),
            );

        final outbox = OutboxDependencyEngine(db);
        await outbox.enqueueOrCoalesce(
          mutationId: '20000000-0000-4000-8000-000000000010',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'update',
          entityId: txXId,
          ledgerId: ledgerId,
          membershipEpoch: '1',
          contentEpoch: '1',
          baseSeq: '11',
          dependsOn: const [],
          payload: {'note': '设备乙改备注'},
          timestamp: '2026-12-26T10:00:00Z',
        );

        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/sync/handshake')) {
            return jsonResponse(handshakeJson());
          }
          if (req.url.path.endsWith('/sync/push')) {
            // Server conflict version references Account B (NOT yet in Device 2 SQLite!)
            return jsonResponse({
              'instance_id': instanceId,
              'sync_epoch': '1',
              'results': [
                {
                  'mutation_id': '20000000-0000-4000-8000-000000000010',
                  'entity_type': 'transaction',
                  'entity_id': txXId,
                  'status': 'conflict',
                  'error_code': 'BASE_SEQ_CONFLICT',
                  'message': 'base_seq mismatch',
                  'retryable': false,
                  'server_deleted': false,
                  'server_record': {
                    'id': txXId,
                    'scope': 'ledger',
                    'owner_user_id': userId,
                    'ledger_id': ledgerId,
                    'author_detached': false,
                    'account_masked': false,
                    'type': 'expense',
                    'amount_cent': 5000,
                    'account_id': accBId, // Unsynced Account B!
                    'category_id': catFoodId,
                    'note': '设备甲改到新建账户B',
                    'source': 'manual',
                    'biz_date': '2026-12-25',
                    'created_by': userId,
                    'created_at': '2026-12-25T10:00:00+08:00',
                    'updated_at': '2026-12-26T11:00:00+08:00',
                    'deleted_at': null,
                    'last_seq': '12',
                  },
                },
              ],
            });
          }
          if (req.url.path.endsWith('/sync/rounds')) {
            return jsonResponse(roundJson());
          }
          if (req.url.path.endsWith('/sync/pull/user')) {
            // Account B arrives in the consistent sync_round_id user snapshot!
            return jsonResponse({
              'snapshot_id': 'snap-u',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'user',
              'sync_epoch': '1',
              'high_watermark': '2',
              'latest_seq': '2',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'account_balance_versions': {accAId: '1', accBId: '1'},
              'items': [
                {
                  'entity_type': 'account',
                  'seq': '2',
                  'deleted': false,
                  'record': {
                    'id': accBId,
                    'user_id': userId,
                    'account_group': 'fund',
                    'sub_type': 'bank_card',
                    'icon_key': 'bank_cmb',
                    'name': '新建账户B',
                    'note': null,
                    'include_in_net_worth': true,
                    'opening_balance_cent': 0,
                    'opening_effective_date': null,
                    'account_balance_version': '1',
                    'sort': 1,
                    'created_at': '2026-12-26T10:30:00+08:00',
                    'updated_at': '2026-12-26T10:30:00+08:00',
                    'deleted_at': null,
                    'last_seq': '2',
                  },
                },
              ],
            });
          }
          if (req.url.path.endsWith('/sync/pull/ledger')) {
            return jsonResponse({
              'snapshot_id': 'snap-l',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'ledger',
              'ledger_id': ledgerId,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '2',
              'high_watermark': '12',
              'latest_seq': '12',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'items': <Object>[],
            });
          }
          return http.Response('Not found', 404);
        });

        final engine = SyncEngine(
          database: db,
          apiClient: CashewApiClient(httpClient: mockHttp),
        );
        final res = await engine.syncNow();
        expect(res.succeeded, isTrue);

        // Both Account B and updated Expense X referencing Account B are committed with ZERO FK violations!
        final accounts = await db.select(db.localAccounts).get();
        expect(accounts.map((a) => a.id), containsAll([accAId, accBId]));
        final tx = await (db.select(
          db.localTransactions,
        )..where((t) => t.id.equals(txXId))).getSingle();
        expect(tx.accountId, accBId);
        expect(tx.note, '设备甲改到新建账户B');
        expect(await db.runForeignKeyCheck(), isEmpty);
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });

    test('TOMBSTONE_CONFLICT forbids Keep Local and only allows Discard or Save as New UUID', () async {
      final dir = await Directory.systemTemp.createTemp('cashew_t07_c3_');
      final db = await openTempDb(dir, 'c3');
      try {
        final service = ConflictResolutionService(db);
        await db
            .into(db.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: 'draft-tomb',
                instanceId: instanceId,
                userId: userId,
                category: 'business_conflict',
                scope: 'ledger',
                entityType: 'transaction',
                operation: 'update',
                entityId: txXId,
                ledgerId: const Value(ledgerId),
                localPayloadJson: jsonEncode({
                  'type': 'expense',
                  'amount_cent': 4500,
                  'account_id': accAId,
                  'category_id': catFoodId,
                  'biz_date': '2026-12-26',
                  'note': '抢救的备注',
                }),
                serverDeleted: const Value(true),
                serverLatestSeq: const Value('15'),
                errorCode: 'TOMBSTONE_CONFLICT',
                errorMessage: '服务端已软删',
                createdAt: '2026-12-26T12:00:00Z',
                updatedAt: '2026-12-26T12:00:00Z',
              ),
            );

        // Keep Local MUST throw!
        await expectLater(
          () => service.resolveKeepLocal('draft-tomb'),
          throwsA(isA<ConflictResolutionException>()),
        );

        // Save as New Record succeeds with a brand-new UUID + new mutation_id
        final saved = await service.resolveSaveAsNewRecord('draft-tomb');
        expect(saved.newEntityId, isNot(equals(txXId)));

        final newTx = await (db.select(
          db.localTransactions,
        )..where((t) => t.id.equals(saved.newEntityId))).getSingle();
        expect(newTx.note, '抢救的备注');
        expect(newTx.amountCent, 4500);
        expect(await db.runForeignKeyCheck(), isEmpty);
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });

    test('Offline create rejected rolls back optimistic row in same drift tx, blocks dependent child, and rebinds child on Save as New', () async {
      final dir = await Directory.systemTemp.createTemp('cashew_t07_c4_');
      final db = await openTempDb(dir, 'c4');
      try {
        const newAccId = 'aaaaaaaa-0000-4000-8000-000000000077';
        const childTxId = 'dddddddd-0000-4000-8000-000000000077';
        const mutAccId = 'mut-acc-create';
        const mutChildId = 'mut-child-tx-create';

        // Optimistic offline create Account + dependent child expense
        await db
            .into(db.localAccounts)
            .insert(
              LocalAccountsCompanion.insert(
                id: newAccId,
                instanceId: instanceId,
                userId: userId,
                accountGroup: 'fund',
                subType: 'cash',
                iconKey: 'cash',
                name: '重名账户',
                createdAt: '2026-12-26T10:00:00Z',
                updatedAt: '2026-12-26T10:00:00Z',
              ),
            );
        await db
            .into(db.localTransactions)
            .insert(
              LocalTransactionsCompanion.insert(
                id: childTxId,
                instanceId: instanceId,
                userId: userId,
                scope: 'ledger',
                ownerUserId: userId,
                ledgerId: const Value(ledgerId),
                type: 'expense',
                amountCent: 2000,
                accountId: const Value(newAccId),
                categoryId: const Value(catFoodId),
                note: const Value('依赖子流水'),
                bizDate: '2026-12-26',
                createdBy: userId,
                createdAt: '2026-12-26T10:01:00Z',
                updatedAt: '2026-12-26T10:01:00Z',
              ),
            );

        final outbox = OutboxDependencyEngine(db);
        await outbox.enqueueOrCoalesce(
          mutationId: mutAccId,
          instanceId: instanceId,
          userId: userId,
          scope: 'user',
          entityType: 'account',
          operation: 'create',
          entityId: newAccId,
          dependsOn: const [],
          payload: {
            'account_group': 'fund',
            'sub_type': 'cash',
            'icon_key': 'cash',
            'name': '重名账户',
            'include_in_net_worth': true,
            'opening_balance_cent': 0,
          },
          timestamp: '2026-12-26T10:00:00Z',
        );
        await outbox.enqueueOrCoalesce(
          mutationId: mutChildId,
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'create',
          entityId: childTxId,
          ledgerId: ledgerId,
          membershipEpoch: '1',
          contentEpoch: '1',
          dependsOn: const [mutAccId],
          payload: {
            'type': 'expense',
            'amount_cent': 2000,
            'account_id': newAccId,
            'category_id': catFoodId,
            'biz_date': '2026-12-26',
            'note': '依赖子流水',
          },
          timestamp: '2026-12-26T10:01:00Z',
        );

        final mockHttp = MockClient((req) async {
          if (req.url.path.endsWith('/sync/handshake')) {
            return jsonResponse(handshakeJson());
          }
          if (req.url.path.endsWith('/sync/push')) {
            return jsonResponse({
              'instance_id': instanceId,
              'sync_epoch': '1',
              'results': [
                {
                  'mutation_id': mutAccId,
                  'entity_type': 'account',
                  'entity_id': newAccId,
                  'status': 'rejected',
                  'error_code': 'ACCOUNT_NAME_CONFLICT',
                  'message': '账户名称已存在',
                  'retryable': false,
                },
              ],
            });
          }
          if (req.url.path.endsWith('/sync/rounds')) {
            return jsonResponse(roundJson());
          }
          if (req.url.path.endsWith('/sync/pull/user')) {
            return jsonResponse({
              'snapshot_id': 's1',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'user',
              'sync_epoch': '1',
              'high_watermark': '2',
              'latest_seq': '2',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'account_balance_versions': {accAId: '1'},
              'items': <Object>[],
            });
          }
          if (req.url.path.endsWith('/sync/pull/ledger')) {
            return jsonResponse({
              'snapshot_id': 's2',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'ledger',
              'ledger_id': ledgerId,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '2',
              'high_watermark': '12',
              'latest_seq': '12',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'items': <Object>[],
            });
          }
          return http.Response('Not found', 404);
        });

        final engine = SyncEngine(
          database: db,
          apiClient: CashewApiClient(httpClient: mockHttp),
        );
        final service = ConflictResolutionService(db);

        await engine.syncNow();

        // Optimistic rejected Account was rolled back!
        final accRow = await (db.select(
          db.localAccounts,
        )..where((t) => t.id.equals(newAccId))).getSingleOrNull();
        expect(accRow, isNull);

        // Child outbox mutation is blocked_by_parent
        final childOutbox = await (db.select(
          db.outboxMutations,
        )..where((t) => t.mutationId.equals(mutChildId))).getSingle();
        expect(childOutbox.status, 'blocked_by_parent');

        // Parent draft is in sync_conflict_drafts
        final drafts = await service.listOpenDrafts(instanceId, userId);
        expect(drafts.length, 1);

        // Resolve parent by Save as New Record (renamed) -> child rebinds to new parent ID & becomes pending!
        final rebound = await service.resolveSaveAsNewRecord(
          drafts.first.draftId,
          editedPayload: {'name': '不重名账户'},
        );
        final reboundChild = await (db.select(
          db.outboxMutations,
        )..where((t) => t.mutationId.equals(mutChildId))).getSingle();
        expect(reboundChild.status, 'pending');
        expect(
          OutboxDependencyEngine.parseDependsOn(reboundChild),
          contains(rebound.newMutationId),
        );
        final childPayload =
            jsonDecode(reboundChild.payloadJson) as Map<String, dynamic>;
        expect(childPayload['account_id'], rebound.newEntityId);
        expect(await db.runForeignKeyCheck(), isEmpty);
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });

    test('sync_epoch change isolates drafts & rebuilds snapshot; auth_epoch 401 safely preserves unsent drafts; logout clears all local copies cleanly', () async {
      final dir = await Directory.systemTemp.createTemp('cashew_t07_c5_');
      final db = await openTempDb(dir, 'c5');
      try {
        final outbox = OutboxDependencyEngine(db);
        await outbox.enqueueOrCoalesce(
          mutationId: 'mut-before-auth-epoch',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'create',
          entityId: 'dddddddd-0000-4000-8000-000000000088',
          ledgerId: ledgerId,
          membershipEpoch: '1',
          contentEpoch: '1',
          dependsOn: const [],
          payload: {'note': '未发离线草稿'},
          timestamp: '2026-12-26T10:00:00Z',
        );

        // 1. Simulate 401 AUTH_EPOCH_MISMATCH on handshake & refresh
        final auth401Http = MockClient((req) async {
          return http.Response(
            jsonEncode({
              'error_code': 'AUTH_EPOCH_MISMATCH',
              'message': 'auth_epoch rotated',
              'retryable': false,
            }),
            401,
          );
        });
        final engine401 = SyncEngine(
          database: db,
          apiClient: CashewApiClient(httpClient: auth401Http),
        );
        final res401 = await engine401.syncNow();
        expect(res401.succeeded, isFalse);
        expect(res401.phase, SyncPhase.authRequired);

        final service = ConflictResolutionService(db);
        final authDrafts = await service.listOpenDrafts(
          instanceId,
          userId,
          category: 'auth_or_epoch',
        );
        expect(authDrafts.length, 1);
        expect(authDrafts.first.errorCode, 'AUTH_EPOCH_MISMATCH');

        // 2. Simulate sync_epoch rotation (1 -> 2) with another pending draft
        await outbox.enqueueOrCoalesce(
          mutationId: 'mut-before-sync-epoch',
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'create',
          entityId: 'dddddddd-0000-4000-8000-000000000089',
          ledgerId: ledgerId,
          membershipEpoch: '1',
          contentEpoch: '1',
          dependsOn: const [],
          payload: {'note': '旧sync_epoch草稿'},
          timestamp: '2026-12-26T10:05:00Z',
        );
        var pushCalled = false;
        final syncEpochHttp = MockClient((req) async {
          if (req.url.path.endsWith('/sync/handshake')) {
            return jsonResponse(
              handshakeJson(syncEpoch: '2', syncEpochChanged: true),
            );
          }
          if (req.url.path.endsWith('/sync/push')) {
            pushCalled = true;
            return http.Response('Should not push!', 500);
          }
          if (req.url.path.endsWith('/sync/rounds')) {
            return jsonResponse(roundJson(syncEpoch: '2'));
          }
          if (req.url.path.endsWith('/sync/pull/user')) {
            return jsonResponse({
              'snapshot_id': 's-u2',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'user',
              'sync_epoch': '2',
              'high_watermark': '2',
              'latest_seq': '2',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'account_balance_versions': {accAId: '1'},
              'items': <Object>[],
            });
          }
          if (req.url.path.endsWith('/sync/pull/ledger')) {
            return jsonResponse({
              'snapshot_id': 's-l2',
              'sync_round_id': '99999999-9999-4999-8999-999999999999',
              'scope': 'ledger',
              'ledger_id': ledgerId,
              'sync_epoch': '2',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '2',
              'high_watermark': '12',
              'latest_seq': '12',
              'expires_at': '2026-12-26T12:15:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'items': <Object>[],
            });
          }
          return http.Response('Not found', 404);
        });
        final engineEpoch = SyncEngine(
          database: db,
          apiClient: CashewApiClient(httpClient: syncEpochHttp),
        );
        final resEpoch = await engineEpoch.syncNow();
        expect(resEpoch.succeeded, isTrue);
        expect(pushCalled, isFalse);

        final allAuthEpochDrafts = await service.listOpenDrafts(
          instanceId,
          userId,
          category: 'auth_or_epoch',
        );
        expect(
          allAuthEpochDrafts.map((d) => d.errorCode),
          containsAll(['AUTH_EPOCH_MISMATCH', 'SYNC_EPOCH_MISMATCH']),
        );

        // 3. Logout clearSession cleans ALL local tables + drafts with 0 FK violations
        expect(await service.countUnsentDrafts(instanceId, userId), 2);
        await SessionStorageRepository(db).clearSession(instanceId, userId);
        expect(await db.select(db.serverSessions).get(), isEmpty);
        expect(await db.select(db.syncConflictDrafts).get(), isEmpty);
        expect(await db.select(db.outboxMutations).get(), isEmpty);
        expect(await db.select(db.localAccounts).get(), isEmpty);
        expect(await db.runForeignKeyCheck(), isEmpty);
      } finally {
        await db.close();
        await dir.delete(recursive: true);
      }
    });
  });
}
