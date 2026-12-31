import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:cashew_app/core/sync/sync_engine.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

void main() {
  group('File-backed SQLite v5->v6 migration & populated forceFullRebuild', () {
    test(
      'upgrades real v5 SQLite file to v6, populates child tables & outbox, rotates sync_epoch via forceFullRebuild, and survives restart with 0 FK errors',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'cashew_v5_v6_rebuild_',
        );
        final dbFile = File(p.join(tempDir.path, 'cashew_test.sqlite'));
        const instanceId = '11111111-1111-4111-8111-111111111111';
        const userId = '22222222-2222-4222-8222-222222222222';
        const ledgerId = '33333333-3333-4333-8333-333333333333';
        const catId = '44444444-4444-4444-8444-444444444444';
        const oldAccId = '55555555-5555-4555-8555-555555555555';
        const newAccId = '66666666-6666-4666-8666-666666666666';
        const oldPlanId = '77777777-7777-4777-8777-777777777777';
        const newPlanId = '77777777-7777-4777-8777-777777777778';
        const oldAdjId = '88888888-8888-4888-8888-888888888888';
        const newAdjId = '88888888-8888-4888-8888-888888888889';
        const oldRecId = '99999999-9999-4999-8999-999999999991';
        const newRecId = '99999999-9999-4999-8999-999999999992';
        const pendingMutId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
        const now = '2026-12-26T10:00:00+08:00';

        try {
          // Step 1: Bootstrap real SQLite file on disk and downgrade it to genuine v5 state
          // (no local_saving_plans / local_account_adjustments tables, PRAGMA user_version = 5)
          final seedDb = CashewDatabase.openFile(dbFile);
          await seedDb.into(seedDb.serverSessions).insert(
                ServerSessionsCompanion.insert(
                  instanceId: instanceId,
                  userId: userId,
                  serverUrl: 'https://sync.example.com',
                  email: 'tester@example.com',
                  nickname: 'Tester',
                  userCreatedAt: now,
                  syncEpoch: '1',
                  authEpoch: '1',
                  protocolVersion: 1,
                  minimumClientVersion: '1.0.0',
                  accessToken: 'at-1',
                  refreshToken: 'rt-1',
                  isActive: const Value(true),
                  updatedAt: now,
                ),
              );
          await seedDb.into(seedDb.localLedgers).insert(
                LocalLedgersCompanion.insert(
                  id: ledgerId,
                  instanceId: instanceId,
                  userId: userId,
                  name: '日常账本',
                  ledgerType: 'daily',
                  coverKey: 'cover_electric_blue',
                  role: 'owner',
                  membershipStatus: 'active',
                  membershipEpoch: '1',
                  contentEpoch: '1',
                  ledgerVersion: '1',
                  isInitial: const Value(true),
                  joinedAt: now,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          await seedDb.into(seedDb.localCategories).insert(
                LocalCategoriesCompanion.insert(
                  id: catId,
                  instanceId: instanceId,
                  userId: userId,
                  ledgerId: ledgerId,
                  kind: 'expense',
                  name: '餐饮',
                  icon: 'food',
                  lastSeq: '1',
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          await seedDb.into(seedDb.localAccounts).insert(
                LocalAccountsCompanion.insert(
                  id: oldAccId,
                  instanceId: instanceId,
                  userId: userId,
                  accountGroup: 'fund',
                  subType: 'bank_card',
                  iconKey: 'bank_cmb',
                  name: '旧招行卡',
                  openingBalanceCent: const Value(100000),
                  openingEffectiveDate: const Value('2026-01-01'),
                  createdAt: now,
                  updatedAt: now,
                  lastSeq: const Value('1'),
                ),
              );
          await seedDb.into(seedDb.localRecurringTasks).insert(
                LocalRecurringTasksCompanion.insert(
                  instanceId: instanceId,
                  userId: userId,
                  id: oldRecId,
                  ledgerId: const Value(ledgerId),
                  categoryId: const Value(catId),
                  accountId: oldAccId,
                  recordJson: jsonEncode({
                    'id': oldRecId,
                    'user_id': userId,
                    'name': '旧房租任务',
                    'ledger_id': ledgerId,
                    'txn_template': {
                      'type': 'expense',
                      'amount_cent': 300000,
                      'account_id': oldAccId,
                      'category_id': catId,
                    },
                    'rule': {'frequency': 'monthly', 'day_of_month': 1},
                    'start_date': '2026-01-01',
                    'enabled': true,
                    'next_run_at': '2027-01-01',
                    'created_at': now,
                    'updated_at': now,
                    'last_seq': '2',
                  }),
                ),
              );
          await seedDb.into(seedDb.outboxMutations).insert(
                OutboxMutationsCompanion.insert(
                  mutationId: pendingMutId,
                  instanceId: instanceId,
                  userId: userId,
                  scope: 'user',
                  entityType: 'account',
                  operation: 'update',
                  entityId: oldAccId,
                  baseSeq: const Value('1'),
                  payloadJson: jsonEncode({'name': '离线改名待发送'}),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          await seedDb.customStatement('DROP TABLE local_saving_plans');
          await seedDb.customStatement('DROP TABLE local_account_adjustments');
          await seedDb.customStatement('PRAGMA user_version = 5');
          await seedDb.close();

          // Step 2: Reopen with v6 CashewDatabase -> executes REAL onUpgrade(5 -> 6)
          final upgradedDb = CashewDatabase.openFile(dbFile);
          expect(await upgradedDb.isForeignKeysEnabled(), isTrue);
          final accountsAfterUpgrade = await upgradedDb
              .select(upgradedDb.localAccounts)
              .get();
          expect(accountsAfterUpgrade.map((a) => a.id), [oldAccId]);
          expect(await upgradedDb.runForeignKeyCheck(), isEmpty);

          // Step 3: Populate v6 child tables referencing oldAccId so FK deletion order is genuinely exercised
          await upgradedDb.into(upgradedDb.localSavingPlans).insert(
                LocalSavingPlansCompanion.insert(
                  id: oldPlanId,
                  instanceId: instanceId,
                  userId: userId,
                  name: '旧旅游计划',
                  targetAmountCent: 500000,
                  accountId: const Value(oldAccId),
                  startDate: '2026-01-01',
                  createdAt: now,
                  updatedAt: now,
                  lastSeq: const Value('3'),
                ),
              );
          await upgradedDb.into(upgradedDb.localAccountAdjustments).insert(
                LocalAccountAdjustmentsCompanion.insert(
                  id: oldAdjId,
                  instanceId: instanceId,
                  userId: userId,
                  accountId: oldAccId,
                  deltaCent: 500,
                  targetBalanceCent: 100500,
                  effectiveDate: '2026-06-01',
                  createdAt: now,
                  updatedAt: now,
                  lastSeq: const Value('4'),
                ),
              );
          expect(await upgradedDb.runForeignKeyCheck(), isEmpty);

          // Step 4: Run SyncEngine with rotated sync_epoch = '2' returning populated personal+ledger snapshot
          var pushCalled = false;
          http.Response jsonResp(Map<String, Object?> body) => http.Response(
                jsonEncode(body),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );

          final mockHttp = MockClient((req) async {
            if (req.url.path.endsWith('/sync/handshake')) {
              return jsonResp({
                'instance_id': instanceId,
                'sync_epoch': '2',
                'auth_epoch': '1',
                'protocol_version': 1,
                'minimum_client_version': '1.0.0',
                'server_time': '2026-12-27T10:00:00+08:00',
                'sync_epoch_changed': true,
                'user_latest_seq': '20',
                'ledgers': [
                  {
                    'ledger_id': ledgerId,
                    'name': '日常账本',
                    'role': 'owner',
                    'membership_epoch': '1',
                    'content_epoch': '1',
                    'ledger_version': '5',
                    'latest_seq': '10',
                    'hidden_at': null,
                  },
                ],
                'revoked_ledger_ids': <String>[],
              });
            }
            if (req.url.path.endsWith('/sync/push')) {
              pushCalled = true;
              return http.Response('Should not push before epoch rebuild!', 500);
            }
            if (req.url.path.endsWith('/sync/rounds')) {
              return jsonResp({
                'sync_round_id': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
                'instance_id': instanceId,
                'sync_epoch': '2',
                'user_high_watermark': '20',
                'ledgers': [
                  {
                    'ledger_id': ledgerId,
                    'membership_epoch': '1',
                    'content_epoch': '1',
                    'ledger_version': '5',
                    'high_watermark': '10',
                  },
                ],
                'account_balance_versions': {newAccId: '3'},
                'expires_at': '2026-12-27T12:00:00+08:00',
              });
            }
            if (req.url.path.endsWith('/sync/pull/user')) {
              return jsonResp({
                'snapshot_id': 'snap-user-e2',
                'sync_round_id': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
                'scope': 'user',
                'sync_epoch': '2',
                'high_watermark': '20',
                'latest_seq': '20',
                'expires_at': '2026-12-27T12:00:00+08:00',
                'has_more': false,
                'next_page_token': null,
                'account_balance_versions': {newAccId: '3'},
                'items': [
                  // Deliberately send child records BEFORE parent account to also prove two-phase insert order!
                  {
                    'entity_type': 'saving_plan',
                    'seq': '19',
                    'deleted': false,
                    'record': {
                      'id': newPlanId,
                      'user_id': userId,
                      'name': '新应急基金',
                      'icon': 'shield',
                      'target_amount_cent': 2000000,
                      'account_id': newAccId,
                      'start_date': '2026-01-01',
                      'end_date': '2026-12-31',
                      'status': 'active',
                      'created_at': now,
                      'updated_at': now,
                      'deleted_at': null,
                      'last_seq': '19',
                    },
                  },
                  {
                    'entity_type': 'account_adjustment',
                    'seq': '18',
                    'deleted': false,
                    'record': {
                      'id': newAdjId,
                      'user_id': userId,
                      'account_id': newAccId,
                      'delta_cent': '1500',
                      'target_balance_cent': '251500',
                      'effective_date': '2026-12-01',
                      'reason': '对账同步',
                      'baseline_account_version': '2',
                      'created_at': now,
                      'updated_at': now,
                      'deleted_at': null,
                      'last_seq': '18',
                    },
                  },
                  {
                    'entity_type': 'recurring_task',
                    'seq': '20',
                    'deleted': false,
                    'record': {
                      'id': newRecId,
                      'user_id': userId,
                      'name': '新周期任务',
                      'ledger_id': null,
                      'txn_template': {
                        'type': 'transfer',
                        'amount_cent': 50000,
                        'account_id': newAccId,
                        'to_account_id': newAccId,
                      },
                      'rule': {
                        'frequency': 'yearly',
                        'month_of_year': 2,
                        'day_of_year_month': 29,
                      },
                      'start_date': '2026-01-01',
                      'end_date': '2028-12-31',
                      'enabled': true,
                      'next_run_at': '2027-02-28',
                      'created_at': now,
                      'updated_at': now,
                      'deleted_at': null,
                      'last_seq': '20',
                    },
                  },
                  {
                    'entity_type': 'account',
                    'seq': '17',
                    'deleted': false,
                    'record': {
                      'id': newAccId,
                      'user_id': userId,
                      'account_group': 'fund',
                      'sub_type': 'bank_card',
                      'icon_key': 'bank_boc',
                      'name': '新中行卡',
                      'note': null,
                      'include_in_net_worth': true,
                      'opening_balance_cent': 250000,
                      'opening_effective_date': '2026-01-01',
                      'account_balance_version': '3',
                      'sort': 0,
                      'credit_limit_cent': null,
                      'statement_day': null,
                      'due_day_rule': null,
                      'statement_day_inclusion': null,
                      'debt_baseline_state': null,
                      'baseline_statement_date': null,
                      'opening_billed_debt_cent': null,
                      'archived_at': null,
                      'created_at': now,
                      'updated_at': now,
                      'deleted_at': null,
                      'last_seq': '17',
                    },
                  },
                ],
              });
            }
            if (req.url.path.endsWith('/sync/pull/ledger')) {
              return jsonResp({
                'snapshot_id': 'snap-ledger-e2',
                'sync_round_id': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
                'scope': 'ledger',
                'ledger_id': ledgerId,
                'sync_epoch': '2',
                'membership_epoch': '1',
                'content_epoch': '1',
                'ledger_version': '5',
                'high_watermark': '10',
                'latest_seq': '10',
                'expires_at': '2026-12-27T12:00:00+08:00',
                'has_more': false,
                'next_page_token': null,
                'items': [
                  {
                    'entity_type': 'category',
                    'seq': '9',
                    'deleted': false,
                    'record': {
                      'id': catId,
                      'ledger_id': ledgerId,
                      'kind': 'expense',
                      'parent_id': null,
                      'name': '餐饮',
                      'icon': 'food',
                      'sort': 0,
                      'archived_at': null,
                      'created_at': now,
                      'updated_at': now,
                      'deleted_at': null,
                      'last_seq': '9',
                    },
                  },
                ],
              });
            }
            return http.Response('Not found: ${req.url}', 404);
          });

          final engine = SyncEngine(
            database: upgradedDb,
            apiClient: CashewApiClient(httpClient: mockHttp),
          );
          final result = await engine.syncNow();
          expect(result.succeeded, isTrue, reason: result.errorMessage);
          expect(pushCalled, isFalse);
          await upgradedDb.close();

          // Step 5: Simulate app restart by reopening the exact SQLite file from disk
          final reopenedDb = CashewDatabase.openFile(dbFile);
          addTearDown(reopenedDb.close);
          expect(await reopenedDb.isForeignKeysEnabled(), isTrue);
          expect(await reopenedDb.runForeignKeyCheck(), isEmpty);

          final accounts = await reopenedDb
              .select(reopenedDb.localAccounts)
              .get();
          expect(accounts.map((a) => a.id).toList(), [newAccId]);

          final plans = await reopenedDb
              .select(reopenedDb.localSavingPlans)
              .get();
          expect(plans.map((p) => p.id).toList(), [newPlanId]);

          final adjustments = await reopenedDb
              .select(reopenedDb.localAccountAdjustments)
              .get();
          expect(adjustments.map((a) => a.id).toList(), [newAdjId]);

          final tasks = await reopenedDb
              .select(reopenedDb.localRecurringTasks)
              .get();
          expect(tasks.map((t) => t.id).toList(), [newRecId]);

          // Pending pre-rotation outbox mutation must be isolated to conflict drafts
          final openDrafts = await reopenedDb
              .select(reopenedDb.syncConflictDrafts)
              .get();
          expect(openDrafts, hasLength(1));
          expect(openDrafts.first.errorCode, 'SYNC_EPOCH_MISMATCH');
          expect(openDrafts.first.originalMutationId, pendingMutId);

          final session = await reopenedDb
              .select(reopenedDb.serverSessions)
              .getSingle();
          expect(session.syncEpoch, '2');
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );
  });
}
