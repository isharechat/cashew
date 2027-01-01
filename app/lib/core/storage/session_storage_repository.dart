import 'package:drift/drift.dart';

import '../contracts/contracts.dart';
import 'cashew_database.dart';
import 'token_secure_store.dart';

class PersistedSessionInput {
  const PersistedSessionInput({
    required this.instanceId,
    required this.userId,
    required this.serverUrl,
    required this.email,
    required this.nickname,
    required this.isAdmin,
    required this.userCreatedAt,
    required this.syncEpoch,
    required this.authEpoch,
    required this.protocolVersion,
    required this.minimumClientVersion,
    required this.accessToken,
    required this.refreshToken,
  });

  final String instanceId;
  final String userId;
  final String serverUrl;
  final String email;
  final String nickname;
  final bool isAdmin;
  final String userCreatedAt;
  final String syncEpoch;
  final String authEpoch;
  final int protocolVersion;
  final String minimumClientVersion;
  final String accessToken;
  final String refreshToken;
}

class SessionStorageRepository {
  SessionStorageRepository(this._db, {this.tokenStore});

  final CashewDatabase _db;
  final TokenSecureStore? tokenStore;

  /// Atomically persists authenticated session, sync cursors, ledgers, and
  /// 2-level categories isolated strictly by `(instance_id, user_id)`.
  ///
  /// - When [tokenStore] is configured, access & refresh tokens are stored
  ///   exclusively in the OS-backed secure store and scrubbed from SQLite.
  /// - Existing sync cursors on the same `sync_epoch` are preserved via
  ///   `InsertMode.insertOrIgnore` (never reset back to `'0'`).
  /// - If the same `(instance_id, user_id)` re-authenticates on a DIFFERENT
  ///   `sync_epoch`, stale domain tables and cursors are cleared while
  ///   preserving `sync_conflict_drafts` for user review.
  Future<void> saveAuthenticatedBootstrap({
    required PersistedSessionInput session,
    required List<LedgerSummaryDto> ledgers,
    required Map<String, List<CategoryDto>> categoriesByLedger,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final deactivatedSessions = <({String instanceId, String userId})>[];
    final store = tokenStore;

    if (store != null) {
      await store.writeTokens(
        instanceId: session.instanceId,
        userId: session.userId,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      );
    }

    await _db.transaction(() async {
      final previousOtherActive =
          await (_db.select(_db.serverSessions)..where(
                (t) =>
                    t.isActive.equals(true) &
                    (t.instanceId.equals(session.instanceId) &
                            t.userId.equals(session.userId))
                        .not(),
              ))
              .get();
      for (final prev in previousOtherActive) {
        deactivatedSessions.add((
          instanceId: prev.instanceId,
          userId: prev.userId,
        ));
      }

      // Check whether this (instanceId, userId) already existed on an older sync_epoch.
      final existingSameSession =
          await (_db.select(_db.serverSessions)..where(
                (t) =>
                    t.instanceId.equals(session.instanceId) &
                    t.userId.equals(session.userId),
              ))
              .getSingleOrNull();
      final syncEpochChanged =
          existingSameSession != null &&
          existingSameSession.syncEpoch != session.syncEpoch;

      // Deactivate any previously active session on other instances/accounts and
      // wipe their plaintext SQLite token columns so no stale credentials linger.
      await (_db.update(_db.serverSessions)..where(
            (t) => (t.instanceId.equals(session.instanceId) &
                    t.userId.equals(session.userId))
                .not(),
          ))
          .write(
            const ServerSessionsCompanion(
              isActive: Value(false),
              accessToken: Value(''),
              refreshToken: Value(''),
            ),
          );

      if (syncEpochChanged) {
        await _wipeDomainTablesPreservingDraftsInTx(
          session.instanceId,
          session.userId,
        );
      }

      await _db
          .into(_db.serverSessions)
          .insertOnConflictUpdate(
            ServerSessionsCompanion.insert(
              instanceId: session.instanceId,
              userId: session.userId,
              serverUrl: session.serverUrl,
              email: session.email,
              nickname: session.nickname,
              isAdmin: Value(session.isAdmin),
              userCreatedAt: session.userCreatedAt,
              syncEpoch: session.syncEpoch,
              authEpoch: session.authEpoch,
              protocolVersion: session.protocolVersion,
              minimumClientVersion: session.minimumClientVersion,
              accessToken: store != null ? '' : session.accessToken,
              refreshToken: store != null ? '' : session.refreshToken,
              isActive: const Value(true),
              updatedAt: nowIso,
            ),
          );

      // User-scope initial cursor: preserve existing cursor progress on re-login!
      await _db
          .into(_db.syncCursors)
          .insert(
            SyncCursorsCompanion.insert(
              instanceId: session.instanceId,
              userId: session.userId,
              scopeKey: 'user',
              scope: 'user',
              ledgerId: const Value(null),
              syncEpoch: session.syncEpoch,
              membershipEpoch: const Value('0'),
              contentEpoch: const Value('0'),
              lastSeq: const Value('0'),
              lastSyncedAt: Value(nowIso),
              lastSyncStatus: const Value('bootstrapped'),
            ),
            mode: InsertMode.insertOrIgnore,
          );

      for (final summary in ledgers) {
        final ledger = summary.ledger;
        final membership = summary.membership;
        await _db
            .into(_db.localLedgers)
            .insertOnConflictUpdate(
              LocalLedgersCompanion.insert(
                id: ledger.id,
                instanceId: session.instanceId,
                userId: session.userId,
                name: ledger.name,
                ledgerType: ledger.ledgerType,
                coverKey: ledger.coverKey,
                isInitial: Value(ledger.isInitial),
                ledgerVersion: ledger.ledgerVersion,
                contentEpoch: ledger.contentEpoch,
                role: membership.role,
                membershipStatus: membership.status,
                membershipEpoch: membership.membershipEpoch,
                hiddenAt: Value(membership.hiddenAt),
                joinedAt: membership.joinedAt,
                createdAt: ledger.createdAt,
                updatedAt: ledger.updatedAt,
                deletedAt: Value(ledger.deletedAt),
              ),
            );

        // Preserve existing ledger cursor progress on re-login unless contentEpoch changed.
        final existingCursor =
            await (_db.select(_db.syncCursors)..where(
                  (t) =>
                      t.instanceId.equals(session.instanceId) &
                      t.userId.equals(session.userId) &
                      t.scopeKey.equals(ledger.id) &
                      t.syncEpoch.equals(session.syncEpoch) &
                      t.membershipEpoch.equals(membership.membershipEpoch),
                ))
                .getSingleOrNull();
        if (existingCursor == null ||
            existingCursor.contentEpoch != ledger.contentEpoch) {
          await _db
              .into(_db.syncCursors)
              .insertOnConflictUpdate(
                SyncCursorsCompanion.insert(
                  instanceId: session.instanceId,
                  userId: session.userId,
                  scopeKey: ledger.id,
                  scope: 'ledger',
                  ledgerId: Value(ledger.id),
                  syncEpoch: session.syncEpoch,
                  membershipEpoch: Value(membership.membershipEpoch),
                  contentEpoch: Value(ledger.contentEpoch),
                  lastSeq: const Value('0'),
                  lastSyncedAt: Value(nowIso),
                  lastSyncStatus: const Value('bootstrapped'),
                ),
              );
        }

        final rawCategories = categoriesByLedger[ledger.id] ?? const [];
        // Topological order: insert root categories (parentId == null) BEFORE level-2 children to satisfy self-FK.
        final roots = rawCategories.where((c) => c.parentId == null);
        final children = rawCategories.where((c) => c.parentId != null);

        for (final cat in [...roots, ...children]) {
          await _db
              .into(_db.localCategories)
              .insertOnConflictUpdate(
                LocalCategoriesCompanion.insert(
                  id: cat.id,
                  instanceId: session.instanceId,
                  userId: session.userId,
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
    });

    if (store != null) {
      for (final old in deactivatedSessions) {
        await store.deleteTokens(old.instanceId, old.userId);
      }
    }
  }

  /// Updates rotated access/refresh tokens (and optional `authEpoch`) without
  /// touching `syncEpoch`. Stores tokens exclusively in [tokenStore] when configured.
  Future<void> updateSessionTokens({
    required String instanceId,
    required String userId,
    required String accessToken,
    required String refreshToken,
    String? authEpoch,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final store = tokenStore;
    if (store != null) {
      await store.writeTokens(
        instanceId: instanceId,
        userId: userId,
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    }
    await (_db.update(_db.serverSessions)..where(
          (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
        ))
        .write(
          ServerSessionsCompanion(
            accessToken: Value(store != null ? '' : accessToken),
            refreshToken: Value(store != null ? '' : refreshToken),
            authEpoch: authEpoch != null
                ? Value(authEpoch)
                : const Value.absent(),
            updatedAt: Value(nowIso),
          ),
        );
  }

  Future<ServerSession?> getActiveSession() async {
    final row = await (_db.select(
      _db.serverSessions,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
    if (row == null) return null;
    final store = tokenStore;
    if (store == null) return row;

    final stored = await store.readTokens(row.instanceId, row.userId);
    if (stored != null) {
      if (row.accessToken.isNotEmpty || row.refreshToken.isNotEmpty) {
        await (_db.update(_db.serverSessions)..where(
              (t) =>
                  t.instanceId.equals(row.instanceId) &
                  t.userId.equals(row.userId),
            ))
            .write(
              const ServerSessionsCompanion(
                accessToken: Value(''),
                refreshToken: Value(''),
              ),
            );
      }
      return row.copyWith(
        accessToken: stored.accessToken,
        refreshToken: stored.refreshToken,
      );
    }
    // Migrate legacy plaintext SQLite tokens into secure store on first read.
    if (row.accessToken.isNotEmpty && row.refreshToken.isNotEmpty) {
      await store.writeTokens(
        instanceId: row.instanceId,
        userId: row.userId,
        accessToken: row.accessToken,
        refreshToken: row.refreshToken,
      );
      await (_db.update(_db.serverSessions)..where(
            (t) =>
                t.instanceId.equals(row.instanceId) &
                t.userId.equals(row.userId),
          ))
          .write(
            const ServerSessionsCompanion(
              accessToken: Value(''),
              refreshToken: Value(''),
            ),
          );
      return row;
    }
    return row;
  }

  Future<List<LocalLedger>> listLedgersForSession(
    String instanceId,
    String userId,
  ) {
    return (_db.select(_db.localLedgers)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.deletedAt.isNull(),
          )
          ..orderBy([
            (t) => OrderingTerm.desc(t.isInitial),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  Future<List<LocalCategory>> listCategoriesForLedger(
    String instanceId,
    String userId,
    String ledgerId,
  ) {
    return (_db.select(_db.localCategories)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.ledgerId.equals(ledgerId) &
                t.deletedAt.isNull(),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.kind),
            (t) => OrderingTerm.asc(t.sort),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .get();
  }

  Future<List<SyncCursor>> listSyncCursorsForSession(
    String instanceId,
    String userId,
  ) {
    return (_db.select(_db.syncCursors)..where(
          (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
        ))
        .get();
  }

  Future<void> _wipeDomainTablesPreservingDraftsInTx(
    String instanceId,
    String userId,
  ) async {
    await (_db.delete(_db.localTransactions)..where(
          (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
        ))
        .go();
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
    await (_db.delete(_db.localLedgerBoundAccounts)..where(
          (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
        ))
        .go();
    await (_db.delete(_db.localCategories)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.parentId.isNotNull(),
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

  /// Removes a single `(instance_id, user_id)` session and all isolated local
  /// copies (transactions, categories, accounts, ledgers, outbox, conflict drafts, cursors)
  /// in strict FK-safe topological order.
  Future<void> clearSession(String instanceId, String userId) async {
    await _db.transaction(() async {
      await _wipeDomainTablesPreservingDraftsInTx(instanceId, userId);
      await (_db.delete(_db.outboxMutations)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
      await (_db.delete(_db.syncConflictDrafts)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
      await (_db.delete(_db.serverSessions)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
    });
    final store = tokenStore;
    if (store != null) {
      await store.deleteTokens(instanceId, userId);
    }
  }
}
