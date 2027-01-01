import 'package:drift/drift.dart';

import '../contracts/contracts.dart';
import '../domain/account_balance_engine.dart';
import '../domain/account_catalog.dart';
import 'cashew_database.dart';
import 'outbox_dependency_engine.dart';

class AccountStorageException implements Exception {
  const AccountStorageException({
    required this.errorCode,
    required this.message,
  });

  final String errorCode;
  final String message;

  @override
  String toString() => 'AccountStorageException($errorCode): $message';
}

/// Local SQLite repository for personal-domain accounts with atomic Outbox enqueueing.
class AccountRepository {
  AccountRepository(this._db) : _outbox = OutboxDependencyEngine(_db);

  static const int maxSingleAmountCent = 99999999999;

  final CashewDatabase _db;
  final OutboxDependencyEngine _outbox;

  Future<List<LocalAccount>> listAccounts(
    String instanceId,
    String userId, {
    bool includeDeleted = false,
  }) {
    final query = _db.select(_db.localAccounts)
      ..where(
        (t) =>
            t.instanceId.equals(instanceId) &
            t.userId.equals(userId) &
            (includeDeleted ? const Constant(true) : t.deletedAt.isNull()),
      )
      ..orderBy([
        (t) => OrderingTerm.asc(t.sort),
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ]);
    return query.get();
  }

