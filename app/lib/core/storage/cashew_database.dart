import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

part 'cashew_database.g.dart';

/// Device-local UI preferences ONLY (never synced across devices; docs/design.md §3.3).
class LocalPreferences extends Table {
  TextColumn get prefKey => text()();
  TextColumn get prefValue => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {prefKey};
}

/// Authenticated session & server instance binding strictly isolated by (instance_id, user_id).
class ServerSessions extends Table {
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get serverUrl => text()();
  TextColumn get email => text()();
  TextColumn get nickname => text()();
  BoolColumn get isAdmin => boolean().withDefault(const Constant(false))();
  TextColumn get userCreatedAt => text()();
  TextColumn get syncEpoch => text()();
  TextColumn get authEpoch => text()();
  IntColumn get protocolVersion => integer()();
  TextColumn get minimumClientVersion => text()();
  TextColumn get accessToken => text()();
  TextColumn get refreshToken => text()();
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
  TextColumn get updatedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId};
}

/// Dual-domain sync cursors isolated by (instance_id, user_id, scope_key, sync_epoch, membership_epoch).
class SyncCursors extends Table {
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get scopeKey => text()(); // 'user' or ledger_id
  TextColumn get scope => text()(); // 'user' | 'ledger'
  TextColumn get ledgerId => text().nullable()();
  TextColumn get syncEpoch => text()();
  TextColumn get membershipEpoch => text().withDefault(const Constant('0'))();
  TextColumn get contentEpoch => text().withDefault(const Constant('0'))();
  TextColumn get lastSeq => text().withDefault(const Constant('0'))();
  TextColumn get lastSyncedAt => text().nullable()();
  TextColumn get lastSyncStatus =>
      text().withDefault(const Constant('initial'))();

  @override
  Set<Column<Object>> get primaryKey => {
    instanceId,
    userId,
    scopeKey,
    syncEpoch,
    membershipEpoch,
  };

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
  ];
}

/// Local copy of user's active ledgers bound to (instance_id, user_id).
class LocalLedgers extends Table {
  TextColumn get id => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get ledgerType => text()();
  TextColumn get coverKey => text()();
  BoolColumn get isInitial => boolean().withDefault(const Constant(false))();
  TextColumn get ledgerVersion => text()();
  TextColumn get contentEpoch => text()();
  TextColumn get role => text()();
  TextColumn get membershipStatus => text()();
  TextColumn get membershipEpoch => text()();
  TextColumn get hiddenAt => text().nullable()();
  TextColumn get joinedAt => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
  ];
}

/// Local copy of two-level ledger categories with strict FK to local_ledgers & parent category.
class LocalCategories extends Table {
  TextColumn get id => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get ledgerId => text()();
  TextColumn get kind => text()(); // 'expense' | 'income'
  TextColumn get parentId => text().nullable()();
  TextColumn get name => text()();
  TextColumn get icon => text()();
  IntColumn get sort => integer().withDefault(const Constant(0))();
  TextColumn get archivedAt => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get lastSeq => text()();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    'CHECK (parent_id IS NULL OR parent_id <> id)',
    'FOREIGN KEY (instance_id, user_id, ledger_id) REFERENCES local_ledgers (instance_id, user_id, id) ON DELETE CASCADE',
    'FOREIGN KEY (instance_id, user_id, parent_id) REFERENCES local_categories (instance_id, user_id, id)',
  ];
}

/// Local copy of user's personal-domain accounts bound to (instance_id, user_id).
class LocalAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get accountGroup => text()(); // 'fund' | 'credit' | 'investment'
  TextColumn get subType => text()();
  TextColumn get iconKey => text()();
  TextColumn get name => text()();
  TextColumn get note => text().nullable()();
  BoolColumn get includeInNetWorth =>
      boolean().withDefault(const Constant(true))();
  IntColumn get openingBalanceCent =>
      integer().withDefault(const Constant(0))();
  TextColumn get openingEffectiveDate => text().nullable()();
  TextColumn get accountBalanceVersion =>
      text().withDefault(const Constant('1'))();
  IntColumn get sort => integer().withDefault(const Constant(0))();
  IntColumn get creditLimitCent => integer().nullable()();
  IntColumn get statementDay => integer().nullable()();
  TextColumn get dueDayRuleType => text().nullable()();
  IntColumn get dueDayRuleValue => integer().nullable()();
  TextColumn get statementDayInclusion => text().nullable()();
  TextColumn get debtBaselineState => text().nullable()();
  TextColumn get baselineStatementDate => text().nullable()();
  IntColumn get openingBilledDebtCent => integer().nullable()();
  TextColumn get archivedAt => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get lastSeq => text().withDefault(const Constant('0'))();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    "CHECK (account_group IN ('fund', 'credit', 'investment'))",
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
  ];
}

