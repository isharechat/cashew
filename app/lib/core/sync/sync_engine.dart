import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../contracts/contracts.dart';
import '../network/network.dart';
import '../storage/cashew_database.dart';
import '../storage/outbox_dependency_engine.dart';
import '../storage/session_storage_repository.dart';
import '../storage/token_secure_store.dart';
import 'auth_token_coordinator.dart';

class _LocalWriteDuringPull implements Exception {
  const _LocalWriteDuringPull();
}

enum SyncPhase {
  idle,
  handshaking,
  pushing,
  openingRound,
  pullingSnapshot,
  committingAtomic,
  authRequired,
  error,
}

class SyncResult {
  const SyncResult({
    required this.succeeded,
    required this.phase,
    this.pushedCount = 0,
    this.pulledUserItems = 0,
    this.pulledLedgerItems = 0,
    this.isolatedCount = 0,
    this.syncRoundId,
    this.errorMessage,
    this.errorCode,
    this.compatibilityIssue,
  });

  final bool succeeded;
  final SyncPhase phase;
  final int pushedCount;
  final int pulledUserItems;
  final int pulledLedgerItems;
  final int isolatedCount;
  final String? syncRoundId;
  final String? errorMessage;
  final CashewErrorCode? errorCode;
  final ServerCompatibilityIssue? compatibilityIssue;
}

typedef PagePulledTestHook = Future<void> Function(String scope, int pageIndex);
typedef BeforeAtomicCommitTestHook = Future<void> Function();

/// Local-first dual-domain sync engine implementing docs/design.md §6.2–§6.3
/// and docs/contracts/sync-state-machine.md:
///
/// 1. Unified Handshake (`POST /api/v1/sync/handshake`) + 401 refresh retry
/// 2. Entity-dependency ordered Push (`POST /api/v1/sync/push`, <= 100/batch):
///    - Resets leftover `in_flight` rows from crashes to `pending` (same `mutation_id` idempotency)
///    - Backfills `assigned_seq` into local entity + dependent `base_seq`
///    - NEVER advances pull cursors from push receipts
/// 3. Consistent View Round (`POST /api/v1/sync/rounds`) + Bounded Snapshot Pagination
///    (`pull/user` & `pull/ledger`, <= 500/page) into in-memory staging ONLY
///    - Discards staging & restarts round on `410 SNAPSHOT_EXPIRED` / `409` / `403`
///    - Supports up to 3 cross-snapshot catchup rounds
/// 4. Single drift SQLite transaction cross-domain atomic commit (ZERO Outbox writes)
class SyncEngine {
  SyncEngine({
    required CashewDatabase database,
    required CashewApiClient apiClient,
    TokenSecureStore? tokenStore,
    SessionStorageRepository? sessionRepository,
    AuthTokenCoordinator? tokenCoordinator,
    this.pageSize = 500,
    this.maxRoundRestarts = 3,
    this.onPagePulledForTest,
    this.onBeforeAtomicCommitForTest,
    Uuid? uuid,
  }) : _db = database,
       _api = apiClient,
       _sessionRepo =
           sessionRepository ??
           SessionStorageRepository(database, tokenStore: tokenStore),
       _outbox = OutboxDependencyEngine(database),
       _uuid = uuid ?? const Uuid() {
    _tokenCoordinator =
        tokenCoordinator ??
        AuthTokenCoordinator(
          apiClient: apiClient,
          sessionRepository: _sessionRepo,
        );
  }

  final CashewDatabase _db;
  final CashewApiClient _api;
  final SessionStorageRepository _sessionRepo;
  late final AuthTokenCoordinator _tokenCoordinator;
  final OutboxDependencyEngine _outbox;
  final Uuid _uuid;
  final int pageSize;
  final int maxRoundRestarts;
  final PagePulledTestHook? onPagePulledForTest;
  final BeforeAtomicCommitTestHook? onBeforeAtomicCommitForTest;

  SyncPhase _phase = SyncPhase.idle;
  SyncPhase get phase => _phase;

  Future<SyncResult> syncNow() async {
    final initialSession = await _sessionRepo.getActiveSession();
    if (initialSession == null) {
      return const SyncResult(
        succeeded: false,
        phase: SyncPhase.authRequired,
        errorMessage: '未登录，无法同步',
      );
    }
    var session = initialSession;

    final instanceId = session.instanceId;
    final userId = session.userId;

    // Recover any `in_flight` outbox rows left from a previous crash/lost-receipt
    // keeping their EXACT SAME mutation_id for idempotent replay!
    await (_db.update(_db.outboxMutations)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.status.equals('in_flight'),
        ))
        .write(const OutboxMutationsCompanion(status: Value('pending')));

    // 1. Handshake (with single 401 refresh attempt)
    _phase = SyncPhase.handshaking;
    final knownLedgers = await _sessionRepo.listLedgersForSession(
      instanceId,
      userId,
    );
    SyncHandshakeResponse handshake;
    try {
      handshake = await _handshakeWithRefresh(
        session: session,
        knownLedgerIds: knownLedgers.map((l) => l.id).toList(growable: false),
      );
      session = (await _sessionRepo.getActiveSession()) ?? session;
    } on CashewApiException catch (e) {
      final code = e.errorResponse?.errorCode;
      if (e.statusCode == 401 ||
          code == CashewErrorCode.authEpochMismatch ||
          code == CashewErrorCode.authRefreshRevoked) {
        // Safely isolate unsent drafts so re-login preserves them for user review (§6.6)
        await _isolateActiveOutboxToConflictDrafts(
          instanceId: instanceId,
          userId: userId,
          category: 'auth_or_epoch',
          errorCode: code?.wireValue ?? 'AUTH_EPOCH_MISMATCH',
          errorMessage: e.message,
        );
        _phase = SyncPhase.authRequired;
        return SyncResult(
          succeeded: false,
          phase: SyncPhase.authRequired,
          errorMessage: e.message,
          errorCode: code,
        );
      }
      _phase = SyncPhase.error;
      return SyncResult(
        succeeded: false,
        phase: SyncPhase.error,
        errorMessage: e.message,
        errorCode: code,
        compatibilityIssue: e.compatibilityIssue,
      );
    }

    if (handshake.instanceId != instanceId) {
      _phase = SyncPhase.error;
      return const SyncResult(
        succeeded: false,
        phase: SyncPhase.error,
        errorMessage: '服务端实例标识不一致，已中止同步',
        errorCode: CashewErrorCode.instanceIdMismatch,
      );
    }

    final activeSyncEpoch = handshake.syncEpoch;
    var pushedCount = 0;
    var isolatedCount = 0;
    var stagedConflictRecords = <_StagedConflictServerRecord>[];
    var needsRecoveryPull = false;

    if (handshake.syncEpochChanged) {
      // Stop push, isolate all old-epoch outbox items into sync_conflict_drafts (§6.6)
      isolatedCount = await _isolateActiveOutboxToConflictDrafts(
        instanceId: instanceId,
        userId: userId,
        category: 'auth_or_epoch',
        errorCode: 'SYNC_EPOCH_MISMATCH',
        errorMessage: '服务端同步代次已变更，已隔离旧代次草稿待重建快照后复核',
      );
    } else {
      isolatedCount += await _isolateLostAccess(session, handshake);

      // 2. Entity-dependency ordered Push (with unified 401 refresh + error handling)
      _phase = SyncPhase.pushing;
      try {
        final pushStats = await _pushAllReadyBatches(
          session: session,
          syncEpoch: activeSyncEpoch,
        );
        session = (await _sessionRepo.getActiveSession()) ?? session;
        pushedCount = pushStats.pushedCount;
        isolatedCount += pushStats.isolatedCount;
        stagedConflictRecords = pushStats.stagedConflictRecords;
        needsRecoveryPull = pushStats.needsRecoveryPull;
      } on CashewApiException catch (e) {
        final code = e.errorResponse?.errorCode;
        if (_isAuthFailure(e, code)) {
          await _isolateActiveOutboxToConflictDrafts(
            instanceId: instanceId,
            userId: userId,
            category: 'auth_or_epoch',
            errorCode: code?.wireValue ?? 'AUTH_EPOCH_MISMATCH',
            errorMessage: e.message,
          );
          _phase = SyncPhase.authRequired;
          return SyncResult(
            succeeded: false,
            phase: SyncPhase.authRequired,
            pushedCount: pushedCount,
            isolatedCount: isolatedCount,
            errorMessage: e.message,
            errorCode: code,
          );
        }
        _phase = SyncPhase.error;
        rethrow;
      }
    }