  Future<LocalAccount?> findAccount(
    String instanceId,
    String userId,
    String accountId,
  ) {
    return (_db.select(_db.localAccounts)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.id.equals(accountId),
        ))
        .getSingleOrNull();
  }

  Future<List<OutboxMutation>> listPendingAccountOutbox(
    String instanceId,
    String userId,
  ) {
    return (_db.select(_db.outboxMutations)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.scope.equals('user') &
                t.entityType.equals('account') &
                t.status.equals('pending'),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// Creates an account locally and atomically enqueues a personal-domain Outbox mutation.
  Future<LocalAccount> createAccountOffline({
    required String instanceId,
    required String userId,
    required String accountId,
    required String mutationId,
    required String accountGroup,
    required String subType,
    required String iconKey,
    required String name,
    String? note,
    required bool includeInNetWorth,
    required int openingBalanceCent,
    required String clientCreatedBizDate,
    int sort = 0,
    int? creditLimitCent,
    int? statementDay,
    CreditCardDueDayRule? dueDayRule,
    String? statementDayInclusion,
    int? openingBilledDebtCent,
    String? nowIso,
    bool coalescePending = false,
  }) async {
    final trimmedName = _normalizeRequired(name, '账户名称', 64);
    final trimmedIcon = _normalizeRequired(iconKey, '图标', 64);
    final normalizedNote = _normalizeNote(note);
    _validateAmount(openingBalanceCent);

    final subSpec = AccountCatalog.findSubType(subType);
    if (subSpec == null || subSpec.groupKey != accountGroup) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '账户类型与分组不匹配',
      );
    }

    final effectiveDate = openingBalanceCent == 0 ? null : clientCreatedBizDate;
    final split = accountGroup == AccountCatalog.groupCredit
        ? _requestedOpeningSplit(
            openingBalanceCent: openingBalanceCent,
            statementDay: statementDay,
            billedCent: openingBilledDebtCent,
            baselineDate: null,
            today: clientCreatedBizDate,
          )
        : (state: null, date: null, billed: null);
    final debtBaselineState = split.state;
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final duplicate = await _existsActiveName(
        instanceId,
        userId,
        trimmedName,
        excludeId: null,
      );
      if (duplicate) {
        throw AccountStorageException(
          errorCode: 'ACCOUNT_NAME_CONFLICT',
          message: '已存在同名账户「$trimmedName」',
        );
      }

      await _db
          .into(_db.localAccounts)
          .insert(
            LocalAccountsCompanion.insert(
              id: accountId,
              instanceId: instanceId,
              userId: userId,
              accountGroup: accountGroup,
              subType: subType,
              iconKey: trimmedIcon,
              name: trimmedName,
              note: Value(normalizedNote),
              includeInNetWorth: Value(includeInNetWorth),
              openingBalanceCent: Value(openingBalanceCent),
              openingEffectiveDate: Value(effectiveDate),
              accountBalanceVersion: const Value('1'),
              sort: Value(sort),
              creditLimitCent: Value(creditLimitCent),
              statementDay: Value(statementDay),
              dueDayRuleType: Value(dueDayRule?.ruleType),
              dueDayRuleValue: Value(dueDayRule?.value),
              statementDayInclusion: Value(statementDayInclusion),
              debtBaselineState: Value(debtBaselineState),
              baselineStatementDate: Value(split.date),
              openingBilledDebtCent: Value(split.billed),
              createdAt: timestamp,
              updatedAt: timestamp,
              lastSeq: const Value('0'),
            ),
          );

      final payload = <String, Object?>{
        'account_group': accountGroup,
        'sub_type': subType,
        'icon_key': trimmedIcon,
        'name': trimmedName,
        'note': normalizedNote,
        'include_in_net_worth': includeInNetWorth,
        'opening_balance_cent': openingBalanceCent,
        'opening_effective_date': effectiveDate,
        'sort': sort,
        'credit_limit_cent': creditLimitCent,
        'statement_day': statementDay,
        'due_day_rule': dueDayRule?.toJson(),
        'statement_day_inclusion': statementDayInclusion,
        if (accountGroup == AccountCatalog.groupCredit) ...{
          'opening_billed_debt_cent': split.billed,
          'baseline_statement_date': split.date,
        },
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'account',
        operation: 'create',
        entityId: accountId,
        dependsOn: const [],
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (await findAccount(instanceId, userId, accountId))!;
    });
  }

  /// Updates an account locally and atomically enqueues a dependency-chained Outbox mutation.
  /// Only increments `accountBalanceVersion` when `openingBalanceCent` changes.
  Future<LocalAccount> updateAccountOffline({
    required String instanceId,
    required String userId,
    required String accountId,
    required String mutationId,
    required String name,
    required String iconKey,
    String? note,
    required bool includeInNetWorth,
    required int openingBalanceCent,
    String? openingEffectiveDate,
    required int sort,
    String? earliestExistingEffectiveDate,
    String? clientBizDateFallback,
    int? creditLimitCent,
    int? statementDay,
    CreditCardDueDayRule? dueDayRule,
    String? statementDayInclusion,
    int? openingBilledDebtCent,
    bool updateOpeningSplit = false,
    bool initializationOnly = false,
    String? nowIso,
    bool coalescePending = false,
  }) async {
    final trimmedName = _normalizeRequired(name, '账户名称', 64);
    final trimmedIcon = _normalizeRequired(iconKey, '图标', 64);
    final normalizedNote = _normalizeNote(note);
    _validateAmount(openingBalanceCent);
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final existing = await findAccount(instanceId, userId, accountId);
      if (existing == null) {
        throw const AccountStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '账户不存在',
        );
      }
      if (existing.deletedAt != null) {
        throw const AccountStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '账户已删除',
        );
      }

      final openingChanged = existing.openingBalanceCent != openingBalanceCent;
      String? nextEffectiveDate;
      if (openingBalanceCent == 0) {
        if (openingEffectiveDate != null && openingEffectiveDate.isNotEmpty) {
          throw const AccountStorageException(
            errorCode: 'OPENING_EFFECTIVE_DATE_VIOLATION',
            message: '0 余额账户期初生效日必须为空',
          );
        }
        nextEffectiveDate = null;
      } else {
        nextEffectiveDate =
            (openingEffectiveDate != null && openingEffectiveDate.isNotEmpty)
            ? openingEffectiveDate
            : (existing.openingEffectiveDate ?? clientBizDateFallback);
      }

      final effectiveDateChanged =
          existing.openingEffectiveDate != nextEffectiveDate;
      if (existing.archivedAt != null &&
          (openingChanged || effectiveDateChanged)) {
        throw const AccountStorageException(
          errorCode: 'ACCOUNT_ARCHIVED',
          message: '已归档账户不可修改期初余额或期初生效日',
        );
      }

      try {
        AccountBalanceEngine.validateOpeningEffectiveDateChange(
          proposedOpeningEffectiveDate: nextEffectiveDate,
          earliestExistingEffectiveDate: earliestExistingEffectiveDate,
        );
      } on OpeningEffectiveDateViolationException catch (e) {
        throw AccountStorageException(
          errorCode: e.errorCode,
          message: e.message,
        );
      }

      if (existing.name != trimmedName) {
        final dup = await _existsActiveName(
          instanceId,
          userId,
          trimmedName,
          excludeId: accountId,
        );
        if (dup) {
          throw AccountStorageException(
            errorCode: 'ACCOUNT_NAME_CONFLICT',
            message: '已存在同名账户「$trimmedName」',
          );
        }
      }

      final isCredit = existing.accountGroup == AccountCatalog.groupCredit;
      final split = isCredit && updateOpeningSplit && openingBilledDebtCent != null
          ? _requestedOpeningSplit(
              openingBalanceCent: openingBalanceCent,
              statementDay: statementDay,
              billedCent: openingBilledDebtCent,
              baselineDate: existing.debtBaselineState == 'confirmed' &&
                      existing.openingBilledDebtCent == openingBilledDebtCent &&
                      existing.statementDay == statementDay
                  ? existing.baselineStatementDate
                  : null,
              today: clientBizDateFallback ?? timestamp.substring(0, 10),
            )
          : _derivedOpeningSplit(
              isCredit: isCredit,
              oldState: existing.debtBaselineState,
              oldDate: existing.baselineStatementDate,
              oldBilled: existing.openingBilledDebtCent,
              oldOpening: existing.openingBalanceCent,
              oldEffectiveDate: existing.openingEffectiveDate,
              newOpening: openingBalanceCent,
              newEffectiveDate: nextEffectiveDate,
              oldStatementDay: existing.statementDay,
              newStatementDay: statementDay,
              oldInclusion: existing.statementDayInclusion,
              newInclusion: statementDayInclusion,
            );
      final nextBalanceVersion = openingChanged || effectiveDateChanged
          ? (BigInt.parse(existing.accountBalanceVersion) + BigInt.one)
                .toString()
          : existing.accountBalanceVersion;

      final dependsOn = await _latestPendingMutationIdsForEntity(
        instanceId,
        userId,
        accountId,
      );

      await (_db.update(_db.localAccounts)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(accountId),
          ))
          .write(
            LocalAccountsCompanion(
              iconKey: Value(trimmedIcon),
              name: Value(trimmedName),
              note: Value(normalizedNote),
              includeInNetWorth: Value(includeInNetWorth),
              openingBalanceCent: Value(openingBalanceCent),
              openingEffectiveDate: Value(nextEffectiveDate),
              accountBalanceVersion: Value(nextBalanceVersion),
              debtBaselineState: Value(split.state),
              baselineStatementDate: Value(split.date),
              openingBilledDebtCent: Value(split.billed),
              sort: Value(sort),
              creditLimitCent: Value(creditLimitCent),
              statementDay: Value(statementDay),
              dueDayRuleType: Value(dueDayRule?.ruleType),
              dueDayRuleValue: Value(dueDayRule?.value),
              statementDayInclusion: Value(statementDayInclusion),
              updatedAt: Value(timestamp),
            ),
          );

      final payload = <String, Object?>{
        'base_seq': existing.lastSeq,
        'name': trimmedName,
        'icon_key': trimmedIcon,
        'note': normalizedNote,
        'include_in_net_worth': includeInNetWorth,
        'opening_balance_cent': openingBalanceCent,
        'opening_effective_date': nextEffectiveDate,
        'sort': sort,
        'credit_limit_cent': creditLimitCent,
        'statement_day': statementDay,
        'due_day_rule': dueDayRule?.toJson(),
        'statement_day_inclusion': statementDayInclusion,
        if (isCredit && updateOpeningSplit && openingBilledDebtCent != null) ...{
          'opening_billed_debt_cent': split.billed,
          'baseline_statement_date': split.date,
        },
        if (initializationOnly && (openingChanged || effectiveDateChanged)) ...{
          'initialization_only': true,
          'expected_account_balance_version': existing.accountBalanceVersion,
        },
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'account',
        operation: 'update',
        entityId: accountId,
        baseSeq: existing.lastSeq,
        dependsOn: dependsOn,
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: coalescePending,
      );

      return (await findAccount(instanceId, userId, accountId))!;
    });
  }

  /// Archives an account locally and atomically enqueues a personal-domain Outbox mutation.
  /// When [archiveBoundSavingPlans] is true, active saving plans bound to this account
  /// are archived locally in the SAME Drift transaction and carried atomically in the
  /// single server `account:archive` mutation (§10.3).
  Future<LocalAccount> archiveAccountOffline({
    required String instanceId,
    required String userId,
    required String accountId,
    required String mutationId,
    bool archiveBoundSavingPlans = false,
    String? nowIso,
  }) async {
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();
    return _db.transaction(() async {
      final existing = await findAccount(instanceId, userId, accountId);
      if (existing == null) {
        throw const AccountStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '账户不存在',
        );
      }
      if (existing.deletedAt != null) {
        throw const AccountStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '账户已删除',
        );
      }

      final activeBoundPlans =
          await (_db.select(_db.localSavingPlans)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.accountId.equals(accountId) &
                    t.status.equals('active') &
                    t.deletedAt.isNull(),
              ))
              .get();
      if (activeBoundPlans.isNotEmpty && !archiveBoundSavingPlans) {
        throw const AccountStorageException(
          errorCode: 'ENTITY_REFERENCED_ARCHIVE_ONLY',
          message: '该账户存在进行中的绑定存钱计划，请确认一并归档',
        );
      }

      final accountDeps = await _latestPendingMutationIdsForEntity(
        instanceId,
        userId,
        accountId,
      );
      final txDeps = await _outbox
          .findActiveTransactionMutationsReferencingAccount(
            instanceId: instanceId,
            userId: userId,
            accountId: accountId,
          );
      final recurringDeps = await _outbox
          .findActiveRecurringTaskMutationsReferencingAccount(
            instanceId: instanceId,
            userId: userId,
            accountId: accountId,
          );
      final dependsOn = <String>{
        ...accountDeps,
        ...txDeps,
        ...recurringDeps,
      }.toList();
      final archivedAt = existing.archivedAt ?? timestamp;

      await (_db.update(_db.localAccounts)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(accountId),
          ))
          .write(
            LocalAccountsCompanion(
              archivedAt: Value(archivedAt),
              updatedAt: Value(timestamp),
            ),
          );

      final boundPlanDeps = <String>[];
      if (archiveBoundSavingPlans && activeBoundPlans.isNotEmpty) {
        boundPlanDeps.addAll(
          await _outbox.findActiveMutationIdsForEntities(
            instanceId: instanceId,
            userId: userId,
            entityIds: [for (final p in activeBoundPlans) p.id],
          ),
        );
        await (_db.update(_db.localSavingPlans)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.accountId.equals(accountId) &
                  t.status.equals('active') &
                  t.deletedAt.isNull(),
            ))
            .write(
              LocalSavingPlansCompanion(
                status: const Value('archived'),
                updatedAt: Value(timestamp),
              ),
            );
      }

      final allDependsOn = <String>{...dependsOn, ...boundPlanDeps}.toList();

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'account',
        operation: 'archive',
        entityId: accountId,
        baseSeq: existing.lastSeq,
        dependsOn: allDependsOn,
        payload: {
          'base_seq': existing.lastSeq,
          if (archiveBoundSavingPlans) 'archive_bound_saving_plans': true,
        },
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (await findAccount(instanceId, userId, accountId))!;
    });
  }

  /// Restores an archived account locally and atomically enqueues a personal-domain Outbox mutation.
  Future<LocalAccount> restoreAccountOffline({
    required String instanceId,
    required String userId,
    required String accountId,
    required String mutationId,
    String? nowIso,
  }) async {
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();
    return _db.transaction(() async {
      final existing = await findAccount(instanceId, userId, accountId);
      if (existing == null) {
        throw const AccountStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '账户不存在',
        );
      }
      if (existing.deletedAt != null) {
        throw const AccountStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '账户已删除',
        );
      }
      if (existing.archivedAt == null) return existing;

      final dependsOn = await _latestPendingMutationIdsForEntity(
        instanceId,
        userId,
        accountId,
      );

      await (_db.update(_db.localAccounts)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(accountId),
          ))
          .write(
            LocalAccountsCompanion(
              archivedAt: const Value(null),
              updatedAt: Value(timestamp),
            ),
          );

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'account',
        operation: 'unarchive',
        entityId: accountId,
        baseSeq: existing.lastSeq,
        dependsOn: dependsOn,
        payload: {'base_seq': existing.lastSeq},
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (await findAccount(instanceId, userId, accountId))!;
    });
  }

  /// Soft-deletes an unreferenced account locally and atomically enqueues an Outbox mutation.
  /// Rejects with `ENTITY_REFERENCED_ARCHIVE_ONLY` when [hasReferences] is true.
  Future<LocalAccount> deleteAccountOffline({
    required String instanceId,
    required String userId,
    required String accountId,
    required String mutationId,
    required bool hasReferences,
    String? nowIso,
  }) async {
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();
    return _db.transaction(() async {
      final existing = await findAccount(instanceId, userId, accountId);
      if (existing == null) {
        throw const AccountStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '账户不存在',
        );
      }
      if (existing.deletedAt != null) {
        throw const AccountStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '账户已删除',
        );
      }
      final hasLocalTxRef =
          await (_db.select(_db.localTransactions)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      (t.accountId.equals(accountId) |
                          t.toAccountId.equals(accountId)),
                )
                ..limit(1))
              .getSingleOrNull();
      final hasLocalAdjRef =
          await (_db.select(_db.localAccountAdjustments)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.accountId.equals(accountId),
                )
                ..limit(1))
              .getSingleOrNull();
      final hasLocalPlanRef =
          await (_db.select(_db.localSavingPlans)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.accountId.equals(accountId),
                )
                ..limit(1))
              .getSingleOrNull();
      final hasLocalTaskRef =
          await (_db.select(_db.localRecurringTasks)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      (t.accountId.equals(accountId) |
                          t.toAccountId.equals(accountId)),
                )
                ..limit(1))
              .getSingleOrNull();
      final hasLocalValuationRef =
          await (_db.select(_db.localAccountValuations)
                ..where(
                  (t) =>
                      t.instanceId.equals(instanceId) &
                      t.userId.equals(userId) &
                      t.accountId.equals(accountId),
                )
                ..limit(1))
              .getSingleOrNull();
      if (hasReferences ||
          hasLocalTxRef != null ||
          hasLocalAdjRef != null ||
          hasLocalPlanRef != null ||
          hasLocalTaskRef != null ||
          hasLocalValuationRef != null) {
        throw const AccountStorageException(
          errorCode: 'ENTITY_REFERENCED_ARCHIVE_ONLY',
          message: '该账户已被流水、对账调整、市值重估、存钱计划或周期任务引用，仅可归档',
        );
      }

      final dependsOn = await _latestPendingMutationIdsForEntity(
        instanceId,
        userId,
        accountId,
      );

      await (_db.update(_db.localAccounts)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(accountId),
          ))
          .write(
            LocalAccountsCompanion(
              deletedAt: Value(timestamp),
              updatedAt: Value(timestamp),
            ),
          );

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'account',
        operation: 'delete',
        entityId: accountId,
        baseSeq: existing.lastSeq,
        dependsOn: dependsOn,
        payload: {'base_seq': existing.lastSeq},
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (await findAccount(instanceId, userId, accountId))!;
    });
  }

  /// Creates an investment market-value re-estimation locally and enqueues an
  /// offline-syncable personal-domain `account_valuation` mutation (§5.8).
  Future<LocalAccountValuation> createValuationOffline({
    required String instanceId,
    required String userId,
    required String accountId,
    required String valuationId,
    required String mutationId,
    required int deltaCent,
    required int targetBalanceCent,
    required String effectiveDate,
    String? reason,
    String? nowIso,
  }) async {
    _validateAmount(targetBalanceCent);
    if (deltaCent == 0) {
      throw const AccountStorageException(
        errorCode: 'ADJUSTMENT_ZERO_DELTA',
        message: '目标市值与当前市值一致，无需重估',
      );
    }
    final normalizedReason = _normalizeNote(reason);
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();
    return _db.transaction(() async {
      final existing = await findAccount(instanceId, userId, accountId);
      if (existing == null || existing.deletedAt != null) {
        throw const AccountStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '账户不存在',
        );
      }
      if (existing.accountGroup != AccountCatalog.groupInvestment) {
        throw const AccountStorageException(
          errorCode: 'VALIDATION_FAILED',
          message: '仅投资理财账户支持市值重估',
        );
      }
      if (existing.archivedAt != null) {
        throw const AccountStorageException(
          errorCode: 'ACCOUNT_ARCHIVED',
          message: '已归档账户不可新增市值重估',
        );
      }
      if (existing.openingEffectiveDate != null &&
          effectiveDate.compareTo(existing.openingEffectiveDate!) < 0) {
        throw const AccountStorageException(
          errorCode: 'OPENING_EFFECTIVE_DATE_VIOLATION',
          message: '重估生效日不能早于账户期初生效日',
        );
      }
      final accountDeps = await _latestPendingMutationIdsForEntity(
        instanceId,
        userId,
        accountId,
      );
      await _db
          .into(_db.localAccountValuations)
          .insert(
            LocalAccountValuationsCompanion.insert(
              id: valuationId,
              instanceId: instanceId,
              userId: userId,
              accountId: accountId,
              deltaCent: deltaCent,
              targetBalanceCent: targetBalanceCent,
              effectiveDate: effectiveDate,
              reason: Value(normalizedReason),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'account_valuation',
        operation: 'create',
        entityId: valuationId,
        dependsOn: accountDeps,
        payload: {
          'account_id': accountId,
          'delta_cent': deltaCent,
          'target_balance_cent': targetBalanceCent,
          'effective_date': effectiveDate,
          'reason': normalizedReason,
        },
        timestamp: timestamp,
        allowCoalesce: false,
      );
      return (await (_db.select(_db.localAccountValuations)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(valuationId),
              ))
              .getSingle());
    });
  }

  /// Soft-deletes a valuation locally and enqueues a chained `delete` mutation.
  Future<LocalAccountValuation> deleteValuationOffline({
    required String instanceId,
    required String userId,
    required String valuationId,
    required String mutationId,
    String? nowIso,
  }) async {
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();
    return _db.transaction(() async {
      final row =
          await (_db.select(_db.localAccountValuations)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(valuationId),
              ))
              .getSingleOrNull();
      if (row == null) {
        throw const AccountStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '市值重估记录不存在',
        );
      }
      if (row.deletedAt != null) {
        throw const AccountStorageException(
          errorCode: 'TOMBSTONE_CONFLICT',
          message: '市值重估记录已删除',
        );
      }
      final account = await findAccount(instanceId, userId, row.accountId);
      if (account != null && account.archivedAt != null) {
        throw const AccountStorageException(
          errorCode: 'ACCOUNT_ARCHIVED',
          message: '已归档账户不可删除市值重估',
        );
      }
      final dependsOn = await _latestPendingMutationIdsForEntity(
        instanceId,
        userId,
        valuationId,
        entityType: 'account_valuation',
      );
      await (_db.update(_db.localAccountValuations)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(valuationId),
          ))
          .write(
            LocalAccountValuationsCompanion(
              deletedAt: Value(timestamp),
              updatedAt: Value(timestamp),
            ),
          );
      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'account_valuation',
        operation: 'delete',
        entityId: valuationId,
        baseSeq: row.lastSeq,
        dependsOn: dependsOn,
        payload: {'base_seq': row.lastSeq},
        timestamp: timestamp,
        allowCoalesce: false,
      );
      return (await (_db.select(_db.localAccountValuations)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(valuationId),
              ))
              .getSingle());
    });
  }

  /// Upserts server-synced accounts WITHOUT enqueuing any outbox mutation.
  Future<void> upsertSyncedAccounts({
    required String instanceId,
    required String userId,
    required List<AccountDto> accounts,
  }) async {
    await _db.transaction(() async {
      for (final dto in accounts) {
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
    });
  }

  Future<bool> _existsActiveName(
    String instanceId,
    String userId,
    String trimmedName, {
    required String? excludeId,
  }) async {
    final rows =
        await (_db.select(_db.localAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.name.equals(trimmedName) &
                  t.deletedAt.isNull(),
            ))
            .get();
    if (excludeId == null) return rows.isNotEmpty;
    return rows.any((r) => r.id != excludeId);
  }

  Future<List<String>> _latestPendingMutationIdsForEntity(
    String instanceId,
    String userId,
    String entityId, {
    String entityType = 'account',
  }) async {
    final active =
        await (_db.select(_db.outboxMutations)
              ..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.entityType.equals(entityType) &
                    t.entityId.equals(entityId) &
                    t.status.isIn(OutboxDependencyEngine.activeStatuses),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
              ..limit(1))
            .get();
    return active.map((m) => m.mutationId).toList(growable: false);
  }

  /// Mirrors server `AccountService.requestedOpeningSplit`: an explicitly supplied billed debt
  /// confirms the first-statement baseline, null keeps the account pending.
  static ({String? state, String? date, int? billed}) _requestedOpeningSplit({
    required int openingBalanceCent,
    required int? statementDay,
    required int? billedCent,
    required String? baselineDate,
    required String today,
  }) {
    if (billedCent == null) {
      return (
        state: openingBalanceCent < 0 ? 'pending_split' : 'confirmed',
        date: null,
        billed: null,
      );
    }
    final maxDebt = openingBalanceCent < 0 ? -openingBalanceCent : 0;
    if (billedCent < 0 || billedCent > maxDebt) {
      throw const AccountStorageException(
        errorCode: 'INVALID_OPENING_BILLED_DEBT',
        message: '已出账欠款须在 ¥0.00 与开卡总欠款之间',
      );
    }
    if (openingBalanceCent >= 0) {
      return (state: 'confirmed', date: null, billed: null);
    }
    final baseline = baselineDate ??
        (statementDay == null
            ? null
            : latestStatementDateOnOrBefore(today, statementDay));
    if (statementDay != null && baseline != null) {
      final parts = baseline.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final expected = statementDay < _lastDayOfMonth(year, month)
          ? statementDay
          : _lastDayOfMonth(year, month);
      if (int.parse(parts[2]) != expected) {
        throw AccountStorageException(
          errorCode: 'VALIDATION_FAILED',
          message: '期初账单日须与出账日一致（每月$expected 日）',
        );
      }
    }
    return (state: 'confirmed', date: baseline, billed: billedCent);
  }

  /// Mirrors server `AccountService.openingSplit`: only the opening amount may move while keeping
  /// a confirmed first-statement baseline, and only while the new debt still covers it.
  static ({String? state, String? date, int? billed}) _derivedOpeningSplit({
    required bool isCredit,
    required String? oldState,
    required String? oldDate,
    required int? oldBilled,
    required int oldOpening,
    required String? oldEffectiveDate,
    required int newOpening,
    required String? newEffectiveDate,
    required int? oldStatementDay,
    required int? newStatementDay,
    required String? oldInclusion,
    required String? newInclusion,
  }) {
    if (!isCredit) return (state: null, date: null, billed: null);
    final boundaryChanged = newEffectiveDate != oldEffectiveDate ||
        newStatementDay != oldStatementDay ||
        newInclusion != oldInclusion;
    if (boundaryChanged) {
      return (
        state: newOpening < 0 ? 'pending_split' : 'confirmed',
        date: null,
        billed: null,
      );
    }
    if (newOpening == oldOpening) {
      return (state: oldState, date: oldDate, billed: oldBilled);
    }
    final maxDebt = newOpening < 0 ? -newOpening : 0;
    if (oldState == 'confirmed' && oldBilled != null && oldBilled <= maxDebt) {
      return (state: 'confirmed', date: oldDate, billed: oldBilled);
    }
    return (
      state: newOpening < 0 ? 'pending_split' : 'confirmed',
      date: null,
      billed: null,
    );
  }

  static int _lastDayOfMonth(int year, int month) =>
      DateTime.utc(year, month + 1, 0).day;

  /// Latest statement date on or before [asOf] (`YYYY-MM-DD`); short months clamp to month end.
  static String latestStatementDateOnOrBefore(String asOf, int statementDay) {
    final parts = asOf.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final day = int.parse(parts[2]);
    String fmt(int y, int m, int d) =>
        '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
    final thisDay = statementDay < _lastDayOfMonth(year, month)
        ? statementDay
        : _lastDayOfMonth(year, month);
    if (thisDay <= day) return fmt(year, month, thisDay);
    final prevMonth = month == 1 ? 12 : month - 1;
    final prevYear = month == 1 ? year - 1 : year;
    final prevDay = statementDay < _lastDayOfMonth(prevYear, prevMonth)
        ? statementDay
        : _lastDayOfMonth(prevYear, prevMonth);
    return fmt(prevYear, prevMonth, prevDay);
  }

  /// True when the account already carries bookkeeping records (active transactions or adjustments).
  Future<bool> hasActiveBookkeepingRecords({
    required String instanceId,
    required String userId,
    required String accountId,
  }) async {
    final tx = await (_db.select(_db.localTransactions)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.deletedAt.isNull() &
                (t.accountId.equals(accountId) |
                    t.toAccountId.equals(accountId)),
          )
          ..limit(1))
        .getSingleOrNull();
    if (tx != null) return true;
    final adj = await (_db.select(_db.localAccountAdjustments)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.deletedAt.isNull() &
                t.accountId.equals(accountId),
          )
          ..limit(1))
        .getSingleOrNull();
    return adj != null;
  }

  static String _normalizeRequired(String raw, String label, int maxLen) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > maxLen) {
      throw AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '$label长度需在 1-$maxLen 个字符之间',
      );
    }
    return trimmed;
  }

  static String? _normalizeNote(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 200) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '备注最多 200 字',
      );
    }
    return trimmed;
  }

  static void _validateAmount(int amountCent) {
    if (amountCent < -maxSingleAmountCent || amountCent > maxSingleAmountCent) {
      throw const AccountStorageException(
        errorCode: 'AMOUNT_OUT_OF_RANGE',
        message: '金额超出允许范围（±¥999,999,999.99）',
      );
    }
  }
}