/// Local copy of all 4 transaction forms + shared-ledger masked projection (Ticket 05).
class LocalTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get scope => text()(); // 'ledger' | 'user'
  TextColumn get ownerUserId => text()();
  TextColumn get ledgerId => text().nullable()();
  BoolColumn get authorDetached =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get accountMasked =>
      boolean().withDefault(const Constant(false))();
  TextColumn get type =>
      text()(); // 'expense' | 'income' | 'refund' | 'transfer'
  IntColumn get amountCent => integer()();
  TextColumn get accountId => text().nullable()();
  TextColumn get toAccountId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get originalTransactionId => text().nullable()();
  TextColumn get recurringTaskId => text().nullable()();
  TextColumn get plannedOccurrence => text().nullable()();
  TextColumn get savingPlanId => text().nullable()();
  TextColumn get originLedgerId => text().nullable()();
  TextColumn get originTransactionId => text().nullable()();
  TextColumn get detachedLedgerName => text().nullable()();
  TextColumn get detachedCategoryName => text().nullable()();
  TextColumn get detachedAt => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get importSourceId => text().nullable()();
  TextColumn get bizDate => text()(); // YYYY-MM-DD (Asia/Shanghai)
  TextColumn get bizTime => text().nullable()(); // HH:mm or null
  TextColumn get createdBy => text()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get lastSeq => text().withDefault(const Constant('0'))();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    "CHECK (scope IN ('ledger', 'user'))",
    "CHECK (type IN ('expense', 'income', 'refund', 'transfer'))",
    'CHECK (amount_cent >= 1 AND amount_cent <= 99999999999)',
    'CHECK (to_account_id IS NULL OR account_id <> to_account_id)',
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
    'FOREIGN KEY (instance_id, user_id, ledger_id) REFERENCES local_ledgers (instance_id, user_id, id)',
    'FOREIGN KEY (instance_id, user_id, category_id) REFERENCES local_categories (instance_id, user_id, id)',
  ];
}

/// Local projection of accounts bound to a ledger (own + read-only member accounts).
class LocalLedgerBoundAccounts extends Table {
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get ledgerId => text()();
  TextColumn get accountId => text()();
  TextColumn get ownerUserId => text()();
  TextColumn get ownerNickname => text()();
  TextColumn get boundByUserId => text()();
  TextColumn get accountGroup => text()();
  TextColumn get subType => text()();
  TextColumn get iconKey => text()();
  TextColumn get name => text()();
  TextColumn get note => text().nullable()();
  IntColumn get currentBalanceCent => integer().withDefault(const Constant(0))();
  IntColumn get creditLimitCent => integer().nullable()();
  TextColumn get archivedAt => text().nullable()();
  TextColumn get createdAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {
    instanceId,
    userId,
    ledgerId,
    accountId,
  };

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (instance_id, user_id, ledger_id) REFERENCES local_ledgers (instance_id, user_id, id) ON DELETE CASCADE',
  ];
}

/// Entity-dependency Outbox for offline-first dual-domain sync (Tickets 04-07).
class OutboxMutations extends Table {
  TextColumn get mutationId => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get scope => text()(); // 'user' | 'ledger'
  TextColumn get entityType => text()();
  TextColumn get operation =>
      text()(); // 'create' | 'update' | 'archive' | 'delete'
  TextColumn get entityId => text()();
  TextColumn get ledgerId => text().nullable()();
  TextColumn get dependsOnJson => text().withDefault(const Constant('[]'))();
  TextColumn get payloadJson => text()();
  TextColumn get payloadHash => text().withDefault(const Constant(''))();
  TextColumn get membershipEpoch => text().nullable()();
  TextColumn get contentEpoch => text().nullable()();
  TextColumn get baseSeq => text().nullable()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastErrorCode => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {mutationId};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
  ];
}

