import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/sync/sync_engine.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const userId = '22222222-2222-4222-8222-222222222222';
  const ledgerId = '33333333-3333-4333-8333-333333333333';
  const expCat1Id = '44444444-4444-4444-8444-444444444441';
  const expCat2Id = '44444444-4444-4444-8444-444444444442';
  const incCatId = '44444444-4444-4444-8444-444444444443';
  const acc1Id = '55555555-5555-4555-8555-555555555551';
  const acc2Id = '55555555-5555-4555-8555-555555555552';

  Future<void> seedBaseData(CashewDatabase db) async {
    await db
        .into(db.serverSessions)
        .insert(
          ServerSessionsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            serverUrl: 'http://localhost:8080',
            email: 'u@example.com',
            nickname: 'TestUser',
            userCreatedAt: '2026-01-01T00:00:00+08:00',
            syncEpoch: '1',
            authEpoch: '1',
            protocolVersion: 1,
            minimumClientVersion: '1.0.0',
            accessToken: 'tok',
            refreshToken: 'ref',
            isActive: const Value(true),
            updatedAt: '2026-03-01T00:00:00+08:00',
          ),
        );
    await db
        .into(db.localLedgers)
        .insert(
          LocalLedgersCompanion.insert(
            id: ledgerId,
            instanceId: instanceId,
            userId: userId,
            name: '日常账本',
            ledgerType: 'daily',
            coverKey: 'cover_daily',
            ledgerVersion: '1',
            contentEpoch: '1',
            role: 'owner',
            membershipStatus: 'active',
            membershipEpoch: '1',
            joinedAt: '2026-01-01T00:00:00+08:00',
            createdAt: '2026-01-01T00:00:00+08:00',
            updatedAt: '2026-01-01T00:00:00+08:00',
          ),
        );
    for (final cat in [
      (expCat1Id, 'expense', '餐饮'),
      (expCat2Id, 'expense', '购物'),
      (incCatId, 'income', '工资'),
    ]) {
      await db
          .into(db.localCategories)
          .insert(
            LocalCategoriesCompanion.insert(
              id: cat.$1,
              instanceId: instanceId,
              userId: userId,
              ledgerId: ledgerId,
              kind: cat.$2,
              name: cat.$3,
              icon: 'cat_icon',
              createdAt: '2026-01-01T00:00:00+08:00',
              updatedAt: '2026-01-01T00:00:00+08:00',
              lastSeq: '1',
            ),
          );
    }
    for (final acc in [(acc1Id, '招行储蓄卡', 50000), (acc2Id, '支付宝', 20000)]) {
      await db
          .into(db.localAccounts)
          .insert(
            LocalAccountsCompanion.insert(
              id: acc.$1,
              instanceId: instanceId,
              userId: userId,
              accountGroup: 'fund',
              subType: 'bank_card',
              iconKey: 'bank_cmb',
              name: acc.$2,
              openingBalanceCent: Value(acc.$3),
              openingEffectiveDate: const Value('2026-02-01'),
              createdAt: '2026-02-01T00:00:00+08:00',
              updatedAt: '2026-02-01T00:00:00+08:00',
              lastSeq: const Value('1'),
            ),
          );
    }
  }

  group(
    'Local edit/delete/refund + Outbox depends_on (real temp-file SQLite)',
    () {
      test('offline refund adds explicit depends_on to unconfirmed original expense and enforces headroom/delete/archived rules', () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'cashew_t08_local_',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final db = CashewDatabase.openFile(
          File('${tempDir.path}/local.sqlite'),
        );
        addTearDown(db.close);

        await seedBaseData(db);
        final txRepo = TransactionRepository(db);
        final accRepo = AccountRepository(db);

        // 1. Offline original expense: 100.00 (10000 cents) on acc1
        const origId = '66666666-6666-4666-8666-666666666601';
        const origMutId = '77777777-7777-4777-8777-777777777701';
        await txRepo.createLedgerTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: origId,
          mutationId: origMutId,
          ledgerId: ledgerId,
          type: 'expense',
          amountCent: 10000,
          accountId: acc1Id,
          categoryId: expCat1Id,
          bizDate: '2026-03-10',
          note: '原单支出',
        );

        // 2. Offline partial refund: 30.00 (3000 cents) into DIFFERENT account acc2
        const refId = '66666666-6666-4666-8666-666666666602';
        const refMutId = '77777777-7777-4777-8777-777777777702';
        final refTx = await txRepo.createRefundOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: refId,
          mutationId: refMutId,
          ledgerId: ledgerId,
          originalTransactionId: origId,
          amountCent: 3000,
          accountId: acc2Id,
          bizDate: '2026-03-11',
          note: '部分退款到支付宝',
        );
        expect(refTx.type, 'refund');
        expect(refTx.categoryId, isNull);
        expect(refTx.originalTransactionId, origId);

        // Verify Outbox depends_on explicitly links refund -> unconfirmed offline original expense!
        final activeOutbox = await txRepo.outbox.listActiveMutations(
          instanceId,
          userId,
        );
        final refOutbox = activeOutbox.firstWhere(
          (m) => m.mutationId == refMutId,
        );
        final deps = OutboxDependencyEngine.parseDependsOn(refOutbox);
        expect(deps, contains(origMutId));

        // 3. Lower original expense to 80.00 & reclassify to expCat2 -> ALLOWED
        final lowered = await txRepo.updateTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: origId,
          mutationId: '77777777-7777-4777-8777-777777777703',
          amountCent: 8000,
          accountId: acc1Id,
          categoryId: expCat2Id,
          bizDate: '2026-03-10',
          note: '降额改分类',
        );
        expect(lowered.amountCent, 8000);
        expect(lowered.categoryId, expCat2Id);

        // 4. Lower original expense to 20.00 (< 30.00 refunded) -> ALLOWED (Qianji mode over-refund)
        final overRefunded = await txRepo.updateTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: origId,
          mutationId: '77777777-7777-4777-8777-777777777704',
          amountCent: 2000,
          accountId: acc1Id,
          categoryId: expCat2Id,
          bizDate: '2026-03-10',
        );
        expect(overRefunded.amountCent, 2000);

        // 5. Restore amount to 80.00 for subsequent checks
        await txRepo.updateTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: origId,
          mutationId: '77777777-7777-4777-8777-777777777705',
          amountCent: 8000,
          accountId: acc1Id,
          categoryId: expCat2Id,
          bizDate: '2026-03-10',
        );

        // 6. Reject refund before original date, type change, and original_transaction_id change
        await expectLater(
          () => txRepo.createRefundOffline(
            instanceId: instanceId,
            userId: userId,
            transactionId: '66666666-6666-4666-8666-666666666699',
            mutationId: '77777777-7777-4777-8777-777777777799',
            ledgerId: ledgerId,
            originalTransactionId: origId,
            amountCent: 1000,
            accountId: acc1Id,
            bizDate: '2026-03-09',
          ),
          throwsA(
            isA<TransactionStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'REFUND_DATE_BEFORE_ORIGINAL',
            ),
          ),
        );

        await expectLater(
          () => txRepo.updateTransactionOffline(
            instanceId: instanceId,
            userId: userId,
            transactionId: origId,
            mutationId: '77777777-7777-4777-8777-777777777798',
            type: 'income',
            amountCent: 8000,
            accountId: acc1Id,
            categoryId: incCatId,
            bizDate: '2026-03-10',
          ),
          throwsA(
            isA<TransactionStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'TRANSACTION_TYPE_IMMUTABLE',
            ),
          ),
        );

        await expectLater(
          () => txRepo.updateTransactionOffline(
            instanceId: instanceId,
            userId: userId,
            transactionId: refId,
            mutationId: '77777777-7777-4777-8777-777777777797',
            amountCent: 3000,
            accountId: acc2Id,
            originalTransactionId: '66666666-6666-4666-8666-666666666688',
            bizDate: '2026-03-11',
          ),
          throwsA(
            isA<TransactionStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'REFUND_ORIGINAL_IMMUTABLE',
            ),
          ),
        );

        // 7. Delete original expense directly -> cascades soft-deleting own linked refund (Qianji mode)
        await txRepo.softDeleteTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: origId,
          mutationId: '77777777-7777-4777-8777-777777777707',
        );
        final deletedRef = await (db.select(
          db.localTransactions,
        )..where((t) => t.id.equals(refId))).getSingle();
        expect(deletedRef.deletedAt, isNotNull);

        // 8. Archived account boundary: note edit allowed, amount edit rejected
        const histId = '66666666-6666-4666-8666-666666666610';
        await txRepo.createLedgerTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: histId,
          mutationId: '77777777-7777-4777-8777-777777777710',
          ledgerId: ledgerId,
          type: 'expense',
          amountCent: 4000,
          accountId: acc2Id,
          categoryId: expCat1Id,
          bizDate: '2026-03-12',
          note: '历史流水',
        );
        await accRepo.archiveAccountOffline(
          instanceId: instanceId,
          userId: userId,
          accountId: acc2Id,
          mutationId: '77777777-7777-4777-8777-777777777711',
        );
        final noteOnly = await txRepo.updateTransactionOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: histId,
          mutationId: '77777777-7777-4777-8777-777777777712',
          amountCent: 4000,
          accountId: acc2Id,
          categoryId: expCat1Id,
          bizDate: '2026-03-12',
          note: '归档账户补备注',
        );
        expect(noteOnly.note, '归档账户补备注');

        await expectLater(
          () => txRepo.updateTransactionOffline(
            instanceId: instanceId,
            userId: userId,
            transactionId: histId,
            mutationId: '77777777-7777-4777-8777-777777777713',
            amountCent: 5000,
            accountId: acc2Id,
            categoryId: expCat1Id,
            bizDate: '2026-03-12',
          ),
          throwsA(
            isA<TransactionStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'ACCOUNT_ARCHIVED',
            ),
          ),
        );

        expect(await db.runForeignKeyCheck(), isEmpty);
      });

      test('dual-device offline 60+60 refund conflict: at most 1 succeeds, loser rolls back optimistic create & isolates conflict', () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'cashew_t08_dual_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final db1 = CashewDatabase.openFile(
          File('${tempDir.path}/dev1.sqlite'),
        );
        final db2 = CashewDatabase.openFile(
          File('${tempDir.path}/dev2.sqlite'),
        );
        addTearDown(db1.close);
        addTearDown(db2.close);

        await seedBaseData(db1);
        await seedBaseData(db2);

        // Seed the same synced 100.00 (10000 cent) original expense on both devices
        const origId = 'eeeeeeee-0000-4000-8000-000000000001';
        for (final db in [db1, db2]) {
          await db
              .into(db.localTransactions)
              .insert(
                LocalTransactionsCompanion.insert(
                  id: origId,
                  instanceId: instanceId,
                  userId: userId,
                  scope: 'ledger',
                  ownerUserId: userId,
                  ledgerId: const Value(ledgerId),
                  type: 'expense',
                  amountCent: 10000,
                  accountId: const Value(acc1Id),
                  categoryId: const Value(expCat1Id),
                  bizDate: '2026-03-10',
                  createdBy: userId,
                  createdAt: '2026-03-10T10:00:00+08:00',
                  updatedAt: '2026-03-10T10:00:00+08:00',
                  lastSeq: const Value('2'),
                ),
              );
        }

        // Shared contract-accurate server state enforcing cumulative active refunds <= 10000
        var ledgerSeq = 2;
        final serverLedgerTxns = <Map<String, dynamic>>[
          {
            'id': origId,
            'scope': 'ledger',
            'owner_user_id': userId,
            'ledger_id': ledgerId,
            'author_detached': false,
            'account_masked': false,
            'type': 'expense',
            'amount_cent': 10000,
            'account_id': acc1Id,
            'to_account_id': null,
            'category_id': expCat1Id,
            'original_transaction_id': null,
            'recurring_task_id': null,
            'planned_occurrence': null,
            'saving_plan_id': null,
            'origin_ledger_id': null,
            'origin_transaction_id': null,
            'detached_ledger_name': null,
            'detached_category_name': null,
            'detached_at': null,
            'note': null,
            'source': 'manual',
            'import_source_id': null,
            'biz_date': '2026-03-10',
            'biz_time': null,
            'created_by': userId,
            'created_at': '2026-03-10T10:00:00+08:00',
            'updated_at': '2026-03-10T10:00:00+08:00',
            'deleted_at': null,
            'last_seq': '2',
          },
        ];

        http.Response jsonResponse(Map<String, dynamic> data, int statusCode) {
          return http.Response.bytes(
            utf8.encode(jsonEncode(data)),
            statusCode,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }

        http.Client buildServerClient() {
          return MockClient((req) async {
            final path = req.url.path;
            final body = req.body.isEmpty
                ? <String, dynamic>{}
                : jsonDecode(req.body) as Map<String, dynamic>;

            if (path == '/api/v1/sync/handshake') {
              return jsonResponse({
                'instance_id': instanceId,
                'protocol_version': 1,
                'minimum_client_version': '1.0.0',
                'auth_epoch': '1',
                'sync_epoch': '1',
                'server_time': '2026-03-12T10:00:00+08:00',
                'sync_epoch_changed': false,
                'user_latest_seq': '1',
                'ledgers': [
                  {
                    'ledger_id': ledgerId,
                    'name': '日常账本',
                    'role': 'owner',
                    'membership_epoch': '1',
                    'content_epoch': '1',
                    'ledger_version': '1',
                    'latest_seq': ledgerSeq.toString(),
                    'hidden_at': null,
                  },
                ],
                'revoked_ledger_ids': <String>[],
              }, 200);
            }

            if (path == '/api/v1/sync/push') {
              final mutations = body['mutations'] as List<dynamic>;
              final results = <Map<String, dynamic>>[];
              for (final raw in mutations) {
                final m = raw as Map<String, dynamic>;
                final p = m['payload'] as Map<String, dynamic>;
                if (p['type'] == 'refund') {
                  final amount = p['amount_cent'] as int;
                  final existingRefunded = serverLedgerTxns
                      .where(
                        (t) =>
                            t['type'] == 'refund' &&
                            t['original_transaction_id'] ==
                                p['original_transaction_id'] &&
                            t['deleted_at'] == null,
                      )
                      .fold<int>(
                        0,
                        (sum, t) => sum + (t['amount_cent'] as int),
                      );
                  if (existingRefunded + amount > 10000) {
                    results.add({
                      'mutation_id': m['mutation_id'],
                      'entity_type': 'transaction',
                      'entity_id': m['entity_id'],
                      'status': 'rejected',
                      'error_code': 'REFUND_AMOUNT_EXCEEDS_ORIGINAL',
                      'message':
                          'Cumulative active refunds exceed original expense',
                      'retryable': false,
                    });
                  } else {
                    ledgerSeq++;
                    serverLedgerTxns.add({
                      'id': m['entity_id'],
                      'scope': 'ledger',
                      'owner_user_id': userId,
                      'ledger_id': ledgerId,
                      'author_detached': false,
                      'account_masked': false,
                      'type': 'refund',
                      'amount_cent': amount,
                      'account_id': p['account_id'],
                      'to_account_id': null,
                      'category_id': null,
                      'original_transaction_id': p['original_transaction_id'],
                      'recurring_task_id': null,
                      'planned_occurrence': null,
                      'saving_plan_id': null,
                      'origin_ledger_id': null,
                      'origin_transaction_id': null,
                      'detached_ledger_name': null,
                      'detached_category_name': null,
                      'detached_at': null,
                      'note': p['note'],
                      'source': 'manual',
                      'import_source_id': null,
                      'biz_date': p['biz_date'],
                      'biz_time': null,
                      'created_by': userId,
                      'created_at': '2026-03-12T10:00:00+08:00',
                      'updated_at': '2026-03-12T10:00:00+08:00',
                      'deleted_at': null,
                      'last_seq': ledgerSeq.toString(),
                    });
                    results.add({
                      'mutation_id': m['mutation_id'],
                      'entity_type': 'transaction',
                      'entity_id': m['entity_id'],
                      'status': 'accepted',
                      'assigned_seq': ledgerSeq.toString(),
                      'account_balance_versions': {p['account_id']: '2'},
                    });
                  }
                }
              }
              return jsonResponse({
                'instance_id': instanceId,
                'sync_epoch': '1',
                'results': results,
              }, 200);
            }

            if (path == '/api/v1/sync/rounds') {
              return jsonResponse({
                'sync_round_id': '99999999-9999-4999-8999-999999999999',
                'instance_id': instanceId,
                'sync_epoch': '1',
                'user_high_watermark': '1',
                'ledgers': [
                  {
                    'ledger_id': ledgerId,
                    'membership_epoch': '1',
                    'content_epoch': '1',
                    'ledger_version': '1',
                    'high_watermark': ledgerSeq.toString(),
                  },
                ],
                'account_balance_versions': {acc1Id: '2', acc2Id: '1'},
                'expires_at': '2026-12-31T00:00:00+08:00',
              }, 201);
            }

            if (path == '/api/v1/sync/pull/user') {
              return jsonResponse({
                'sync_round_id': '99999999-9999-4999-8999-999999999999',
                'snapshot_id': '88888888-8888-4888-8888-888888888881',
                'scope': 'user',
                'sync_epoch': '1',
                'high_watermark': '1',
                'latest_seq': '1',
                'has_more': false,
                'next_page_token': null,
                'expires_at': '2026-12-31T00:00:00+08:00',
                'account_balance_versions': {acc1Id: '2', acc2Id: '1'},
                'items': <dynamic>[],
              }, 200);
            }

            if (path == '/api/v1/sync/pull/ledger') {
              final sinceSeq = int.parse(body['since_seq'] as String);
              final items = serverLedgerTxns
                  .where((t) => int.parse(t['last_seq'] as String) > sinceSeq)
                  .map(
                    (t) => {
                      'seq': t['last_seq'],
                      'entity_type': 'transaction',
                      'deleted': t['deleted_at'] != null,
                      'record': t,
                    },
                  )
                  .toList();
              return jsonResponse({
                'sync_round_id': '99999999-9999-4999-8999-999999999999',
                'snapshot_id': '88888888-8888-4888-8888-888888888882',
                'scope': 'ledger',
                'ledger_id': ledgerId,
                'sync_epoch': '1',
                'membership_epoch': '1',
                'content_epoch': '1',
                'ledger_version': '1',
                'high_watermark': ledgerSeq.toString(),
                'latest_seq': ledgerSeq.toString(),
                'has_more': false,
                'next_page_token': null,
                'expires_at': '2026-12-31T00:00:00+08:00',
                'items': items,
              }, 200);
            }

            return http.Response('Not found', 404);
          });
        }

        // Offline: Device 1 creates 60元 refund, Device 2 creates 60元 refund
        final txRepo1 = TransactionRepository(db1);
        final txRepo2 = TransactionRepository(db2);
        const ref1Id = 'ffffffff-0000-4000-8000-000000000001';
        const ref2Id = 'ffffffff-0000-4000-8000-000000000002';

        await txRepo1.createRefundOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: ref1Id,
          mutationId: '30000000-0000-4000-8000-000000000001',
          ledgerId: ledgerId,
          originalTransactionId: origId,
          amountCent: 6000,
          accountId: acc1Id,
          bizDate: '2026-03-12',
          note: '设备1退60',
        );
        await txRepo2.createRefundOffline(
          instanceId: instanceId,
          userId: userId,
          transactionId: ref2Id,
          mutationId: '30000000-0000-4000-8000-000000000002',
          ledgerId: ledgerId,
          originalTransactionId: origId,
          amountCent: 6000,
          accountId: acc2Id,
          bizDate: '2026-03-12',
          note: '设备2退60',
        );

        final sync1 = SyncEngine(
          database: db1,
          apiClient: CashewApiClient(httpClient: buildServerClient()),
        );
        final sync2 = SyncEngine(
          database: db2,
          apiClient: CashewApiClient(httpClient: buildServerClient()),
        );

        // Device 1 syncs first -> wins!
        final r1 = await sync1.syncNow();
        expect(r1.succeeded, isTrue, reason: r1.errorMessage);
        expect(r1.pushedCount, 1);
        expect(r1.isolatedCount, 0);

        // Device 2 syncs second -> ref2 rejected as REFUND_AMOUNT_EXCEEDS_ORIGINAL, rolled back locally & isolated!
        final r2 = await sync2.syncNow();
        expect(r2.succeeded, isTrue, reason: r2.errorMessage);
        expect(r2.pushedCount, 0);
        expect(r2.isolatedCount, 1);

        // Verify Device 2 rolled back its optimistic ref2 and received ref1 from server
        final txns1 = await txRepo1.listAllActiveTransactions(
          instanceId,
          userId,
        );
        final txns2 = await txRepo2.listAllActiveTransactions(
          instanceId,
          userId,
        );
        expect(txns1.map((t) => t.id).toSet(), {origId, ref1Id});
        expect(txns2.map((t) => t.id).toSet(), {origId, ref1Id});

        // Verify Device 2 has isolated conflict record with REFUND_AMOUNT_EXCEEDS_ORIGINAL
        final isolated = await (db2.select(
          db2.outboxMutations,
        )..where((t) => t.status.equals('isolated'))).get();
        expect(isolated.length, 1);
        expect(isolated.first.entityId, ref2Id);
        expect(isolated.first.lastErrorCode, 'REFUND_AMOUNT_EXCEEDS_ORIGINAL');

        // Verify BOTH devices compute identical net expense (10000 - 6000 = 4000) and balances
        final summary1 = AccountBalanceEngine.computeLedgerMonthlySummary(
          ledgerId: ledgerId,
          yearMonth: '2026-03',
          transactions: txns1
              .map(
                (t) => BalanceTransactionInput(
                  id: t.id,
                  scope: t.scope,
                  ledgerId: t.ledgerId,
                  type: t.type,
                  amountCent: t.amountCent,
                  accountId: t.accountId,
                  categoryId: t.categoryId,
                  originalTransactionId: t.originalTransactionId,
                  bizDate: t.bizDate,
                ),
              )
              .toList(),
        );
        final summary2 = AccountBalanceEngine.computeLedgerMonthlySummary(
          ledgerId: ledgerId,
          yearMonth: '2026-03',
          transactions: txns2
              .map(
                (t) => BalanceTransactionInput(
                  id: t.id,
                  scope: t.scope,
                  ledgerId: t.ledgerId,
                  type: t.type,
                  amountCent: t.amountCent,
                  accountId: t.accountId,
                  categoryId: t.categoryId,
                  originalTransactionId: t.originalTransactionId,
                  bizDate: t.bizDate,
                ),
              )
              .toList(),
        );
        expect(summary1.expenseCent, 4000);
        expect(summary2.expenseCent, 4000);

        expect(await db1.runForeignKeyCheck(), isEmpty);
        expect(await db2.runForeignKeyCheck(), isEmpty);
      });
    },
  );
}