    // 3 & 4. Open consistent sync_round_id + Bounded Snapshot Pagination + Catchup
    var forceFullRebuild = handshake.syncEpochChanged || needsRecoveryPull;
    var currentHandshake = handshake;
    var maxAttempts = maxRoundRestarts;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        _phase = SyncPhase.openingRound;
        final manifestPreview = {
          for (final entry in currentHandshake.ledgers) entry.ledgerId: entry,
        };
        final rejoinedPreview = {
          for (final l in knownLedgers)
            if (manifestPreview.containsKey(l.id) &&
                manifestPreview[l.id]!.membershipEpoch != l.membershipEpoch)
              l.id,
        };
        final reloadPersonalPreview =
            currentHandshake.revokedLedgerIds.isNotEmpty ||
            rejoinedPreview.isNotEmpty;
        final userSinceSeqHint = forceFullRebuild || reloadPersonalPreview
            ? '0'
            : await _readCursorLastSeq(
                instanceId: instanceId,
                userId: userId,
                scopeKey: 'user',
                syncEpoch: activeSyncEpoch,
                membershipEpoch: '0',
              );
        final ledgerSinceSeqHints = <String, String>{};
        for (final entry in currentHandshake.ledgers) {
          if (forceFullRebuild) {
            ledgerSinceSeqHints[entry.ledgerId] = '0';
          } else {
            final cur = await _readCursorRow(
              instanceId: instanceId,
              userId: userId,
              scopeKey: entry.ledgerId,
              syncEpoch: activeSyncEpoch,
              membershipEpoch: entry.membershipEpoch,
            );
            ledgerSinceSeqHints[entry.ledgerId] =
                (cur == null || cur.contentEpoch != entry.contentEpoch)
                ? '0'
                : cur.lastSeq;
          }
        }

        final round = await _tokenCoordinator.runAuthenticated(
          session,
          (curSession) => _api.openSyncRound(
            curSession.serverUrl,
            curSession.accessToken,
            instanceId: instanceId,
            syncEpoch: activeSyncEpoch,
            ledgerIds: currentHandshake.ledgers
                .map((l) => l.ledgerId)
                .toList(growable: false),
            userSinceSeq: userSinceSeqHint,
            ledgerSinceSeqs: ledgerSinceSeqHints,
          ),
        );
        session = (await _sessionRepo.getActiveSession()) ?? session;

        // Revocation between handshake and round creation can otherwise apply archives
        // while the original ledger copy is still counted.
        final manifest = {
          for (final entry in currentHandshake.ledgers) entry.ledgerId: entry,
        };
        if (round.instanceId != instanceId ||
            round.syncEpoch != activeSyncEpoch ||
            manifest.length != round.ledgers.length ||
            round.ledgers.any(
              (v) =>
                  manifest[v.ledgerId]?.membershipEpoch != v.membershipEpoch ||
                  manifest[v.ledgerId]?.contentEpoch != v.contentEpoch,
            )) {
          if (attempt == maxAttempts) break;
          currentHandshake = await _handshakeWithRefresh(
            session: session,
            knownLedgerIds: knownLedgers.map((l) => l.id).toList(),
          );
          session = (await _sessionRepo.getActiveSession()) ?? session;
          if (currentHandshake.syncEpoch != activeSyncEpoch ||
              currentHandshake.instanceId != instanceId) {
            break;
          }
          isolatedCount += await _isolateLostAccess(session, currentHandshake);
          continue;
        }
        final rejoined = {
          for (final l in knownLedgers)
            if (manifest.containsKey(l.id) &&
                manifest[l.id]!.membershipEpoch != l.membershipEpoch)
              l.id,
        };
        final resetIds = {...currentHandshake.revokedLedgerIds, ...rejoined};
        stagedConflictRecords.removeWhere(
          (c) => resetIds.contains(c.recordJson['ledger_id']),
        );
        _phase = SyncPhase.pullingSnapshot;
        final staged = await _pullWholeRoundIntoStaging(
          session: session,
          syncEpoch: activeSyncEpoch,
          round: round,
          reloadPersonal: resetIds.isNotEmpty,
          forceFullRebuild: forceFullRebuild,
        );
        session = (await _sessionRepo.getActiveSession()) ?? session;

        // Check cross-snapshot dependency closure (including staged conflict server_records)
        final missingDeps = await _hasUnresolvedCrossDomainDeps(
          instanceId: instanceId,
          userId: userId,
          staged: staged,
          stagedConflictRecords: stagedConflictRecords,
        );
        if (missingDeps) {
          final hasNewerServerData =
              BigInt.parse(staged.userLatestSeq) >
                  BigInt.parse(round.userHighWatermark) ||
              staged.ledgerLatestSeqs.entries.any((e) {
                final vec = round.ledgers.firstWhere(
                  (v) => v.ledgerId == e.key,
                );
                return BigInt.parse(e.value) > BigInt.parse(vec.highWatermark);
              });
          if (attempt < maxAttempts && hasNewerServerData) {
            continue;
          }
          if (!forceFullRebuild) {
            forceFullRebuild = true;
            if (attempt == maxAttempts) {
              maxAttempts++;
            }
            continue;
          }
        }

        // 5. Single drift SQLite transaction cross-domain atomic commit
        _phase = SyncPhase.committingAtomic;
        await _commitStagedRoundAtomically(
          session: session,
          handshake: currentHandshake,
          resetIds: resetIds,
          round: round,
          staged: staged,
          stagedConflictRecords: stagedConflictRecords,
          forceFullRebuild: forceFullRebuild,
        );

