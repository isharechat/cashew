import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/cashew_clock.dart';
import '../storage/storage.dart';

class ConflictResolutionException implements Exception {
  const ConflictResolutionException(this.message);
  final String message;

  @override
  String toString() => 'ConflictResolutionException: $message';
}

/// Manages persisted conflict drafts (`sync_conflict_drafts`) and resolution
/// actions per docs/design.md §6.4, §6.7 & docs/contracts/sync-state-machine.md §3.
class ConflictResolutionService {
  ConflictResolutionService(this._db, {Uuid? uuid})
    : _outbox = OutboxDependencyEngine(_db),
      _uuid = uuid ?? const Uuid();

  final CashewDatabase _db;
  final OutboxDependencyEngine _outbox;
  final Uuid _uuid;

  Future<List<SyncConflictDraft>> listOpenDrafts(
    String instanceId,
    String userId, {
    String? category,
  }) {
    return (_db.select(_db.syncConflictDrafts)
          ..where((t) {
            final base =
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.status.equals('open');
            return category == null ? base : base & t.category.equals(category);
          })
          ..orderBy([
            (t) => OrderingTerm.desc(t.updatedAt),
            (t) => OrderingTerm.asc(t.draftId),
          ]))
        .get();
  }

  Future<List<OutboxMutation>> listNetworkFailures(
    String instanceId,
    String userId,
  ) {
    return (_db.select(_db.outboxMutations)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.status.equals('pending') &
                (t.retryCount.isBiggerThanValue(0) |
                    t.lastErrorCode.isNotNull()),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<int> countPendingAttention(String instanceId, String userId) async {
    final openDrafts = await listOpenDrafts(instanceId, userId);
    final networkFails = await listNetworkFailures(instanceId, userId);
    return openDrafts.length + networkFails.length;
  }

  /// Counts ALL unsent local work (active outbox + open conflict drafts) for logout warning.
  Future<int> countUnsentDrafts(String instanceId, String userId) async {
    final activeOutbox = await _outbox.listActiveMutations(instanceId, userId);
    final openDrafts = await listOpenDrafts(instanceId, userId);
    return activeOutbox.length + openDrafts.length;
  }

  /// Resolution ①: Keep Server — clears conflict draft with ZERO outbox enqueue,
  /// removes isolated outbox item, and cascades discard to dependent children.
  Future<void> resolveKeepServer(String draftId) async {
    final draft = await _requireOpenDraft(draftId);
    if (draft.serverDeleted) {
      throw const ConflictResolutionException('服务端已删除该记录，请使用「放弃修改」或「另存为新记录」');
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _db.transaction(() async {
      await (_db.update(
        _db.syncConflictDrafts,
      )..where((t) => t.draftId.equals(draftId))).write(
        SyncConflictDraftsCompanion(
          status: const Value('resolved'),
          updatedAt: Value(nowIso),
        ),
      );

      if (draft.originalMutationId != null) {
        await _cascadeDiscardBlockedChildrenInTx(
          instanceId: draft.instanceId,
          userId: draft.userId,
          parentMutationId: draft.originalMutationId!,
        );
        await (_db.delete(
          _db.outboxMutations,
        )..where((t) => t.mutationId.equals(draft.originalMutationId!))).go();
      }
    });
  }

  /// Resolution ②: Keep Local — generates a NEW `mutation_id` + carries latest
  /// `base_seq = draft.serverLatestSeq`, re-enqueues without reusing the old mutation_id,
  /// and unblocks any dependent children to depend on the new mutation_id.
  ///
  /// Strictly forbidden for `serverDeleted == true` (tombstone) or
  /// `ACCOUNT_BALANCE_VERSION_MISMATCH` (reconciliation baseline stale).
  Future<String> resolveKeepLocal(
    String draftId, {
    Map<String, Object?>? editedPayload,
  }) async {
    final draft = await _requireOpenDraft(draftId);
    if (draft.serverDeleted || draft.errorCode == 'TOMBSTONE_CONFLICT') {
      throw const ConflictResolutionException(
        '服务端记录已删除（墓碑不可复活），禁止覆盖，请选择「放弃修改」或「另存为新记录」',
      );
    }
    if (draft.errorCode == 'ACCOUNT_BALANCE_VERSION_MISMATCH') {
      throw const ConflictResolutionException('对账基线已过期，严禁强行覆盖，请同步完成后重新发起对账');
    }

    final payload = _mergePayload(draft.localPayloadJson, editedPayload);
    final newMutationId = _uuid.v4();
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await _db.transaction(() async {
      String? ledgerMemEpoch;
      String? ledgerContentEpoch;
      if (draft.ledgerId != null) {
        final ledger =
            await (_db.select(_db.localLedgers)..where(
                  (t) =>
                      t.instanceId.equals(draft.instanceId) &
                      t.userId.equals(draft.userId) &
                      t.id.equals(draft.ledgerId!),
                ))
                .getSingleOrNull();
        ledgerMemEpoch = ledger?.membershipEpoch;
        ledgerContentEpoch = ledger?.contentEpoch;
      }

      // Apply local edited fields optimistically to local table if updating existing entity
      await _applyLocalPayloadOptimisticallyInTx(
        draft: draft,
        entityId: draft.entityId,
        payload: payload,
        isCreate: draft.operation == 'create',
        nowIso: nowIso,
      );

      await _outbox.enqueueOrCoalesce(
        mutationId: newMutationId,
        instanceId: draft.instanceId,
        userId: draft.userId,
        scope: draft.scope,
        entityType: draft.entityType,
        operation: draft.operation,
        entityId: draft.entityId,
        ledgerId: draft.ledgerId,
        membershipEpoch: ledgerMemEpoch,
        contentEpoch: ledgerContentEpoch,
        baseSeq: draft.operation == 'create' ? null : draft.serverLatestSeq,
        dependsOn: const [],
        payload: payload,
        timestamp: nowIso,
        allowCoalesce: false,
      );

      await (_db.update(
        _db.syncConflictDrafts,
      )..where((t) => t.draftId.equals(draftId))).write(
        SyncConflictDraftsCompanion(
          status: const Value('resolved'),
          updatedAt: Value(nowIso),
        ),
      );

      if (draft.originalMutationId != null) {
        await _rebindBlockedChildrenInTx(
          instanceId: draft.instanceId,
          userId: draft.userId,
          oldParentMutationId: draft.originalMutationId!,
          newParentMutationId: newMutationId,
          oldParentEntityId: draft.entityId,
          newParentEntityId: draft.entityId,
          parentEntityType: draft.entityType,
          nowIso: nowIso,
        );
        await (_db.delete(
          _db.outboxMutations,
        )..where((t) => t.mutationId.equals(draft.originalMutationId!))).go();
      }
    });

    return newMutationId;
  }

  /// Resolution ③: Save as New Record — generates a NEW entity UUID + NEW `mutation_id`,
  /// inserts optimistic local record + enqueues `create` outbox item, marks draft resolved,
  /// and automatically rebinds any `blocked_by_parent` children to the new parent ID.
  Future<({String newEntityId, String newMutationId})> resolveSaveAsNewRecord(
    String draftId, {
    Map<String, Object?>? editedPayload,
  }) async {
    final draft = await _requireOpenDraft(draftId);
    if (draft.errorCode == 'ACCOUNT_BALANCE_VERSION_MISMATCH') {
      throw const ConflictResolutionException('对账基线已过期，请同步完成后重新发起对账');
    }

    final payload = _mergePayload(draft.localPayloadJson, editedPayload);
    payload.remove('base_seq');
    final newEntityId = _uuid.v4();
    final newMutationId = _uuid.v4();
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await _db.transaction(() async {
      String? ledgerMemEpoch;
      String? ledgerContentEpoch;
      if (draft.ledgerId != null) {
        final ledger =
            await (_db.select(_db.localLedgers)..where(
                  (t) =>
                      t.instanceId.equals(draft.instanceId) &
                      t.userId.equals(draft.userId) &
                      t.id.equals(draft.ledgerId!),
                ))
                .getSingleOrNull();
        ledgerMemEpoch = ledger?.membershipEpoch;
        ledgerContentEpoch = ledger?.contentEpoch;
      }

      await _applyLocalPayloadOptimisticallyInTx(
        draft: draft,
        entityId: newEntityId,
        payload: payload,
        isCreate: true,
        nowIso: nowIso,
      );

      await _outbox.enqueueOrCoalesce(
        mutationId: newMutationId,
        instanceId: draft.instanceId,
        userId: draft.userId,
        scope: draft.scope,
        entityType: draft.entityType,
        operation: 'create',
        entityId: newEntityId,
        ledgerId: draft.ledgerId,
        membershipEpoch: ledgerMemEpoch,
        contentEpoch: ledgerContentEpoch,
        baseSeq: null,
        dependsOn: const [],
        payload: payload,
        timestamp: nowIso,
        allowCoalesce: false,
      );

      await (_db.update(
        _db.syncConflictDrafts,
      )..where((t) => t.draftId.equals(draftId))).write(
        SyncConflictDraftsCompanion(
          status: const Value('resolved'),
          updatedAt: Value(nowIso),
        ),
      );

      if (draft.originalMutationId != null) {
        await _rebindBlockedChildrenInTx(
          instanceId: draft.instanceId,
          userId: draft.userId,
          oldParentMutationId: draft.originalMutationId!,
          newParentMutationId: newMutationId,
          oldParentEntityId: draft.entityId,
          newParentEntityId: newEntityId,
          parentEntityType: draft.entityType,
          nowIso: nowIso,
        );
        await (_db.delete(
          _db.outboxMutations,
        )..where((t) => t.mutationId.equals(draft.originalMutationId!))).go();
      }
    });

    return (newEntityId: newEntityId, newMutationId: newMutationId);
  }

  /// Resolution ④: Discard — marks draft discarded, deletes isolated outbox item,
  /// and cascades discard to all `blocked_by_parent` children (rolling back any
  /// optimistic local creates so zero ghost records remain).
  Future<void> resolveDiscard(String draftId) async {
    final draft = await _requireOpenDraft(draftId);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _db.transaction(() async {
      await (_db.update(
        _db.syncConflictDrafts,
      )..where((t) => t.draftId.equals(draftId))).write(
        SyncConflictDraftsCompanion(
          status: const Value('discarded'),
          updatedAt: Value(nowIso),
        ),
      );
      if (draft.originalMutationId != null) {
        await _cascadeDiscardBlockedChildrenInTx(
          instanceId: draft.instanceId,
          userId: draft.userId,
          parentMutationId: draft.originalMutationId!,
        );
        await (_db.delete(
          _db.outboxMutations,
        )..where((t) => t.mutationId.equals(draft.originalMutationId!))).go();
      }
    });
  }

  /// Discards a `pending` network-failed outbox mutation (rolling back local optimistic
  /// create if applicable) and cascades discard to dependent children.
  Future<void> discardNetworkFailure(String mutationId) async {
    final item = await (_db.select(
      _db.outboxMutations,
    )..where((t) => t.mutationId.equals(mutationId))).getSingleOrNull();
    if (item == null) return;

    await _db.transaction(() async {
      await _cascadeDiscardBlockedChildrenInTx(
        instanceId: item.instanceId,
        userId: item.userId,
        parentMutationId: mutationId,
      );
      if (item.operation == 'create') {
        await _rollbackOptimisticEntityInTx(
          instanceId: item.instanceId,
          userId: item.userId,
          entityType: item.entityType,
          entityId: item.entityId,
        );
      }
      await (_db.delete(
        _db.outboxMutations,
      )..where((t) => t.mutationId.equals(mutationId))).go();
    });
  }

  Future<SyncConflictDraft> _requireOpenDraft(String draftId) async {
    final draft = await (_db.select(
      _db.syncConflictDrafts,
    )..where((t) => t.draftId.equals(draftId))).getSingleOrNull();
    if (draft == null || draft.status != 'open') {
      throw const ConflictResolutionException('待处理冲突草稿不存在或已处理');
    }
    return draft;
  }

  Map<String, Object?> _mergePayload(
    String rawJson,
    Map<String, Object?>? edits,
  ) {
    final decoded = jsonDecode(rawJson);
    final result = <String, Object?>{};
    if (decoded is Map) {
      for (final e in decoded.entries) {
        result[e.key.toString()] = e.value;
      }
    }
    if (edits != null) {
      result.addAll(edits);
    }
    return result;
  }

  Future<void> _applyLocalPayloadOptimisticallyInTx({
    required SyncConflictDraft draft,
    required String entityId,
    required Map<String, Object?> payload,
    required bool isCreate,
    required String nowIso,
  }) async {
    if (draft.entityType == 'account') {
      if (isCreate) {
        await _db
            .into(_db.localAccounts)
            .insertOnConflictUpdate(
              LocalAccountsCompanion.insert(
                id: entityId,
                instanceId: draft.instanceId,
                userId: draft.userId,
                accountGroup: (payload['account_group'] as String?) ?? 'fund',
                subType: (payload['sub_type'] as String?) ?? 'cash',
                iconKey: (payload['icon_key'] as String?) ?? 'cash',
                name: (payload['name'] as String?) ?? '未命名账户',
                note: Value(payload['note'] as String?),
                includeInNetWorth: Value(
                  (payload['include_in_net_worth'] as bool?) ?? true,
                ),
                openingBalanceCent: Value(
                  (payload['opening_balance_cent'] as num?)?.toInt() ?? 0,
                ),
                openingEffectiveDate: Value(
                  payload['opening_effective_date'] as String?,
                ),
                sort: Value((payload['sort'] as num?)?.toInt() ?? 0),
                createdAt: nowIso,
                updatedAt: nowIso,
                lastSeq: const Value('0'),
              ),
            );
      } else {
        final dueRule = payload['due_day_rule'];
        await (_db.update(_db.localAccounts)..where(
              (t) =>
                  t.instanceId.equals(draft.instanceId) &
                  t.userId.equals(draft.userId) &
                  t.id.equals(entityId),
            ))
            .write(
              LocalAccountsCompanion(
                iconKey: payload.containsKey('icon_key')
                    ? Value(payload['icon_key'] as String)
                    : const Value.absent(),
                name: payload.containsKey('name')
                    ? Value(payload['name'] as String)
                    : const Value.absent(),
                note: payload.containsKey('note')
                    ? Value(payload['note'] as String?)
                    : const Value.absent(),
                includeInNetWorth: payload.containsKey('include_in_net_worth')
                    ? Value(payload['include_in_net_worth'] as bool)
                    : const Value.absent(),
                openingBalanceCent: payload.containsKey('opening_balance_cent')
                    ? Value((payload['opening_balance_cent'] as num).toInt())
                    : const Value.absent(),
                openingEffectiveDate:
                    payload.containsKey('opening_effective_date')
                    ? Value(payload['opening_effective_date'] as String?)
                    : const Value.absent(),
                sort: payload.containsKey('sort')
                    ? Value((payload['sort'] as num).toInt())
                    : const Value.absent(),
                creditLimitCent: payload.containsKey('credit_limit_cent')
                    ? Value((payload['credit_limit_cent'] as num?)?.toInt())
                    : const Value.absent(),
                statementDay: payload.containsKey('statement_day')
                    ? Value((payload['statement_day'] as num?)?.toInt())
                    : const Value.absent(),
                dueDayRuleType: payload.containsKey('due_day_rule')
                    ? Value(
                        dueRule is Map
                            ? dueRule['rule_type'] as String?
                            : null,
                      )
                    : const Value.absent(),
                dueDayRuleValue: payload.containsKey('due_day_rule')
                    ? Value(
                        dueRule is Map
                            ? (dueRule['value'] as num?)?.toInt()
                            : null,
                      )
                    : const Value.absent(),
                statementDayInclusion:
                    payload.containsKey('statement_day_inclusion')
                    ? Value(payload['statement_day_inclusion'] as String?)
                    : const Value.absent(),
                openingBilledDebtCent: payload.containsKey(
                  'opening_billed_debt_cent',
                )
                    ? Value(
                        (payload['opening_billed_debt_cent'] as num?)?.toInt(),
                      )
                    : const Value.absent(),
                baselineStatementDate:
                    payload.containsKey('baseline_statement_date')
                    ? Value(payload['baseline_statement_date'] as String?)
                    : const Value.absent(),
                debtBaselineState:
                    payload['opening_billed_debt_cent'] != null
                    ? const Value('confirmed')
                    : const Value.absent(),
                updatedAt: Value(nowIso),
              ),
            );
      }
    } else if (draft.entityType == 'transaction') {
      if (isCreate) {
        final serverMap = draft.serverRecordJson == null
            ? const <String, dynamic>{}
            : Map<String, dynamic>.from(
                jsonDecode(draft.serverRecordJson!) as Map,
              );
        final type =
            (payload['type'] as String?) ??
            (serverMap['type'] as String?) ??
            'expense';
        final amountCent =
            (payload['amount_cent'] as num?)?.toInt() ??
            (serverMap['amount_cent'] as num?)?.toInt() ??
            1;
        final accountId =
            (payload['account_id'] as String?) ??
            (serverMap['account_id'] as String?);
        final toAccountId =
            (payload['to_account_id'] as String?) ??
            (serverMap['to_account_id'] as String?);
        final categoryId =
            (payload['category_id'] as String?) ??
            (serverMap['category_id'] as String?);
        final originalTxId =
            (payload['original_transaction_id'] as String?) ??
            (serverMap['original_transaction_id'] as String?);
        final savingPlanId =
            (payload['saving_plan_id'] as String?) ??
            (serverMap['saving_plan_id'] as String?);
        final bizDate =
            (payload['biz_date'] as String?) ??
            (serverMap['biz_date'] as String?) ??
            CashewClock.todayBizDate();
        final bizTime =
            (payload['biz_time'] as String?) ??
            (serverMap['biz_time'] as String?);
        final note = payload.containsKey('note')
            ? payload['note'] as String?
            : serverMap['note'] as String?;

        // Ensure payload has all required create fields so sync push succeeds cleanly
        payload['type'] = type;
        payload['amount_cent'] = amountCent;
        if (accountId != null) payload['account_id'] = accountId;
        if (toAccountId != null) payload['to_account_id'] = toAccountId;
        if (categoryId != null) payload['category_id'] = categoryId;
        if (originalTxId != null) {
          payload['original_transaction_id'] = originalTxId;
        }
        if (savingPlanId != null) payload['saving_plan_id'] = savingPlanId;
        payload['biz_date'] = bizDate;
        if (bizTime != null) payload['biz_time'] = bizTime;
        if (note != null) payload['note'] = note;

        await _db
            .into(_db.localTransactions)
            .insertOnConflictUpdate(
              LocalTransactionsCompanion.insert(
                id: entityId,
                instanceId: draft.instanceId,
                userId: draft.userId,
                scope: draft.scope,
                ownerUserId: draft.userId,
                ledgerId: Value(draft.ledgerId),
                type: type,
                amountCent: amountCent,
                accountId: Value(accountId),
                toAccountId: Value(toAccountId),
                categoryId: Value(categoryId),
                originalTransactionId: Value(originalTxId),
                savingPlanId: Value(savingPlanId),
                note: Value(note),
                bizDate: bizDate,
                bizTime: Value(bizTime),
                createdBy: draft.userId,
                createdAt: nowIso,
                updatedAt: nowIso,
                lastSeq: const Value('0'),
              ),
            );
      } else {
        await (_db.update(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(draft.instanceId) &
                  t.userId.equals(draft.userId) &
                  t.id.equals(entityId),
            ))
            .write(
              LocalTransactionsCompanion(
                amountCent: payload.containsKey('amount_cent')
                    ? Value((payload['amount_cent'] as num).toInt())
                    : const Value.absent(),
                accountId: payload.containsKey('account_id')
                    ? Value(payload['account_id'] as String?)
                    : const Value.absent(),
                toAccountId: payload.containsKey('to_account_id')
                    ? Value(payload['to_account_id'] as String?)
                    : const Value.absent(),
                categoryId: payload.containsKey('category_id')
                    ? Value(payload['category_id'] as String?)
                    : const Value.absent(),
                savingPlanId: payload.containsKey('saving_plan_id')
                    ? Value(payload['saving_plan_id'] as String?)
                    : const Value.absent(),
                note: payload.containsKey('note')
                    ? Value(payload['note'] as String?)
                    : const Value.absent(),
                bizDate: payload.containsKey('biz_date')
                    ? Value(payload['biz_date'] as String)
                    : const Value.absent(),
                bizTime: payload.containsKey('biz_time')
                    ? Value(payload['biz_time'] as String?)
                    : const Value.absent(),
                updatedAt: Value(nowIso),
              ),
            );
      }
    } else if (draft.entityType == 'saving_plan') {
      final serverMap = draft.serverRecordJson == null
          ? const <String, dynamic>{}
          : Map<String, dynamic>.from(
              jsonDecode(draft.serverRecordJson!) as Map,
            );
      if (isCreate) {
        final name =
            (payload['name'] as String?) ??
            (serverMap['name'] as String?) ??
            '存钱计划';
        final icon =
            (payload['icon'] as String?) ??
            (serverMap['icon'] as String?) ??
            'compass';
        final target =
            (payload['target_amount_cent'] as num?)?.toInt() ??
            (serverMap['target_amount_cent'] as num?)?.toInt() ??
            10000;
        final accountId =
            (payload['account_id'] as String?) ??
            (serverMap['account_id'] as String?);
        final startDate =
            (payload['start_date'] as String?) ??
            (serverMap['start_date'] as String?) ??
            CashewClock.todayBizDate();
        final endDate =
            (payload['end_date'] as String?) ??
            (serverMap['end_date'] as String?);
        payload['name'] = name;
        payload['icon'] = icon;
        payload['target_amount_cent'] = target;
        if (accountId != null) payload['account_id'] = accountId;
        payload['start_date'] = startDate;
        if (endDate != null) payload['end_date'] = endDate;
        await _db
            .into(_db.localSavingPlans)
            .insertOnConflictUpdate(
              LocalSavingPlansCompanion.insert(
                id: entityId,
                instanceId: draft.instanceId,
                userId: draft.userId,
                name: name,
                icon: Value(icon),
                targetAmountCent: target,
                accountId: Value(accountId),
                startDate: startDate,
                endDate: Value(endDate),
                status: Value((payload['status'] as String?) ?? 'active'),
                createdAt: nowIso,
                updatedAt: nowIso,
                lastSeq: const Value('0'),
              ),
            );
      } else {
        await (_db.update(_db.localSavingPlans)..where(
              (t) =>
                  t.instanceId.equals(draft.instanceId) &
                  t.userId.equals(draft.userId) &
                  t.id.equals(entityId),
            ))
            .write(
              LocalSavingPlansCompanion(
                name: payload.containsKey('name')
                    ? Value(payload['name'] as String)
                    : const Value.absent(),
                icon: payload.containsKey('icon')
                    ? Value(payload['icon'] as String)
                    : const Value.absent(),
                targetAmountCent: payload.containsKey('target_amount_cent')
                    ? Value((payload['target_amount_cent'] as num).toInt())
                    : const Value.absent(),
                accountId: payload.containsKey('account_id')
                    ? Value(payload['account_id'] as String?)
                    : const Value.absent(),
                startDate: payload.containsKey('start_date')
                    ? Value(payload['start_date'] as String)
                    : const Value.absent(),
                endDate: payload.containsKey('end_date')
                    ? Value(payload['end_date'] as String?)
                    : const Value.absent(),
                status: payload.containsKey('status')
                    ? Value(payload['status'] as String)
                    : const Value.absent(),
                updatedAt: Value(nowIso),
              ),
            );
      }
    } else if (draft.entityType == 'recurring_task') {
      final serverMap = draft.serverRecordJson == null
          ? const <String, dynamic>{}
          : Map<String, dynamic>.from(
              jsonDecode(draft.serverRecordJson!) as Map,
            );
      final merged = <String, dynamic>{...serverMap, ...payload};
      merged['id'] = entityId;
      merged['user_id'] = draft.userId;
      merged['updated_at'] = nowIso;
      merged['created_at'] ??= nowIso;
      merged['last_seq'] ??= '0';
      final tpl = merged['txn_template'] is Map
          ? Map<String, dynamic>.from(merged['txn_template'] as Map)
          : const <String, dynamic>{};
      final accId = tpl['account_id']?.toString();
      if (accId != null && accId.isNotEmpty) {
        await _db
            .into(_db.localRecurringTasks)
            .insertOnConflictUpdate(
              LocalRecurringTasksCompanion.insert(
                instanceId: draft.instanceId,
                userId: draft.userId,
                id: entityId,
                ledgerId: Value(
                  (merged['ledger_id'] as String?) ?? draft.ledgerId,
                ),
                categoryId: Value(tpl['category_id'] as String?),
                accountId: accId,
                toAccountId: Value(tpl['to_account_id'] as String?),
                recordJson: jsonEncode(merged),
              ),
            );
      }
    } else if (draft.entityType == 'category') {
      if (isCreate) {
        final serverMap = draft.serverRecordJson == null
            ? const <String, dynamic>{}
            : Map<String, dynamic>.from(
                jsonDecode(draft.serverRecordJson!) as Map,
              );
        final kind =
            (payload['kind'] as String?) ??
            (serverMap['kind'] as String?) ??
            'expense';
        final parentId =
            (payload['parent_id'] as String?) ??
            (serverMap['parent_id'] as String?);
        final name =
            (payload['name'] as String?) ??
            (serverMap['name'] as String?) ??
            '未命名分类';
        final icon =
            (payload['icon'] as String?) ??
            (serverMap['icon'] as String?) ??
            'tag';
        final sort =
            (payload['sort'] as num?)?.toInt() ??
            (serverMap['sort'] as num?)?.toInt() ??
            0;

        payload['kind'] = kind;
        payload['parent_id'] = parentId;
        payload['name'] = name;
        payload['icon'] = icon;
        payload['sort'] = sort;

        await _db
            .into(_db.localCategories)
            .insertOnConflictUpdate(
              LocalCategoriesCompanion.insert(
                id: entityId,
                instanceId: draft.instanceId,
                userId: draft.userId,
                ledgerId: draft.ledgerId ?? '',
                kind: kind,
                parentId: Value(parentId),
                name: name,
                icon: icon,
                sort: Value(sort),
                createdAt: nowIso,
                updatedAt: nowIso,
                lastSeq: '0',
              ),
            );
      } else {
        await (_db.update(_db.localCategories)..where(
              (t) =>
                  t.instanceId.equals(draft.instanceId) &
                  t.userId.equals(draft.userId) &
                  t.id.equals(entityId),
            ))
            .write(
              LocalCategoriesCompanion(
                name: payload.containsKey('name')
                    ? Value(payload['name'] as String)
                    : const Value.absent(),
                icon: payload.containsKey('icon')
                    ? Value(payload['icon'] as String)
                    : const Value.absent(),
                sort: payload.containsKey('sort')
                    ? Value((payload['sort'] as num).toInt())
                    : const Value.absent(),
                updatedAt: Value(nowIso),
              ),
            );
      }
    }
  }

  Future<void> _rebindBlockedChildrenInTx({
    required String instanceId,
    required String userId,
    required String oldParentMutationId,
    required String newParentMutationId,
    required String oldParentEntityId,
    required String newParentEntityId,
    required String parentEntityType,
    required String nowIso,
  }) async {
    final blocked =
        await (_db.select(_db.outboxMutations)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.status.equals('blocked_by_parent'),
            ))
            .get();

    for (final child in blocked) {
      final deps = OutboxDependencyEngine.parseDependsOn(child);
      if (!deps.contains(oldParentMutationId)) continue;

      final updatedDeps = deps
          .map((d) => d == oldParentMutationId ? newParentMutationId : d)
          .toList(growable: false);

      final decoded = jsonDecode(child.payloadJson);
      final childPayload = decoded is Map
          ? Map<String, Object?>.from(
              decoded.map((k, v) => MapEntry(k.toString(), v)),
            )
          : <String, Object?>{};

      var nextChildEntityId = child.entityId;
      if (oldParentEntityId != newParentEntityId) {
        if (child.entityType == parentEntityType &&
            child.entityId == oldParentEntityId) {
          nextChildEntityId = newParentEntityId;
        }
        if (parentEntityType == 'account') {
          if (childPayload['account_id'] == oldParentEntityId) {
            childPayload['account_id'] = newParentEntityId;
          }
          if (childPayload['to_account_id'] == oldParentEntityId) {
            childPayload['to_account_id'] = newParentEntityId;
          }
          if (child.entityType == 'recurring_task' &&
              childPayload['txn_template'] is Map) {
            final tpl = Map<String, Object?>.from(
              childPayload['txn_template'] as Map,
            );
            if (tpl['account_id'] == oldParentEntityId) {
              tpl['account_id'] = newParentEntityId;
            }
            if (tpl['to_account_id'] == oldParentEntityId) {
              tpl['to_account_id'] = newParentEntityId;
            }
            childPayload['txn_template'] = tpl;
          }
        } else if (parentEntityType == 'transaction') {
          if (childPayload['original_transaction_id'] == oldParentEntityId) {
            childPayload['original_transaction_id'] = newParentEntityId;
          }
        } else if (parentEntityType == 'category') {
          if (childPayload['category_id'] == oldParentEntityId) {
            childPayload['category_id'] = newParentEntityId;
          }
          if (childPayload['parent_id'] == oldParentEntityId) {
            childPayload['parent_id'] = newParentEntityId;
          }
        } else if (parentEntityType == 'saving_plan') {
          if (childPayload['saving_plan_id'] == oldParentEntityId) {
            childPayload['saving_plan_id'] = newParentEntityId;
          }
        }

        // Rebind or restore optimistic local child row if present/rolled back
        if (child.entityType == 'transaction') {
          final existingChildRow =
              await (_db.select(_db.localTransactions)..where(
                    (t) =>
                        t.instanceId.equals(instanceId) &
                        t.userId.equals(userId) &
                        t.id.equals(nextChildEntityId),
                  ))
                  .getSingleOrNull();
          if (existingChildRow != null) {
            await (_db.update(_db.localTransactions)..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.id.equals(nextChildEntityId),
                ))
                .write(
                  LocalTransactionsCompanion(
                    accountId:
                        parentEntityType == 'account' &&
                            childPayload['account_id'] == newParentEntityId
                        ? Value(newParentEntityId)
                        : const Value.absent(),
                    toAccountId:
                        parentEntityType == 'account' &&
                            childPayload['to_account_id'] == newParentEntityId
                        ? Value(newParentEntityId)
                        : const Value.absent(),
                    originalTransactionId:
                        parentEntityType == 'transaction' &&
                            childPayload['original_transaction_id'] ==
                                newParentEntityId
                        ? Value(newParentEntityId)
                        : const Value.absent(),
                    categoryId:
                        parentEntityType == 'category' &&
                            childPayload['category_id'] == newParentEntityId
                        ? Value(newParentEntityId)
                        : const Value.absent(),
                    savingPlanId:
                        parentEntityType == 'saving_plan' &&
                            childPayload['saving_plan_id'] == newParentEntityId
                        ? Value(newParentEntityId)
                        : const Value.absent(),
                    updatedAt: Value(nowIso),
                  ),
                );
          } else if (child.operation == 'create') {
            await _db
                .into(_db.localTransactions)
                .insertOnConflictUpdate(
                  LocalTransactionsCompanion.insert(
                    id: nextChildEntityId,
                    instanceId: instanceId,
                    userId: userId,
                    scope: child.scope,
                    ownerUserId: userId,
                    ledgerId: Value(child.ledgerId),
                    type: (childPayload['type'] as String?) ?? 'expense',
                    amountCent:
                        (childPayload['amount_cent'] as num?)?.toInt() ?? 1,
                    accountId: Value(childPayload['account_id'] as String?),
                    toAccountId: Value(
                      childPayload['to_account_id'] as String?,
                    ),
                    categoryId: Value(childPayload['category_id'] as String?),
                    originalTransactionId: Value(
                      childPayload['original_transaction_id'] as String?,
                    ),
                    savingPlanId: Value(
                      childPayload['saving_plan_id'] as String?,
                    ),
                    note: Value(childPayload['note'] as String?),
                    bizDate:
                        (childPayload['biz_date'] as String?) ??
                        CashewClock.todayBizDate(),
                    bizTime: Value(childPayload['biz_time'] as String?),
                    createdBy: userId,
                    createdAt: nowIso,
                    updatedAt: nowIso,
                    lastSeq: const Value('0'),
                  ),
                );
          }
        } else if (child.entityType == 'category' &&
            parentEntityType == 'category') {
          final existingCatRow =
              await (_db.select(_db.localCategories)..where(
                    (t) =>
                        t.instanceId.equals(instanceId) &
                        t.userId.equals(userId) &
                        t.id.equals(nextChildEntityId),
                  ))
                  .getSingleOrNull();
          if (existingCatRow != null) {
            await (_db.update(_db.localCategories)..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.id.equals(nextChildEntityId),
                ))
                .write(
                  LocalCategoriesCompanion(
                    parentId: Value(childPayload['parent_id'] as String?),
                    updatedAt: Value(nowIso),
                  ),
                );
          } else if (child.operation == 'create') {
            await _db
                .into(_db.localCategories)
                .insertOnConflictUpdate(
                  LocalCategoriesCompanion.insert(
                    id: nextChildEntityId,
                    instanceId: instanceId,
                    userId: userId,
                    ledgerId: child.ledgerId ?? '',
                    kind: (childPayload['kind'] as String?) ?? 'expense',
                    parentId: Value(childPayload['parent_id'] as String?),
                    name: (childPayload['name'] as String?) ?? '未命名分类',
                    icon: (childPayload['icon'] as String?) ?? 'tag',
                    sort: Value((childPayload['sort'] as num?)?.toInt() ?? 0),
                    createdAt: nowIso,
                    updatedAt: nowIso,
                    lastSeq: '0',
                  ),
                );
          }
        }
      }

      final canonicalJson = CanonicalJsonHasher.canonicalize(childPayload);
      final hash = CanonicalJsonHasher.sha256Hex(childPayload);

      await (_db.update(
        _db.outboxMutations,
      )..where((t) => t.mutationId.equals(child.mutationId))).write(
        OutboxMutationsCompanion(
          entityId: Value(nextChildEntityId),
          dependsOnJson: Value(jsonEncode(updatedDeps)),
          payloadJson: Value(canonicalJson),
          payloadHash: Value(hash),
          status: const Value('pending'),
          updatedAt: Value(nowIso),
        ),
      );
    }
  }

