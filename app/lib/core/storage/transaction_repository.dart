import 'package:drift/drift.dart';

import '../contracts/contracts.dart';
import '../domain/account_balance_engine.dart';
import '../domain/cashew_clock.dart';
import 'cashew_database.dart';
import 'outbox_dependency_engine.dart';

class TransactionStorageException implements Exception {
  const TransactionStorageException({
    required this.errorCode,
    required this.message,
  });

  final String errorCode;
  final String message;

  @override
  String toString() => 'TransactionStorageException($errorCode): $message';
}

/// Local SQLite repository for core transactions (`expense` / `income` / `transfer`)
/// with single-drift-transaction atomicity for business table + entity-dependency Outbox.
class TransactionRepository {
  TransactionRepository(this._db) : _outbox = OutboxDependencyEngine(_db);

  static const int minPositiveAmountCent = 1;
  static const int maxPositiveAmountCent = 99999999999;
  static const int maxRefundsPerOriginal = 25;
  static final RegExp _bizTimeRegex = RegExp(
    r'^([01][0-9]|2[0-3]):[0-5][0-9]$',
  );

  final CashewDatabase _db;
  final OutboxDependencyEngine _outbox;

  OutboxDependencyEngine get outbox => _outbox;

  /// Lists all active (`deletedAt == null`) transactions for a user across all ledgers & personal scope.
  /// Used by the global net balance engine.
  Future<List<LocalTransaction>> listAllActiveTransactions(
    String instanceId,
    String userId,
  ) {
    return (_db.select(_db.localTransactions)
          ..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.deletedAt.isNull(),
          )
          ..orderBy([
            (t) => OrderingTerm.desc(t.bizDate),
            (t) => OrderingTerm.desc(t.bizTime),
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .get();
  }

  /// Creates a ledger-scope `expense` or `income` locally and atomically enqueues
  /// an entity-dependency Outbox mutation within a single drift SQLite transaction.
  ///
  /// Optional [onBeforeCommitForTest] hook allows real file-backed crash/rollback atomicity tests.
  Future<LocalTransaction> createLedgerTransactionOffline({
    required String instanceId,
    required String userId,
    required String transactionId,
    required String mutationId,
    required String ledgerId,
    required String type, // 'expense' | 'income'
    required int amountCent,
    required String accountId,
    required String categoryId,
    required String bizDate,
    String? bizTime,
    String? note,
    String? savingPlanId,
    String source = 'manual',
    String? importSourceId,
    String? nowIso,
    Future<void> Function()? onBeforeCommitForTest,
  }) async {
    if (type != 'expense' && type != 'income') {
      throw const TransactionStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '账本收支仅支持 expense 或 income',
      );
    }
    _validateRealBizDate(bizDate);
    _validateAmount(amountCent);
    final normalizedNote = _normalizeNote(note);
    final normalizedBizTime = _normalizeBizTime(bizTime);
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final ledger = await _findActiveLedger(instanceId, userId, ledgerId);
      if (ledger == null) {
        throw const TransactionStorageException(
          errorCode: 'AUTH_FORBIDDEN',
          message: '目标账本不存在或无权限',
        );
      }

      final account = await _resolveLedgerWritableAccount(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        accountId: accountId,
        bizDate: bizDate,
        allowMemberInflow: type == 'income',
      );

      final category =
          await (_db.select(_db.localCategories)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(categoryId),
              ))
              .getSingleOrNull();
      if (category == null || category.deletedAt != null) {
        throw const TransactionStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '分类不存在',
        );
      }
      if (category.ledgerId != ledgerId) {
        throw const TransactionStorageException(
          errorCode: 'CROSS_LEDGER_REFERENCE_FORBIDDEN',
          message: '禁止跨账本引用分类',
        );
      }
      if (category.kind != type) {
        throw const TransactionStorageException(
          errorCode: 'VALIDATION_FAILED',
          message: '分类类型与流水类型不匹配',
        );
      }
      if (category.archivedAt != null) {
        throw const TransactionStorageException(
          errorCode: 'CATEGORY_ARCHIVED',
          message: '已归档分类不可新增流水',
        );
      }

      if (savingPlanId != null && savingPlanId.isNotEmpty) {
        if (type != 'income') {
          throw const TransactionStorageException(
            errorCode: 'SAVING_PLAN_INVALID_TYPE',
            message: '仅收入或转账流水可关联存钱计划',
          );
        }
        await _validateSavingPlanLink(
          instanceId: instanceId,
          userId: userId,
          savingPlanId: savingPlanId,
          targetAccountId: accountId,
          bizDate: bizDate,
        );
      }