        _phase = SyncPhase.idle;
        return SyncResult(
          succeeded: true,
          phase: SyncPhase.idle,
          pushedCount: pushedCount,
          pulledUserItems: staged.userItems.length,
          pulledLedgerItems: staged.totalLedgerItemCount,
          isolatedCount: isolatedCount,
          syncRoundId: round.syncRoundId,
        );
      } on _LocalWriteDuringPull {
        _phase = SyncPhase.error;
        return SyncResult(
          succeeded: false,
          phase: _phase,
          pushedCount: pushedCount,
          isolatedCount: isolatedCount,
          errorMessage: '有新的本地更改，等待下一轮同步',
        );
      } on CashewApiException catch (e) {
        final code = e.errorResponse?.errorCode;
        if (_isAuthFailure(e, code)) {
          await _isolateActiveOutboxToConflictDrafts(
            instanceId: instanceId,
            userId: userId,
            category: 'auth_or_epoch',
            errorCode: code?.wireValue ?? 'AUTH_EPOCH_MISMATCH',
            errorMessage: e.message,
          );
          _phase = SyncPhase.authRequired;
          return SyncResult(
            succeeded: false,
            phase: SyncPhase.authRequired,
            pushedCount: pushedCount,
            isolatedCount: isolatedCount,
            errorMessage: e.message,
            errorCode: code,
          );
        }
        final shouldRestartRound =
            e.statusCode == 410 ||
            e.statusCode == 403 ||
            code == CashewErrorCode.snapshotExpired ||
            code == CashewErrorCode.syncRoundInconsistent ||
            code == CashewErrorCode.contentEpochMismatch ||
            code == CashewErrorCode.membershipEpochMismatch;
        if (shouldRestartRound && attempt < maxAttempts) {
          // Discard staging completely & re-handshake before opening a new round
          currentHandshake = await _handshakeWithRefresh(
            session: session,
            knownLedgerIds: knownLedgers
                .map((l) => l.id)
                .toList(growable: false),
          );
          session = (await _sessionRepo.getActiveSession()) ?? session;
          if (currentHandshake.syncEpoch != activeSyncEpoch ||
              currentHandshake.instanceId != instanceId) {
            return const SyncResult(
              succeeded: false,
              phase: SyncPhase.error,
              errorMessage: '服务端同步代次或实例已变更，请重新同步',
            );
          }
          isolatedCount += await _isolateLostAccess(session, currentHandshake);
          continue;
        }
        _phase = SyncPhase.error;
        return SyncResult(
          succeeded: false,
          phase: SyncPhase.error,
          pushedCount: pushedCount,
          isolatedCount: isolatedCount,
          errorMessage: e.message,
          errorCode: code,
        );
      }
    }

    _phase = SyncPhase.error;
    return const SyncResult(
      succeeded: false,
      phase: SyncPhase.error,
      errorMessage: '同步轮次重试超限，请稍后重试',
    );
  }

  static bool _isAuthFailure(CashewApiException e, CashewErrorCode? code) {
    return e.statusCode == 401 ||
        code == CashewErrorCode.authEpochMismatch ||
        code == CashewErrorCode.authRefreshRevoked;
  }

  Future<SyncHandshakeResponse> _handshakeWithRefresh({
    required ServerSession session,
    required List<String> knownLedgerIds,
  }) {
    final req = SyncHandshakeRequest(
      instanceId: session.instanceId,
      clientProtocolVersion: _api.clientProtocolVersion,
      clientVersion: _api.clientVersion,
      clientSyncEpoch: session.syncEpoch,
      knownLedgerIds: knownLedgerIds,
    );
    return _tokenCoordinator.runAuthenticated(
      session,
      (curSession) =>
          _api.syncHandshake(curSession.serverUrl, curSession.accessToken, req),
    );
  }

  Future<_PushStats> _pushAllReadyBatches({
    required ServerSession session,
    required String syncEpoch,
  }) async {
    var pushedCount = 0;
    var isolatedCount = 0;
    var needsRecoveryPull = false;
    final stagedConflictRecords = <_StagedConflictServerRecord>[];
    var activeSession = session;

    while (true) {
      // Claim the exact payload we read. An edit cannot coalesce into this batch mid-claim.
      final ready = await _db.transaction(() async {
        final batch = await _outbox.listReadyToPush(
          activeSession.instanceId,
          activeSession.userId,
          limit: 100,
        );
        if (batch.isNotEmpty) {
          await (_db.update(_db.outboxMutations)..where(
                (t) => t.mutationId.isIn(batch.map((m) => m.mutationId)),
              ))
              .write(
                const OutboxMutationsCompanion(status: Value('in_flight')),
              );
        }
        return batch;
      });
      if (ready.isEmpty) break;

      final mutationItems = ready
          .map(_toSyncMutationItem)
          .toList(growable: false);

      SyncPushResponse response;
      try {
        response = await _tokenCoordinator.runAuthenticated(
          activeSession,
          (curSession) => _api.syncPush(
            curSession.serverUrl,
            curSession.accessToken,
            SyncPushRequest(
              instanceId: curSession.instanceId,
              syncEpoch: syncEpoch,
              mutations: mutationItems,
            ),
          ),
        );
        activeSession = (await _sessionRepo.getActiveSession()) ?? activeSession;
      } on CashewApiException catch (e) {
        // Network/server failure: keep original mutation_ids as pending for idempotent retry
        // and record retryCount/lastErrorCode so Pending Sync surfaces them under "网络失败".
        final errCode = e.errorResponse?.errorCode.wireValue ?? 'NETWORK_ERROR';
        await _db.transaction(() async {
          for (final m in ready) {
            await (_db.update(
              _db.outboxMutations,
            )..where((t) => t.mutationId.equals(m.mutationId))).write(
              OutboxMutationsCompanion(
                status: const Value('pending'),
                retryCount: Value(m.retryCount + 1),
                lastErrorCode: Value(errCode),
              ),
            );
          }
        });
        rethrow;
      }

      final byId = {for (final m in ready) m.mutationId: m};
      var hitRetryable = false;
      final nowIso = DateTime.now().toUtc().toIso8601String();

      await _db.transaction(() async {
        for (final receipt in response.results) {
          final original = byId[receipt.mutationId];
          if (original == null) continue;

          if (receipt.status == 'accepted' ||
              receipt.status == 'idempotent_replay') {
            pushedCount++;
            // Remove acked mutation from outbox
            await (_db.delete(
              _db.outboxMutations,
            )..where((t) => t.mutationId.equals(receipt.mutationId))).go();

            // Backfill assigned_seq on local entity & dependent pending outbox items
            // NEVER advance sync_cursors here!
            if (receipt.assignedSeq != null) {
              await _backfillAssignedSeq(
                instanceId: session.instanceId,
                userId: session.userId,
                entityType: original.entityType,
                entityId: original.entityId,
                assignedSeq: receipt.assignedSeq!,
              );
            }
          } else if (receipt.retryable == true) {
            hitRetryable = true;
            await (_db.update(
              _db.outboxMutations,
            )..where((t) => t.mutationId.equals(receipt.mutationId))).write(
              OutboxMutationsCompanion(
                status: const Value('pending'),
                retryCount: Value(original.retryCount + 1),
                lastErrorCode: Value(
                  receipt.errorCode?.wireValue ?? 'LOCK_TIMEOUT',
                ),
              ),
            );
          } else {
            // Conflict or non-retryable rejection:
            // 1. Persist conflict draft into `sync_conflict_drafts`
            // 2. Isolate out of executable outbox & block only dependent children
            // 3. If offline `create` rejected -> roll back optimistic local record in SAME drift tx
            // 4. If `serverRecord` returned -> stage for atomic commit with sync_round_id (NEVER break local FKs)
            isolatedCount++;
            final errCode = receipt.errorCode;
            final category = _classifyConflictCategory(errCode);
            final serverRecordMap = receipt.serverRecord;
            final serverLatestSeq = serverRecordMap?['last_seq']?.toString();

            await _db
                .into(_db.syncConflictDrafts)
                .insert(
                  SyncConflictDraftsCompanion.insert(
                    draftId: _uuid.v4(),
                    instanceId: session.instanceId,
                    userId: session.userId,
                    originalMutationId: Value(original.mutationId),
                    category: category,
                    scope: original.scope,
                    entityType: original.entityType,
                    operation: original.operation,
                    entityId: original.entityId,
                    ledgerId: Value(original.ledgerId),
                    localPayloadJson: original.payloadJson,
                    serverRecordJson: Value(
                      serverRecordMap == null
                          ? null
                          : jsonEncode(serverRecordMap),
                    ),
                    serverDeleted: Value(receipt.serverDeleted ?? false),
                    serverLatestSeq: Value(serverLatestSeq),
                    errorCode: errCode?.wireValue ?? 'CONFLICT',
                    errorMessage:
                        receipt.message ??
                        (receipt.serverDeleted == true
                            ? '服务端记录已删除'
                            : '存在同步冲突，请确认处理方式'),
                    retryable: const Value(false),
                    status: const Value('open'),
                    createdAt: nowIso,
                    updatedAt: nowIso,
                  ),
                );

            await (_db.update(
              _db.outboxMutations,
            )..where((t) => t.mutationId.equals(receipt.mutationId))).write(
              OutboxMutationsCompanion(
                status: const Value('isolated'),
                lastErrorCode: Value(errCode?.wireValue),
              ),
            );
            await _blockDependentChildren(
              instanceId: session.instanceId,
              userId: session.userId,
              parentMutationId: receipt.mutationId,
            );

            if (original.operation == 'create' &&
                receipt.status == 'rejected') {
              await _rollbackOptimisticCreateInTx(
                instanceId: session.instanceId,
                userId: session.userId,
                entityType: original.entityType,
                entityId: original.entityId,
              );
            }

            if (serverRecordMap != null) {
              stagedConflictRecords.add(
                _StagedConflictServerRecord(
                  entityType: original.entityType,
                  recordJson: serverRecordMap,
                ),
              );
            } else if (original.operation != 'create') {
              // Non-create optimistic local mutation was rejected without server_record:
              // trigger a full rebuild pull so local state converges with server truth.
              needsRecoveryPull = true;
            }
          }
        }
      });

      if (hitRetryable) break;
    }

    return _PushStats(
      pushedCount: pushedCount,
      isolatedCount: isolatedCount,
      stagedConflictRecords: stagedConflictRecords,
      needsRecoveryPull: needsRecoveryPull,
    );
  }

  static String _classifyConflictCategory(CashewErrorCode? code) {
    return switch (code) {
      CashewErrorCode.authForbidden ||
      CashewErrorCode.authEpochMismatch ||
      CashewErrorCode.membershipEpochMismatch ||
      CashewErrorCode.contentEpochMismatch ||
      CashewErrorCode.syncEpochMismatch => 'auth_or_epoch',
      CashewErrorCode.lockTimeout ||
      CashewErrorCode.serviceUnavailable => 'network_failure',
      _ => 'business_conflict',
    };
  }

  Future<int> _isolateLostAccess(
    ServerSession session,
    SyncHandshakeResponse handshake,
  ) async {
    final entries = {for (final e in handshake.ledgers) e.ledgerId: e};
    final staleMembership = await _isolateActiveOutboxToConflictDrafts(
      instanceId: session.instanceId,
      userId: session.userId,
      category: 'auth_or_epoch',
      errorCode: 'MEMBERSHIP_EPOCH_MISMATCH',
      errorMessage: '成员身份已变更，旧草稿已隔离',
      matches: (m) =>
          entries.containsKey(m.ledgerId) &&
          m.membershipEpoch != null &&
          m.membershipEpoch != entries[m.ledgerId]!.membershipEpoch,
    );
    final staleContent = await _isolateActiveOutboxToConflictDrafts(
      instanceId: session.instanceId,
      userId: session.userId,
      category: 'auth_or_epoch',
      errorCode: 'CONTENT_EPOCH_MISMATCH',
      errorMessage: '账本内容代次已变更（已清空或迁移），旧草稿已隔离',
      matches: (m) =>
          entries.containsKey(m.ledgerId) &&
          m.contentEpoch != null &&
          m.contentEpoch != entries[m.ledgerId]!.contentEpoch,
    );
    return staleMembership +
        staleContent +
        await _isolateActiveOutboxToConflictDrafts(
          instanceId: session.instanceId,
          userId: session.userId,
          category: 'auth_or_epoch',
          errorCode: 'AUTH_FORBIDDEN',
          errorMessage: '已失去该操作权限，草稿已隔离',
          matches: (m) =>
              m.ledgerId != null &&
              (!entries.containsKey(m.ledgerId) ||
                  (entries[m.ledgerId]!.role != 'owner' &&
                      const {
                        'category',
                        'ledger',
                        'ledger_invite',
                        'ledger_member',
                      }.contains(m.entityType))),
        );
  }

  Future<int> _isolateActiveOutboxToConflictDrafts({
    required String instanceId,
    required String userId,
    required String category,
    required String errorCode,
    required String errorMessage,
    bool Function(OutboxMutation)? matches,
  }) async {
    final active = await _outbox.listActiveMutations(instanceId, userId);
    final targets = matches == null ? active : active.where(matches).toList();
    if (targets.isEmpty) return 0;

    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _db.transaction(() async {
      for (final m in targets) {
        await _db
            .into(_db.syncConflictDrafts)
            .insert(
              SyncConflictDraftsCompanion.insert(
                draftId: _uuid.v4(),
                instanceId: instanceId,
                userId: userId,
                originalMutationId: Value(m.mutationId),
                category: category,
                scope: m.scope,
                entityType: m.entityType,
                operation: m.operation,
                entityId: m.entityId,
                ledgerId: Value(m.ledgerId),
                localPayloadJson: m.payloadJson,
                errorCode: errorCode,
                errorMessage: errorMessage,
                retryable: const Value(false),
                status: const Value('open'),
                createdAt: nowIso,
                updatedAt: nowIso,
              ),
            );
        await (_db.update(
          _db.outboxMutations,
        )..where((t) => t.mutationId.equals(m.mutationId))).write(
          OutboxMutationsCompanion(
            status: const Value('isolated'),
            lastErrorCode: Value(errorCode),
          ),
        );
        await _blockDependentChildren(
          instanceId: instanceId,
          userId: userId,
          parentMutationId: m.mutationId,
        );
        if (m.operation == 'create') {
          await _rollbackOptimisticCreateInTx(
            instanceId: instanceId,
            userId: userId,
            entityType: m.entityType,
            entityId: m.entityId,
          );
        }
      }
    });
    return targets.length;
  }

  Future<void> _rollbackOptimisticCreateInTx({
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
      // Remove any unpushed optimistic child transactions referencing this rejected account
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
    } else if (entityType == 'saving_plan') {
      await (_db.delete(_db.localSavingPlans)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .go();
    } else if (entityType == 'recurring_task') {
      await (_db.delete(_db.localRecurringTasks)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .go();
    }
  }

  SyncMutationItem _toSyncMutationItem(OutboxMutation m) {
    final decoded = jsonDecode(m.payloadJson);
    final payload = decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
    // Strip client-local helper base_seq inside payload; authoritative base_seq is top-level
    payload.remove('base_seq');

    final isLedger = m.scope == 'ledger';
    final isUserWithLedgerRef =
        m.scope == 'user' && m.ledgerId != null && m.ledgerId!.isNotEmpty;

    return SyncMutationItem(
      mutationId: m.mutationId,
      scope: m.scope,
      entityType: m.entityType,
      operation: m.operation,
      entityId: m.entityId,
      ledgerId: isLedger ? m.ledgerId : null,
      baseSeq: m.operation == 'create' ? null : m.baseSeq,
      membershipEpoch: isLedger ? m.membershipEpoch : null,
      contentEpoch: isLedger ? m.contentEpoch : null,
      referencedLedgerId: isUserWithLedgerRef ? m.ledgerId : null,
      referencedLedgerMembershipEpoch: isUserWithLedgerRef
          ? m.membershipEpoch
          : null,
      referencedLedgerContentEpoch: isUserWithLedgerRef ? m.contentEpoch : null,
      payload: payload,
    );
  }

  Future<void> _backfillAssignedSeq({
    required String instanceId,
    required String userId,
    required String entityType,
    required String entityId,
    required String assignedSeq,
  }) async {
    if (entityType == 'account') {
      await (_db.update(_db.localAccounts)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .write(LocalAccountsCompanion(lastSeq: Value(assignedSeq)));
    } else if (entityType == 'transaction') {
      await (_db.update(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .write(LocalTransactionsCompanion(lastSeq: Value(assignedSeq)));
    } else if (entityType == 'category') {
      await (_db.update(_db.localCategories)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .write(LocalCategoriesCompanion(lastSeq: Value(assignedSeq)));
    } else if (entityType == 'saving_plan') {
      await (_db.update(_db.localSavingPlans)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .write(LocalSavingPlansCompanion(lastSeq: Value(assignedSeq)));
    } else if (entityType == 'account_valuation') {
      await (_db.update(_db.localAccountValuations)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(entityId),
          ))
          .write(LocalAccountValuationsCompanion(lastSeq: Value(assignedSeq)));
    } else if (entityType == 'recurring_task') {
      final row =
          await (_db.select(_db.localRecurringTasks)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(entityId),
              ))
              .getSingleOrNull();
      if (row != null) {
        final decoded = Map<String, dynamic>.from(
          jsonDecode(row.recordJson) as Map,
        );
        decoded['last_seq'] = assignedSeq;
        await (_db.update(_db.localRecurringTasks)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(entityId),
            ))
            .write(
              LocalRecurringTasksCompanion(
                recordJson: Value(jsonEncode(decoded)),
              ),
            );
      }
    }

    // Update base_seq on remaining pending outbox items targeting this same entity
    await (_db.update(_db.outboxMutations)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.entityType.equals(entityType) &
              t.entityId.equals(entityId) &
              t.status.equals('pending') &
              t.operation.isNotValue('create'),
        ))
        .write(OutboxMutationsCompanion(baseSeq: Value(assignedSeq)));
  }

  Future<void> _blockDependentChildren({
    required String instanceId,
    required String userId,
    required String parentMutationId,
  }) async {
    final active = await _outbox.listActiveMutations(instanceId, userId);
    for (final m in active) {
      if (m.status != 'pending') continue;
      final deps = OutboxDependencyEngine.parseDependsOn(m);
      if (deps.contains(parentMutationId)) {
        await (_db.update(
          _db.outboxMutations,
        )..where((t) => t.mutationId.equals(m.mutationId))).write(
          const OutboxMutationsCompanion(status: Value('blocked_by_parent')),
        );
      }
    }
  }

  Future<_StagedSyncRound> _pullWholeRoundIntoStaging({
    required ServerSession session,
    required String syncEpoch,
    required SyncRoundResponse round,
    required bool reloadPersonal,
    required bool forceFullRebuild,
  }) async {
    final instanceId = session.instanceId;
    final userId = session.userId;

    // Determine user since_seq from isolated cursor
    final userSinceSeq = forceFullRebuild || reloadPersonal
        ? '0'
        : await _readCursorLastSeq(
            instanceId: instanceId,
            userId: userId,
            scopeKey: 'user',
            syncEpoch: syncEpoch,
            membershipEpoch: '0',
          );

    // Pull all user-scope pages
    final userItems = <SyncUserDeltaItem>[];
    String? userSnapshotId;
    String? userPageToken;
    var userLatestSeq = round.userHighWatermark;
    var userPageIdx = 0;

    var activeSession = session;
    while (true) {
      userPageIdx++;
      final res = await _tokenCoordinator.runAuthenticated(
        activeSession,
        (curSession) => _api.syncPullUser(
          curSession.serverUrl,
          curSession.accessToken,
          instanceId: instanceId,
          syncEpoch: syncEpoch,
          syncRoundId: round.syncRoundId,
          sinceSeq: userSinceSeq,
          snapshotId: userSnapshotId,
          pageToken: userPageToken,
          pageSize: pageSize,
        ),
      );
      activeSession = (await _sessionRepo.getActiveSession()) ?? activeSession;
      userSnapshotId = res.snapshotId;
      userLatestSeq = res.latestSeq;
      userItems.addAll(res.items);

      if (onPagePulledForTest != null) {
        await onPagePulledForTest!('user', userPageIdx);
      }

      if (!res.hasMore) break;
      userPageToken = res.nextPageToken;
    }

    // Pull all ledger-scope pages for every ledger in the round
    final ledgerItemsByLedgerId = <String, List<SyncLedgerDeltaItem>>{};
    final ledgerLatestSeqs = <String, String>{};
    final boundAccountsByLedgerId = <String, List<LedgerBoundAccountDto>>{};

    for (final vec in round.ledgers) {
      final ledgerCursor = forceFullRebuild
          ? null
          : await _readCursorRow(
              instanceId: instanceId,
              userId: userId,
              scopeKey: vec.ledgerId,
              syncEpoch: syncEpoch,
              membershipEpoch: vec.membershipEpoch,
            );
      // If content_epoch changed, rebuild that ledger from seq 0
      final ledgerSinceSeq =
          (ledgerCursor == null ||
              ledgerCursor.contentEpoch != vec.contentEpoch)
          ? '0'
          : ledgerCursor.lastSeq;

      final items = <SyncLedgerDeltaItem>[];
      String? snapId;
      String? pageToken;
      var latestSeq = vec.highWatermark;
      var pageIdx = 0;

      while (true) {
        pageIdx++;
        final res = await _tokenCoordinator.runAuthenticated(
          activeSession,
          (curSession) => _api.syncPullLedger(
            curSession.serverUrl,
            curSession.accessToken,
            instanceId: instanceId,
            syncEpoch: syncEpoch,
            syncRoundId: round.syncRoundId,
            ledgerId: vec.ledgerId,
            membershipEpoch: vec.membershipEpoch,
            contentEpoch: vec.contentEpoch,
            sinceSeq: ledgerSinceSeq,
            snapshotId: snapId,
            pageToken: pageToken,
            pageSize: pageSize,
          ),
        );
        activeSession =
            (await _sessionRepo.getActiveSession()) ?? activeSession;
        snapId = res.snapshotId;
        latestSeq = res.latestSeq;
        items.addAll(res.items);
        if (res.boundAccounts != null) {
          boundAccountsByLedgerId[vec.ledgerId] = res.boundAccounts!;
        }

        if (onPagePulledForTest != null) {
          await onPagePulledForTest!('ledger', pageIdx);
        }

        if (!res.hasMore) break;
        pageToken = res.nextPageToken;
      }

      ledgerItemsByLedgerId[vec.ledgerId] = items;
      ledgerLatestSeqs[vec.ledgerId] = latestSeq;
    }

    return _StagedSyncRound(
      userItems: userItems,
      userLatestSeq: userLatestSeq,
      ledgerItemsByLedgerId: ledgerItemsByLedgerId,
      ledgerLatestSeqs: ledgerLatestSeqs,
      boundAccountsByLedgerId: boundAccountsByLedgerId,
    );
  }

  Future<bool> _hasUnresolvedCrossDomainDeps({
    required String instanceId,
    required String userId,
    required _StagedSyncRound staged,
    required List<_StagedConflictServerRecord> stagedConflictRecords,
  }) async {
    final existingAccountIds =
        (await (_db.select(_db.localAccounts)..where(
                  (t) =>
                      t.instanceId.equals(instanceId) & t.userId.equals(userId),
                ))
                .get())
            .map((a) => a.id)
            .toSet();
    for (final item in staged.userItems) {
      if (item.record is AccountDto) {
        existingAccountIds.add((item.record as AccountDto).id);
      }
    }
    for (final conflict in stagedConflictRecords) {
      if (conflict.entityType == 'account') {
        final id = conflict.recordJson['id']?.toString();
        if (id != null) existingAccountIds.add(id);
      }
    }

    for (final list in staged.boundAccountsByLedgerId.values) {
      for (final b in list) {
        existingAccountIds.add(b.accountId);
      }
    }
    final existingBoundIds =
        (await (_db.select(_db.localLedgerBoundAccounts)..where(
                  (t) =>
                      t.instanceId.equals(instanceId) & t.userId.equals(userId),
                ))
                .get())
            .map((b) => b.accountId)
            .toSet();
    existingAccountIds.addAll(existingBoundIds);

    final existingCategoryIds =
        (await (_db.select(_db.localCategories)..where(
                  (t) =>
                      t.instanceId.equals(instanceId) & t.userId.equals(userId),
                ))
                .get())
            .map((c) => c.id)
            .toSet();
    for (final list in staged.ledgerItemsByLedgerId.values) {
      for (final item in list) {
        if (item.record is CategoryDto) {
          existingCategoryIds.add((item.record as CategoryDto).id);
        }
      }
    }

    for (final item in staged.userItems) {
      final rec = item.record;
      if (rec is TransactionDto) {
        if (rec.accountId != null &&
            !rec.accountMasked &&
            !rec.authorDetached &&
            !existingAccountIds.contains(rec.accountId)) {
          return true;
        }
        if (rec.toAccountId != null &&
            !rec.accountMasked &&
            !rec.authorDetached &&
            !existingAccountIds.contains(rec.toAccountId)) {
          return true;
        }
      } else if (rec is SavingPlanDto) {
        if (rec.accountId != null &&
            !existingAccountIds.contains(rec.accountId)) {
          return true;
        }
      } else if (rec is AccountAdjustmentDto) {
        if (!existingAccountIds.contains(rec.accountId)) {
          return true;
        }
      } else if (rec is AccountValuationDto) {
        if (!existingAccountIds.contains(rec.accountId)) {
          return true;
        }
      } else if (rec is RecurringTaskDto) {
        if (rec.txnTemplate.categoryId != null &&
            !existingCategoryIds.contains(rec.txnTemplate.categoryId)) {
          return true;
        }
      }
    }

    for (final list in staged.ledgerItemsByLedgerId.values) {
      for (final item in list) {
        if (item.record is TransactionDto) {
          final tx = item.record as TransactionDto;
          if (tx.accountId != null &&
              !tx.accountMasked &&
              !tx.authorDetached &&
              !existingAccountIds.contains(tx.accountId)) {
            return true;
          }
          if (tx.toAccountId != null &&
              !tx.accountMasked &&
              !tx.authorDetached &&
              !existingAccountIds.contains(tx.toAccountId)) {
            return true;
          }
          if (tx.categoryId != null &&
              !existingCategoryIds.contains(tx.categoryId)) {
            return true;
          }
        }
      }
    }
    for (final conflict in stagedConflictRecords) {
      if (conflict.entityType == 'transaction') {
        final accId = conflict.recordJson['account_id']?.toString();
        final toAccId = conflict.recordJson['to_account_id']?.toString();
        final catId = conflict.recordJson['category_id']?.toString();
        final masked = conflict.recordJson['account_masked'] == true;
        final detached = conflict.recordJson['author_detached'] == true;
        if (accId != null &&
            !masked &&
            !detached &&
            !existingAccountIds.contains(accId)) {
          return true;
        }
        if (toAccId != null && !existingAccountIds.contains(toAccId)) {
          return true;
        }
        if (catId != null && !existingCategoryIds.contains(catId)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Single drift SQLite transaction committing ALL staged cross-domain deltas,
  /// staged conflict server_records, account_balance_versions, revoked ledger
  /// cleanups, and cursor advances. NEVER writes to `outbox_mutations`.
  Future<void> _commitStagedRoundAtomically({
    required Set<String> resetIds,
    required ServerSession session,
    required SyncHandshakeResponse handshake,
    required SyncRoundResponse round,
    required _StagedSyncRound staged,
    required List<_StagedConflictServerRecord> stagedConflictRecords,
    required bool forceFullRebuild,
  }) async {
    final instanceId = session.instanceId;
    final userId = session.userId;
    final syncEpoch = round.syncEpoch;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await _db.transaction(() async {
      // An edit made during pull must be pushed before its local row can be
      // replaced by the older snapshot. Leave all cursors untouched for retry.
      final unsent = await _outbox.listReadyToPush(
        instanceId,
        userId,
        limit: 1,
      );
      if (unsent.isNotEmpty) throw const _LocalWriteDuringPull();
      // Update session sync_epoch & auth_epoch
      await (_db.update(_db.serverSessions)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .write(
            ServerSessionsCompanion(
              syncEpoch: Value(handshake.syncEpoch),
              authEpoch: Value(handshake.authEpoch),
              updatedAt: Value(nowIso),
            ),
          );

      if (forceFullRebuild) {
        await (_db.delete(_db.localRecurringTasks)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.localAccountAdjustments)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.localAccountValuations)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.localSavingPlans)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.localTransactions)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.localCategories)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.localAccounts)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.localLedgers)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
        await (_db.delete(_db.syncCursors)..where(
              (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
            ))
            .go();
      }

      // 1. Upsert active ledgers from handshake manifest
      final existingLedgers = {
        for (final l in await _sessionRepo.listLedgersForSession(
          instanceId,
          userId,
        ))
          l.id: l,
      };
      // Reload linked private rows from the full personal snapshot. This also removes
      // optimistic transfers whose only surviving copy belongs in the isolated draft.
      for (final id in resetIds) {
        await (_db.delete(_db.localRecurringTasks)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(id),
            ))
            .go();
        await (_db.delete(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(id),
            ))
            .go();
        await (_db.delete(_db.localLedgers)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(id),
            ))
            .go();
        await (_db.delete(_db.syncCursors)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.scopeKey.equals(id),
            ))
            .go();
      }
      final versions = {
        for (final v in round.ledgers) v.ledgerId: v.ledgerVersion,
      };
      final ledgerDtosById = <String, LedgerDto>{};
      for (final list in staged.ledgerItemsByLedgerId.values) {
        for (final item in list) {
          if (item.record is LedgerDto) {
            final dto = item.record as LedgerDto;
            ledgerDtosById[dto.id] = dto;
          }
        }
      }
      for (final entry in handshake.ledgers) {
        final prev = existingLedgers[entry.ledgerId];
        final pulledLedger = ledgerDtosById[entry.ledgerId];
        await _db
            .into(_db.localLedgers)
            .insertOnConflictUpdate(
              LocalLedgersCompanion.insert(
                id: entry.ledgerId,
                instanceId: instanceId,
                userId: userId,
                name: pulledLedger?.name ?? entry.name,
                ledgerType:
                    pulledLedger?.ledgerType ?? prev?.ledgerType ?? 'daily',
                coverKey:
                    pulledLedger?.coverKey ??
                    prev?.coverKey ??
                    'cover_electric_blue',
                isInitial: Value(
                  pulledLedger?.isInitial ?? prev?.isInitial ?? false,
                ),
                ledgerVersion:
                    pulledLedger?.ledgerVersion ?? versions[entry.ledgerId]!,
                contentEpoch: pulledLedger?.contentEpoch ?? entry.contentEpoch,
                role: entry.role,
                membershipStatus: 'active',
                membershipEpoch: entry.membershipEpoch,
                hiddenAt: Value(entry.hiddenAt),
                joinedAt: resetIds.contains(entry.ledgerId)
                    ? handshake.serverTime
                    : prev?.joinedAt ?? handshake.serverTime,
                createdAt:
                    pulledLedger?.createdAt ??
                    prev?.createdAt ??
                    handshake.serverTime,
                updatedAt: pulledLedger?.updatedAt ?? handshake.serverTime,
                deletedAt: Value(pulledLedger?.deletedAt),
              ),
            );
      }

      // 2b. Replace ledger bound account projections atomically per pulled ledger
      for (final entry in staged.boundAccountsByLedgerId.entries) {
        final lid = entry.key;
        await (_db.delete(_db.localLedgerBoundAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(lid),
            ))
            .go();
        for (final dto in entry.value) {
          await _db
              .into(_db.localLedgerBoundAccounts)
              .insertOnConflictUpdate(
                LocalLedgerBoundAccountsCompanion.insert(
                  instanceId: instanceId,
                  userId: userId,
                  ledgerId: dto.ledgerId,
                  accountId: dto.accountId,
                  ownerUserId: dto.ownerUserId,
                  ownerNickname: dto.ownerNickname,
                  boundByUserId: dto.boundByUserId,
                  accountGroup: dto.accountGroup,
                  subType: dto.subType,
                  iconKey: dto.iconKey,
                  name: dto.name,
                  note: Value(dto.note),
                  currentBalanceCent: Value(dto.currentBalanceCent),
                  creditLimitCent: Value(dto.creditLimitCent),
                  archivedAt: Value(dto.archivedAt),
                  createdAt: dto.createdAt,
                ),
              );
        }
      }

      // 2. Upsert staged user-scope accounts BEFORE transactions (FK safety)
      for (final item in staged.userItems) {
        if (item.record is AccountDto) {
          final dto = item.record as AccountDto;
          await _db
              .into(_db.localAccounts)
              .insertOnConflictUpdate(
                LocalAccountsCompanion.insert(
                  id: dto.id,
                  instanceId: instanceId,
                  userId: userId,
                  accountGroup: dto.accountGroup,
                  subType: dto.subType,
                  iconKey: dto.iconKey,
                  name: dto.name,
                  note: Value(dto.note),
                  includeInNetWorth: Value(dto.includeInNetWorth),
                  openingBalanceCent: Value(dto.openingBalanceCent),
                  openingEffectiveDate: Value(dto.openingEffectiveDate),
                  accountBalanceVersion: Value(dto.accountBalanceVersion),
                  sort: Value(dto.sort),
                  creditLimitCent: Value(dto.creditLimitCent),
                  statementDay: Value(dto.statementDay),
                  dueDayRuleType: Value(dto.dueDayRule?.ruleType),
                  dueDayRuleValue: Value(dto.dueDayRule?.value),
                  statementDayInclusion: Value(dto.statementDayInclusion),
                  debtBaselineState: Value(dto.debtBaselineState),
                  baselineStatementDate: Value(dto.baselineStatementDate),
                  openingBilledDebtCent: Value(dto.openingBilledDebtCent),
                  archivedAt: Value(dto.archivedAt),
                  createdAt: dto.createdAt,
                  updatedAt: dto.updatedAt,
                  deletedAt: Value(dto.deletedAt),
                  lastSeq: Value(dto.lastSeq),
                ),
              );
        }
      }

      // 3. Apply frozen account_balance_versions map from consistent round
      for (final entry in round.accountBalanceVersions.entries) {
        await (_db.update(_db.localAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(entry.key),
            ))
            .write(
              LocalAccountsCompanion(accountBalanceVersion: Value(entry.value)),
            );
      }

      // 4. Upsert staged ledger categories (parents first, then children)
      for (final list in staged.ledgerItemsByLedgerId.values) {
        final cats = list
            .where((i) => i.record is CategoryDto)
            .map((i) => i.record as CategoryDto)
            .toList(growable: false);
        final parents = cats.where((c) => c.parentId == null);
        final children = cats.where((c) => c.parentId != null);
        for (final cat in [...parents, ...children]) {
          await _db
              .into(_db.localCategories)
              .insertOnConflictUpdate(
                LocalCategoriesCompanion.insert(
                  id: cat.id,
                  instanceId: instanceId,
                  userId: userId,
                  ledgerId: cat.ledgerId,
                  kind: cat.kind,
                  parentId: Value(cat.parentId),
                  name: cat.name,
                  icon: cat.icon,
                  sort: Value(cat.sort),
                  archivedAt: Value(cat.archivedAt),
                  createdAt: cat.createdAt,
                  updatedAt: cat.updatedAt,
                  deletedAt: Value(cat.deletedAt),
                  lastSeq: cat.lastSeq,
                ),
              );
        }
      }

      // 5. Persist personal saving plans, adjustments, recurring tasks & transactions after accounts/categories.
      for (final item in staged.userItems) {
        final rec = item.record;
        if (rec is SavingPlanDto) {
          if (rec.userId != userId) throw StateError('存钱计划用户不匹配');
          await _db
              .into(_db.localSavingPlans)
              .insertOnConflictUpdate(
                LocalSavingPlansCompanion.insert(
                  id: rec.id,
                  instanceId: instanceId,
                  userId: userId,
                  name: rec.name,
                  icon: Value(rec.icon),
                  targetAmountCent: rec.targetAmountCent,
                  accountId: Value(rec.accountId),
                  startDate: rec.startDate,
                  endDate: Value(rec.endDate),
                  status: Value(rec.status),
                  createdAt: rec.createdAt,
                  updatedAt: rec.updatedAt,
                  deletedAt: Value(rec.deletedAt),
                  lastSeq: Value(rec.lastSeq),
                ),
              );
        }
        if (rec is AccountValuationDto) {
          if (rec.userId != userId) throw StateError('市值重估用户不匹配');
          await _db
              .into(_db.localAccountValuations)
              .insertOnConflictUpdate(
                LocalAccountValuationsCompanion.insert(
                  id: rec.id,
                  instanceId: instanceId,
                  userId: userId,
                  accountId: rec.accountId,
                  deltaCent: int.parse(rec.deltaCent),
                  targetBalanceCent: int.parse(rec.targetBalanceCent),
                  effectiveDate: rec.effectiveDate,
                  reason: Value(rec.reason),
                  createdAt: rec.createdAt,
                  updatedAt: rec.updatedAt,
                  deletedAt: Value(rec.deletedAt),
                  lastSeq: Value(rec.lastSeq),
                ),
              );
        }
        if (rec is AccountAdjustmentDto) {
          if (rec.userId != userId) throw StateError('对账调整用户不匹配');
          await _db
              .into(_db.localAccountAdjustments)
              .insertOnConflictUpdate(
                LocalAccountAdjustmentsCompanion.insert(
                  id: rec.id,
                  instanceId: instanceId,
                  userId: userId,
                  accountId: rec.accountId,
                  deltaCent: int.parse(rec.deltaCent),
                  targetBalanceCent: int.parse(rec.targetBalanceCent),
                  effectiveDate: rec.effectiveDate,
                  reason: Value(rec.reason),
                  baselineAccountVersion: Value(rec.baselineAccountVersion),
                  createdAt: rec.createdAt,
                  updatedAt: rec.updatedAt,
                  deletedAt: Value(rec.deletedAt),
                  lastSeq: Value(rec.lastSeq),
                ),
              );
        }
        if (rec is RecurringTaskDto) {
          if (rec.userId != userId) throw StateError('周期任务用户不匹配');
          await _db
              .into(_db.localRecurringTasks)
              .insertOnConflictUpdate(
                LocalRecurringTasksCompanion.insert(
                  instanceId: instanceId,
                  userId: userId,
                  id: rec.id,
                  ledgerId: Value(rec.ledgerId),
                  categoryId: Value(rec.txnTemplate.categoryId),
                  accountId: rec.txnTemplate.accountId,
                  toAccountId: Value(rec.txnTemplate.toAccountId),
                  recordJson: jsonEncode(rec.toJson()),
                ),
              );
        }
        if (item.record is TransactionDto) {
          await _upsertTransactionInTx(
            instanceId: instanceId,
            userId: userId,
            dto: item.record as TransactionDto,
          );
        }
      }

      // 6. Upsert staged ledger-scope transactions
      for (final list in staged.ledgerItemsByLedgerId.values) {
        for (final item in list) {
          if (item.record is TransactionDto) {
            await _upsertTransactionInTx(
              instanceId: instanceId,
              userId: userId,
              dto: item.record as TransactionDto,
            );
          }
        }
      }

      // 6b. Apply staged conflict server_records atomically in strict FK order:
      // account -> category (parents then children) -> saving_plan -> transaction -> recurring_task
      for (final conflict in stagedConflictRecords) {
        if (conflict.entityType == 'account') {
          AccountDto? dto;
          try {
            dto = AccountDto.fromJson(conflict.recordJson);
          } on FormatException {
            dto = null;
          } on TypeError {
            dto = null;
          }
          if (dto != null) {
            await _db
                .into(_db.localAccounts)
                .insertOnConflictUpdate(
                  LocalAccountsCompanion.insert(
                    id: dto.id,
                    instanceId: instanceId,
                    userId: userId,
                    accountGroup: dto.accountGroup,
                    subType: dto.subType,
                    iconKey: dto.iconKey,
                    name: dto.name,
                    note: Value(dto.note),
                    includeInNetWorth: Value(dto.includeInNetWorth),
                    openingBalanceCent: Value(dto.openingBalanceCent),
                    openingEffectiveDate: Value(dto.openingEffectiveDate),
                    accountBalanceVersion: Value(dto.accountBalanceVersion),
                    sort: Value(dto.sort),
                    creditLimitCent: Value(dto.creditLimitCent),
                    statementDay: Value(dto.statementDay),
                    dueDayRuleType: Value(dto.dueDayRule?.ruleType),
                    dueDayRuleValue: Value(dto.dueDayRule?.value),
                    statementDayInclusion: Value(dto.statementDayInclusion),
                    debtBaselineState: Value(dto.debtBaselineState),
                    baselineStatementDate: Value(dto.baselineStatementDate),
                    openingBilledDebtCent: Value(dto.openingBilledDebtCent),
                    archivedAt: Value(dto.archivedAt),
                    createdAt: dto.createdAt,
                    updatedAt: dto.updatedAt,
                    deletedAt: Value(dto.deletedAt),
                    lastSeq: Value(dto.lastSeq),
                  ),
                );
          }
        }
      }
      final conflictCategories = <CategoryDto>[];
      for (final conflict in stagedConflictRecords) {
        if (conflict.entityType == 'category') {
          try {
            conflictCategories.add(CategoryDto.fromJson(conflict.recordJson));
          } on FormatException {
            // Partial mock server_record; authoritative delta already applied from snapshot
          } on TypeError {
            // Partial mock server_record
          }
        }
      }
      for (final dto in [
        ...conflictCategories.where((c) => c.parentId == null),
        ...conflictCategories.where((c) => c.parentId != null),
      ]) {
        await _db
            .into(_db.localCategories)
            .insertOnConflictUpdate(
              LocalCategoriesCompanion.insert(
                id: dto.id,
                instanceId: instanceId,
                userId: userId,
                ledgerId: dto.ledgerId,
                kind: dto.kind,
                parentId: Value(dto.parentId),
                name: dto.name,
                icon: dto.icon,
                sort: Value(dto.sort),
                archivedAt: Value(dto.archivedAt),
                createdAt: dto.createdAt,
                updatedAt: dto.updatedAt,
                deletedAt: Value(dto.deletedAt),
                lastSeq: dto.lastSeq,
              ),
            );
      }
      for (final conflict in stagedConflictRecords) {
        if (conflict.entityType == 'saving_plan') {
          SavingPlanDto? dto;
          try {
            dto = SavingPlanDto.fromJson(conflict.recordJson);
          } on FormatException {
            dto = null;
          } on TypeError {
            dto = null;
          }
          if (dto != null) {
            await _db
                .into(_db.localSavingPlans)
                .insertOnConflictUpdate(
                  LocalSavingPlansCompanion.insert(
                    id: dto.id,
                    instanceId: instanceId,
                    userId: userId,
                    name: dto.name,
                    icon: Value(dto.icon),
                    targetAmountCent: dto.targetAmountCent,
                    accountId: Value(dto.accountId),
                    startDate: dto.startDate,
                    endDate: Value(dto.endDate),
                    status: Value(dto.status),
                    createdAt: dto.createdAt,
                    updatedAt: dto.updatedAt,
                    deletedAt: Value(dto.deletedAt),
                    lastSeq: Value(dto.lastSeq),
                  ),
                );
          }
        }
      }
      for (final conflict in stagedConflictRecords) {
        if (conflict.entityType == 'transaction') {
          TransactionDto? dto;
          try {
            dto = TransactionDto.fromJson(conflict.recordJson);
          } on FormatException {
            dto = null;
          } on TypeError {
            dto = null;
          }
          if (dto != null) {
            await _upsertTransactionInTx(
              instanceId: instanceId,
              userId: userId,
              dto: dto,
            );
          }
        }
      }
      for (final conflict in stagedConflictRecords) {
        if (conflict.entityType == 'recurring_task') {
          RecurringTaskDto? dto;
          try {
            dto = RecurringTaskDto.fromJson(conflict.recordJson);
          } on FormatException {
            dto = null;
          } on TypeError {
            dto = null;
          }
          if (dto != null) {
            await _db
                .into(_db.localRecurringTasks)
                .insertOnConflictUpdate(
                  LocalRecurringTasksCompanion.insert(
                    instanceId: instanceId,
                    userId: userId,
                    id: dto.id,
                    ledgerId: Value(dto.ledgerId),
                    categoryId: Value(dto.txnTemplate.categoryId),
                    accountId: dto.txnTemplate.accountId,
                    toAccountId: Value(dto.txnTemplate.toAccountId),
                    recordJson: jsonEncode(dto.toJson()),
                  ),
                );
          }
        }
      }

      // 8. Advance sync cursors atomically
      await _db
          .into(_db.syncCursors)
          .insertOnConflictUpdate(
            SyncCursorsCompanion.insert(
              instanceId: instanceId,
              userId: userId,
              scopeKey: 'user',
              scope: 'user',
              ledgerId: const Value(null),
              syncEpoch: syncEpoch,
              membershipEpoch: const Value('0'),
              contentEpoch: const Value('0'),
              lastSeq: Value(round.userHighWatermark),
              lastSyncedAt: Value(nowIso),
              lastSyncStatus: const Value('ok'),
            ),
          );
      for (final vec in round.ledgers) {
        await _db
            .into(_db.syncCursors)
            .insertOnConflictUpdate(
              SyncCursorsCompanion.insert(
                instanceId: instanceId,
                userId: userId,
                scopeKey: vec.ledgerId,
                scope: 'ledger',
                ledgerId: Value(vec.ledgerId),
                syncEpoch: syncEpoch,
                membershipEpoch: Value(vec.membershipEpoch),
                contentEpoch: Value(vec.contentEpoch),
                lastSeq: Value(vec.highWatermark),
                lastSyncedAt: Value(nowIso),
                lastSyncStatus: const Value('ok'),
              ),
            );
      }

      if (onBeforeAtomicCommitForTest != null) {
        await onBeforeAtomicCommitForTest!();
      }
    });
  }

  Future<void> _upsertTransactionInTx({
    required String instanceId,
    required String userId,
    required TransactionDto dto,
  }) async {
    await _db
        .into(_db.localTransactions)
        .insertOnConflictUpdate(
          LocalTransactionsCompanion.insert(
            id: dto.id,
            instanceId: instanceId,
            userId: userId,
            scope: dto.scope,
            ownerUserId: dto.ownerUserId,
            ledgerId: Value(dto.ledgerId),
            authorDetached: Value(dto.authorDetached),
            accountMasked: Value(dto.accountMasked),
            type: dto.type,
            amountCent: dto.amountCent,
            accountId: Value(dto.accountId),
            toAccountId: Value(dto.toAccountId),
            categoryId: Value(dto.categoryId),
            originalTransactionId: Value(dto.originalTransactionId),
            recurringTaskId: Value(dto.recurringTaskId),
            plannedOccurrence: Value(dto.plannedOccurrence),
            savingPlanId: Value(dto.savingPlanId),
            originLedgerId: Value(dto.originLedgerId),
            originTransactionId: Value(dto.originTransactionId),
            detachedLedgerName: Value(dto.detachedLedgerName),
            detachedCategoryName: Value(dto.detachedCategoryName),
            detachedAt: Value(dto.detachedAt),
            note: Value(dto.note),
            source: Value(dto.source),
            importSourceId: Value(dto.importSourceId),
            bizDate: dto.bizDate,
            bizTime: Value(dto.bizTime),
            createdBy: dto.createdBy,
            createdAt: dto.createdAt,
            updatedAt: dto.updatedAt,
            deletedAt: Value(dto.deletedAt),
            lastSeq: Value(dto.lastSeq),
          ),
        );
  }

  Future<String> _readCursorLastSeq({
    required String instanceId,
    required String userId,
    required String scopeKey,
    required String syncEpoch,
    required String membershipEpoch,
  }) async {
    final row = await _readCursorRow(
      instanceId: instanceId,
      userId: userId,
      scopeKey: scopeKey,
      syncEpoch: syncEpoch,
      membershipEpoch: membershipEpoch,
    );
    return row?.lastSeq ?? '0';
  }

  Future<SyncCursor?> _readCursorRow({
    required String instanceId,
    required String userId,
    required String scopeKey,
    required String syncEpoch,
    required String membershipEpoch,
  }) {
    return (_db.select(_db.syncCursors)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.scopeKey.equals(scopeKey) &
              t.syncEpoch.equals(syncEpoch) &
              t.membershipEpoch.equals(membershipEpoch),
        ))
        .getSingleOrNull();
  }
}