/// Persisted conflict & isolated drafts for Pending Sync resolution (Ticket 07, §6.4 / §6.7).
class SyncConflictDrafts extends Table {
  TextColumn get draftId => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get originalMutationId => text().nullable()();
  TextColumn get category =>
      text()(); // 'network_failure' | 'auth_or_epoch' | 'business_conflict'
  TextColumn get scope => text()(); // 'user' | 'ledger'
  TextColumn get entityType => text()(); // 'account' | 'transaction'
  TextColumn get operation =>
      text()(); // 'create' | 'update' | 'archive' | 'delete'
  TextColumn get entityId => text()();
  TextColumn get ledgerId => text().nullable()();
  TextColumn get localPayloadJson => text()();
  TextColumn get serverRecordJson => text().nullable()();
  BoolColumn get serverDeleted =>
      boolean().withDefault(const Constant(false))();
  TextColumn get serverLatestSeq => text().nullable()();
  TextColumn get errorCode => text()();
  TextColumn get errorMessage => text()();
  BoolColumn get retryable => boolean().withDefault(const Constant(false))();
  TextColumn get status => text().withDefault(
    const Constant('open'),
  )(); // 'open' | 'resolved' | 'discarded'
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {draftId};

  @override
  List<String> get customConstraints => [
    "CHECK (category IN ('network_failure', 'auth_or_epoch', 'business_conflict'))",
    "CHECK (status IN ('open', 'resolved', 'discarded'))",
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
  ];
}

class LocalRecurringTasks extends Table {
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get id => text()();
  TextColumn get ledgerId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get accountId => text()();
  TextColumn get toAccountId => text().nullable()();
  TextColumn get recordJson => text()();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
    'FOREIGN KEY (instance_id, user_id, ledger_id) REFERENCES local_ledgers (instance_id, user_id, id)',
    'FOREIGN KEY (instance_id, user_id, category_id) REFERENCES local_categories (instance_id, user_id, id)',
  ];
}

/// Personal-domain saving plans (`docs/design.md` §5.7 / §10).
class LocalSavingPlans extends Table {
  TextColumn get id => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('compass'))();
  IntColumn get targetAmountCent => integer()();
  TextColumn get accountId => text().nullable()();
  TextColumn get startDate => text()(); // YYYY-MM-DD
  TextColumn get endDate => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get lastSeq => text().withDefault(const Constant('0'))();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    "CHECK (status IN ('active', 'archived'))",
    'CHECK (target_amount_cent > 0)',
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
    'FOREIGN KEY (instance_id, user_id, account_id) REFERENCES local_accounts (instance_id, user_id, id)',
  ];
}

/// Personal-domain target-balance reconciliation adjustments (`docs/design.md` §5.5 / §8.2).
class LocalAccountAdjustments extends Table {
  TextColumn get id => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get accountId => text()();
  IntColumn get deltaCent => integer()();
  IntColumn get targetBalanceCent => integer()();
  TextColumn get effectiveDate => text()(); // YYYY-MM-DD
  TextColumn get reason => text().nullable()();
  TextColumn get baselineAccountVersion =>
      text().withDefault(const Constant('1'))();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get lastSeq => text().withDefault(const Constant('0'))();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    'CHECK (delta_cent <> 0)',
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
    'FOREIGN KEY (instance_id, user_id, account_id) REFERENCES local_accounts (instance_id, user_id, id)',
  ];
}

/// Personal-domain investment market-value re-estimations (`docs/design.md` §5.8).
class LocalAccountValuations extends Table {
  TextColumn get id => text()();
  TextColumn get instanceId => text()();
  TextColumn get userId => text()();
  TextColumn get accountId => text()();
  IntColumn get deltaCent => integer()();
  IntColumn get targetBalanceCent => integer()();
  TextColumn get effectiveDate => text()(); // YYYY-MM-DD
  TextColumn get reason => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get lastSeq => text().withDefault(const Constant('0'))();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, userId, id};

  @override
  List<String> get customConstraints => [
    'CHECK (delta_cent <> 0)',
    'FOREIGN KEY (instance_id, user_id) REFERENCES server_sessions (instance_id, user_id) ON DELETE CASCADE',
    'FOREIGN KEY (instance_id, user_id, account_id) REFERENCES local_accounts (instance_id, user_id, id)',
  ];
}