  Future<void> _cascadeDiscardBlockedChildrenInTx({
    required String instanceId,
    required String userId,
    required String parentMutationId,
  }) async {
    final all =
        await (_db.select(_db.outboxMutations)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.status.isIn(OutboxDependencyEngine.activeStatuses),
            ))
            .get();

    final toDiscardIds = <String>{};
    final queue = <String>[parentMutationId];
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final m in all) {
        if (toDiscardIds.contains(m.mutationId)) continue;
        final deps = OutboxDependencyEngine.parseDependsOn(m);
        if (deps.contains(current)) {
          toDiscardIds.add(m.mutationId);
          queue.add(m.mutationId);
        }
      }
    }

    // Roll back optimistic local creates in reverse order (transactions before accounts)
    final discardRows = all
        .where((m) => toDiscardIds.contains(m.mutationId))
        .toList();
    for (final m in discardRows.where((r) => r.entityType == 'transaction')) {
      if (m.operation == 'create') {
        await _rollbackOptimisticEntityInTx(
          instanceId: instanceId,
          userId: userId,
          entityType: m.entityType,
          entityId: m.entityId,
        );
      }
    }
    for (final m in discardRows.where((r) => r.entityType != 'transaction')) {
      if (m.operation == 'create') {
        await _rollbackOptimisticEntityInTx(
          instanceId: instanceId,
          userId: userId,
          entityType: m.entityType,
          entityId: m.entityId,
        );
      }
    }
    if (toDiscardIds.isNotEmpty) {
      await (_db.delete(
        _db.outboxMutations,
      )..where((t) => t.mutationId.isIn(toDiscardIds))).go();
    }
  }

  Future<void> _rollbackOptimisticEntityInTx({
    required String instanceId,
    required String userId,
    required String entityType,
    required String entityId,
  }) async {
    if (entityType == 'transaction') {
      await (_db.delete(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .go();
    } else if (entityType == 'account_valuation') {
      await (_db.delete(_db.localAccountValuations)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .go();
    } else if (entityType == 'account') {
      // Remove any optimistic transactions still pointing to this unpushed account
      await (_db.delete(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                (t.accountId.equals(entityId) | t.toAccountId.equals(entityId)),
          ))
          .go();
      await (_db.delete(_db.localAccountValuations)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.accountId.equals(entityId),
          ))
          .go();
      await (_db.delete(_db.localAccounts)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .go();
    } else if (entityType == 'category') {
      // Remove optimistic child categories first (self-FK), then transactions
      // referencing this rejected category, then the category itself.
      await (_db.delete(_db.localCategories)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.parentId.equals(entityId),
          ))
          .go();
      await (_db.delete(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.categoryId.equals(entityId),
          ))
          .go();
      await (_db.delete(_db.localCategories)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .go();
    }
  }
}
