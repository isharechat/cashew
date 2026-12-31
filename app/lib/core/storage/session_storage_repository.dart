import 'package:drift/drift.dart';

import '../contracts/contracts.dart';
import 'cashew_database.dart';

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
  SessionStorageRepository(this._db);

  final CashewDatabase _db;

  /// Atomically persists authenticated session, sync cursors, ledgers, and
  /// 2-level categories isolated strictly by `(instance_id, user_id)`.
  Future<void> saveAuthenticatedBootstrap({
    required PersistedSessionInput session,
    required List<LedgerSummaryDto> ledgers,
    required Map<String, List<CategoryDto>> categoriesByLedger,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _db.transaction(() async {
      // Deactivate any previously active session on other instances/accounts.
      await _db
          .update(_db.serverSessions)
          .write(const ServerSessionsCompanion(isActive: Value(false)));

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
              accessToken: session.accessToken,
              refreshToken: session.refreshToken,
              isActive: const Value(true),
              updatedAt: nowIso,
            ),
          );

      // User-scope initial cursor
      await _db
          .into(_db.syncCursors)
          .insertOnConflictUpdate(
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
  }

  Future<ServerSession?> getActiveSession() {
    return (_db.select(
      _db.serverSessions,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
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

  /// Removes a single `(instance_id, user_id)` session and all isolated local
  /// copies (transactions, categories, accounts, ledgers, outbox, conflict drafts, cursors)
  /// in strict FK-safe topological order.
  Future<void> clearSession(String instanceId, String userId) async {
    await _db.transaction(() async {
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
      await (_db.delete(_db.localSavingPlans)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
      // Clear child categories (parentId != null) first to satisfy self-referential FK.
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
      await (_db.delete(_db.outboxMutations)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
      await (_db.delete(_db.syncConflictDrafts)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
      await (_db.delete(_db.syncCursors)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
      await (_db.delete(_db.serverSessions)..where(
            (t) => t.instanceId.equals(instanceId) & t.userId.equals(userId),
          ))
          .go();
    });
  }
}