typedef TestUpgradeCallback = Future<void> Function(
  Migrator migrator,
  int from,
  int to,
);

@DriftDatabase(
  tables: [
    LocalPreferences,
    ServerSessions,
    SyncCursors,
    LocalLedgers,
    LocalLedgerBoundAccounts,
    LocalCategories,
    LocalAccounts,
    LocalTransactions,
    LocalRecurringTasks,
    LocalSavingPlans,
    LocalAccountAdjustments,
    LocalAccountValuations,
    OutboxMutations,
    SyncConflictDrafts,
  ],
)
class CashewDatabase extends _$CashewDatabase {
  CashewDatabase._(
    super.executor, [
    this._overrideSchemaVersion,
    this._onTestUpgrade,
  ]);

  static const int currentSchemaVersion = 12;

  final int? _overrideSchemaVersion;
  final TestUpgradeCallback? _onTestUpgrade;

  factory CashewDatabase.openFile(File file) {
    return CashewDatabase._(NativeDatabase(file));
  }

  factory CashewDatabase.openFileInBackground(File file) {
    return CashewDatabase._(NativeDatabase.createInBackground(file));
  }

  factory CashewDatabase.inMemory() {
    return CashewDatabase._(NativeDatabase.memory());
  }

  factory CashewDatabase.openFileForMigrationTest(
    File file, {
    required int overrideSchemaVersion,
    required TestUpgradeCallback onTestUpgrade,
  }) {
    return CashewDatabase._(
      NativeDatabase(file),
      overrideSchemaVersion,
      onTestUpgrade,
    );
  }

  static File databaseFileForInstance(Directory rootDir, String instanceId) {
    final sanitized = instanceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File(p.join(rootDir.path, 'cashew_$sanitized.sqlite'));
  }

