import 'dart:convert';

import 'package:drift/drift.dart';

import '../contracts/contracts.dart';
import 'cashew_database.dart';
import 'outbox_dependency_engine.dart';

class CategoryStorageException implements Exception {
  const CategoryStorageException({
    required this.errorCode,
    required this.message,
  });

  final String errorCode;
  final String message;

  @override
  String toString() => 'CategoryStorageException($errorCode): $message';
}

/// Result of an optimistic category archive: locally cascaded children and
/// locally paused recurring tasks (server returns only the actor's own paused IDs).
class CategoryArchiveOutcome {
  const CategoryArchiveOutcome({
    required this.category,
    required this.cascadedChildIds,
    required this.pausedRecurringTaskIds,
  });

  final LocalCategory category;
  final List<String> cascadedChildIds;
  final List<String> pausedRecurringTaskIds;
}

/// Local SQLite repository for two-level ledger categories (owner-only writes)
/// with atomic entity-dependency Outbox enqueueing. Mirrors the server-side
/// constraint set of `CategoryMutationService` so offline writes fail fast with
/// the same wire error codes.
class CategoryRepository {
  CategoryRepository(this._db) : _outbox = OutboxDependencyEngine(_db);

  final CashewDatabase _db;
  final OutboxDependencyEngine _outbox;

  Future<List<LocalCategory>> listCategories(
    String instanceId,
    String userId,
    String ledgerId, {
    bool includeDeleted = false,
  }) {
    final query = _db.select(_db.localCategories)
      ..where(
        (t) =>
            t.instanceId.equals(instanceId) &
            t.userId.equals(userId) &
            t.ledgerId.equals(ledgerId) &
            (includeDeleted ? const Constant(true) : t.deletedAt.isNull()),
      )
      ..orderBy([
        (t) => OrderingTerm.asc(t.kind),
        (t) => OrderingTerm.asc(t.sort),
        (t) => OrderingTerm.asc(t.name),
      ]);
    return query.get();
  }

