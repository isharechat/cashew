import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/sync/sync_engine.dart';
import 'package:cashew_app/core/theme/cashew_theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/shell/cashew_main_shell.dart';
import 'package:drift/drift.dart' hide Column, isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  const instanceId = '11111111-1111-4111-8111-111111111111';
  const ownerAId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const memberBId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  const sharedLedgerId = '22222222-2222-4222-8222-222222222222';
  const personalLedgerId = '33333333-3333-4333-8333-333333333333';
  const expenseCatId = '44444444-4444-4444-8444-444444444444';
  const memberBAccountId = '55555555-5555-4555-8555-555555555555';
  const ownerExpenseId = '66666666-6666-4666-8666-666666666666';
  const frozenHistoryId = '77777777-7777-4777-8777-777777777777';
  const memberOwnTxId = '88888888-8888-4888-8888-888888888888';

  http.Response jsonResp(Object body, int status) => http.Response(
    jsonEncode(body),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  Future<CashewDatabase> openTempDb(Directory dir) async {
    return CashewDatabase.openFile(File(p.join(dir.path, 'cashew_t09.sqlite')));
  }

  Future<void> seedMemberBSession(CashewDatabase db) async {
    const now = '2026-04-12T10:00:00+08:00';
    await db
        .into(db.serverSessions)
        .insert(
          ServerSessionsCompanion.insert(
            instanceId: instanceId,
            userId: memberBId,
            serverUrl: 'http://localhost:8080',
            email: 'member-b@example.com',
            nickname: 'Member B',
            userCreatedAt: now,
            syncEpoch: '1',
            authEpoch: '1',
            protocolVersion: 1,
            minimumClientVersion: '1.0.0',
            accessToken: 'token-b',
            refreshToken: 'refresh-b',
            isActive: const Value(true),
            updatedAt: now,
          ),
        );
    await db
        .into(db.localLedgers)
        .insert(
          LocalLedgersCompanion.insert(
            id: personalLedgerId,
            instanceId: instanceId,
            userId: memberBId,
            name: 'B日常账本',
            ledgerType: 'daily',
            coverKey: 'cover_blue',
            isInitial: const Value(true),
            ledgerVersion: '1',
            contentEpoch: '1',
            role: 'owner',
            membershipStatus: 'active',
            membershipEpoch: '1',
            joinedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: memberBAccountId,
            instanceId: instanceId,
            userId: memberBId,
            accountGroup: 'fund',
            subType: 'alipay',
            iconKey: 'alipay',
            name: 'B支付宝',
            openingBalanceCent: const Value(50000),
            createdAt: now,
            updatedAt: now,
            lastSeq: const Value('1'),
          ),
        );
  }

  test('CashewApiClient supports ledger invite create/list/revoke, join, and member listing', () async {
    final seenPaths = <String>[];
    final mockClient = MockClient((req) async {
      seenPaths.add('${req.method} ${req.url.path}');
      if (req.method == 'POST' &&
          req.url.path == '/api/v1/ledgers/$sharedLedgerId/invites') {
        return http.Response(
          jsonEncode({
            'command_id': 'cmd-1',
            'idempotent_replay': false,
            'ledger_version': '2',
            'invite': {
              'id': 'inv-1',
              'ledger_id': sharedLedgerId,
              'code': 'LEDGER-ABCD-EFGH-JKLM',
              'created_by': ownerAId,
              'created_at': '2026-04-12T10:00:00+08:00',
              'expires_at': null,
              'revoked_at': null,
              'used_count': 0,
            },
          }),
          201,
        );
      }
      if (req.method == 'GET' &&
          req.url.path == '/api/v1/ledgers/$sharedLedgerId/invites') {
        return http.Response(
          jsonEncode({
            'invites': [
              {
                'id': 'inv-1',
                'ledger_id': sharedLedgerId,
                'code': 'LEDGER-ABCD-EFGH-JKLM',
                'created_by': ownerAId,
                'created_at': '2026-04-12T10:00:00+08:00',
                'expires_at': null,
                'revoked_at': null,
                'used_count': 0,
              },
            ],
          }),
          200,
        );
      }
      if (req.method == 'POST' && req.url.path == '/api/v1/ledgers/join') {
        return jsonResp({
          'command_id': 'cmd-2',
          'idempotent_replay': false,
          'ledger': {
            'id': sharedLedgerId,
            'name': '家庭账本',
            'ledger_type': 'family',
            'cover_key': 'cover_blue',
            'is_initial': false,
            'ledger_version': '3',
            'content_epoch': '1',
            'created_at': '2026-04-10T10:00:00+08:00',
            'updated_at': '2026-04-12T10:00:00+08:00',
            'deleted_at': null,
          },
          'membership': {
            'ledger_id': sharedLedgerId,
            'user_id': memberBId,
            'nickname': 'Member B',
            'role': 'member',
            'status': 'active',
            'membership_epoch': '1',
            'hidden_at': null,
            'joined_at': '2026-04-12T10:00:00+08:00',
          },
        }, 200);
      }
      if (req.method == 'GET' &&
          req.url.path == '/api/v1/ledgers/$sharedLedgerId/members') {
        return http.Response(
          jsonEncode({
            'ledger_id': sharedLedgerId,
            'ledger_version': '3',
            'members': [
              {
                'ledger_id': sharedLedgerId,
                'user_id': ownerAId,
                'nickname': 'Owner A',
                'role': 'owner',
                'status': 'active',
                'membership_epoch': '1',
                'hidden_at': null,
                'joined_at': '2026-04-10T10:00:00+08:00',
              },
              {
                'ledger_id': sharedLedgerId,
                'user_id': memberBId,
                'nickname': 'Member B',
                'role': 'member',
                'status': 'active',
                'membership_epoch': '1',
                'hidden_at': null,
                'joined_at': '2026-04-12T10:00:00+08:00',
              },
            ],
          }),
          200,
        );
      }
      if (req.method == 'POST' &&
          req.url.path ==
              '/api/v1/ledgers/$sharedLedgerId/invites/inv-1/revoke') {
        return http.Response(
          jsonEncode({
            'command_id': 'cmd-3',
            'idempotent_replay': false,
            'ledger_version': '4',
            'invite': {
              'id': 'inv-1',
              'ledger_id': sharedLedgerId,
              'code': 'LEDGER-ABCD-EFGH-JKLM',
              'created_by': ownerAId,
              'created_at': '2026-04-12T10:00:00+08:00',
              'expires_at': null,
              'revoked_at': '2026-04-12T10:05:00+08:00',
              'used_count': 1,
            },
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final api = CashewApiClient(httpClient: mockClient);
    final created = await api.createLedgerInvite(
      'http://localhost:8080',
      'token-a',
      sharedLedgerId,
      const CreateLedgerInviteCommandRequest(
        commandId: 'cmd-1',
        syncEpoch: '1',
        membershipEpoch: '1',
        expectedLedgerVersion: '1',
      ),
    );
    expect(created.invite.code, 'LEDGER-ABCD-EFGH-JKLM');
    expect(created.ledgerVersion, '2');

    final listed = await api.listLedgerInvites(
      'http://localhost:8080',
      'token-a',
      sharedLedgerId,
    );
    expect(listed, hasLength(1));

    final joined = await api.joinLedger(
      'http://localhost:8080',
      'token-b',
      const JoinLedgerCommandRequest(
        syncEpoch: '1',
        commandId: 'cmd-2',
        inviteCode: 'LEDGER-ABCD-EFGH-JKLM',
      ),
    );
    expect(joined.ledger.id, sharedLedgerId);
    expect(joined.membership.membershipEpoch, '1');

    final members = await api.listLedgerMembers(
      'http://localhost:8080',
      'token-b',
      sharedLedgerId,
    );
    expect(members.members, hasLength(2));

    final revoked = await api.revokeLedgerInvite(
      'http://localhost:8080',
      'token-a',
      sharedLedgerId,
      'inv-1',
      const StandardLedgerCommandBase(
        commandId: 'cmd-3',
        syncEpoch: '1',
        membershipEpoch: '1',
        expectedLedgerVersion: '3',
      ),
    );
    expect(revoked.invite.revokedAt, isNotNull);
    expect(seenPaths, hasLength(5));
  });

  Future<void> verifyRevocation(bool revokeAtOpen) async {
    final dir = await Directory.systemTemp.createTemp('cashew_t09_sync_');
    addTearDown(() => dir.delete(recursive: true));
    final db = await openTempDb(dir);
    addTearDown(db.close);
    await seedMemberBSession(db);

    var revokedSharedLedger = false;
    var pullLedgerCalls = 0;

    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/v1/sync/handshake') {
        return jsonResp({
          'instance_id': instanceId,
          'protocol_version': 1,
          'minimum_client_version': '1.0.0',
          'sync_epoch': '1',
          'auth_epoch': '1',
          'server_time': '2026-04-12T10:00:00+08:00',
          'sync_epoch_changed': false,
          'user_latest_seq': revokedSharedLedger ? '2' : '1',
          'ledgers': [
            {
              'ledger_id': personalLedgerId,
              'name': 'B日常账本',
              'role': 'owner',
              'membership_epoch': '1',
              'ledger_version': '1',
              'content_epoch': '1',
              'hidden_at': null,
              'latest_seq': '0',
            },
            if (!revokedSharedLedger)
              {
                'ledger_id': sharedLedgerId,
                'name': '家庭账本',
                'role': 'member',
                'membership_epoch': '1',
                'ledger_version': '3',
                'content_epoch': '1',
                'hidden_at': null,
                'latest_seq': '3',
              },
          ],
          'revoked_ledger_ids': revokedSharedLedger
              ? [sharedLedgerId]
              : <String>[],
        }, 200);
      }

      if (req.url.path == '/api/v1/sync/push') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final mutations = body['mutations'] as List<dynamic>;
        return jsonResp({
          'instance_id': instanceId,
          'sync_epoch': '1',
          'results': [
            for (final m in mutations)
              {
                'mutation_id': (m as Map<String, dynamic>)['mutation_id'],
                'entity_type': m['entity_type'],
                'entity_id': m['entity_id'],
                'status': 'accepted',
                'assigned_seq': '4',
                'account_balance_versions': {memberBAccountId: '2'},
                'error_code': null,
                'error_message': null,
                'retryable': false,
                'server_record': null,
              },
          ],
        }, 200);
      }

      if (req.url.path == '/api/v1/sync/rounds') {
        if (revokeAtOpen && pullLedgerCalls > 0) revokedSharedLedger = true;
        return http.Response(
          jsonEncode({
            'sync_round_id': 'round-${revokedSharedLedger ? 2 : 1}',
            'instance_id': instanceId,
            'sync_epoch': '1',
            'user_high_watermark': revokedSharedLedger ? '2' : '1',
            'ledgers': [
              {
                'ledger_id': personalLedgerId,
                'membership_epoch': '1',
                'content_epoch': '1',
                'ledger_version': '1',
                'high_watermark': '0',
              },
              if (!revokedSharedLedger)
                {
                  'ledger_id': sharedLedgerId,
                  'membership_epoch': '1',
                  'content_epoch': '1',
                  'ledger_version': '3',
                  'high_watermark': '3',
                },
            ],
            'account_balance_versions': {memberBAccountId: '1'},
            'expires_at': '2026-04-12T10:05:00+08:00',
          }),
          201,
        );
      }

      if (req.url.path == '/api/v1/sync/pull/user') {
        return http.Response(
          jsonEncode({
            'snapshot_id': 'snap-user-1',
            'sync_round_id': 'round-${revokedSharedLedger ? 2 : 1}',
            'scope': 'user',
            'sync_epoch': '1',
            'high_watermark': revokedSharedLedger ? '2' : '1',
            'latest_seq': revokedSharedLedger ? '2' : '1',
            'expires_at': '2026-04-12T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'account_balance_versions': {memberBAccountId: '1'},
            'items': [
              {
                'entity_type': 'recurring_task',
                'seq': revokedSharedLedger ? '2' : '1',
                'deleted': false,
                'record': {
                  'id': 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
                  'user_id': memberBId,
                  'name': '早餐',
                  'ledger_id': revokedSharedLedger ? null : sharedLedgerId,
                  'detached_ledger_name': revokedSharedLedger ? '家庭账本' : null,
                  'detached_category_name': revokedSharedLedger ? '餐饮' : null,
                  'txn_template': {
                    'type': 'expense',
                    'amount_cent': 900,
                    'account_id': memberBAccountId,
                    'category_id': revokedSharedLedger ? null : expenseCatId,
                  },
                  'rule': {'frequency': 'daily'},
                  'start_date': '2027-01-01',
                  'enabled': !revokedSharedLedger,
                  'paused_reason': revokedSharedLedger
                      ? 'ledger_revoked'
                      : null,
                  'created_at': '2026-04-10T10:00:00+08:00',
                  'updated_at': '2026-04-12T10:00:00+08:00',
                  'last_seq': revokedSharedLedger ? '2' : '1',
                },
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }

      if (req.url.path == '/api/v1/sync/pull/ledger') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final lid = body['ledger_id'] as String;
        if (lid == personalLedgerId) {
          return http.Response(
            jsonEncode({
              'snapshot_id': 'snap-p-1',
              'sync_round_id': body['sync_round_id'],
              'scope': 'ledger',
              'ledger_id': personalLedgerId,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '1',
              'high_watermark': '0',
              'latest_seq': '0',
              'expires_at': '2026-04-12T10:05:00+08:00',
              'has_more': false,
              'next_page_token': null,
              'items': <Map<String, dynamic>>[],
            }),
            200,
          );
        }

        pullLedgerCalls++;
        // First sync: return masked expense + Form 2 frozen history
        if (pullLedgerCalls == 1) {
          return jsonResp({
            'snapshot_id': 'snap-s-1',
            'sync_round_id': body['sync_round_id'],
            'scope': 'ledger',
            'ledger_id': sharedLedgerId,
            'sync_epoch': '1',
            'membership_epoch': '1',
            'content_epoch': '1',
            'ledger_version': '3',
            'high_watermark': '3',
            'latest_seq': '3',
            'expires_at': '2026-04-12T10:05:00+08:00',
            'has_more': false,
            'next_page_token': null,
            'items': [
              {
                'entity_type': 'category',
                'seq': '1',
                'deleted': false,
                'record': {
                  'id': expenseCatId,
                  'ledger_id': sharedLedgerId,
                  'kind': 'expense',
                  'parent_id': null,
                  'name': '餐饮',
                  'icon': 'food_dining',
                  'sort': 1,
                  'archived_at': null,
                  'created_at': '2026-04-10T10:00:00+08:00',
                  'updated_at': '2026-04-10T10:00:00+08:00',
                  'deleted_at': null,
                  'last_seq': '1',
                },
              },
              {
                'entity_type': 'transaction',
                'seq': '2',
                'deleted': false,
                'record': {
                  'id': ownerExpenseId,
                  'scope': 'ledger',
                  'owner_user_id': ownerAId,
                  'ledger_id': sharedLedgerId,
                  'author_detached': false,
                  'account_masked': true,
                  'type': 'expense',
                  'amount_cent': 10000,
                  'account_id': null,
                  'to_account_id': null,
                  'category_id': expenseCatId,
                  'original_transaction_id': null,
                  'recurring_task_id': null,
                  'planned_occurrence': null,
                  'saving_plan_id': null,
                  'origin_ledger_id': null,
                  'origin_transaction_id': null,
                  'detached_ledger_name': null,
                  'detached_category_name': null,
                  'detached_at': null,
                  'note': 'A请客',
                  'source': 'manual',
                  'import_source_id': null,
                  'biz_date': '2026-04-10',
                  'biz_time': '19:00',
                  'created_by': ownerAId,
                  'created_at': '2026-04-10T19:00:00+08:00',
                  'updated_at': '2026-04-10T19:00:00+08:00',
                  'deleted_at': null,
                  'last_seq': '2',
                },
              },
              {
                'entity_type': 'transaction',
                'seq': '3',
                'deleted': false,
                'record': {
                  'id': frozenHistoryId,
                  'scope': 'ledger',
                  'owner_user_id': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
                  'ledger_id': sharedLedgerId,
                  'author_detached': true,
                  'account_masked': false,
                  'type': 'expense',
                  'amount_cent': 2000,
                  'account_id': null,
                  'to_account_id': null,
                  'category_id': expenseCatId,
                  'original_transaction_id': null,
                  'recurring_task_id': null,
                  'planned_occurrence': null,
                  'saving_plan_id': null,
                  'origin_ledger_id': null,
                  'origin_transaction_id': null,
                  'detached_ledger_name': null,
                  'detached_category_name': null,
                  'detached_at': null,
                  'note': '离队成员历史',
                  'source': 'manual',
                  'import_source_id': null,
                  'biz_date': '2026-04-09',
                  'biz_time': null,
                  'created_by': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
                  'created_at': '2026-04-09T12:00:00+08:00',
                  'updated_at': '2026-04-09T12:00:00+08:00',
                  'deleted_at': null,
                  'last_seq': '3',
                },
              },
            ],
          }, 200);
        }

        // Second sync: page 1 succeeds with has_more=true, then Member B is revoked before page 2!
        if (body['page_token'] == null) {
          revokedSharedLedger = true;
          return http.Response(
            jsonEncode({
              'snapshot_id': 'snap-s-2',
              'sync_round_id': body['sync_round_id'],
              'scope': 'ledger',
              'ledger_id': sharedLedgerId,
              'sync_epoch': '1',
              'membership_epoch': '1',
              'content_epoch': '1',
              'ledger_version': '3',
              'high_watermark': '3',
              'latest_seq': '3',
              'expires_at': '2026-04-12T10:05:00+08:00',
              'has_more': true,
              'next_page_token': '1',
              'items': <Map<String, dynamic>>[],
            }),
            200,
          );
        }
        // Page 2 rejected with 403 AUTH_FORBIDDEN
        return http.Response(
          jsonEncode({
            'error_code': 'AUTH_FORBIDDEN',
            'message': 'Ledger access revoked during pagination',
            'retryable': false,
            'request_id': 'req-403',
            'timestamp': '2026-04-12T10:01:00+08:00',
          }),
          403,
        );
      }

      return http.Response('{}', 404);
    });

    final api = CashewApiClient(httpClient: mockClient);
    final sessionRepo = SessionStorageRepository(db);
    final syncEngine = SyncEngine(database: db, apiClient: api);
    final txRepo = TransactionRepository(db);

    // 1. First sync pulls masked projection + Form 2 cleanly
    final firstSync = await syncEngine.syncNow();
    expect(firstSync.succeeded, isTrue);
    final activeTask = await db
        .customSelect('SELECT * FROM local_recurring_tasks')
        .getSingle();
    expect(activeTask.read<String>('ledger_id'), sharedLedgerId);
    expect(activeTask.read<String>('category_id'), expenseCatId);

    final fkViolations1 = await db
        .customSelect('PRAGMA foreign_key_check')
        .get();
    expect(fkViolations1, isEmpty);

    final localTxns =
        await (db.select(db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(memberBId) &
                  t.ledgerId.equals(sharedLedgerId),
            ))
            .get();
    expect(localTxns, hasLength(2));
    final maskedTx = localTxns.firstWhere((t) => t.id == ownerExpenseId);
    final frozenTx = localTxns.firstWhere((t) => t.id == frozenHistoryId);
    expect(maskedTx.accountMasked, isTrue);
    expect(maskedTx.authorDetached, isFalse);
    expect(maskedTx.accountId, isNull);
    expect(maskedTx.savingPlanId, isNull);
    expect(frozenTx.accountMasked, isFalse);
    expect(frozenTx.authorDetached, isTrue);

    // Balance engine excludes masked & detached from Member B's personal account balance
    final accounts = await db.select(db.localAccounts).get();
    final overview = AccountBalanceEngine.computeNetWorthOverview(
      accounts: accounts
          .map(
            (a) => BalanceAccountInput(
              id: a.id,
              accountGroup: a.accountGroup,
              includeInNetWorth: a.includeInNetWorth,
              openingBalanceCent: a.openingBalanceCent,
              openingEffectiveDate: a.openingEffectiveDate,
            ),
          )
          .toList(),
      transactions: localTxns
          .map(
            (t) => BalanceTransactionInput(
              id: t.id,
              type: t.type,
              amountCent: t.amountCent,
              bizDate: t.bizDate,
              scope: t.scope,
              ledgerId: t.ledgerId,
              accountId: t.accountId,
              authorDetached: t.authorDetached,
              accountMasked: t.accountMasked,
            ),
          )
          .toList(),
      asOfDate: '2026-04-12',
      adjustments: const [],
    );
    expect(overview.balanceCentByAccountId[memberBAccountId], 50000);

    // 2. Member B CANNOT edit or delete Owner A's masked expense
    await expectLater(
      () => txRepo.updateTransactionOffline(
        instanceId: instanceId,
        userId: memberBId,
        transactionId: ownerExpenseId,
        mutationId: '99999999-9999-4999-8999-999999999991',
        amountCent: 9000,
        accountId: memberBAccountId,
        categoryId: expenseCatId,
        ledgerId: sharedLedgerId,
        bizDate: '2026-04-10',
      ),
      throwsA(
        isA<TransactionStorageException>().having(
          (e) => e.errorCode,
          'errorCode',
          'TRANSACTION_CREATOR_ONLY',
        ),
      ),
    );
    await expectLater(
      () => txRepo.softDeleteTransactionOffline(
        instanceId: instanceId,
        userId: memberBId,
        transactionId: ownerExpenseId,
        mutationId: '99999999-9999-4999-8999-999999999992',
      ),
      throwsA(
        isA<TransactionStorageException>().having(
          (e) => e.errorCode,
          'errorCode',
          'TRANSACTION_CREATOR_ONLY',
        ),
      ),
    );

    // 3. Member B CAN create a refund against Owner A's masked expense into Member B's own account
    final refund = await txRepo.createRefundOffline(
      instanceId: instanceId,
      userId: memberBId,
      transactionId: memberOwnTxId,
      mutationId: '99999999-9999-4999-8999-999999999993',
      ledgerId: sharedLedgerId,
      originalTransactionId: ownerExpenseId,
      amountCent: 3000,
      accountId: memberBAccountId,
      bizDate: '2026-04-11',
      note: 'AA退款',
    );
    expect(refund.amountCent, 3000);
    expect(refund.accountId, memberBAccountId);

    // Both a filtered round and a 403 during pagination must discard staging.
    final secondSync = await syncEngine.syncNow();
    expect(secondSync.succeeded, isTrue);
    final paused = await db
        .customSelect('SELECT * FROM local_recurring_tasks')
        .getSingle();
    expect(paused.data['ledger_id'], isNull);
    expect(paused.data['category_id'], isNull);
    final savedTask = RecurringTaskDto.fromJson(
      jsonDecode(paused.read<String>('record_json')) as Map<String, dynamic>,
    );
    expect(savedTask.enabled, isFalse);
    expect(savedTask.pausedReason, 'ledger_revoked');
    expect(savedTask.detachedCategoryName, '餐饮');
    expect(savedTask.detachedLedgerName, '家庭账本');
    expect(savedTask.txnTemplate.categoryId, isNull);

    final remainingLedgers = await sessionRepo.listLedgersForSession(
      instanceId,
      memberBId,
    );
    expect(remainingLedgers.map((l) => l.id), [personalLedgerId]);

    final pendingOutbox = await db.select(db.outboxMutations).get();
    expect(
      pendingOutbox.where(
        (o) => o.ledgerId == sharedLedgerId && o.status == 'pending',
      ),
      isEmpty,
    );

    final fkViolations2 = await db
        .customSelect('PRAGMA foreign_key_check')
        .get();
    expect(fkViolations2, isEmpty);
    expect(pullLedgerCalls, revokeAtOpen ? 1 : 3);
    expect(
      (await db.select(db.syncCursors).get()).where(
        (c) => c.ledgerId == sharedLedgerId,
      ),
      isEmpty,
    );
  }

  for (final revokeAtOpen in [false, true]) {
    test(
      'Masked and frozen rows, private refunds and task cleanup on revocation '
      '${revokeAtOpen ? 'at round creation' : 'during pagination'}',
      () => verifyRevocation(revokeAtOpen),
    );
  }

  testWidgets(
    'Shared bill row masks the account and the detail sheet only allows refund',
    (tester) async {
      final db = CashewDatabase.inMemory();
      addTearDown(db.close);
      await seedMemberBSession(db);

      const now = '2026-04-12T10:00:00+08:00';
      await db
          .into(db.localLedgers)
          .insert(
            LocalLedgersCompanion.insert(
              id: sharedLedgerId,
              instanceId: instanceId,
              userId: memberBId,
              name: '家庭账本',
              ledgerType: 'family',
              coverKey: 'cover_blue',
              ledgerVersion: '3',
              contentEpoch: '1',
              role: 'member',
              membershipStatus: 'active',
              membershipEpoch: '1',
              joinedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.localCategories)
          .insert(
            LocalCategoriesCompanion.insert(
              id: expenseCatId,
              instanceId: instanceId,
              userId: memberBId,
              ledgerId: sharedLedgerId,
              kind: 'expense',
              name: '餐饮',
              icon: 'food_dining',
              createdAt: now,
              updatedAt: now,
              lastSeq: '1',
            ),
          );
      await db
          .into(db.localTransactions)
          .insert(
            LocalTransactionsCompanion.insert(
              id: ownerExpenseId,
              instanceId: instanceId,
              userId: memberBId,
              scope: 'ledger',
              ownerUserId: ownerAId,
              ledgerId: const Value(sharedLedgerId),
              authorDetached: const Value(false),
              accountMasked: const Value(true),
              type: 'expense',
              amountCent: 10000,
              accountId: const Value(null),
              categoryId: const Value(expenseCatId),
              note: const Value('A请客'),
              bizDate: '2026-04-10',
              createdBy: ownerAId,
              createdAt: now,
              updatedAt: now,
              lastSeq: const Value('2'),
            ),
          );

      final controller = CashewAppController(
        database: db,
        apiClient: CashewApiClient(
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
      );
      await controller.initialize();
      await controller.selectLedger(sharedLedgerId);

      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: CashewMainShell(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('他人账户'), findsWidgets);
      await tester.tap(find.byKey(const Key('bill_tx_row_$ownerExpenseId')));
      await tester.pumpAndSettle();
      expect(find.text('账单详情'), findsOneWidget);
      expect(find.byKey(const Key('bill_detail_edit_btn')), findsNothing);
      expect(find.byKey(const Key('bill_detail_delete_btn')), findsNothing);
      expect(find.byKey(const Key('bill_detail_refund_btn')), findsOneWidget);
    },
  );
}