  @override
  int get schemaVersion => _overrideSchemaVersion ?? currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(localAccounts);
      }
      if (from < 3) {
        await m.createTable(localTransactions);
        await m.addColumn(outboxMutations, outboxMutations.payloadHash);
        await m.addColumn(outboxMutations, outboxMutations.membershipEpoch);
        await m.addColumn(outboxMutations, outboxMutations.contentEpoch);
        await m.addColumn(outboxMutations, outboxMutations.baseSeq);
        await m.addColumn(outboxMutations, outboxMutations.retryCount);
        await m.addColumn(outboxMutations, outboxMutations.lastErrorCode);
      }
      if (from < 4) {
        await m.createTable(syncConflictDrafts);
      }
      if (from < 5) {
        await m.createTable(localRecurringTasks);
        // Prior clients advanced the personal cursor without storing task records.
        await customStatement(
          "UPDATE sync_cursors SET last_seq = '0' WHERE scope = 'user'",
        );
      }
      if (from < 6) {
        await m.createTable(localSavingPlans);
        await m.createTable(localAccountAdjustments);
        // Reset user cursor so upgrades from v5 pull existing saving plans & adjustments.
        await customStatement(
          "UPDATE sync_cursors SET last_seq = '0' WHERE scope = 'user'",
        );
      }
      if (from >= 6 && from < 8) {
        // dev shipped v6/v7 with local_adjustments; the prototype branch
        // shipped v6 with local_account_adjustments. Preserve both histories.
        final tables = (await customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ).get()).map((row) => row.read<String>('name')).toSet();
        if (tables.contains('local_adjustments')) {
          await customStatement(
            'ALTER TABLE local_adjustments RENAME TO local_account_adjustments',
          );
        }
        await m.alterTable(TableMigration(localAccountAdjustments));
        if (tables.contains('local_saving_plans')) {
          // Preserve rows while adopting defaults required by offline writes.
          await m.alterTable(TableMigration(localSavingPlans));
        } else {
          await m.createTable(localSavingPlans);
        }
      }
      if (from >= 2 && from < 9) {
        await customStatement(
          "UPDATE local_accounts SET account_group = 'fund', sub_type = 'cash', icon_key = 'cash' "
          "WHERE account_group = 'prepaid' "
          "OR (account_group = 'fund' AND sub_type NOT IN ('cash', 'wechat', 'alipay', 'bank_card'))",
        );
        await customStatement(
          "UPDATE local_accounts SET sub_type = 'credit_card', icon_key = 'bank_cmb' "
          "WHERE account_group = 'credit' "
          "AND sub_type NOT IN ('credit_card', 'huabei', 'jiebei', 'jd_baitiao', 'meituan_yuefu', 'douyin_yuefu', 'wechat_fenfu')",
        );
        await m.alterTable(TableMigration(localAccounts));
      }
      if (from < 10) {
        await m.createTable(localLedgerBoundAccounts);
        if (from >= 3) {
          await m.alterTable(TableMigration(localTransactions));
        }
      }
      if (from < 11 && from >= 5) {
        // Drop hard local_accounts FK on local_recurring_tasks so tasks targeting
        // another member's bound account in a shared ledger sync cleanly.
        await m.alterTable(TableMigration(localRecurringTasks));
      }
      if (from < 12) {
        await m.createTable(localAccountValuations);
        if (from >= 2) {
          await m.alterTable(TableMigration(localAccounts));
        }
      }
      if (_onTestUpgrade != null) {
        await _onTestUpgrade(m, from, to);
      }
      await _createIndexes();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _createIndexes() async {
    // Mirrors PostgreSQL UNIQUE NULLS NOT DISTINCT (ledger_id, kind, parent_id, name) WHERE deleted_at IS NULL
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_local_categories_active_name '
      "ON local_categories (instance_id, user_id, ledger_id, kind, COALESCE(parent_id, ''), name) "
      'WHERE deleted_at IS NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_categories_ledger_parent '
      'ON local_categories (instance_id, user_id, ledger_id, parent_id)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_local_accounts_active_name '
      'ON local_accounts (instance_id, user_id, name) '
      'WHERE deleted_at IS NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_accounts_user_sort '
      'ON local_accounts (instance_id, user_id, sort, created_at, id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_outbox_status_created '
      'ON outbox_mutations (instance_id, user_id, status, created_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_transactions_ledger_sort '
      'ON local_transactions (instance_id, user_id, ledger_id, biz_date DESC, biz_time DESC, created_at DESC, id DESC) '
      'WHERE deleted_at IS NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_transactions_account '
      'ON local_transactions (instance_id, user_id, account_id, biz_date) '
      'WHERE deleted_at IS NULL AND account_id IS NOT NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_transactions_to_account '
      'ON local_transactions (instance_id, user_id, to_account_id, biz_date) '
      'WHERE deleted_at IS NULL AND to_account_id IS NOT NULL',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_local_transactions_personal_archive '
      'ON local_transactions (instance_id, user_id, owner_user_id, origin_ledger_id, origin_transaction_id) '
      "WHERE scope = 'user' AND origin_transaction_id IS NOT NULL",
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sync_conflict_drafts_open '
      'ON sync_conflict_drafts (instance_id, user_id, status, category, created_at)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_local_saving_plans_active_name '
      'ON local_saving_plans (instance_id, user_id, name) '
      'WHERE deleted_at IS NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_account_valuations_account '
      'ON local_account_valuations (instance_id, user_id, account_id, effective_date) '
      'WHERE deleted_at IS NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_account_adjustments_account '
      'ON local_account_adjustments (instance_id, user_id, account_id, effective_date) '
      'WHERE deleted_at IS NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_transactions_active_sort '
      'ON local_transactions (instance_id, user_id, biz_date DESC, biz_time DESC, created_at DESC, id DESC) '
      'WHERE deleted_at IS NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_transactions_original '
      'ON local_transactions (instance_id, user_id, original_transaction_id) '
      'WHERE deleted_at IS NULL AND original_transaction_id IS NOT NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_transactions_category '
      'ON local_transactions (instance_id, user_id, category_id) '
      'WHERE deleted_at IS NULL AND category_id IS NOT NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_outbox_entity_status '
      'ON outbox_mutations (instance_id, user_id, entity_type, entity_id, status)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_local_recurring_tasks_ledger '
      'ON local_recurring_tasks (instance_id, user_id, ledger_id)',
    );
  }

  Future<bool> isForeignKeysEnabled() async {
    final rows = await customSelect('PRAGMA foreign_keys').get();
    if (rows.isEmpty) return false;
    return rows.first.read<int>('foreign_keys') == 1;
  }

  Future<List<Map<String, Object?>>> runForeignKeyCheck() async {
    final rows = await customSelect('PRAGMA foreign_key_check').get();
    return rows.map((r) => Map<String, Object?>.from(r.data)).toList();
  }
}