class _PushStats {
  const _PushStats({
    required this.pushedCount,
    required this.isolatedCount,
    this.stagedConflictRecords = const [],
    this.needsRecoveryPull = false,
  });

  final int pushedCount;
  final int isolatedCount;
  final List<_StagedConflictServerRecord> stagedConflictRecords;
  final bool needsRecoveryPull;
}

class _StagedConflictServerRecord {
  const _StagedConflictServerRecord({
    required this.entityType,
    required this.recordJson,
  });

  final String entityType;
  final Map<String, dynamic> recordJson;
}

class _StagedSyncRound {
  const _StagedSyncRound({
    required this.userItems,
    required this.userLatestSeq,
    required this.ledgerItemsByLedgerId,
    required this.ledgerLatestSeqs,
    this.boundAccountsByLedgerId = const {},
  });

  final List<SyncUserDeltaItem> userItems;
  final String userLatestSeq;
  final Map<String, List<SyncLedgerDeltaItem>> ledgerItemsByLedgerId;
  final Map<String, String> ledgerLatestSeqs;
  final Map<String, List<LedgerBoundAccountDto>> boundAccountsByLedgerId;

  int get totalLedgerItemCount {
    var sum = 0;
    for (final list in ledgerItemsByLedgerId.values) {
      sum += list.length;
    }
    return sum;
  }
}
