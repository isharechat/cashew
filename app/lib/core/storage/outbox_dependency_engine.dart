import 'dart:convert';

import 'package:drift/drift.dart';

import 'canonical_json_hasher.dart';
import 'cashew_database.dart';

/// Entity-dependency Outbox helper enforcing docs/contracts/sync-state-machine.md §2:
/// - Explicit `depends_on` DAG edges (same-entity + cross-entity strong dependencies).
/// - Canonical payload SHA-256 hashing.
/// - Pre-push same-record edit coalescing for `pending` mutations (never mutating `in_flight`).
/// - Topological ready-queue selection (only items whose `depends_on` are all satisfied).
class OutboxDependencyEngine {
  OutboxDependencyEngine(this._db);

  static const Set<String> activeStatuses = {
    'pending',
    'in_flight',
    'blocked_by_parent',
  };

  final CashewDatabase _db;

  /// Lists all active (`pending` | `in_flight` | `blocked_by_parent`) outbox mutations
  /// for `(instanceId, userId)` ordered by creation time.
  Future<List<OutboxMutation>> listActiveMutations(
    String instanceId,
    String userId,
  ) {
    return (_db.select(_db.outboxMutations)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.status.isIn(activeStatuses),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.mutationId),
          ]))
        .get();
  }

  /// Parses the `depends_on` list of a mutation row.
  static List<String> parseDependsOn(OutboxMutation mutation) {
    final decoded = jsonDecode(mutation.dependsOnJson);
    if (decoded is! List) return const [];
    return decoded.map((e) => e.toString()).toList(growable: false);
  }

  /// Returns `pending` mutations whose `depends_on` prerequisites are all satisfied
  /// (i.e. not present in `pending`, `in_flight`, or `blocked_by_parent`).
  Future<List<OutboxMutation>> listReadyToPush(
    String instanceId,
    String userId, {
    int limit = 100,
  }) async {
    final active = await listActiveMutations(instanceId, userId);
    final activeIds = active.map((m) => m.mutationId).toSet();
    final ready = <OutboxMutation>[];
    for (final m in active) {
      if (m.status != 'pending') continue;
      final deps = parseDependsOn(m);
      final allSatisfied = deps.every((d) => !activeIds.contains(d));
      if (allSatisfied) {
        ready.add(m);
        if (ready.length >= limit) break;
      }
    }
    return ready;
  }

  /// Computes a full topological push order of all currently active `pending` mutations
  /// (useful for deterministic verification and batch scheduling).
  Future<List<OutboxMutation>> computeTopologicalOrder(
    String instanceId,
    String userId,
  ) async {
    final active = await listActiveMutations(instanceId, userId);
    final remaining = <String, OutboxMutation>{
      for (final m in active) m.mutationId: m,
    };
    final result = <OutboxMutation>[];

    while (remaining.isNotEmpty) {
      OutboxMutation? next;
      for (final m in active) {
        if (!remaining.containsKey(m.mutationId)) continue;
        final deps = parseDependsOn(m);
        if (deps.every((d) => !remaining.containsKey(d))) {
          next = m;
          break;
        }
      }
      if (next == null) {
        throw StateError('Cycle detected in outbox depends_on DAG');
      }
      result.add(next);
      remaining.remove(next.mutationId);
    }
    return result;
  }

  /// Finds all active mutation IDs targeting any of [entityIds] (matching `entityType` when provided).
  Future<List<String>> findActiveMutationIdsForEntities({
    required String instanceId,
    required String userId,
    required Iterable<String> entityIds,
    String? entityType,
  }) async {
    final idSet = entityIds.where((id) => id.isNotEmpty).toSet();
    if (idSet.isEmpty) return const [];
    final rows =
        await (_db.select(_db.outboxMutations)
              ..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.entityId.isIn(idSet) &
                    (entityType == null
                        ? const Constant(true)
                        : t.entityType.equals(entityType)) &
                    t.status.isIn(activeStatuses),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    return rows.map((m) => m.mutationId).toList(growable: false);
  }

  /// Finds all active `transaction` mutation IDs whose payload references [accountId]
  /// (as `account_id` or `to_account_id`). Used when archiving/deleting an account so
  /// `archive(A)` strictly depends on prior offline `create_tx(A)` mutations.
  Future<List<String>> findActiveTransactionMutationsReferencingAccount({
    required String instanceId,
    required String userId,
    required String accountId,
  }) async {
    final txMutations =
        await (_db.select(_db.outboxMutations)
              ..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.entityType.equals('transaction') &
                    t.status.isIn(activeStatuses),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();

    final result = <String>[];
    for (final m in txMutations) {
      final payload = jsonDecode(m.payloadJson);
      if (payload is Map<String, dynamic>) {
        if (payload['account_id'] == accountId ||
            payload['to_account_id'] == accountId) {
          result.add(m.mutationId);
        }
      }
    }
    return result;
  }

  /// Finds all active `recurring_task` mutation IDs whose `txn_template` references [accountId].
  Future<List<String>> findActiveRecurringTaskMutationsReferencingAccount({
    required String instanceId,
    required String userId,
    required String accountId,
  }) async {
    final taskMutations =
        await (_db.select(_db.outboxMutations)
              ..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.entityType.equals('recurring_task') &
                    t.status.isIn(activeStatuses),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();

    final result = <String>[];
    for (final m in taskMutations) {
      final payload = jsonDecode(m.payloadJson);
      if (payload is Map<String, dynamic>) {
        final tpl = payload['txn_template'];
        if (tpl is Map) {
          if (tpl['account_id'] == accountId ||
              tpl['to_account_id'] == accountId) {
            result.add(m.mutationId);
          }
        }
      }
    }
    return result;
  }

  Future<bool> _wouldCreateCycle({
    required String instanceId,
    required String userId,
    required String targetMutationId,
    required Set<String> candidateDeps,
  }) async {
    if (candidateDeps.isEmpty) return false;
    final active = await listActiveMutations(instanceId, userId);
    final depsById = <String, List<String>>{
      for (final m in active) m.mutationId: parseDependsOn(m),
    };
    final visited = <String>{};
    final queue = <String>[...candidateDeps];
    while (queue.isNotEmpty) {
      final cur = queue.removeLast();
      if (cur == targetMutationId) return true;
      if (!visited.add(cur)) continue;
      final next = depsById[cur];
      if (next != null) {
        queue.addAll(next);
      }
    }
    return false;
  }

  /// Enqueues an outbox mutation inside the caller's active drift transaction,
  /// applying pre-push same-record edit coalescing when [allowCoalesce] is true
  /// and an eligible `pending` mutation for `(entityType, entityId)` already exists.
  ///
  /// Returns the effective `mutationId` (existing ID if coalesced, or [mutationId] if inserted).
  Future<String> enqueueOrCoalesce({
    required String mutationId,
    required String instanceId,
    required String userId,
    required String scope,
    required String entityType,
    required String operation,
    required String entityId,
    String? ledgerId,
    String? membershipEpoch,
    String? contentEpoch,
    String? baseSeq,
    required List<String> dependsOn,
    required Map<String, Object?> payload,
    required String timestamp,
    bool allowCoalesce = true,
  }) async {
    final dedupDeps = <String>{...dependsOn}..remove(mutationId);

    // Pre-push same-record edit coalescing (sync-state-machine.md §2):
    // Only coalesce `update` into an existing `pending` (`create` or `update`) for the same entity.
    // Never overwrite `in_flight` items or coalesce `archive`/`delete`.
    if (allowCoalesce && operation == 'update') {
      final existingPending =
          await (_db.select(_db.outboxMutations)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.entityType.equals(entityType) &
                      t.entityId.equals(entityId) &
                      t.status.equals('pending') &
                      t.operation.isIn(const ['create', 'update']),
                )
                ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
                ..limit(1))
              .getSingleOrNull();

      if (existingPending != null) {
        final candidateNewDeps = <String>{...dedupDeps}
          ..remove(existingPending.mutationId);
        final createsCycle = await _wouldCreateCycle(
          instanceId: instanceId,
          userId: userId,
          targetMutationId: existingPending.mutationId,
          candidateDeps: candidateNewDeps,
        );
        if (!createsCycle) {
          final mergedPayload = <String, Object?>{};
          final prevMap = jsonDecode(existingPending.payloadJson);
          if (prevMap is Map) {
            for (final entry in prevMap.entries) {
              mergedPayload[entry.key.toString()] = entry.value;
            }
          }
          mergedPayload.addAll(payload);
          // Preserve `create` semantics (no base_seq needed for a coalesced create).
          if (existingPending.operation == 'create') {
            mergedPayload.remove('base_seq');
            mergedPayload.remove('initialization_only');
            mergedPayload.remove('expected_account_balance_version');
          } else if (prevMap is Map &&
              prevMap.containsKey('expected_account_balance_version')) {
            // The local balance version bumps on every edit; keep the first synced baseline.
            mergedPayload['expected_account_balance_version'] =
                prevMap['expected_account_balance_version'];
          }

          final mergedDeps = <String>{
            ...parseDependsOn(existingPending),
            ...candidateNewDeps,
          }..remove(existingPending.mutationId);

          final canonicalJson = CanonicalJsonHasher.canonicalize(mergedPayload);
          final hash = CanonicalJsonHasher.sha256Hex(mergedPayload);
          final updateLedgerFields =
              ledgerId != null || payload.containsKey('ledger_id');

          await (_db.update(_db.outboxMutations)
                ..where((t) => t.mutationId.equals(existingPending.mutationId)))
              .write(
                OutboxMutationsCompanion(
                  ledgerId: updateLedgerFields
                      ? Value(ledgerId)
                      : const Value.absent(),
                  dependsOnJson: Value(jsonEncode(mergedDeps.toList())),
                  payloadJson: Value(canonicalJson),
                  payloadHash: Value(hash),
                  membershipEpoch: updateLedgerFields
                      ? Value(membershipEpoch)
                      : Value(
                          membershipEpoch ?? existingPending.membershipEpoch,
                        ),
                  contentEpoch: updateLedgerFields
                      ? Value(contentEpoch)
                      : Value(contentEpoch ?? existingPending.contentEpoch),
                  updatedAt: Value(timestamp),
                ),
              );
          return existingPending.mutationId;
        }
        // Coalescing would introduce a DAG cycle: fall through and enqueue as
        // a sequential update strictly depending on existingPending.
        dedupDeps.add(existingPending.mutationId);
      }
    }

    final canonicalJson = CanonicalJsonHasher.canonicalize(payload);
    final hash = CanonicalJsonHasher.sha256Hex(payload);

    await _db
        .into(_db.outboxMutations)
        .insert(
          OutboxMutationsCompanion.insert(
            mutationId: mutationId,
            instanceId: instanceId,
            userId: userId,
            scope: scope,
            entityType: entityType,
            operation: operation,
            entityId: entityId,
            ledgerId: Value(ledgerId),
            dependsOnJson: Value(jsonEncode(dedupDeps.toList())),
            payloadJson: canonicalJson,
            payloadHash: Value(hash),
            membershipEpoch: Value(membershipEpoch),
            contentEpoch: Value(contentEpoch),
            baseSeq: Value(baseSeq),
            createdAt: timestamp,
            updatedAt: timestamp,
          ),
        );
    return mutationId;
  }
}