  Future<LocalCategory?> findCategory(
    String instanceId,
    String userId,
    String ledgerId,
    String categoryId,
  ) {
    return (_db.select(_db.localCategories)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.ledgerId.equals(ledgerId) &
              t.id.equals(categoryId),
        ))
        .getSingleOrNull();
  }

  /// Creates a level-1 or level-2 category locally and atomically enqueues a
  /// ledger-scope Outbox mutation. [parentId] must reference an active root
  /// category of the SAME kind within the same ledger.
  Future<LocalCategory> createCategoryOffline({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String categoryId,
    required String mutationId,
    required String kind,
    required String name,
    required String icon,
    String? parentId,
    int sort = 0,
    String? nowIso,
  }) async {
    if (kind != 'expense' && kind != 'income') {
      throw const CategoryStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '分类类型仅支持 expense 或 income',
      );
    }
    final trimmedName = _normalizeRequired(name, '分类名称', 64);
    final trimmedIcon = _normalizeIcon(icon);
    final timestamp = nowIso ?? DateTime.now().toIso8601String();

    return _db.transaction(() async {
      final ledger = await _requireOwnerLedger(instanceId, userId, ledgerId);

      final parent = parentId == null
          ? null
          : await _requireActiveParent(
              instanceId,
              userId,
              ledgerId,
              parentId,
              kind,
              selfId: categoryId,
            );
      if (parentId != null && parent!.parentId != null) {
        throw const CategoryStorageException(
          errorCode: 'CATEGORY_DEPTH_EXCEEDED',
          message: '分类最多两级，不能挂在二级分类下',
        );
      }

      await _requireNoDuplicateActiveName(
        instanceId,
        userId,
        ledgerId,
        kind,
        parentId,
        trimmedName,
        excludeId: null,
      );

      final dependsOn = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [?parentId],
        entityType: 'category',
      );

      await _db
          .into(_db.localCategories)
          .insert(
            LocalCategoriesCompanion.insert(
              id: categoryId,
              instanceId: instanceId,
              userId: userId,
              ledgerId: ledgerId,
              kind: kind,
              parentId: Value(parentId),
              name: trimmedName,
              icon: trimmedIcon,
              sort: Value(sort),
              createdAt: timestamp,
              updatedAt: timestamp,
              lastSeq: '0',
            ),
          );

      final payload = <String, Object?>{
        'kind': kind,
        'parent_id': parentId,
        'name': trimmedName,
        'icon': trimmedIcon,
        'sort': sort,
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'ledger',
        entityType: 'category',
        operation: 'create',
        entityId: categoryId,
        ledgerId: ledgerId,
        membershipEpoch: ledger.membershipEpoch,
        contentEpoch: ledger.contentEpoch,
        dependsOn: dependsOn,
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (await findCategory(instanceId, userId, ledgerId, categoryId))!;
    });
  }

  /// Updates name/icon/sort (and optionally reparents; explicit `null` [parentId]
  /// with [clearParent] promotes a level-2 category back to level-1).
  Future<LocalCategory> updateCategoryOffline({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String categoryId,
    required String mutationId,
    required String name,
    required String icon,
    required int sort,
    bool clearParent = false,
    String? parentId,
    String? nowIso,
  }) async {
    final trimmedName = _normalizeRequired(name, '分类名称', 64);
    final trimmedIcon = _normalizeIcon(icon);
    final timestamp = nowIso ?? DateTime.now().toIso8601String();

    return _db.transaction(() async {
      final ledger = await _requireOwnerLedger(instanceId, userId, ledgerId);
      final existing = await findCategory(
        instanceId,
        userId,
        ledgerId,
        categoryId,
      );
      if (existing == null) {
        throw const CategoryStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '分类不存在',
        );
      }
      if (existing.deletedAt != null) {
        throw const CategoryStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '分类已删除',
        );
      }
      if (existing.archivedAt != null) {
        throw const CategoryStorageException(
          errorCode: 'CATEGORY_ARCHIVED',
          message: '已归档分类不可修改',
        );
      }

      final nextParentId = clearParent ? null : (parentId ?? existing.parentId);
      final hasChildren =
          await _countActiveChildren(instanceId, userId, ledgerId, categoryId) >
          0;

      if (nextParentId != null) {
        if (nextParentId == categoryId) {
          throw const CategoryStorageException(
            errorCode: 'CATEGORY_CYCLE_FORBIDDEN',
            message: '分类不能引用自身',
          );
        }
        if (hasChildren) {
          throw const CategoryStorageException(
            errorCode: 'CATEGORY_HAS_ACTIVE_CHILDREN',
            message: '存在未归档子分类时不能变更层级',
          );
        }
        final parent = await _requireActiveParent(
          instanceId,
          userId,
          ledgerId,
          nextParentId,
          existing.kind,
          selfId: categoryId,
        );
        if (parent.parentId != null) {
          throw const CategoryStorageException(
            errorCode: 'CATEGORY_DEPTH_EXCEEDED',
            message: '分类最多两级，不能挂在二级分类下',
          );
        }
      }

      if (existing.name != trimmedName || existing.parentId != nextParentId) {
        await _requireNoDuplicateActiveName(
          instanceId,
          userId,
          ledgerId,
          existing.kind,
          nextParentId,
          trimmedName,
          excludeId: categoryId,
        );
      }

      final dependsOn = <String>{
        ...await _outbox.findActiveMutationIdsForEntities(
          instanceId: instanceId,
          userId: userId,
          entityIds: [categoryId],
          entityType: 'category',
        ),
        if (nextParentId != null && nextParentId != existing.parentId)
          ...await _outbox.findActiveMutationIdsForEntities(
            instanceId: instanceId,
            userId: userId,
            entityIds: [nextParentId],
            entityType: 'category',
          ),
      }.toList(growable: false);

      await (_db.update(_db.localCategories)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.ledgerId.equals(ledgerId) &
                t.id.equals(categoryId),
          ))
          .write(
            LocalCategoriesCompanion(
              parentId: Value(nextParentId),
              name: Value(trimmedName),
              icon: Value(trimmedIcon),
              sort: Value(sort),
              updatedAt: Value(timestamp),
            ),
          );

      final payload = <String, Object?>{
        'base_seq': existing.lastSeq,
        'parent_id': nextParentId,
        'name': trimmedName,
        'icon': trimmedIcon,
        'sort': sort,
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'ledger',
        entityType: 'category',
        operation: 'update',
        entityId: categoryId,
        ledgerId: ledgerId,
        membershipEpoch: ledger.membershipEpoch,
        contentEpoch: ledger.contentEpoch,
        baseSeq: existing.lastSeq,
        dependsOn: dependsOn,
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: true,
      );

      return (await findCategory(instanceId, userId, ledgerId, categoryId))!;
    });
  }

  /// Archives a category locally, cascades `archived_at` to active children,
  /// pauses the actor's own enabled recurring tasks referencing this category
  /// tree, and enqueues a single archive mutation (server cascades too).
  Future<CategoryArchiveOutcome> archiveCategoryOffline({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String categoryId,
    required String mutationId,
    String? nowIso,
  }) async {
    final timestamp = nowIso ?? DateTime.now().toIso8601String();

    return _db.transaction(() async {
      final ledger = await _requireOwnerLedger(instanceId, userId, ledgerId);
      final existing = await findCategory(
        instanceId,
        userId,
        ledgerId,
        categoryId,
      );
      if (existing == null) {
        throw const CategoryStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '分类不存在',
        );
      }
      if (existing.deletedAt != null) {
        throw const CategoryStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '分类已删除',
        );
      }
      if (existing.archivedAt != null) {
        throw const CategoryStorageException(
          errorCode: 'CATEGORY_ARCHIVED',
          message: '分类已归档',
        );
      }

      final children =
          await (_db.select(_db.localCategories)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.ledgerId.equals(ledgerId) &
                    t.parentId.equals(categoryId) &
                    t.archivedAt.isNull() &
                    t.deletedAt.isNull(),
              ))
              .get();

      // Pause the actor's own enabled recurring tasks referencing this tree
      // (mirrors server: pauses every member's tasks, returns only actor's IDs).
      final taskRows =
          await (_db.select(_db.localRecurringTasks)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.ledgerId.equals(ledgerId),
              ))
              .get();
      final treeIds = {categoryId, ...children.map((c) => c.id)};
      final pausedTaskIds = <String>[];
      for (final row in taskRows) {
        final decoded = jsonDecode(row.recordJson);
        if (decoded is! Map) continue;
        final template = decoded['txn_template'];
        final taskCategoryId = template is Map
            ? template['category_id']?.toString()
            : null;
        if (taskCategoryId == null || !treeIds.contains(taskCategoryId)) {
          continue;
        }
        if (decoded['enabled'] != true) continue;
        pausedTaskIds.add(row.id);
        decoded['enabled'] = false;
        decoded['next_run_at'] = null;
        decoded['paused_reason'] = 'category_archived';
        decoded['updated_at'] = timestamp;
        await (_db.update(_db.localRecurringTasks)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(row.id),
            ))
            .write(
              LocalRecurringTasksCompanion(
                recordJson: Value(jsonEncode(decoded)),
              ),
            );
      }

      final dependsOn = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [categoryId],
        entityType: 'category',
      );

      for (final child in children) {
        await (_db.update(_db.localCategories)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(child.id),
            ))
            .write(
              LocalCategoriesCompanion(
                archivedAt: Value(timestamp),
                updatedAt: Value(timestamp),
              ),
            );
      }
      await (_db.update(_db.localCategories)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(categoryId),
          ))
          .write(
            LocalCategoriesCompanion(
              archivedAt: Value(timestamp),
              updatedAt: Value(timestamp),
            ),
          );

      // Server requires an EMPTY payload for archive/delete; `_toSyncMutationItem`
      // strips `base_seq`, so a base_seq-only payload serializes to `{}`.
      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'ledger',
        entityType: 'category',
        operation: 'archive',
        entityId: categoryId,
        ledgerId: ledgerId,
        membershipEpoch: ledger.membershipEpoch,
        contentEpoch: ledger.contentEpoch,
        baseSeq: existing.lastSeq,
        dependsOn: dependsOn,
        payload: {'base_seq': existing.lastSeq},
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return CategoryArchiveOutcome(
        category: (await findCategory(
          instanceId,
          userId,
          ledgerId,
          categoryId,
        ))!,
        cascadedChildIds: children.map((c) => c.id).toList(growable: false),
        pausedRecurringTaskIds: pausedTaskIds,
      );
    });
  }

  /// Soft-deletes an unreferenced category locally and enqueues a delete mutation.
  /// Rejects when active children exist or transactions/recurring tasks reference it.
  Future<LocalCategory> deleteCategoryOffline({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String categoryId,
    required String mutationId,
    String? nowIso,
  }) async {
    final timestamp = nowIso ?? DateTime.now().toIso8601String();

    return _db.transaction(() async {
      final ledger = await _requireOwnerLedger(instanceId, userId, ledgerId);
      final existing = await findCategory(
        instanceId,
        userId,
        ledgerId,
        categoryId,
      );
      if (existing == null) {
        throw const CategoryStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '分类不存在',
        );
      }
      if (existing.deletedAt != null) {
        throw const CategoryStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '分类已删除',
        );
      }
      if (await _countActiveChildren(instanceId, userId, ledgerId, categoryId) >
          0) {
        throw const CategoryStorageException(
          errorCode: 'CATEGORY_HAS_ACTIVE_CHILDREN',
          message: '存在子分类时不能删除，请先归档或删除子分类',
        );
      }

      final txRef =
          await (_db.select(_db.localTransactions)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.categoryId.equals(categoryId),
                )
                ..limit(1))
              .getSingleOrNull();
      final taskRef =
          await (_db.select(_db.localRecurringTasks)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.categoryId.equals(categoryId),
                )
                ..limit(1))
              .getSingleOrNull();
      if (txRef != null || taskRef != null) {
        throw const CategoryStorageException(
          errorCode: 'ENTITY_REFERENCED_ARCHIVE_ONLY',
          message: '该分类已被流水或周期任务引用，仅可归档',
        );
      }

      final dependsOn = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [categoryId],
        entityType: 'category',
      );

      await (_db.update(_db.localCategories)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(categoryId),
          ))
          .write(
            LocalCategoriesCompanion(
              deletedAt: Value(timestamp),
              updatedAt: Value(timestamp),
            ),
          );

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'ledger',
        entityType: 'category',
        operation: 'delete',
        entityId: categoryId,
        ledgerId: ledgerId,
        membershipEpoch: ledger.membershipEpoch,
        contentEpoch: ledger.contentEpoch,
        baseSeq: existing.lastSeq,
        dependsOn: dependsOn,
        payload: {'base_seq': existing.lastSeq},
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (await findCategory(instanceId, userId, ledgerId, categoryId))!;
    });
  }

  /// Upserts server-synced categories WITHOUT enqueuing any outbox mutation
  /// (parents first, then children, to satisfy the self-referential FK).
  Future<void> upsertSyncedCategories({
    required String instanceId,
    required String userId,
    required List<CategoryDto> categories,
  }) async {
    await _db.transaction(() async {
      final parents = categories.where((c) => c.parentId == null);
      final children = categories.where((c) => c.parentId != null);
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
    });
  }

  Future<LocalLedger> _requireOwnerLedger(
    String instanceId,
    String userId,
    String ledgerId,
  ) async {
    final ledger =
        await (_db.select(_db.localLedgers)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(ledgerId) &
                  t.deletedAt.isNull() &
                  t.membershipStatus.equals('active'),
            ))
            .getSingleOrNull();
    if (ledger == null) {
      throw const CategoryStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '账本不存在或无权限',
      );
    }
    if (ledger.role != 'owner') {
      throw const CategoryStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '仅账本所有者可以管理分类',
      );
    }
    return ledger;
  }

  Future<LocalCategory> _requireActiveParent(
    String instanceId,
    String userId,
    String ledgerId,
    String parentId,
    String kind, {
    required String? selfId,
  }) async {
    if (parentId == selfId) {
      throw const CategoryStorageException(
        errorCode: 'CATEGORY_CYCLE_FORBIDDEN',
        message: '分类不能引用自身',
      );
    }
    final parent = await findCategory(instanceId, userId, ledgerId, parentId);
    if (parent == null || parent.deletedAt != null) {
      throw const CategoryStorageException(
        errorCode: 'CROSS_LEDGER_REFERENCE_FORBIDDEN',
        message: '上级分类不存在或不属于该账本',
      );
    }
    if (parent.kind != kind) {
      throw const CategoryStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '上级分类与当前分类收支类型不一致',
      );
    }
    if (parent.archivedAt != null) {
      throw const CategoryStorageException(
        errorCode: 'CATEGORY_ARCHIVED',
        message: '已归档分类不能作为上级分类',
      );
    }
    return parent;
  }

  Future<int> _countActiveChildren(
    String instanceId,
    String userId,
    String ledgerId,
    String parentId,
  ) async {
    final rows =
        await (_db.select(_db.localCategories)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(ledgerId) &
                  t.parentId.equals(parentId) &
                  t.deletedAt.isNull(),
            ))
            .get();
    return rows.length;
  }

  /// Mirrors PostgreSQL `uq_categories_active_name` (NULLS NOT DISTINCT):
  /// unique active name per (ledger, kind, parent-scope).
  Future<void> _requireNoDuplicateActiveName(
    String instanceId,
    String userId,
    String ledgerId,
    String kind,
    String? parentId,
    String trimmedName, {
    required String? excludeId,
  }) async {
    final rows =
        await (_db.select(_db.localCategories)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(ledgerId) &
                  t.kind.equals(kind) &
                  t.name.equals(trimmedName) &
                  t.deletedAt.isNull(),
            ))
            .get();
    final duplicate = rows.any(
      (r) => r.id != excludeId && r.parentId == parentId,
    );
    if (duplicate) {
      throw CategoryStorageException(
        errorCode: 'CATEGORY_NAME_CONFLICT',
        message: '同层级已存在同名分类「$trimmedName」',
      );
    }
  }

  static const int maxCustomIconLength = 65536;
  static final RegExp _customIconDataUriPattern = RegExp(
    r'^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$',
  );

  static String _normalizeRequired(String raw, String label, int maxLen) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > maxLen) {
      throw CategoryStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '$label长度需在 1-$maxLen 个字符之间',
      );
    }
    return trimmed;
  }

  static String _normalizeIcon(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const CategoryStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '图标不能为空',
      );
    }
    if (trimmed.startsWith('data:image/')) {
      if (trimmed.length > maxCustomIconLength ||
          !_customIconDataUriPattern.hasMatch(trimmed)) {
        throw const CategoryStorageException(
          errorCode: 'VALIDATION_FAILED',
          message: '自定义图标格式无效或超过大小限制',
        );
      }
      final comma = trimmed.indexOf(',');
      try {
        final decoded = base64Decode(trimmed.substring(comma + 1));
        if (decoded.isEmpty) {
          throw const CategoryStorageException(
            errorCode: 'VALIDATION_FAILED',
            message: '自定义图标内容为空',
          );
        }
      } catch (e) {
        if (e is CategoryStorageException) rethrow;
        throw const CategoryStorageException(
          errorCode: 'VALIDATION_FAILED',
          message: '自定义图标编码无效',
        );
      }
      return trimmed;
    }
    if (trimmed.length > 64) {
      throw const CategoryStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '内置图标标识长度需在 1-64 个字符之间',
      );
    }
    return trimmed;
  }
}