      final dependsOn = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [
          accountId,
          categoryId,
          if (savingPlanId != null && savingPlanId.isNotEmpty) savingPlanId,
        ],
      );

      await _db
          .into(_db.localTransactions)
          .insert(
            LocalTransactionsCompanion.insert(
              id: transactionId,
              instanceId: instanceId,
              userId: userId,
              scope: 'ledger',
              ownerUserId: userId,
              ledgerId: Value(ledgerId),
              authorDetached: const Value(false),
              accountMasked: const Value(false),
              type: type,
              amountCent: amountCent,
              accountId: Value(accountId),
              categoryId: Value(categoryId),
              savingPlanId: Value(
                (savingPlanId != null && savingPlanId.isNotEmpty)
                    ? savingPlanId
                    : null,
              ),
              note: Value(normalizedNote),
              source: Value(source),
              importSourceId: Value(importSourceId),
              bizDate: bizDate,
              bizTime: Value(normalizedBizTime),
              createdBy: userId,
              createdAt: timestamp,
              updatedAt: timestamp,
              lastSeq: const Value('0'),
            ),
          );

      if (account != null) {
        await _incrementLocalAccountBalanceVersion(
          instanceId,
          userId,
          account,
          timestamp,
        );
      }

      final payload = <String, Object?>{
        'scope': 'ledger',
        'ledger_id': ledgerId,
        'membership_epoch': ledger.membershipEpoch,
        'content_epoch': ledger.contentEpoch,
        'type': type,
        'amount_cent': amountCent,
        'account_id': accountId,
        'to_account_id': null,
        'category_id': categoryId,
        'original_transaction_id': null,
        'saving_plan_id': (savingPlanId != null && savingPlanId.isNotEmpty)
            ? savingPlanId
            : null,
        if (source != 'manual') 'source': source,
        if (importSourceId != null && importSourceId.isNotEmpty)
          'import_source_id': importSourceId,
        'note': normalizedNote,
        'biz_date': bizDate,
        'biz_time': normalizedBizTime,
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'ledger',
        entityType: 'transaction',
        operation: 'create',
        entityId: transactionId,
        ledgerId: ledgerId,
        membershipEpoch: ledger.membershipEpoch,
        contentEpoch: ledger.contentEpoch,
        dependsOn: dependsOn,
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: false,
      );

      if (onBeforeCommitForTest != null) {
        await onBeforeCommitForTest();
      }

      return (_db.select(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(transactionId),
          ))
          .getSingle();
    });
  }

  /// Creates a personal-domain `transfer` between two distinct owned accounts locally
  /// and atomically enqueues an Outbox mutation within a single drift SQLite transaction.
  Future<LocalTransaction> createPersonalTransferOffline({
    required String instanceId,
    required String userId,
    required String transactionId,
    required String mutationId,
    required int amountCent,
    required String fromAccountId,
    required String toAccountId,
    String? ledgerId,
    String? savingPlanId,
    required String bizDate,
    String? bizTime,
    String? note,
    String source = 'manual',
    String? importSourceId,
    String? nowIso,
    Future<void> Function()? onBeforeCommitForTest,
  }) async {
    _validateRealBizDate(bizDate);
    _validateAmount(amountCent);
    if (fromAccountId == toAccountId) {
      throw const TransactionStorageException(
        errorCode: 'SAME_ACCOUNT_TRANSFER_FORBIDDEN',
        message: '转出账户与转入账户不能相同',
      );
    }
    final normalizedNote = _normalizeNote(note);
    final normalizedBizTime = _normalizeBizTime(bizTime);
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final fromAccount = await _findOwnedActiveAccount(
        instanceId,
        userId,
        fromAccountId,
        bizDate: bizDate,
      );
      final toAccount = await _findOwnedActiveAccount(
        instanceId,
        userId,
        toAccountId,
        bizDate: bizDate,
      );

      LocalLedger? linkedLedger;
      if (ledgerId != null && ledgerId.isNotEmpty) {
        linkedLedger = await _findActiveLedger(instanceId, userId, ledgerId);
        if (linkedLedger == null) {
          throw const TransactionStorageException(
            errorCode: 'AUTH_FORBIDDEN',
            message: '挂靠账本不存在或无权限',
          );
        }
        await _requireBoundToLedgerIfConfigured(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          accountIds: [fromAccountId, toAccountId],
        );
      }

      if (savingPlanId != null && savingPlanId.isNotEmpty) {
        await _validateSavingPlanLink(
          instanceId: instanceId,
          userId: userId,
          savingPlanId: savingPlanId,
          targetAccountId: toAccountId,
          bizDate: bizDate,
        );
      }

      final dependsOn = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [
          fromAccountId,
          toAccountId,
          if (savingPlanId != null && savingPlanId.isNotEmpty) savingPlanId,
        ],
      );

      await _db
          .into(_db.localTransactions)
          .insert(
            LocalTransactionsCompanion.insert(
              id: transactionId,
              instanceId: instanceId,
              userId: userId,
              scope: 'user',
              ownerUserId: userId,
              ledgerId: Value(linkedLedger?.id),
              authorDetached: const Value(false),
              accountMasked: const Value(false),
              type: 'transfer',
              amountCent: amountCent,
              accountId: Value(fromAccountId),
              toAccountId: Value(toAccountId),
              savingPlanId: Value(
                (savingPlanId != null && savingPlanId.isNotEmpty)
                    ? savingPlanId
                    : null,
              ),
              note: Value(normalizedNote),
              source: Value(source),
              importSourceId: Value(importSourceId),
              bizDate: bizDate,
              bizTime: Value(normalizedBizTime),
              createdBy: userId,
              createdAt: timestamp,
              updatedAt: timestamp,
              lastSeq: const Value('0'),
            ),
          );

      await _incrementLocalAccountBalanceVersion(
        instanceId,
        userId,
        fromAccount,
        timestamp,
      );
      await _incrementLocalAccountBalanceVersion(
        instanceId,
        userId,
        toAccount,
        timestamp,
      );

      final payload = <String, Object?>{
        'scope': 'user',
        'ledger_id': linkedLedger?.id,
        'membership_epoch': linkedLedger?.membershipEpoch,
        'content_epoch': linkedLedger?.contentEpoch,
        'type': 'transfer',
        'amount_cent': amountCent,
        'account_id': fromAccountId,
        'to_account_id': toAccountId,
        'category_id': null,
        'original_transaction_id': null,
        'saving_plan_id': (savingPlanId != null && savingPlanId.isNotEmpty)
            ? savingPlanId
            : null,
        if (source != 'manual') 'source': source,
        if (importSourceId != null && importSourceId.isNotEmpty)
          'import_source_id': importSourceId,
        'note': normalizedNote,
        'biz_date': bizDate,
        'biz_time': normalizedBizTime,
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'user',
        entityType: 'transaction',
        operation: 'create',
        entityId: transactionId,
        ledgerId: linkedLedger?.id,
        membershipEpoch: linkedLedger?.membershipEpoch,
        contentEpoch: linkedLedger?.contentEpoch,
        dependsOn: dependsOn,
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: false,
      );

      if (onBeforeCommitForTest != null) {
        await onBeforeCommitForTest();
      }

      return (_db.select(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(transactionId),
          ))
          .getSingle();
    });
  }

  /// Creates a ledger-scope cross-user `transfer` (Form 5: own bound account ->
  /// same-ledger member's bound account) locally and enqueues an Outbox mutation.
  Future<LocalTransaction> createLedgerTransferOffline({
    required String instanceId,
    required String userId,
    required String transactionId,
    required String mutationId,
    required String ledgerId,
    required int amountCent,
    required String fromAccountId,
    required String toAccountId,
    required String bizDate,
    String? bizTime,
    String? note,
    String? nowIso,
  }) async {
    _validateRealBizDate(bizDate);
    _validateAmount(amountCent);
    if (fromAccountId == toAccountId) {
      throw const TransactionStorageException(
        errorCode: 'SAME_ACCOUNT_TRANSFER_FORBIDDEN',
        message: '转出账户和转入账户不能相同',
      );
    }
    final normalizedNote = _normalizeNote(note);
    final normalizedBizTime = _normalizeBizTime(bizTime);
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final ledger = await _findActiveLedger(instanceId, userId, ledgerId);
      if (ledger == null) {
        throw const TransactionStorageException(
          errorCode: 'AUTH_FORBIDDEN',
          message: '目标账本不存在或无权限',
        );
      }

      final fromAcc = await _resolveLedgerWritableAccount(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        accountId: fromAccountId,
        bizDate: bizDate,
        allowMemberInflow: false,
        allowInvestment: true,
      );
      await _resolveLedgerWritableAccount(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        accountId: toAccountId,
        bizDate: bizDate,
        allowMemberInflow: true,
        allowInvestment: true,
      );

      final dependsOn = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [fromAccountId],
      );

      await _db
          .into(_db.localTransactions)
          .insert(
            LocalTransactionsCompanion.insert(
              id: transactionId,
              instanceId: instanceId,
              userId: userId,
              scope: 'ledger',
              ownerUserId: userId,
              ledgerId: Value(ledgerId),
              authorDetached: const Value(false),
              accountMasked: const Value(false),
              type: 'transfer',
              amountCent: amountCent,
              accountId: Value(fromAccountId),
              toAccountId: Value(toAccountId),
              note: Value(normalizedNote),
              source: const Value('manual'),
              bizDate: bizDate,
              bizTime: Value(normalizedBizTime),
              createdBy: userId,
              createdAt: timestamp,
              updatedAt: timestamp,
              lastSeq: const Value('0'),
            ),
          );

      if (fromAcc != null) {
        await _incrementLocalAccountBalanceVersion(
          instanceId,
          userId,
          fromAcc,
          timestamp,
        );
      }

      final payload = <String, Object?>{
        'scope': 'ledger',
        'ledger_id': ledgerId,
        'membership_epoch': ledger.membershipEpoch,
        'content_epoch': ledger.contentEpoch,
        'type': 'transfer',
        'amount_cent': amountCent,
        'account_id': fromAccountId,
        'to_account_id': toAccountId,
        'category_id': null,
        'original_transaction_id': null,
        'saving_plan_id': null,
        'note': normalizedNote,
        'biz_date': bizDate,
        'biz_time': normalizedBizTime,
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'ledger',
        entityType: 'transaction',
        operation: 'create',
        entityId: transactionId,
        ledgerId: ledgerId,
        membershipEpoch: ledger.membershipEpoch,
        contentEpoch: ledger.contentEpoch,
        dependsOn: dependsOn,
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (_db.select(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(transactionId),
          ))
          .getSingle();
    });
  }

  /// Creates a ledger-scope `refund` locally and atomically enqueues an Outbox
  /// mutation with explicit `depends_on` referencing any unconfirmed offline
  /// original expense (and destination account).
  Future<LocalTransaction> createRefundOffline({
    required String instanceId,
    required String userId,
    required String transactionId,
    required String mutationId,
    required String ledgerId,
    required String originalTransactionId,
    required int amountCent,
    required String accountId,
    required String bizDate,
    String? bizTime,
    String? note,
    String? nowIso,
    Future<void> Function()? onBeforeCommitForTest,
  }) async {
    _validateAmount(amountCent);
    if (transactionId == originalTransactionId) {
      throw const TransactionStorageException(
        errorCode: 'REFUND_ORIGINAL_INVALID',
        message: '退款原单不能引用自身',
      );
    }
    final normalizedNote = _normalizeNote(note);
    final normalizedBizTime = _normalizeBizTime(bizTime);
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final ledger = await _findActiveLedger(instanceId, userId, ledgerId);
      if (ledger == null) {
        throw const TransactionStorageException(
          errorCode: 'AUTH_FORBIDDEN',
          message: '目标账本不存在或无权限',
        );
      }

      final account = await _resolveLedgerWritableAccount(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        accountId: accountId,
        bizDate: bizDate,
        allowMemberInflow: true,
      );

      final original =
          await (_db.select(_db.localTransactions)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(originalTransactionId),
              ))
              .getSingleOrNull();
      if (original == null || original.deletedAt != null) {
        throw const TransactionStorageException(
          errorCode: 'REFUND_ORIGINAL_INVALID',
          message: '原支出流水不存在或已删除',
        );
      }
      if (original.scope != 'ledger' || original.type != 'expense') {
        throw const TransactionStorageException(
          errorCode: 'REFUND_ORIGINAL_INVALID',
          message: '仅允许对支出流水发起退款',
        );
      }
      if (original.ledgerId != ledgerId) {
        throw const TransactionStorageException(
          errorCode: 'CROSS_LEDGER_REFERENCE_FORBIDDEN',
          message: '退款必须与原支出位于同一账本',
        );
      }
      _validateRealBizDate(bizDate);
      if (bizDate.compareTo(original.bizDate) < 0) {
        throw const TransactionStorageException(
          errorCode: 'REFUND_DATE_BEFORE_ORIGINAL',
          message: '退款日期不能早于原支出日期',
        );
      }

      final activeRefundCount = await _countActiveRefundsForOriginal(
        instanceId,
        userId,
        original.id,
      );
      if (activeRefundCount >= maxRefundsPerOriginal) {
        throw const TransactionStorageException(
          errorCode: 'REFUND_COUNT_LIMIT_REACHED',
          message: '单笔支出最多支持 $maxRefundsPerOriginal 笔退款',
        );
      }

      final dependsOn = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [accountId, originalTransactionId],
      );

      await _db
          .into(_db.localTransactions)
          .insert(
            LocalTransactionsCompanion.insert(
              id: transactionId,
              instanceId: instanceId,
              userId: userId,
              scope: 'ledger',
              ownerUserId: userId,
              ledgerId: Value(ledgerId),
              authorDetached: const Value(false),
              accountMasked: const Value(false),
              type: 'refund',
              amountCent: amountCent,
              accountId: Value(accountId),
              categoryId: const Value(null),
              originalTransactionId: Value(originalTransactionId),
              note: Value(normalizedNote),
              source: const Value('manual'),
              bizDate: bizDate,
              bizTime: Value(normalizedBizTime),
              createdBy: userId,
              createdAt: timestamp,
              updatedAt: timestamp,
              lastSeq: const Value('0'),
            ),
          );

      if (account != null) {
        await _incrementLocalAccountBalanceVersion(
          instanceId,
          userId,
          account,
          timestamp,
        );
      }

      final payload = <String, Object?>{
        'scope': 'ledger',
        'ledger_id': ledgerId,
        'membership_epoch': ledger.membershipEpoch,
        'content_epoch': ledger.contentEpoch,
        'type': 'refund',
        'amount_cent': amountCent,
        'account_id': accountId,
        'to_account_id': null,
        'category_id': null,
        'original_transaction_id': originalTransactionId,
        'saving_plan_id': null,
        'note': normalizedNote,
        'biz_date': bizDate,
        'biz_time': normalizedBizTime,
      };

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: 'ledger',
        entityType: 'transaction',
        operation: 'create',
        entityId: transactionId,
        ledgerId: ledgerId,
        membershipEpoch: ledger.membershipEpoch,
        contentEpoch: ledger.contentEpoch,
        dependsOn: dependsOn,
        payload: payload,
        timestamp: timestamp,
        allowCoalesce: false,
      );

      if (onBeforeCommitForTest != null) {
        await onBeforeCommitForTest();
      }

      return (_db.select(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(transactionId),
          ))
          .getSingle();
    });
  }

  /// Whole-record offline edit enforcing immutable `type`, immutable refund
  /// `original_transaction_id`, archived-account boundary, and expense refund headroom.
  Future<LocalTransaction> updateTransactionOffline({
    required String instanceId,
    required String userId,
    required String transactionId,
    required String mutationId,
    String? type,
    required int amountCent,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? originalTransactionId,
    String? ledgerId,
    bool clearLedgerId = false,
    String? savingPlanId,
    bool clearSavingPlanId = false,
    required String bizDate,
    String? bizTime,
    String? note,
    String? nowIso,
  }) async {
    _validateAmount(amountCent);
    if (!CashewClock.isValidRealIsoDate(bizDate)) {
      throw const TransactionStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '业务日期无效（须为真实公历日期 YYYY-MM-DD）',
      );
    }
    final normalizedNote = _normalizeNote(note);
    final normalizedBizTime = _normalizeBizTime(bizTime);
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final existing =
          await (_db.select(_db.localTransactions)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(transactionId),
              ))
              .getSingleOrNull();
      if (existing == null || existing.deletedAt != null) {
        throw const TransactionStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '流水不存在或已删除',
        );
      }
      if (existing.authorDetached) {
        throw const TransactionStorageException(
          errorCode: 'TRANSACTION_FROZEN_READ_ONLY',
          message: '已退出成员的历史流水不可编辑',
        );
      }
      if (existing.createdBy != userId) {
        throw const TransactionStorageException(
          errorCode: 'TRANSACTION_CREATOR_ONLY',
          message: '仅流水创建者可修改',
        );
      }
      if (type != null && type != existing.type) {
        throw const TransactionStorageException(
          errorCode: 'TRANSACTION_TYPE_IMMUTABLE',
          message: '流水类型不可修改，请删除后重新记账',
        );
      }

      // Form 4 personal archive: note-only edit
      if (existing.scope == 'user' && existing.originTransactionId != null) {
        final factChanged =
            existing.amountCent != amountCent ||
            existing.accountId != accountId ||
            existing.bizDate != bizDate ||
            existing.bizTime != normalizedBizTime ||
            ledgerId != null;
        if (factChanged) {
          throw const TransactionStorageException(
            errorCode: 'TRANSACTION_FROZEN_READ_ONLY',
            message: '个人归档流水仅允许修改备注',
          );
        }
        await (_db.update(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(transactionId),
            ))
            .write(
              LocalTransactionsCompanion(
                note: Value(normalizedNote),
                updatedAt: Value(timestamp),
              ),
            );
        final deps = await _outbox.findActiveMutationIdsForEntities(
          instanceId: instanceId,
          userId: userId,
          entityIds: [transactionId],
        );
        await _outbox.enqueueOrCoalesce(
          mutationId: mutationId,
          instanceId: instanceId,
          userId: userId,
          scope: 'user',
          entityType: 'transaction',
          operation: 'update',
          entityId: transactionId,
          baseSeq: existing.lastSeq,
          dependsOn: deps,
          payload: {
            'amount_cent': existing.amountCent,
            'account_id': existing.accountId,
            'biz_date': existing.bizDate,
            'biz_time': existing.bizTime,
            'note': normalizedNote,
          },
          timestamp: timestamp,
        );
        return (_db.select(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(transactionId),
            ))
            .getSingle();
      }

      final isLedgerTransfer =
          existing.scope == 'ledger' && existing.type == 'transfer';
      final allowCrossUserAccountId =
          existing.scope == 'ledger' &&
          (existing.type == 'income' || existing.type == 'refund');

      LocalAccount? oldAccount;
      LocalAccount? newAccount;
      if (allowCrossUserAccountId) {
        oldAccount = existing.accountId == null
            ? null
            : await _findOwnedAccountOrNull(
                instanceId,
                userId,
                existing.accountId!,
              );
        newAccount = await _resolveLedgerAccountForEdit(
          instanceId: instanceId,
          userId: userId,
          ledgerId: existing.ledgerId!,
          oldAccountId: existing.accountId,
          newAccountId: accountId,
          oldAmountCent: existing.amountCent,
          newAmountCent: amountCent,
          oldBizDate: existing.bizDate,
          newBizDate: bizDate,
          allowMemberInflow: true,
        );
      } else {
        oldAccount = existing.accountId == null
            ? null
            : await _findOwnedAccountRaw(
                instanceId,
                userId,
                existing.accountId!,
              );
        newAccount = await _findOwnedAccountRaw(instanceId, userId, accountId);
        _validateAccountEditBoundaryLocal(
          oldAccount: oldAccount,
          newAccount: newAccount,
          oldAmountCent: existing.amountCent,
          newAmountCent: amountCent,
          oldBizDate: existing.bizDate,
          newBizDate: bizDate,
        );
        if (existing.scope == 'ledger' &&
            existing.ledgerId != null &&
            (existing.accountId != accountId ||
                existing.amountCent != amountCent ||
                existing.bizDate != bizDate)) {
          await _requireBoundToLedgerIfConfigured(
            instanceId: instanceId,
            userId: userId,
            ledgerId: existing.ledgerId!,
            accountIds: [accountId],
          );
        }
      }

      if (existing.scope == 'user' && existing.type == 'transfer') {
        if (toAccountId == null || toAccountId.isEmpty) {
          throw const TransactionStorageException(
            errorCode: 'VALIDATION_FAILED',
            message: '转账必须指定转入账户',
          );
        }
        if (accountId == toAccountId) {
          throw const TransactionStorageException(
            errorCode: 'SAME_ACCOUNT_TRANSFER_FORBIDDEN',
            message: '转出账户与转入账户不能相同',
          );
        }
        final oldTo = existing.toAccountId == null
            ? null
            : await _findOwnedAccountRaw(
                instanceId,
                userId,
                existing.toAccountId!,
              );
        final newTo = await _findOwnedAccountRaw(
          instanceId,
          userId,
          toAccountId,
        );
        _validateAccountEditBoundaryLocal(
          oldAccount: oldTo,
          newAccount: newTo,
          oldAmountCent: existing.amountCent,
          newAmountCent: amountCent,
          oldBizDate: existing.bizDate,
          newBizDate: bizDate,
        );

        LocalLedger? linkedLedger;
        final targetLedgerId = clearLedgerId
            ? null
            : (ledgerId ?? existing.ledgerId);
        if (targetLedgerId != null && targetLedgerId.isNotEmpty) {
          linkedLedger = await _findActiveLedger(
            instanceId,
            userId,
            targetLedgerId,
          );
          if (linkedLedger == null) {
            throw const TransactionStorageException(
              errorCode: 'AUTH_FORBIDDEN',
              message: '挂靠账本不存在或无权限',
            );
          }
          await _requireBoundToLedgerIfConfigured(
            instanceId: instanceId,
            userId: userId,
            ledgerId: targetLedgerId,
            accountIds: [accountId, toAccountId],
          );
        }

        final nextSavingPlanId = clearSavingPlanId
            ? null
            : (savingPlanId ?? existing.savingPlanId);
        if (nextSavingPlanId != null &&
            nextSavingPlanId.isNotEmpty &&
            (nextSavingPlanId != existing.savingPlanId ||
                existing.amountCent != amountCent ||
                existing.toAccountId != toAccountId ||
                existing.bizDate != bizDate)) {
          await _validateSavingPlanLink(
            instanceId: instanceId,
            userId: userId,
            savingPlanId: nextSavingPlanId,
            targetAccountId: toAccountId,
            bizDate: bizDate,
          );
        }

        await (_db.update(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(transactionId),
            ))
            .write(
              LocalTransactionsCompanion(
                ledgerId: Value(linkedLedger?.id),
                amountCent: Value(amountCent),
                accountId: Value(accountId),
                toAccountId: Value(toAccountId),
                savingPlanId: Value(nextSavingPlanId),
                note: Value(normalizedNote),
                bizDate: Value(bizDate),
                bizTime: Value(normalizedBizTime),
                updatedAt: Value(timestamp),
              ),
            );

        final financialChanged =
            existing.amountCent != amountCent ||
            existing.accountId != accountId ||
            existing.toAccountId != toAccountId ||
            existing.bizDate != bizDate;
        if (financialChanged) {
          final affected = <LocalAccount>{
            ?oldAccount,
            ?oldTo,
            ?newAccount,
            newTo,
          };
          for (final acc in affected) {
            await _incrementLocalAccountBalanceVersion(
              instanceId,
              userId,
              acc,
              timestamp,
            );
          }
        }

        final deps = await _outbox.findActiveMutationIdsForEntities(
          instanceId: instanceId,
          userId: userId,
          entityIds: [
            transactionId,
            accountId,
            toAccountId,
            if (nextSavingPlanId != null && nextSavingPlanId.isNotEmpty)
              nextSavingPlanId,
          ],
        );
        await _outbox.enqueueOrCoalesce(
          mutationId: mutationId,
          instanceId: instanceId,
          userId: userId,
          scope: 'user',
          entityType: 'transaction',
          operation: 'update',
          entityId: transactionId,
          ledgerId: linkedLedger?.id,
          membershipEpoch: linkedLedger?.membershipEpoch,
          contentEpoch: linkedLedger?.contentEpoch,
          baseSeq: existing.lastSeq,
          dependsOn: deps,
          payload: {
            'type': 'transfer',
            'ledger_id': linkedLedger?.id,
            'amount_cent': amountCent,
            'account_id': accountId,
            'to_account_id': toAccountId,
            'saving_plan_id': nextSavingPlanId,
            'note': normalizedNote,
            'biz_date': bizDate,
            'biz_time': normalizedBizTime,
          },
          timestamp: timestamp,
        );
      } else if (isLedgerTransfer) {
        // Form 5: ledger-scope cross-user transfer edit
        final ledger = await _findActiveLedger(
          instanceId,
          userId,
          existing.ledgerId!,
        );
        if (ledger == null) {
          throw const TransactionStorageException(
            errorCode: 'AUTH_FORBIDDEN',
            message: '目标账本不存在或无权限',
          );
        }
        final targetToAccountId = toAccountId ?? existing.toAccountId;
        if (targetToAccountId == null || targetToAccountId.isEmpty) {
          throw const TransactionStorageException(
            errorCode: 'VALIDATION_FAILED',
            message: '转账必须指定转入账户',
          );
        }
        if (accountId == targetToAccountId) {
          throw const TransactionStorageException(
            errorCode: 'SAME_ACCOUNT_TRANSFER_FORBIDDEN',
            message: '转出账户与转入账户不能相同',
          );
        }
        // Destination MUST be another member's bound account (not self)
        final ownedTo = await _findOwnedAccountOrNull(
          instanceId,
          userId,
          targetToAccountId,
        );
        if (ownedTo != null) {
          throw const TransactionStorageException(
            errorCode: 'VALIDATION_FAILED',
            message: '跨成员账本转账的转入账户必须为其他成员的绑定账户',
          );
        }
        await _resolveLedgerAccountForEdit(
          instanceId: instanceId,
          userId: userId,
          ledgerId: existing.ledgerId!,
          oldAccountId: existing.toAccountId,
          newAccountId: targetToAccountId,
          oldAmountCent: existing.amountCent,
          newAmountCent: amountCent,
          oldBizDate: existing.bizDate,
          newBizDate: bizDate,
          allowMemberInflow: true,
        );

        await (_db.update(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(transactionId),
            ))
            .write(
              LocalTransactionsCompanion(
                amountCent: Value(amountCent),
                accountId: Value(accountId),
                toAccountId: Value(targetToAccountId),
                note: Value(normalizedNote),
                bizDate: Value(bizDate),
                bizTime: Value(normalizedBizTime),
                updatedAt: Value(timestamp),
              ),
            );

        final financialChanged =
            existing.amountCent != amountCent ||
            existing.accountId != accountId ||
            existing.toAccountId != targetToAccountId ||
            existing.bizDate != bizDate;
        if (financialChanged) {
          final affected = <LocalAccount>{?oldAccount, ?newAccount};
          for (final acc in affected) {
            await _incrementLocalAccountBalanceVersion(
              instanceId,
              userId,
              acc,
              timestamp,
            );
          }
        }

        final deps = await _outbox.findActiveMutationIdsForEntities(
          instanceId: instanceId,
          userId: userId,
          entityIds: [transactionId, accountId],
        );
        await _outbox.enqueueOrCoalesce(
          mutationId: mutationId,
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'update',
          entityId: transactionId,
          ledgerId: existing.ledgerId,
          membershipEpoch: ledger.membershipEpoch,
          contentEpoch: ledger.contentEpoch,
          baseSeq: existing.lastSeq,
          dependsOn: deps,
          payload: {
            'type': 'transfer',
            'amount_cent': amountCent,
            'account_id': accountId,
            'to_account_id': targetToAccountId,
            'category_id': null,
            'original_transaction_id': null,
            'saving_plan_id': null,
            'note': normalizedNote,
            'biz_date': bizDate,
            'biz_time': normalizedBizTime,
          },
          timestamp: timestamp,
        );
      } else {
        // Ledger-scope expense / income / refund
        final ledger = await _findActiveLedger(
          instanceId,
          userId,
          existing.ledgerId!,
        );
        if (ledger == null) {
          throw const TransactionStorageException(
            errorCode: 'AUTH_FORBIDDEN',
            message: '目标账本不存在或无权限',
          );
        }

        String? finalCategoryId;
        if (existing.type == 'refund') {
          if (categoryId != null) {
            throw const TransactionStorageException(
              errorCode: 'VALIDATION_FAILED',
              message: '退款分类必须为空',
            );
          }
          if (originalTransactionId != null &&
              originalTransactionId != existing.originalTransactionId) {
            throw const TransactionStorageException(
              errorCode: 'REFUND_ORIGINAL_IMMUTABLE',
              message: '退款原单不可修改，请删除后重新退款',
            );
          }
          final original =
              await (_db.select(_db.localTransactions)..where(
                    (t) =>
                        t.instanceId.equals(instanceId) &
                        t.userId.equals(userId) &
                        t.id.equals(existing.originalTransactionId!),
                  ))
                  .getSingleOrNull();
          if (original == null || original.deletedAt != null) {
            throw const TransactionStorageException(
              errorCode: 'REFUND_ORIGINAL_INVALID',
              message: '原支出流水不存在或已删除',
            );
          }
          if (bizDate.compareTo(original.bizDate) < 0) {
            throw const TransactionStorageException(
              errorCode: 'REFUND_DATE_BEFORE_ORIGINAL',
              message: '退款日期不能早于原支出日期',
            );
          }
          finalCategoryId = null;
        } else {
          final targetCatId = categoryId ?? existing.categoryId;
          if (targetCatId == null) {
            throw const TransactionStorageException(
              errorCode: 'VALIDATION_FAILED',
              message: '收支流水必须指定分类',
            );
          }
          if (targetCatId != existing.categoryId) {
            final cat =
                await (_db.select(_db.localCategories)..where(
                      (t) =>
                          t.instanceId.equals(instanceId) &
                          t.userId.equals(userId) &
                          t.id.equals(targetCatId),
                    ))
                    .getSingleOrNull();
            if (cat == null || cat.deletedAt != null) {
              throw const TransactionStorageException(
                errorCode: 'RESOURCE_NOT_FOUND',
                message: '分类不存在',
              );
            }
            if (cat.ledgerId != existing.ledgerId) {
              throw const TransactionStorageException(
                errorCode: 'CROSS_LEDGER_REFERENCE_FORBIDDEN',
                message: '禁止跨账本引用分类',
              );
            }
            if (cat.kind != existing.type) {
              throw const TransactionStorageException(
                errorCode: 'VALIDATION_FAILED',
                message: '分类类型与流水类型不匹配',
              );
            }
            if (cat.archivedAt != null) {
              throw const TransactionStorageException(
                errorCode: 'CATEGORY_ARCHIVED',
                message: '不可更换为已归档分类',
              );
            }
          }
          if (existing.type == 'expense') {
            final earliestRefundDate = await _findEarliestActiveRefundDate(
              instanceId,
              userId,
              existing.id,
            );
            if (earliestRefundDate != null &&
                bizDate.compareTo(earliestRefundDate) > 0) {
              throw const TransactionStorageException(
                errorCode: 'REFUND_DATE_BEFORE_ORIGINAL',
                message: '原单日期不能晚于已有退款日期',
              );
            }
          }
          finalCategoryId = targetCatId;
        }

        final nextSavingPlanId = existing.type == 'income'
            ? (clearSavingPlanId
                  ? null
                  : (savingPlanId ?? existing.savingPlanId))
            : existing.savingPlanId;
        if (existing.type == 'income' &&
            nextSavingPlanId != null &&
            nextSavingPlanId.isNotEmpty &&
            (nextSavingPlanId != existing.savingPlanId ||
                existing.amountCent != amountCent ||
                existing.accountId != accountId ||
                existing.bizDate != bizDate)) {
          await _validateSavingPlanLink(
            instanceId: instanceId,
            userId: userId,
            savingPlanId: nextSavingPlanId,
            targetAccountId: accountId,
            bizDate: bizDate,
          );
        }

        await (_db.update(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(transactionId),
            ))
            .write(
              LocalTransactionsCompanion(
                amountCent: Value(amountCent),
                accountId: Value(accountId),
                categoryId: Value(finalCategoryId),
                savingPlanId: Value(nextSavingPlanId),
                note: Value(normalizedNote),
                bizDate: Value(bizDate),
                bizTime: Value(normalizedBizTime),
                updatedAt: Value(timestamp),
              ),
            );

        final financialChanged =
            existing.amountCent != amountCent ||
            existing.accountId != accountId ||
            existing.bizDate != bizDate;
        if (financialChanged) {
          if (oldAccount != null && oldAccount.id != newAccount?.id) {
            await _incrementLocalAccountBalanceVersion(
              instanceId,
              userId,
              oldAccount,
              timestamp,
            );
          }
          if (newAccount != null) {
            await _incrementLocalAccountBalanceVersion(
              instanceId,
              userId,
              newAccount,
              timestamp,
            );
          }
        }

        final deps = await _outbox.findActiveMutationIdsForEntities(
          instanceId: instanceId,
          userId: userId,
          entityIds: [
            transactionId,
            accountId,
            ?finalCategoryId,
            if (nextSavingPlanId != null && nextSavingPlanId.isNotEmpty)
              nextSavingPlanId,
          ],
        );
        await _outbox.enqueueOrCoalesce(
          mutationId: mutationId,
          instanceId: instanceId,
          userId: userId,
          scope: 'ledger',
          entityType: 'transaction',
          operation: 'update',
          entityId: transactionId,
          ledgerId: existing.ledgerId,
          membershipEpoch: ledger.membershipEpoch,
          contentEpoch: ledger.contentEpoch,
          baseSeq: existing.lastSeq,
          dependsOn: deps,
          payload: {
            'type': existing.type,
            'amount_cent': amountCent,
            'account_id': accountId,
            'category_id': finalCategoryId,
            'original_transaction_id': existing.originalTransactionId,
            'saving_plan_id': nextSavingPlanId,
            'note': normalizedNote,
            'biz_date': bizDate,
            'biz_time': normalizedBizTime,
          },
          timestamp: timestamp,
        );
      }

      return (_db.select(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(transactionId),
          ))
          .getSingle();
    });
  }

  /// Soft-deletes a transaction locally and atomically enqueues an Outbox delete mutation.
  /// Blocks deleting an `expense` that has any active (non-deleted) refund.
  Future<LocalTransaction> softDeleteTransactionOffline({
    required String instanceId,
    required String userId,
    required String transactionId,
    required String mutationId,
    String? nowIso,
  }) async {
    final timestamp = nowIso ?? DateTime.now().toUtc().toIso8601String();

    return _db.transaction(() async {
      final existing =
          await (_db.select(_db.localTransactions)..where(
                (t) =>
                    t.instanceId.equals(instanceId) &
                    t.userId.equals(userId) &
                    t.id.equals(transactionId),
              ))
              .getSingleOrNull();
      if (existing == null || existing.deletedAt != null) {
        throw const TransactionStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '流水不存在或已删除',
        );
      }
      if (existing.authorDetached ||
          (existing.scope == 'user' && existing.originTransactionId != null)) {
        throw const TransactionStorageException(
          errorCode: 'TRANSACTION_FROZEN_READ_ONLY',
          message: '该历史流水为冻结只读状态，不可删除',
        );
      }
      if (existing.createdBy != userId) {
        final ownTarget =
            (existing.scope == 'ledger' &&
                (existing.type == 'income' || existing.type == 'refund') &&
                existing.accountId != null &&
                (await _findOwnedAccountOrNull(
                      instanceId,
                      userId,
                      existing.accountId!,
                    )) !=
                    null) ||
            (existing.scope == 'ledger' &&
                existing.type == 'transfer' &&
                existing.toAccountId != null &&
                (await _findOwnedAccountOrNull(
                      instanceId,
                      userId,
                      existing.toAccountId!,
                    )) !=
                    null);
        if (!ownTarget) {
          throw const TransactionStorageException(
            errorCode: 'TRANSACTION_CREATOR_ONLY',
            message: '仅流水创建者或目标账户持有人可删除',
          );
        }
      }
      var activeRefunds = const <LocalTransaction>[];
      if (existing.scope == 'ledger' && existing.type == 'expense') {
        activeRefunds = await _listActiveRefundsForOriginal(
          instanceId,
          userId,
          existing.id,
        );
        final hasOtherMemberRefund = activeRefunds.any(
          (r) => r.createdBy != userId,
        );
        if (hasOtherMemberRefund) {
          throw const TransactionStorageException(
            errorCode: 'REFUND_ORIGINAL_HAS_ACTIVE_REFUNDS',
            message: '该支出存在其他成员创建的退款记录，请先由对方删除',
          );
        }
      }

      LocalLedger? ledger;
      if (existing.scope == 'ledger' && existing.ledgerId != null) {
        ledger = await _findActiveLedger(
          instanceId,
          userId,
          existing.ledgerId!,
        );
        if (ledger == null) {
          throw const TransactionStorageException(
            errorCode: 'AUTH_FORBIDDEN',
            message: '目标账本不存在或无权限',
          );
        }
      }

      await (_db.update(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(transactionId),
          ))
          .write(
            LocalTransactionsCompanion(
              deletedAt: Value(timestamp),
              updatedAt: Value(timestamp),
            ),
          );

      if (existing.accountId != null) {
        final acc = await _findOwnedAccountOrNull(
          instanceId,
          userId,
          existing.accountId!,
        );
        if (acc != null) {
          await _incrementLocalAccountBalanceVersion(
            instanceId,
            userId,
            acc,
            timestamp,
          );
        }
      }
      if (existing.toAccountId != null) {
        final toAcc = await _findOwnedAccountOrNull(
          instanceId,
          userId,
          existing.toAccountId!,
        );
        if (toAcc != null) {
          await _incrementLocalAccountBalanceVersion(
            instanceId,
            userId,
            toAcc,
            timestamp,
          );
        }
      }

      for (final refund in activeRefunds) {
        await (_db.update(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(refund.id),
            ))
            .write(
              LocalTransactionsCompanion(
                deletedAt: Value(timestamp),
                updatedAt: Value(timestamp),
              ),
            );
        if (refund.accountId != null) {
          final refundAcc = await _findOwnedAccountOrNull(
            instanceId,
            userId,
            refund.accountId!,
          );
          if (refundAcc != null) {
            await _incrementLocalAccountBalanceVersion(
              instanceId,
              userId,
              refundAcc,
              timestamp,
            );
          }
        }
      }

      final deps = await _outbox.findActiveMutationIdsForEntities(
        instanceId: instanceId,
        userId: userId,
        entityIds: [transactionId, for (final r in activeRefunds) r.id],
      );

      await _outbox.enqueueOrCoalesce(
        mutationId: mutationId,
        instanceId: instanceId,
        userId: userId,
        scope: existing.scope,
        entityType: 'transaction',
        operation: 'delete',
        entityId: transactionId,
        ledgerId: existing.scope == 'ledger' ? existing.ledgerId : null,
        membershipEpoch: ledger?.membershipEpoch,
        contentEpoch: ledger?.contentEpoch,
        baseSeq: existing.lastSeq,
        dependsOn: deps,
        payload: {'deleted_at': timestamp},
        timestamp: timestamp,
        allowCoalesce: false,
      );

      return (_db.select(_db.localTransactions)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.id.equals(transactionId),
          ))
          .getSingle();
    });
  }

  Future<List<LocalTransaction>> _listActiveRefundsForOriginal(
    String instanceId,
    String userId,
    String originalTransactionId,
  ) {
    return (_db.select(_db.localTransactions)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.scope.equals('ledger') &
              t.type.equals('refund') &
              t.originalTransactionId.equals(originalTransactionId) &
              t.deletedAt.isNull(),
        ))
        .get();
  }

  Future<int> _countActiveRefundsForOriginal(
    String instanceId,
    String userId,
    String originalTransactionId,
  ) async {
    final rows = await _listActiveRefundsForOriginal(
      instanceId,
      userId,
      originalTransactionId,
    );
    return rows.length;
  }

  Future<String?> _findEarliestActiveRefundDate(
    String instanceId,
    String userId,
    String originalTransactionId,
  ) async {
    final rows =
        await (_db.select(_db.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.scope.equals('ledger') &
                  t.type.equals('refund') &
                  t.originalTransactionId.equals(originalTransactionId) &
                  t.deletedAt.isNull(),
            ))
            .get();
    String? earliest;
    for (final r in rows) {
      if (earliest == null || r.bizDate.compareTo(earliest) < 0) {
        earliest = r.bizDate;
      }
    }
    return earliest;
  }

  Future<LocalAccount?> _findOwnedAccountOrNull(
    String instanceId,
    String userId,
    String accountId,
  ) async {
    final account =
        await (_db.select(_db.localAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(accountId),
            ))
            .getSingleOrNull();
    if (account == null || account.deletedAt != null) return null;
    return account;
  }

  Future<LocalAccount> _findOwnedAccountRaw(
    String instanceId,
    String userId,
    String accountId,
  ) async {
    final account =
        await (_db.select(_db.localAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(accountId),
            ))
            .getSingleOrNull();
    if (account == null || account.deletedAt != null) {
      throw const TransactionStorageException(
        errorCode: 'RESOURCE_NOT_FOUND',
        message: '账户不存在',
      );
    }
    return account;
  }

  void _validateAccountEditBoundaryLocal({
    required LocalAccount? oldAccount,
    required LocalAccount newAccount,
    required int oldAmountCent,
    required int newAmountCent,
    required String oldBizDate,
    required String newBizDate,
  }) {
    final switchedAccount =
        oldAccount == null || oldAccount.id != newAccount.id;
    if (switchedAccount) {
      if (newAccount.archivedAt != null) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_ARCHIVED',
          message: '不能将流水换入已归档账户',
        );
      }
      if (oldAccount != null && oldAccount.archivedAt != null) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_ARCHIVED',
          message: '已归档账户的历史流水仅允许修改备注',
        );
      }
    } else if (newAccount.archivedAt != null) {
      if (oldAmountCent != newAmountCent || oldBizDate != newBizDate) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_ARCHIVED',
          message: '已归档账户的历史流水仅允许修改备注，禁止调整金额或日期',
        );
      }
    }
    final balanceInput = BalanceAccountInput(
      id: newAccount.id,
      accountGroup: newAccount.accountGroup,
      includeInNetWorth: newAccount.includeInNetWorth,
      openingBalanceCent: newAccount.openingBalanceCent,
      openingEffectiveDate: newAccount.openingEffectiveDate,
      archivedAt: newAccount.archivedAt,
      deletedAt: newAccount.deletedAt,
    );
    if (AccountBalanceEngine.isDateBeforeOpeningEffectiveDate(
      account: balanceInput,
      bizDate: newBizDate,
    )) {
      throw const TransactionStorageException(
        errorCode: 'OPENING_EFFECTIVE_DATE_VIOLATION',
        message: '记账日期早于该账户期初生效日',
      );
    }
  }

  Future<void> upsertSyncedTransactions({
    required String instanceId,
    required String userId,
    required List<TransactionDto> transactions,
  }) async {
    await _db.transaction(() async {
      for (final dto in transactions) {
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
    });
  }

  Future<LocalLedger?> _findActiveLedger(
    String instanceId,
    String userId,
    String ledgerId,
  ) {
    return (_db.select(_db.localLedgers)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.id.equals(ledgerId) &
              t.deletedAt.isNull() &
              t.membershipStatus.equals('active'),
        ))
        .getSingleOrNull();
  }

  Future<void> _requireBoundToLedgerIfConfigured({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required List<String> accountIds,
  }) async {
    final boundRows =
        await (_db.select(_db.localLedgerBoundAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(ledgerId),
            ))
            .get();
    if (boundRows.isEmpty) return;
    final boundIds = {for (final b in boundRows) b.accountId};
    for (final aid in accountIds) {
      if (!boundIds.contains(aid)) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_NOT_BOUND_TO_LEDGER',
          message: '该账户尚未绑定到当前账本，请先在账本详情中绑定',
        );
      }
    }
  }

  Future<LocalAccount?> _resolveLedgerAccountForEdit({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String? oldAccountId,
    required String newAccountId,
    required int oldAmountCent,
    required int newAmountCent,
    required String oldBizDate,
    required String newBizDate,
    required bool allowMemberInflow,
  }) async {
    final boundRows =
        await (_db.select(_db.localLedgerBoundAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(ledgerId),
            ))
            .get();
    final ledgerHasBindings = boundRows.isNotEmpty;
    final boundById = {for (final b in boundRows) b.accountId: b};

    final switched = oldAccountId != newAccountId;
    final financialChanged =
        switched || oldAmountCent != newAmountCent || oldBizDate != newBizDate;

    final oldOwned = oldAccountId == null
        ? null
        : await _findOwnedAccountOrNull(instanceId, userId, oldAccountId);
    final newOwned = await _findOwnedAccountOrNull(
      instanceId,
      userId,
      newAccountId,
    );

    if (oldOwned != null && newOwned != null) {
      _validateAccountEditBoundaryLocal(
        oldAccount: oldOwned,
        newAccount: newOwned,
        oldAmountCent: oldAmountCent,
        newAmountCent: newAmountCent,
        oldBizDate: oldBizDate,
        newBizDate: newBizDate,
      );
      if (ledgerHasBindings &&
          financialChanged &&
          !boundById.containsKey(newAccountId)) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_NOT_BOUND_TO_LEDGER',
          message: '该账户尚未绑定到当前账本，请先在账本详情中绑定',
        );
      }
      return newOwned;
    }

    if (switched && oldOwned != null && oldOwned.archivedAt != null) {
      throw const TransactionStorageException(
        errorCode: 'ACCOUNT_ARCHIVED',
        message: '已归档账户的历史流水仅允许修改备注',
      );
    }
    final oldBound = oldAccountId == null ? null : boundById[oldAccountId];
    if (oldBound != null && oldBound.archivedAt != null && financialChanged) {
      throw const TransactionStorageException(
        errorCode: 'ACCOUNT_ARCHIVED',
        message: '已归档账户的历史流水仅允许修改备注',
      );
    }

    if (newOwned != null) {
      if (newOwned.archivedAt != null && financialChanged) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_ARCHIVED',
          message: '不能将流水换入已归档账户',
        );
      }
      if (ledgerHasBindings && !boundById.containsKey(newAccountId)) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_NOT_BOUND_TO_LEDGER',
          message: '该账户尚未绑定到当前账本，请先在账本详情中绑定',
        );
      }
      final balanceInput = BalanceAccountInput(
        id: newOwned.id,
        accountGroup: newOwned.accountGroup,
        includeInNetWorth: newOwned.includeInNetWorth,
        openingBalanceCent: newOwned.openingBalanceCent,
        openingEffectiveDate: newOwned.openingEffectiveDate,
        archivedAt: newOwned.archivedAt,
        deletedAt: newOwned.deletedAt,
      );
      if (AccountBalanceEngine.isDateBeforeOpeningEffectiveDate(
        account: balanceInput,
        bizDate: newBizDate,
      )) {
        throw const TransactionStorageException(
          errorCode: 'OPENING_EFFECTIVE_DATE_VIOLATION',
          message: '记账日期早于该账户期初生效日',
        );
      }
      return newOwned;
    }

    final newBound = boundById[newAccountId];
    if (newBound == null) {
      if (!switched && !financialChanged) {
        return null; // note-only edit on an unbound historical member account
      }
      throw const TransactionStorageException(
        errorCode: 'FOREIGN_ACCOUNT_FORBIDDEN',
        message: '无权使用未绑定到当前账本的他人账户',
      );
    }
    if (!allowMemberInflow) {
      throw const TransactionStorageException(
        errorCode: 'ACCOUNT_INFLOW_ONLY',
        message: '他人绑定账户仅支持查看与转入资金，不支持支出或转出',
      );
    }
    if (newBound.archivedAt != null && financialChanged) {
      throw const TransactionStorageException(
        errorCode: 'ACCOUNT_ARCHIVED',
        message: '该成员账户已归档，不可变更金额或日期',
      );
    }
    return null;
  }

  /// Resolves an account for ledger-scope writes.
  /// Returns the owned [LocalAccount] when the account belongs to [userId],
  /// or `null` when it is a same-ledger member's bound account allowed for inflow.
  Future<LocalAccount?> _resolveLedgerWritableAccount({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String accountId,
    required String bizDate,
    required bool allowMemberInflow,
    bool allowInvestment = false,
  }) async {
    final boundRows =
        await (_db.select(_db.localLedgerBoundAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.ledgerId.equals(ledgerId),
            ))
            .get();
    final ledgerHasBindings = boundRows.isNotEmpty;
    LocalLedgerBoundAccount? matchedBound;
    for (final b in boundRows) {
      if (b.accountId == accountId) {
        matchedBound = b;
        break;
      }
    }

    final owned = await _findOwnedAccountOrNull(instanceId, userId, accountId);
    if (owned != null) {
      // 投资理财账户可绑定账本并参与账本内转账（买入/卖出），
      // 但不可记入账本的支出/收入/退款流水（docs/design.md §5.3）。
      if (!allowInvestment && owned.accountGroup == 'investment') {
        throw const TransactionStorageException(
          errorCode: 'VALIDATION_FAILED',
          message: '投资理财账户不可记入账本收支流水',
        );
      }
      if (ledgerHasBindings && matchedBound == null) {
        throw const TransactionStorageException(
          errorCode: 'ACCOUNT_NOT_BOUND_TO_LEDGER',
          message: '该账户尚未绑定到当前账本，请先在账本详情中绑定',
        );
      }
      return _findOwnedActiveAccount(
        instanceId,
        userId,
        accountId,
        bizDate: bizDate,
      );
    }

    // Foreign account path: only allowed if bound to ledger AND inflow-permitted
    if (matchedBound == null) {
      throw const TransactionStorageException(
        errorCode: 'FOREIGN_ACCOUNT_FORBIDDEN',
        message: '无权使用未绑定到当前账本的他人账户',
      );
    }
    if (!allowMemberInflow) {
      throw const TransactionStorageException(
        errorCode: 'ACCOUNT_INFLOW_ONLY',
        message: '他人绑定账户仅支持查看与转入资金，不支持支出或转出',
      );
    }
    if (matchedBound.archivedAt != null) {
      throw const TransactionStorageException(
        errorCode: 'ACCOUNT_ARCHIVED',
        message: '该成员账户已归档，不可转入资金',
      );
    }
    return null;
  }

  Future<LocalAccount> _findOwnedActiveAccount(
    String instanceId,
    String userId,
    String accountId, {
    required String bizDate,
  }) async {
    final account =
        await (_db.select(_db.localAccounts)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(accountId),
            ))
            .getSingleOrNull();
    if (account == null || account.deletedAt != null) {
      throw const TransactionStorageException(
        errorCode: 'RESOURCE_NOT_FOUND',
        message: '账户不存在',
      );
    }
    if (account.archivedAt != null) {
      throw const TransactionStorageException(
        errorCode: 'ACCOUNT_ARCHIVED',
        message: '已归档账户不可新增流水',
      );
    }
    final balanceInput = BalanceAccountInput(
      id: account.id,
      accountGroup: account.accountGroup,
      includeInNetWorth: account.includeInNetWorth,
      openingBalanceCent: account.openingBalanceCent,
      openingEffectiveDate: account.openingEffectiveDate,
      archivedAt: account.archivedAt,
      deletedAt: account.deletedAt,
    );
    if (AccountBalanceEngine.isDateBeforeOpeningEffectiveDate(
      account: balanceInput,
      bizDate: bizDate,
    )) {
      throw const TransactionStorageException(
        errorCode: 'OPENING_EFFECTIVE_DATE_VIOLATION',
        message: '记账日期早于该账户期初生效日',
      );
    }
    return account;
  }

  Future<void> _incrementLocalAccountBalanceVersion(
    String instanceId,
    String userId,
    LocalAccount account,
    String timestamp,
  ) async {
    final nextVersion =
        (BigInt.parse(account.accountBalanceVersion) + BigInt.one).toString();
    await (_db.update(_db.localAccounts)..where(
          (t) =>
              t.instanceId.equals(instanceId) &
              t.userId.equals(userId) &
              t.id.equals(account.id),
        ))
        .write(
          LocalAccountsCompanion(
            accountBalanceVersion: Value(nextVersion),
            updatedAt: Value(timestamp),
          ),
        );
  }

  static void _validateRealBizDate(String bizDate) {
    if (!CashewClock.isValidRealIsoDate(bizDate)) {
      throw TransactionStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '业务日期无效：$bizDate',
      );
    }
  }

  static void _validateAmount(int amountCent) {
    if (amountCent < minPositiveAmountCent ||
        amountCent > maxPositiveAmountCent) {
      throw const TransactionStorageException(
        errorCode: 'AMOUNT_OUT_OF_RANGE',
        message: '金额需在 ¥0.01 至 ¥999,999,999.99 之间',
      );
    }
  }

  static String? _normalizeNote(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 500) {
      throw const TransactionStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '备注最多 500 字',
      );
    }
    return trimmed;
  }

  Future<void> _validateSavingPlanLink({
    required String instanceId,
    required String userId,
    required String savingPlanId,
    required String targetAccountId,
    required String bizDate,
  }) async {
    final plan =
        await (_db.select(_db.localSavingPlans)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.userId.equals(userId) &
                  t.id.equals(savingPlanId),
            ))
            .getSingleOrNull();
    if (plan == null || plan.deletedAt != null) {
      throw const TransactionStorageException(
        errorCode: 'RESOURCE_NOT_FOUND',
        message: '存钱计划不存在',
      );
    }
    if (plan.status != 'active') {
      throw const TransactionStorageException(
        errorCode: 'SAVING_PLAN_ARCHIVED',
        message: '已归档存钱计划不可新增关联',
      );
    }
    if (bizDate.compareTo(plan.startDate) < 0 ||
        (plan.endDate != null && bizDate.compareTo(plan.endDate!) > 0)) {
      throw const TransactionStorageException(
        errorCode: 'SAVING_PLAN_DATE_OUT_OF_RANGE',
        message: '业务日期不在存钱计划起止范围内',
      );
    }
    if (plan.accountId != targetAccountId) {
      throw const TransactionStorageException(
        errorCode: 'SAVING_PLAN_ACCOUNT_MISMATCH',
        message: '资金到达账户与存钱计划绑定账户不一致',
      );
    }
  }

  static String? _normalizeBizTime(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (!_bizTimeRegex.hasMatch(trimmed)) {
      throw const TransactionStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '时间格式需为 HH:mm',
      );
    }
    return trimmed;
  }
}
