import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/sync/sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _jsonRes(Object body, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  group('SyncEngine + real temp-file SQLite (Ticket 06)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cashew_sync_engine_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    const instanceId = '00000000-0000-4000-8000-000000000001';
    const userId = '11111111-1111-4111-8111-111111111111';
    const ledgerAId = '22222222-2222-4222-8222-222222222222';
    const ledgerBId = '22222222-2222-4222-8222-222222222233';
    const expCatAId = '33333333-3333-4333-8333-333333333301';
    const expCatBId = '33333333-3333-4333-8333-333333333302';
    const serverUrl = 'https://sync.example.com';

    Future<void> seedSession(
      CashewDatabase db, {
      bool includeLedgerB = false,
    }) async {
      final sessionRepo = SessionStorageRepository(db);
      final ledgers = <LedgerSummaryDto>[
        const LedgerSummaryDto(
          ledger: LedgerDto(
            id: ledgerAId,
            name: '日常账本',
            ledgerType: 'daily',
            coverKey: 'cover_blue',
            isInitial: true,
            ledgerVersion: '1',
            contentEpoch: '1',
            createdAt: '2026-03-01T08:00:00+08:00',
            updatedAt: '2026-03-01T08:00:00+08:00',
            deletedAt: null,
          ),
          membership: LedgerMemberDto(
            ledgerId: ledgerAId,
            userId: userId,
            nickname: 'Alice',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: '2026-03-01T08:00:00+08:00',
          ),
        ),
        if (includeLedgerB)
          const LedgerSummaryDto(
            ledger: LedgerDto(
              id: ledgerBId,
              name: '旅行账本',
              ledgerType: 'travel',
              coverKey: 'cover_blue',
              isInitial: false,
              ledgerVersion: '1',
              contentEpoch: '1',
              createdAt: '2026-03-01T08:00:00+08:00',
              updatedAt: '2026-03-01T08:00:00+08:00',
              deletedAt: null,
            ),
            membership: LedgerMemberDto(
              ledgerId: ledgerBId,
              userId: userId,
              nickname: 'Alice',
              role: 'owner',
              status: 'active',
              membershipEpoch: '1',
              hiddenAt: null,
              joinedAt: '2026-03-01T08:00:00+08:00',
            ),
          ),
      ];
      final cats = <String, List<CategoryDto>>{
        ledgerAId: const [
          CategoryDto(
            id: expCatAId,
            ledgerId: ledgerAId,
            kind: 'expense',
            parentId: null,
            name: '餐饮',
            icon: 'food',
            sort: 0,
            archivedAt: null,
            createdAt: '2026-03-01T08:00:00+08:00',
            updatedAt: '2026-03-01T08:00:00+08:00',
            deletedAt: null,
            lastSeq: '1',
          ),
        ],
        if (includeLedgerB)
          ledgerBId: const [
            CategoryDto(
              id: expCatBId,
              ledgerId: ledgerBId,
              kind: 'expense',
              parentId: null,
              name: '餐饮',
              icon: 'food',
              sort: 0,
              archivedAt: null,
              createdAt: '2026-03-01T08:00:00+08:00',
              updatedAt: '2026-03-01T08:00:00+08:00',
              deletedAt: null,
              lastSeq: '1',
            ),
          ],
      };

      await sessionRepo.saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceId,
          userId: userId,
          serverUrl: serverUrl,
          email: 'alice@example.com',
          nickname: 'Alice',
          isAdmin: false,
          userCreatedAt: '2026-03-01T08:00:00+08:00',
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'access-tok',
          refreshToken: 'refresh-tok',
        ),
        ledgers: ledgers,
        categoriesByLedger: cats,
      );
    }

    test(
      'demotion and rejoin isolate stale drafts before the first push',
      () async {
        final db = CashewDatabase.openFile(
          File('${tempDir.path}/roles.sqlite'),
        );
        addTearDown(db.close);
        await seedSession(db);
        for (final (id, type, epoch) in [
          ('old', 'transaction', '1'),
          ('category', 'category', '2'),
          ('current', 'transaction', '2'),
        ]) {
          await db.customStatement(
            '''
          INSERT INTO outbox_mutations (mutation_id, instance_id, user_id, scope, entity_type,
          operation, entity_id, ledger_id, payload_json, membership_epoch, content_epoch, created_at, updated_at)
          VALUES (?, ?, ?, 'ledger', ?, 'create', ?, ?, '{}', ?, '1', '2026-04-01', '2026-04-01')
        ''',
            [id, instanceId, userId, type, id, ledgerAId, epoch],
          );
        }
        final pushed = <String>[];
        final client = MockClient((request) async {
          if (request.url.path.endsWith('/handshake')) {
            return _jsonRes({
              'instance_id': instanceId,
              'protocol_version': 1,
              'minimum_client_version': '1.0.0',
              'sync_epoch': '1',
              'auth_epoch': '1',
              'server_time': '2026-04-10T10:00:00+08:00',
              'sync_epoch_changed': false,
              'user_latest_seq': '0',
              'revoked_ledger_ids': <String>[],
              'ledgers': [
                {
                  'ledger_id': ledgerAId,
                  'name': '日常账本',
                  'role': 'member',
                  'membership_epoch': '2',
                  'content_epoch': '1',
                  'ledger_version': '4',
                  'latest_seq': '0',
                },
              ],
            });
          }
          if (request.url.path.endsWith('/push')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            for (final m in body['mutations'] as List<dynamic>) {
              pushed.add((m as Map<String, dynamic>)['mutation_id'] as String);
            }
          }
          // Even if the network drops after handshake the isolated drafts must be durable.
          return _jsonRes({}, 503);
        });
        final engine = SyncEngine(
          database: db,
          apiClient: CashewApiClient(httpClient: client),
        );
        await expectLater(engine.syncNow(), throwsA(isA<CashewApiException>()));
        expect(pushed, ['current']);
        final drafts = await db.select(db.syncConflictDrafts).get();
        expect(
          drafts.map((d) => d.originalMutationId),
          unorderedEquals(['old', 'category']),
        );
      },
    );

    test('pushes create A -> spend A -> archive A in dependency order, never advances pull cursor from push receipts, and leaves zero outbox loop', () async {
      final dbFile = File('${tempDir.path}/dep_order.sqlite');
      final db = CashewDatabase.openFile(dbFile);
      addTearDown(db.close);
      await seedSession(db);

      final accRepo = AccountRepository(db);
      final txRepo = TransactionRepository(db);

      const accAId = 'aaaaaaaa-0000-4000-8000-000000000001';
      const txAId = 'bbbbbbbb-0000-4000-8000-000000000001';
      const txDeviceBId = 'bbbbbbbb-0000-4000-8000-000000000099';

      await accRepo.createAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: accAId,
        mutationId: '10000000-0000-4000-8000-000000000001',
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_cmb',
        name: '招行A',
        includeInNetWorth: true,
        openingBalanceCent: 50000,
        clientCreatedBizDate: '2026-03-01',
        nowIso: '2026-03-10T09:00:00+08:00',
      );
      await txRepo.createLedgerTransactionOffline(
        instanceId: instanceId,
        userId: userId,
        transactionId: txAId,
        mutationId: '10000000-0000-4000-8000-000000000002',
        ledgerId: ledgerAId,
        type: 'expense',
        amountCent: 12000,
        accountId: accAId,
        categoryId: expCatAId,
        bizDate: '2026-03-10',
        bizTime: '12:00',
        note: '离线支出',
        nowIso: '2026-03-10T09:01:00+08:00',
      );
      await accRepo.archiveAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: accAId,
        mutationId: '10000000-0000-4000-8000-000000000003',
        nowIso: '2026-03-10T09:02:00+08:00',
      );

      final pushedOps = <String>[];
      final pushedBaseSeqs = <String?>[];
      String? observedLedgerPullSinceSeq;
      int userSeq = 0;
      int ledgerSeq = 2; // Device B already wrote at ledger_seq = 2!
      var minimumVersion = '1.2.0';
      bool metaAvailable = true;

      final mockHttp = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v1/meta') {
          expect(request.headers['authorization'], isNull);
          if (!metaAvailable) return _jsonRes({}, 503);
          return _jsonRes({
            'instance_id': instanceId,
            'protocol_version': 1,
            'minimum_client_version': minimumVersion,
            'sync_epoch': '1',
            'health': 'ok',
            'timezone': 'Asia/Shanghai',
            'currency': 'CNY',
            'open_registration': false,
          });
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;

        if (path == '/api/v1/sync/handshake') {
          expect(body['client_version'], '1.1.0');
          if (minimumVersion == '1.2.0') {
            return _jsonRes({
              'error_code': 'PROTOCOL_VERSION_UNSUPPORTED',
              'message': 'Client version is below minimum supported version',
              'retryable': false,
              'request_id': 'req-upgrade',
              'timestamp': '2026-03-10T10:00:00+08:00',
            }, 426);
          }
          return _jsonRes({
            'instance_id': instanceId,
            'protocol_version': 1,
            'minimum_client_version': '1.0.0',
            'sync_epoch': '1',
            'auth_epoch': '1',
            'server_time': '2026-03-10T10:00:00+08:00',
            'sync_epoch_changed': false,
            'user_latest_seq': '$userSeq',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'name': '日常账本',
                'role': 'owner',
                'membership_epoch': '1',
                'ledger_version': '2',
                'content_epoch': '1',
                'hidden_at': null,
                'latest_seq': '$ledgerSeq',
              },
            ],
            'revoked_ledger_ids': <String>[],
          }, 200);
        }

        if (path == '/api/v1/sync/push') {
          final mutations = body['mutations'] as List<dynamic>;
          final receipts = <Map<String, dynamic>>[];
          for (final raw in mutations) {
            final m = Map<String, dynamic>.from(raw as Map);
            pushedOps.add('${m['entity_type']}:${m['operation']}');
            pushedBaseSeqs.add(m['base_seq'] as String?);
            final isUser = m['scope'] == 'user';
            final seq = isUser ? ++userSeq : ++ledgerSeq;
            receipts.add({
              'mutation_id': m['mutation_id'],
              'entity_type': m['entity_type'],
              'entity_id': m['entity_id'],
              'status': 'accepted',
              'assigned_seq': '$seq',
              'account_balance_versions': {accAId: isUser ? '1' : '2'},
              'error_code': null,
              'message': null,
              'retryable': null,
              'server_deleted': null,
              'server_record': null,
            });
          }
          return _jsonRes({
            'instance_id': instanceId,
            'sync_epoch': '1',
            'results': receipts,
          }, 200);
        }

        if (path == '/api/v1/sync/rounds') {
          return _jsonRes({
            'sync_round_id': '66666666-6666-4666-8666-666666666601',
            'instance_id': instanceId,
            'sync_epoch': '1',
            'user_high_watermark': '$userSeq',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'membership_epoch': '1',
                'content_epoch': '1',
                'ledger_version': '3',
                'high_watermark': '$ledgerSeq',
              },
            ],
            'account_balance_versions': {accAId: '2'},
            'expires_at': '2026-03-10T10:05:00+08:00',
          }, 201);
        }

        if (path == '/api/v1/sync/pull/user') {
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-777777777701',
            'sync_round_id': '66666666-6666-4666-8666-666666666601',
            'scope': 'user',
            'sync_epoch': '1',
            'high_watermark': '$userSeq',
            'latest_seq': '$userSeq',
            'expires_at': '2026-03-10T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'account_balance_versions': {accAId: '2'},
            'items': [
              {
                'entity_type': 'account',
                'seq': '$userSeq',
                'deleted': false,
                'record': {
                  'id': accAId,
                  'user_id': userId,
                  'account_group': 'fund',
                  'sub_type': 'bank_card',
                  'icon_key': 'bank_cmb',
                  'name': '招行A',
                  'note': null,
                  'include_in_net_worth': true,
                  'opening_balance_cent': 50000,
                  'opening_effective_date': '2026-03-01',
                  'account_balance_version': '2',
                  'sort': 0,
                  'archived_at': '2026-03-10T09:02:00+08:00',
                  'created_at': '2026-03-10T09:00:00+08:00',
                  'updated_at': '2026-03-10T09:02:00+08:00',
                  'deleted_at': null,
                  'last_seq': '$userSeq',
                },
              },
            ],
          }, 200);
        }

        if (path == '/api/v1/sync/pull/ledger') {
          observedLedgerPullSinceSeq = body['since_seq'] as String;
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-777777777702',
            'sync_round_id': '66666666-6666-4666-8666-666666666601',
            'scope': 'ledger',
            'ledger_id': ledgerAId,
            'sync_epoch': '1',
            'membership_epoch': '1',
            'content_epoch': '1',
            'ledger_version': '3',
            'high_watermark': '$ledgerSeq',
            'latest_seq': '$ledgerSeq',
            'expires_at': '2026-03-10T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'items': [
              {
                'entity_type': 'transaction',
                'seq': '2',
                'deleted': false,
                'record': {
                  'id': txDeviceBId,
                  'scope': 'ledger',
                  'owner_user_id': userId,
                  'ledger_id': ledgerAId,
                  'author_detached': false,
                  'account_masked': false,
                  'type': 'expense',
                  'amount_cent': 3000,
                  'account_id': accAId,
                  'to_account_id': null,
                  'category_id': expCatAId,
                  'note': '设备B先行写入',
                  'source': 'manual',
                  'biz_date': '2026-03-10',
                  'biz_time': '11:00',
                  'created_by': userId,
                  'created_at': '2026-03-10T11:00:00+08:00',
                  'updated_at': '2026-03-10T11:00:00+08:00',
                  'deleted_at': null,
                  'last_seq': '2',
                },
              },
              {
                'entity_type': 'transaction',
                'seq': '3',
                'deleted': false,
                'record': {
                  'id': txAId,
                  'scope': 'ledger',
                  'owner_user_id': userId,
                  'ledger_id': ledgerAId,
                  'author_detached': false,
                  'account_masked': false,
                  'type': 'expense',
                  'amount_cent': 12000,
                  'account_id': accAId,
                  'to_account_id': null,
                  'category_id': expCatAId,
                  'note': '离线支出',
                  'source': 'manual',
                  'biz_date': '2026-03-10',
                  'biz_time': '12:00',
                  'created_by': userId,
                  'created_at': '2026-03-10T09:01:00+08:00',
                  'updated_at': '2026-03-10T09:01:00+08:00',
                  'deleted_at': null,
                  'last_seq': '3',
                },
              },
            ],
          }, 200);
        }

        return http.Response('{}', 404);
      });

      final engine = SyncEngine(
        database: db,
        apiClient: CashewApiClient(
          httpClient: mockHttp,
          clientVersion: '1.1.0',
        ),
      );
      final pendingBefore = await txRepo.outbox.listActiveMutations(
        instanceId,
        userId,
      );
      final blocked = await engine.syncNow();
      expect(blocked.compatibilityIssue, ServerCompatibilityIssue.appUpgrade);
      expect(blocked.errorCode, CashewErrorCode.protocolVersionUnsupported);
      expect(pushedOps, isEmpty);
      expect(
        await txRepo.outbox.listActiveMutations(instanceId, userId),
        pendingBefore,
      );
      expect(
        (await txRepo.listAllActiveTransactions(instanceId, userId)).single.id,
        txAId,
      );

      metaAvailable = false;
      final unavailable = await engine.syncNow();
      expect(
        unavailable.compatibilityIssue,
        ServerCompatibilityIssue.unverified,
      );
      expect(
        await txRepo.outbox.listActiveMutations(instanceId, userId),
        pendingBefore,
      );

      minimumVersion = '1.0.0';
      final result = await engine.syncNow();
      expect(result.succeeded, isTrue);
      // Exact dependency order: create A -> spend A -> archive A
      expect(pushedOps, [
        'account:create',
        'transaction:create',
        'account:archive',
      ]);
      // Archive A received backfilled base_seq = "1" from create A!
      expect(pushedBaseSeqs[2], '1');
      // Push receipt (seq=3) NEVER advanced pull cursor before pull!
      expect(observedLedgerPullSinceSeq, '0');

      // Both Device B's tx (seq=2) and Device A's tx (seq=3) are locally persisted!
      final txns = await txRepo.listAllActiveTransactions(instanceId, userId);
      expect(txns.map((t) => t.id).toSet(), {txAId, txDeviceBId});

      // Outbox is completely empty (zero post-pull re-enqueue loop!)
      final remainingOutbox = await txRepo.outbox.listActiveMutations(
        instanceId,
        userId,
      );
      expect(remainingOutbox, isEmpty);
      expect(await db.runForeignKeyCheck(), isEmpty);
    });

    test('mid-pagination crash on real file SQLite leaves tables/cursors untouched, and restart completes cleanly', () async {
      final dbFile = File('${tempDir.path}/pagination_crash.sqlite');
      var db = CashewDatabase.openFile(dbFile);
      await seedSession(db);

      const accId = 'aaaaaaaa-0000-4000-8000-000000000010';
      // Prepare 520 ledger transactions across 2 pages (500 + 20)
      final allLedgerItems = List.generate(520, (idx) {
        final seq = idx + 2;
        final idHex = (idx + 1).toRadixString(16).padLeft(12, '0');
        return {
          'entity_type': 'transaction',
          'seq': '$seq',
          'deleted': false,
          'record': {
            'id': 'bbbbbbbb-0000-4000-8000-$idHex',
            'scope': 'ledger',
            'owner_user_id': userId,
            'ledger_id': ledgerAId,
            'author_detached': false,
            'account_masked': false,
            'type': 'expense',
            'amount_cent': 100,
            'account_id': accId,
            'to_account_id': null,
            'category_id': expCatAId,
            'note': 'bulk-$idx',
            'source': 'manual',
            'biz_date': '2026-03-10',
            'biz_time': '10:00',
            'created_by': userId,
            'created_at': '2026-03-10T10:00:00+08:00',
            'updated_at': '2026-03-10T10:00:00+08:00',
            'deleted_at': null,
            'last_seq': '$seq',
          },
        };
      });

      http.Client buildMockServer({bool expireSecondPageOnce = false}) {
        var expiredOnce = false;
        var roundCounter = 0;
        return MockClient((request) async {
          final path = request.url.path;
          final body = jsonDecode(request.body) as Map<String, dynamic>;

          if (path == '/api/v1/sync/handshake') {
            return _jsonRes({
              'instance_id': instanceId,
              'protocol_version': 1,
              'minimum_client_version': '1.0.0',
              'sync_epoch': '1',
              'auth_epoch': '1',
              'server_time': '2026-03-10T10:00:00+08:00',
              'sync_epoch_changed': false,
              'user_latest_seq': '1',
              'ledgers': [
                {
                  'ledger_id': ledgerAId,
                  'name': '日常账本',
                  'role': 'owner',
                  'membership_epoch': '1',
                  'ledger_version': '521',
                  'content_epoch': '1',
                  'hidden_at': null,
                  'latest_seq': '521',
                },
              ],
              'revoked_ledger_ids': <String>[],
            }, 200);
          }

          if (path == '/api/v1/sync/rounds') {
            roundCounter++;
            return _jsonRes({
              'sync_round_id':
                  '66666666-6666-4666-8666-00000000000$roundCounter',
              'instance_id': instanceId,
              'sync_epoch': '1',
              'user_high_watermark': '1',
              'ledgers': [
                {
                  'ledger_id': ledgerAId,
                  'membership_epoch': '1',
                  'content_epoch': '1',
                  'ledger_version': '521',
                  'high_watermark': '521',
                },
              ],
              'account_balance_versions': {accId: '1'},
              'expires_at': '2026-03-10T10:05:00+08:00',
            }, 201);
          }

          if (path == '/api/v1/sync/pull/user') {
            return _jsonRes({
              'snapshot_id': '77777777-7777-4777-8777-000000000001',
              'sync_round_id': body['sync_round_id'],
              'scope': 'user',
              'sync_epoch': '1',
              'high_watermark': '1',
              'latest_seq': '1',
              'expires_at': '2026-03-10T10:05:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'account_balance_versions': {accId: '1'},
              'items': [
                {
                  'entity_type': 'account',
                  'seq': '1',
                  'deleted': false,
                  'record': {
                    'id': accId,
                    'user_id': userId,
                    'account_group': 'fund',
                    'sub_type': 'bank_card',
                    'icon_key': 'bank_cmb',
                    'name': '大批量卡',
                    'include_in_net_worth': true,
                    'opening_balance_cent': 100000,
                    'opening_effective_date': '2026-03-01',
                    'account_balance_version': '1',
                    'sort': 0,
                    'created_at': '2026-03-01T08:00:00+08:00',
                    'updated_at': '2026-03-01T08:00:00+08:00',
                    'last_seq': '1',
                  },
                },
              ],
            }, 200);
          }

          if (path == '/api/v1/sync/pull/ledger') {
            final token = body['page_token'] as String?;
            final offset = token == null ? 0 : int.parse(token);
            if (expireSecondPageOnce && offset > 0 && !expiredOnce) {
              expiredOnce = true;
              return _jsonRes({
                'error_code': 'SNAPSHOT_EXPIRED',
                'message': 'Snapshot expired mid-pagination',
                'retryable': true,
                'request_id': 'req-exp',
              }, 410);
            }
            final slice = allLedgerItems.skip(offset).take(500).toList();
            final nextOffset = offset + slice.length;
            final hasMore = nextOffset < allLedgerItems.length;
            return _jsonRes({
              'snapshot_id': '77777777-7777-4777-8777-000000000002',
              'sync_round_id': body['sync_round_id'],
              'scope': 'ledger',
              'ledger_id': ledgerAId,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '521',
              'high_watermark': '521',
              'latest_seq': '521',
              'expires_at': '2026-03-10T10:05:00+08:00',
              'has_more': hasMore,
              'next_page_token': hasMore ? '$nextOffset' : null,
              'items': slice,
            }, 200);
          }

          return http.Response('{}', 404);
        });
      }

      // 1. Simulate abrupt process kill on ledger page 2
      var ledgerPagesPulled = 0;
      final crashingEngine = SyncEngine(
        database: db,
        apiClient: CashewApiClient(httpClient: buildMockServer()),
        onPagePulledForTest: (scope, pageIndex) async {
          if (scope == 'ledger') {
            ledgerPagesPulled++;
            if (ledgerPagesPulled == 2) {
              throw StateError('SIMULATED_PROCESS_KILL_ON_PAGE_2');
            }
          }
        },
      );
      await expectLater(crashingEngine.syncNow(), throwsA(isA<StateError>()));
      await db.close();

      // 2. Reopen real SQLite file after crash: ZERO partial rows & cursor still '0'!
      db = CashewDatabase.openFile(dbFile);
      addTearDown(db.close);
      final txRepo = TransactionRepository(db);
      expect(
        await txRepo.listAllActiveTransactions(instanceId, userId),
        isEmpty,
      );
      final cursorsAfterCrash = await (db.select(db.syncCursors)).get();
      for (final c in cursorsAfterCrash) {
        expect(c.lastSeq, '0');
      }

      // 3. Restart sync with expired snapshot on first attempt -> auto-restarts round & commits all 520 atomically!
      final recoveryEngine = SyncEngine(
        database: db,
        apiClient: CashewApiClient(
          httpClient: buildMockServer(expireSecondPageOnce: true),
        ),
      );
      final recoveryResult = await recoveryEngine.syncNow();
      expect(recoveryResult.succeeded, isTrue);
      final finalTxns = await txRepo.listAllActiveTransactions(
        instanceId,
        userId,
      );
      expect(finalTxns.length, 520);
      expect(await db.runForeignKeyCheck(), isEmpty);
    });

    test('migration atomic commit preserves exact 40,000 balance across ledgers A and B with zero torn states', () async {
      final dbFile = File('${tempDir.path}/migration_atomic.sqlite');
      final db = CashewDatabase.openFile(dbFile);
      addTearDown(db.close);
      await seedSession(db, includeLedgerB: true);

      const accXId = 'aaaaaaaa-0000-4000-8000-000000000088';
      const txAId = 'bbbbbbbb-0000-4000-8000-000000000081';
      const txBId = 'bbbbbbbb-0000-4000-8000-000000000082';

      // Seed pre-migration state locally: Account X (50,000) + 10,000 expense in Ledger A
      final accRepo = AccountRepository(db);
      final txRepo = TransactionRepository(db);
      await accRepo.upsertSyncedAccounts(
        instanceId: instanceId,
        userId: userId,
        accounts: const [
          AccountDto(
            id: accXId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'bank_card',
            iconKey: 'bank_cmb',
            name: '账户X',
            note: null,
            includeInNetWorth: true,
            openingBalanceCent: 50000,
            openingEffectiveDate: '2026-03-01',
            accountBalanceVersion: '2',
            sort: 0,
            creditLimitCent: null,
            statementDay: null,
            dueDayRule: null,
            statementDayInclusion: null,
            debtBaselineState: null,
            baselineStatementDate: null,
            openingBilledDebtCent: null,
            archivedAt: null,
            createdAt: '2026-03-01T08:00:00+08:00',
            updatedAt: '2026-03-01T08:00:00+08:00',
            deletedAt: null,
            lastSeq: '1',
          ),
        ],
      );
      await txRepo.upsertSyncedTransactions(
        instanceId: instanceId,
        userId: userId,
        transactions: const [
          TransactionDto(
            id: txAId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: ledgerAId,
            authorDetached: false,
            accountMasked: false,
            type: 'expense',
            amountCent: 10000,
            accountId: accXId,
            toAccountId: null,
            categoryId: expCatAId,
            originalTransactionId: null,
            recurringTaskId: null,
            plannedOccurrence: null,
            savingPlanId: null,
            originLedgerId: null,
            originTransactionId: null,
            detachedLedgerName: null,
            detachedCategoryName: null,
            detachedAt: null,
            note: null,
            source: 'manual',
            importSourceId: null,
            bizDate: '2026-03-10',
            bizTime: '12:00',
            createdBy: userId,
            createdAt: '2026-03-10T12:00:00+08:00',
            updatedAt: '2026-03-10T12:00:00+08:00',
            deletedAt: null,
            lastSeq: '2',
          ),
        ],
      );

      // Server delivers atomic migration round: tombstone txA in A + new txB in B
      final mockHttp = MockClient((request) async {
        final path = request.url.path;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (path == '/api/v1/sync/handshake') {
          return _jsonRes({
            'instance_id': instanceId,
            'protocol_version': 1,
            'minimum_client_version': '1.0.0',
            'sync_epoch': '1',
            'auth_epoch': '1',
            'server_time': '2026-03-10T13:00:00+08:00',
            'sync_epoch_changed': false,
            'user_latest_seq': '1',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'name': '日常账本',
                'role': 'owner',
                'membership_epoch': '1',
                'ledger_version': '3',
                'content_epoch': '2',
                'hidden_at': null,
                'latest_seq': '3',
              },
              {
                'ledger_id': ledgerBId,
                'name': '旅行账本',
                'role': 'owner',
                'membership_epoch': '1',
                'ledger_version': '2',
                'content_epoch': '1',
                'hidden_at': null,
                'latest_seq': '2',
              },
            ],
            'revoked_ledger_ids': <String>[],
          }, 200);
        }
        if (path == '/api/v1/sync/rounds') {
          return _jsonRes({
            'sync_round_id': '66666666-6666-4666-8666-666666666699',
            'instance_id': instanceId,
            'sync_epoch': '1',
            'user_high_watermark': '1',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'membership_epoch': '1',
                'content_epoch': '2',
                'ledger_version': '3',
                'high_watermark': '3',
              },
              {
                'ledger_id': ledgerBId,
                'membership_epoch': '1',
                'content_epoch': '1',
                'ledger_version': '2',
                'high_watermark': '2',
              },
            ],
            'account_balance_versions': {accXId: '2'},
            'expires_at': '2026-03-10T13:05:00+08:00',
          }, 201);
        }
        if (path == '/api/v1/sync/pull/user') {
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-666666666601',
            'sync_round_id': body['sync_round_id'],
            'scope': 'user',
            'sync_epoch': '1',
            'high_watermark': '1',
            'latest_seq': '1',
            'expires_at': '2026-03-10T13:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'account_balance_versions': {accXId: '2'},
            'items': const [],
          }, 200);
        }
        if (path == '/api/v1/sync/pull/ledger') {
          final lid = body['ledger_id'] as String;
          if (lid == ledgerAId) {
            return _jsonRes({
              'snapshot_id': '77777777-7777-4777-8777-666666666602',
              'sync_round_id': body['sync_round_id'],
              'scope': 'ledger',
              'ledger_id': ledgerAId,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '2',
              'ledger_version': '3',
              'high_watermark': '3',
              'latest_seq': '3',
              'expires_at': '2026-03-10T13:05:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'items': [
                {
                  'entity_type': 'transaction',
                  'seq': '3',
                  'deleted': true,
                  'record': {
                    'id': txAId,
                    'scope': 'ledger',
                    'owner_user_id': userId,
                    'ledger_id': ledgerAId,
                    'author_detached': false,
                    'account_masked': false,
                    'type': 'expense',
                    'amount_cent': 10000,
                    'account_id': accXId,
                    'category_id': expCatAId,
                    'source': 'manual',
                    'biz_date': '2026-03-10',
                    'biz_time': '12:00',
                    'created_by': userId,
                    'created_at': '2026-03-10T12:00:00+08:00',
                    'updated_at': '2026-03-10T13:00:00+08:00',
                    'deleted_at': '2026-03-10T13:00:00+08:00',
                    'last_seq': '3',
                  },
                },
              ],
            }, 200);
          }
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-666666666603',
            'sync_round_id': body['sync_round_id'],
            'scope': 'ledger',
            'ledger_id': ledgerBId,
            'sync_epoch': '1',
            'membership_epoch': '1',
            'content_epoch': '1',
            'ledger_version': '2',
            'high_watermark': '2',
            'latest_seq': '2',
            'expires_at': '2026-03-10T13:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'items': [
              {
                'entity_type': 'transaction',
                'seq': '2',
                'deleted': false,
                'record': {
                  'id': txBId,
                  'scope': 'ledger',
                  'owner_user_id': userId,
                  'ledger_id': ledgerBId,
                  'author_detached': false,
                  'account_masked': false,
                  'type': 'expense',
                  'amount_cent': 10000,
                  'account_id': accXId,
                  'category_id': expCatBId,
                  'source': 'manual',
                  'biz_date': '2026-03-10',
                  'biz_time': '12:00',
                  'created_by': userId,
                  'created_at': '2026-03-10T12:00:00+08:00',
                  'updated_at': '2026-03-10T13:00:00+08:00',
                  'deleted_at': null,
                  'last_seq': '2',
                },
              },
            ],
          }, 200);
        }
        return http.Response('{}', 404);
      });

      final engine = SyncEngine(
        database: db,
        apiClient: CashewApiClient(httpClient: mockHttp),
      );
      final res = await engine.syncNow();
      expect(res.succeeded, isTrue);

      final accounts = await accRepo.listAccounts(instanceId, userId);
      final txns = await txRepo.listAllActiveTransactions(instanceId, userId);
      expect(txns.length, 1);
      expect(txns.first.id, txBId);
      expect(txns.first.ledgerId, ledgerBId);

      final overview = AccountBalanceEngine.computeNetWorthOverview(
        accounts: accounts
            .map(
              (a) => BalanceAccountInput(
                id: a.id,
                accountGroup: a.accountGroup,
                includeInNetWorth: a.includeInNetWorth,
                openingBalanceCent: a.openingBalanceCent,
                openingEffectiveDate: a.openingEffectiveDate,
                archivedAt: a.archivedAt,
                deletedAt: a.deletedAt,
              ),
            )
            .toList(),
        transactions: txns
            .map(
              (t) => BalanceTransactionInput(
                id: t.id,
                scope: t.scope,
                ledgerId: t.ledgerId,
                type: t.type,
                amountCent: t.amountCent,
                bizDate: t.bizDate,
                accountId: t.accountId,
                toAccountId: t.toAccountId,
                authorDetached: t.authorDetached,
                accountMasked: t.accountMasked,
                deletedAt: t.deletedAt,
              ),
            )
            .toList(),
        adjustments: const [],
        asOfDate: '2026-03-10',
      );
      expect(overview.balanceCentByAccountId[accXId], 40000);
      expect(await db.runForeignKeyCheck(), isEmpty);
    });

    test('lost push receipt retains mutation_id across real SQLite restart and retries idempotently', () async {
      final dbFile = File('${tempDir.path}/lost_receipt.sqlite');
      var db = CashewDatabase.openFile(dbFile);
      await seedSession(db);

      const accId = 'aaaaaaaa-0000-4000-8000-000000000077';
      const mutId = '10000000-0000-4000-8000-000000000077';

      final accRepo = AccountRepository(db);
      await accRepo.createAccountOffline(
        instanceId: instanceId,
        userId: userId,
        accountId: accId,
        mutationId: mutId,
        accountGroup: 'fund',
        subType: 'cash',
        iconKey: 'cash',
        name: '现金钱包',
        includeInNetWorth: true,
        openingBalanceCent: 30000,
        clientCreatedBizDate: '2026-03-01',
        nowIso: '2026-03-10T09:00:00+08:00',
      );

      final seenMutationIds = <String>[];
      var dropPushResponseOnce = true;

      http.Client buildServer() => MockClient((request) async {
        final path = request.url.path;
        final body = jsonDecode(request.body) as Map<String, dynamic>;

        if (path == '/api/v1/sync/handshake') {
          return _jsonRes({
            'instance_id': instanceId,
            'protocol_version': 1,
            'minimum_client_version': '1.0.0',
            'sync_epoch': '1',
            'auth_epoch': '1',
            'server_time': '2026-03-10T10:00:00+08:00',
            'sync_epoch_changed': false,
            'user_latest_seq': '1',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'name': '日常账本',
                'role': 'owner',
                'membership_epoch': '1',
                'ledger_version': '1',
                'content_epoch': '1',
                'hidden_at': null,
                'latest_seq': '1',
              },
            ],
            'revoked_ledger_ids': <String>[],
          });
        }

        if (path == '/api/v1/sync/push') {
          final mutations = body['mutations'] as List<dynamic>;
          final m = Map<String, dynamic>.from(mutations.first as Map);
          seenMutationIds.add(m['mutation_id'] as String);
          if (dropPushResponseOnce) {
            dropPushResponseOnce = false;
            throw const SocketException(
              'Simulated HTTP response lost after server commit',
            );
          }
          return _jsonRes({
            'instance_id': instanceId,
            'sync_epoch': '1',
            'results': [
              {
                'mutation_id': m['mutation_id'],
                'entity_type': 'account',
                'entity_id': accId,
                'status': 'idempotent_replay',
                'assigned_seq': '1',
                'account_balance_versions': {accId: '1'},
              },
            ],
          });
        }

        if (path == '/api/v1/sync/rounds') {
          return _jsonRes({
            'sync_round_id': '66666666-6666-4666-8666-000000000077',
            'instance_id': instanceId,
            'sync_epoch': '1',
            'user_high_watermark': '1',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'membership_epoch': '1',
                'content_epoch': '1',
                'ledger_version': '1',
                'high_watermark': '1',
              },
            ],
            'account_balance_versions': {accId: '1'},
            'expires_at': '2026-03-10T10:05:00+08:00',
          }, 201);
        }

        if (path == '/api/v1/sync/pull/user') {
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-000000000071',
            'sync_round_id': body['sync_round_id'],
            'scope': 'user',
            'sync_epoch': '1',
            'high_watermark': '1',
            'latest_seq': '1',
            'expires_at': '2026-03-10T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'account_balance_versions': {accId: '1'},
            'items': [
              {
                'entity_type': 'account',
                'seq': '1',
                'deleted': false,
                'record': {
                  'id': accId,
                  'user_id': userId,
                  'account_group': 'fund',
                  'sub_type': 'cash',
                  'icon_key': 'cash',
                  'name': '现金钱包',
                  'include_in_net_worth': true,
                  'opening_balance_cent': 30000,
                  'opening_effective_date': '2026-03-01',
                  'account_balance_version': '1',
                  'sort': 0,
                  'created_at': '2026-03-10T09:00:00+08:00',
                  'updated_at': '2026-03-10T09:00:00+08:00',
                  'last_seq': '1',
                },
              },
            ],
          });
        }

        if (path == '/api/v1/sync/pull/ledger') {
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-000000000072',
            'sync_round_id': body['sync_round_id'],
            'scope': 'ledger',
            'ledger_id': ledgerAId,
            'sync_epoch': '1',
            'membership_epoch': '1',
            'content_epoch': '1',
            'ledger_version': '1',
            'high_watermark': '1',
            'latest_seq': '1',
            'expires_at': '2026-03-10T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'items': const [],
          });
        }
        return _jsonRes({}, 404);
      });

      // 1. First sync fails when HTTP push response is lost
      final engine1 = SyncEngine(
        database: db,
        apiClient: CashewApiClient(httpClient: buildServer()),
      );
      await expectLater(engine1.syncNow(), throwsA(isA<CashewApiException>()));
      await db.close();

      // 2. Reopen SQLite file and sync again -> MUST retry with EXACT SAME mutation_id
      db = CashewDatabase.openFile(dbFile);
      addTearDown(db.close);
      final engine2 = SyncEngine(
        database: db,
        apiClient: CashewApiClient(httpClient: buildServer()),
      );
      final res2 = await engine2.syncNow();
      expect(res2.succeeded, isTrue);
      expect(seenMutationIds, [mutId, mutId]);

      final remaining = await OutboxDependencyEngine(db)
          .listActiveMutations(instanceId, userId);
      expect(remaining, isEmpty);
    });

    test('cross-snapshot missing account dependency triggers catchup round and commits cleanly with zero FK violations', () async {
      final dbFile = File('${tempDir.path}/catchup.sqlite');
      final db = CashewDatabase.openFile(dbFile);
      addTearDown(db.close);
      await seedSession(db);

      const newAccId = 'aaaaaaaa-0000-4000-8000-000000000055';
      const newTxId = 'bbbbbbbb-0000-4000-8000-000000000055';
      var roundNum = 0;

      final mockHttp = MockClient((request) async {
        final path = request.url.path;
        final body = jsonDecode(request.body) as Map<String, dynamic>;

        if (path == '/api/v1/sync/handshake') {
          return _jsonRes({
            'instance_id': instanceId,
            'protocol_version': 1,
            'minimum_client_version': '1.0.0',
            'sync_epoch': '1',
            'auth_epoch': '1',
            'server_time': '2026-03-10T10:00:00+08:00',
            'sync_epoch_changed': false,
            'user_latest_seq': '1',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'name': '日常账本',
                'role': 'owner',
                'membership_epoch': '1',
                'ledger_version': '2',
                'content_epoch': '1',
                'hidden_at': null,
                'latest_seq': '2',
              },
            ],
            'revoked_ledger_ids': <String>[],
          });
        }

        if (path == '/api/v1/sync/rounds') {
          roundNum++;
          return _jsonRes({
            'sync_round_id': '66666666-6666-4666-8666-00000000005$roundNum',
            'instance_id': instanceId,
            'sync_epoch': '1',
            'user_high_watermark': roundNum == 1 ? '0' : '1',
            'ledgers': [
              {
                'ledger_id': ledgerAId,
                'membership_epoch': '1',
                'content_epoch': '1',
                'ledger_version': '2',
                'high_watermark': '2',
              },
            ],
            'account_balance_versions': roundNum == 1
                ? <String, String>{}
                : {newAccId: '2'},
            'expires_at': '2026-03-10T10:05:00+08:00',
          }, 201);
        }

        if (path == '/api/v1/sync/pull/user') {
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-00000000005$roundNum',
            'sync_round_id': body['sync_round_id'],
            'scope': 'user',
            'sync_epoch': '1',
            'high_watermark': roundNum == 1 ? '0' : '1',
            // On round 1, latest_seq (1) > high_watermark (0) signals newer user data!
            'latest_seq': '1',
            'expires_at': '2026-03-10T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'account_balance_versions': roundNum == 1
                ? <String, String>{}
                : {newAccId: '2'},
            'items': roundNum == 1
                ? const []
                : [
                    {
                      'entity_type': 'account',
                      'seq': '1',
                      'deleted': false,
                      'record': {
                        'id': newAccId,
                        'user_id': userId,
                        'account_group': 'fund',
                        'sub_type': 'bank_card',
                        'icon_key': 'bank_cmb',
                        'name': '追赶账户',
                        'include_in_net_worth': true,
                        'opening_balance_cent': 20000,
                        'opening_effective_date': '2026-03-01',
                        'account_balance_version': '2',
                        'sort': 0,
                        'created_at': '2026-03-10T09:00:00+08:00',
                        'updated_at': '2026-03-10T09:00:00+08:00',
                        'last_seq': '1',
                      },
                    },
                  ],
          });
        }

        if (path == '/api/v1/sync/pull/ledger') {
          return _jsonRes({
            'snapshot_id': '77777777-7777-4777-8777-00000000006$roundNum',
            'sync_round_id': body['sync_round_id'],
            'scope': 'ledger',
            'ledger_id': ledgerAId,
            'sync_epoch': '1',
            'membership_epoch': '1',
            'content_epoch': '1',
            'ledger_version': '2',
            'high_watermark': '2',
            'latest_seq': '2',
            'expires_at': '2026-03-10T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'items': [
              {
                'entity_type': 'transaction',
                'seq': '2',
                'deleted': false,
                'record': {
                  'id': newTxId,
                  'scope': 'ledger',
                  'owner_user_id': userId,
                  'ledger_id': ledgerAId,
                  'author_detached': false,
                  'account_masked': false,
                  'type': 'expense',
                  'amount_cent': 5000,
                  'account_id': newAccId,
                  'category_id': expCatAId,
                  'source': 'manual',
                  'biz_date': '2026-03-10',
                  'biz_time': '12:00',
                  'created_by': userId,
                  'created_at': '2026-03-10T12:00:00+08:00',
                  'updated_at': '2026-03-10T12:00:00+08:00',
                  'last_seq': '2',
                },
              },
            ],
          });
        }
        return _jsonRes({}, 404);
      });

      final engine = SyncEngine(
        database: db,
        apiClient: CashewApiClient(httpClient: mockHttp),
      );
      final res = await engine.syncNow();
      expect(res.succeeded, isTrue);
      expect(roundNum, 2);
      expect(await db.runForeignKeyCheck(), isEmpty);
      final txns = await TransactionRepository(db)
          .listAllActiveTransactions(instanceId, userId);
      expect(txns.map((t) => t.id), [newTxId]);
    });
  });
}
