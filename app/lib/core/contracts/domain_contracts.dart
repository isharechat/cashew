import 'primitives.dart';

class LedgerDto {
  const LedgerDto({
    required this.id,
    required this.name,
    required this.ledgerType,
    required this.coverKey,
    required this.isInitial,
    required this.ledgerVersion,
    required this.contentEpoch,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
  });

  final String id;
  final String name;
  final String ledgerType;
  final String coverKey;
  final bool isInitial;
  final String ledgerVersion;
  final String contentEpoch;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  factory LedgerDto.fromJson(Map<String, dynamic> json) {
    return LedgerDto(
      id: json['id'] as String,
      name: json['name'] as String,
      ledgerType: json['ledger_type'] as String,
      coverKey: json['cover_key'] as String,
      isInitial: json['is_initial'] as bool,
      ledgerVersion: Uint64String.requireValid(
        json['ledger_version'] as String,
        fieldName: 'ledger_version',
      ),
      contentEpoch: Uint64String.requireValid(
        json['content_epoch'] as String,
        fieldName: 'content_epoch',
      ),
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'ledger_type': ledgerType,
    'cover_key': coverKey,
    'is_initial': isInitial,
    'ledger_version': ledgerVersion,
    'content_epoch': contentEpoch,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };
}

class LedgerMemberDto {
  const LedgerMemberDto({
    required this.ledgerId,
    required this.userId,
    required this.nickname,
    required this.role,
    required this.status,
    required this.membershipEpoch,
    required this.hiddenAt,
    required this.joinedAt,
  });

  final String ledgerId;
  final String userId;
  final String nickname;
  final String role;
  final String status;
  final String membershipEpoch;
  final String? hiddenAt;
  final String joinedAt;

  factory LedgerMemberDto.fromJson(Map<String, dynamic> json) {
    return LedgerMemberDto(
      ledgerId: json['ledger_id'] as String,
      userId: json['user_id'] as String,
      nickname: json['nickname'] as String,
      role: json['role'] as String,
      status: json['status'] as String,
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
        fieldName: 'membership_epoch',
      ),
      hiddenAt: json['hidden_at'] as String?,
      joinedAt: json['joined_at'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'ledger_id': ledgerId,
    'user_id': userId,
    'nickname': nickname,
    'role': role,
    'status': status,
    'membership_epoch': membershipEpoch,
    'hidden_at': hiddenAt,
    'joined_at': joinedAt,
  };
}

class LedgerSummaryDto {
  const LedgerSummaryDto({required this.ledger, required this.membership});

  final LedgerDto ledger;
  final LedgerMemberDto membership;

  factory LedgerSummaryDto.fromJson(Map<String, dynamic> json) {
    return LedgerSummaryDto(
      ledger: LedgerDto.fromJson(
        Map<String, dynamic>.from(json['ledger'] as Map<dynamic, dynamic>),
      ),
      membership: LedgerMemberDto.fromJson(
        Map<String, dynamic>.from(json['membership'] as Map<dynamic, dynamic>),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'ledger': ledger.toJson(),
    'membership': membership.toJson(),
  };
}

class LedgerListResponse {
  const LedgerListResponse({required this.ledgers});

  final List<LedgerSummaryDto> ledgers;

  factory LedgerListResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['ledgers'] as List<dynamic>;
    return LedgerListResponse(
      ledgers: raw
          .map(
            (e) => LedgerSummaryDto.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'ledgers': ledgers.map((e) => e.toJson()).toList(),
  };
}

class CategoryDto {
  const CategoryDto({
    required this.id,
    required this.ledgerId,
    required this.kind,
    required this.parentId,
    required this.name,
    required this.icon,
    required this.sort,
    required this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.lastSeq,
  });

  final String id;
  final String ledgerId;
  final String kind;
  final String? parentId;
  final String name;
  final String icon;
  final int sort;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;

  factory CategoryDto.fromJson(Map<String, dynamic> json) {
    return CategoryDto(
      id: json['id'] as String,
      ledgerId: json['ledger_id'] as String,
      kind: json['kind'] as String,
      parentId: json['parent_id'] as String?,
      name: json['name'] as String,
      icon: json['icon'] as String,
      sort: json['sort'] as int,
      archivedAt: json['archived_at'] as String?,
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
      lastSeq: Uint64String.requireValid(
        json['last_seq'] as String,
        fieldName: 'last_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'ledger_id': ledgerId,
    'kind': kind,
    'parent_id': parentId,
    'name': name,
    'icon': icon,
    'sort': sort,
    'archived_at': archivedAt,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'last_seq': lastSeq,
  };
}

class CategoryArchiveResponse {
  const CategoryArchiveResponse({
    required this.category,
    required this.cascadedChildIds,
    required this.pausedRecurringTaskIds,
  });

  final CategoryDto category;
  final List<String> cascadedChildIds;
  final List<String> pausedRecurringTaskIds;

  factory CategoryArchiveResponse.fromJson(Map<String, dynamic> json) {
    return CategoryArchiveResponse(
      category: CategoryDto.fromJson(
        Map<String, dynamic>.from(json['category'] as Map<dynamic, dynamic>),
      ),
      cascadedChildIds: (json['cascaded_child_ids'] as List<dynamic>)
          .map((e) => e as String)
          .toList(growable: false),
      pausedRecurringTaskIds:
          (json['paused_recurring_task_ids'] as List<dynamic>)
              .map((e) => e as String)
              .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
    'category': category.toJson(),
    'cascaded_child_ids': cascadedChildIds,
    'paused_recurring_task_ids': pausedRecurringTaskIds,
  };
}

class CategoryListResponse {
  const CategoryListResponse({required this.categories});

  final List<CategoryDto> categories;

  factory CategoryListResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['categories'] as List<dynamic>;
    return CategoryListResponse(
      categories: raw
          .map(
            (e) => CategoryDto.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'categories': categories.map((e) => e.toJson()).toList(),
  };
}

class CreditCardDueDayRule {
  const CreditCardDueDayRule({required this.ruleType, required this.value});

  final String ruleType;
  final int value;

  factory CreditCardDueDayRule.fromJson(Map<String, dynamic> json) {
    return CreditCardDueDayRule(
      ruleType: json['rule_type'] as String,
      value: json['value'] as int,
    );
  }

  Map<String, dynamic> toJson() => {'rule_type': ruleType, 'value': value};
}

class AccountDto {
  const AccountDto({
    required this.id,
    required this.userId,
    required this.accountGroup,
    required this.subType,
    required this.iconKey,
    required this.name,
    required this.note,
    required this.includeInNetWorth,
    required this.openingBalanceCent,
    required this.openingEffectiveDate,
    required this.accountBalanceVersion,
    required this.sort,
    required this.creditLimitCent,
    required this.statementDay,
    required this.dueDayRule,
    required this.statementDayInclusion,
    required this.debtBaselineState,
    required this.baselineStatementDate,
    required this.openingBilledDebtCent,
    required this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.lastSeq,
  });

  final String id;
  final String userId;
  final String accountGroup;
  final String subType;
  final String iconKey;
  final String name;
  final String? note;
  final bool includeInNetWorth;
  final int openingBalanceCent;
  final String? openingEffectiveDate;
  final String accountBalanceVersion;
  final int sort;
  final int? creditLimitCent;
  final int? statementDay;
  final CreditCardDueDayRule? dueDayRule;
  final String? statementDayInclusion;
  final String? debtBaselineState;
  final String? baselineStatementDate;
  final int? openingBilledDebtCent;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;

  factory AccountDto.fromJson(Map<String, dynamic> json) {
    return AccountDto(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      accountGroup: json['account_group'] as String,
      subType: json['sub_type'] as String,
      iconKey: json['icon_key'] as String,
      name: json['name'] as String,
      note: json['note'] as String?,
      includeInNetWorth: json['include_in_net_worth'] as bool,
      openingBalanceCent: json['opening_balance_cent'] as int,
      openingEffectiveDate: json['opening_effective_date'] as String?,
      accountBalanceVersion: Uint64String.requireValid(
        json['account_balance_version'] as String,
        fieldName: 'account_balance_version',
      ),
      sort: json['sort'] as int,
      creditLimitCent: json['credit_limit_cent'] as int?,
      statementDay: json['statement_day'] as int?,
      dueDayRule: json['due_day_rule'] == null
          ? null
          : CreditCardDueDayRule.fromJson(
              Map<String, dynamic>.from(
                json['due_day_rule'] as Map<dynamic, dynamic>,
              ),
            ),
      statementDayInclusion: json['statement_day_inclusion'] as String?,
      debtBaselineState: json['debt_baseline_state'] as String?,
      baselineStatementDate: json['baseline_statement_date'] as String?,
      openingBilledDebtCent: json['opening_billed_debt_cent'] as int?,
      archivedAt: json['archived_at'] as String?,
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
      lastSeq: Uint64String.requireValid(
        json['last_seq'] as String,
        fieldName: 'last_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'account_group': accountGroup,
    'sub_type': subType,
    'icon_key': iconKey,
    'name': name,
    'note': note,
    'include_in_net_worth': includeInNetWorth,
    'opening_balance_cent': openingBalanceCent,
    'opening_effective_date': openingEffectiveDate,
    'account_balance_version': accountBalanceVersion,
    'sort': sort,
    'credit_limit_cent': creditLimitCent,
    'statement_day': statementDay,
    'due_day_rule': dueDayRule?.toJson(),
    'statement_day_inclusion': statementDayInclusion,
    'debt_baseline_state': debtBaselineState,
    'baseline_statement_date': baselineStatementDate,
    'opening_billed_debt_cent': openingBilledDebtCent,
    'archived_at': archivedAt,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'last_seq': lastSeq,
  };
}

class AccountAdjustmentDto {
  const AccountAdjustmentDto({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.deltaCent,
    required this.targetBalanceCent,
    required this.effectiveDate,
    required this.reason,
    required this.baselineAccountVersion,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.lastSeq,
  });

  final String id;
  final String userId;
  final String accountId;
  final String deltaCent;
  final String targetBalanceCent;
  final String effectiveDate;
  final String? reason;
  final String baselineAccountVersion;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;

  factory AccountAdjustmentDto.fromJson(Map<String, dynamic> json) {
    return AccountAdjustmentDto(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      accountId: json['account_id'] as String,
      deltaCent: SignedInt64String.requireValid(
        json['delta_cent'] as String,
        fieldName: 'delta_cent',
      ),
      targetBalanceCent: SignedInt64String.requireValid(
        json['target_balance_cent'] as String,
        fieldName: 'target_balance_cent',
      ),
      effectiveDate: json['effective_date'] as String,
      reason: json['reason'] as String?,
      baselineAccountVersion: Uint64String.requireValid(
        json['baseline_account_version'] as String,
        fieldName: 'baseline_account_version',
      ),
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
      lastSeq: Uint64String.requireValid(
        json['last_seq'] as String,
        fieldName: 'last_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'account_id': accountId,
    'delta_cent': deltaCent,
    'target_balance_cent': targetBalanceCent,
    'effective_date': effectiveDate,
    'reason': reason,
    'baseline_account_version': baselineAccountVersion,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'last_seq': lastSeq,
  };
}

class AccountValuationDto {
  const AccountValuationDto({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.deltaCent,
    required this.targetBalanceCent,
    required this.effectiveDate,
    required this.reason,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.lastSeq,
  });

  final String id;
  final String userId;
  final String accountId;
  final String deltaCent;
  final String targetBalanceCent;
  final String effectiveDate;
  final String? reason;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;

  factory AccountValuationDto.fromJson(Map<String, dynamic> json) {
    return AccountValuationDto(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      accountId: json['account_id'] as String,
      deltaCent: SignedInt64String.requireValid(
        json['delta_cent'] as String,
        fieldName: 'delta_cent',
      ),
      targetBalanceCent: SignedInt64String.requireValid(
        json['target_balance_cent'] as String,
        fieldName: 'target_balance_cent',
      ),
      effectiveDate: json['effective_date'] as String,
      reason: json['reason'] as String?,
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
      lastSeq: Uint64String.requireValid(
        json['last_seq'] as String,
        fieldName: 'last_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'account_id': accountId,
    'delta_cent': deltaCent,
    'target_balance_cent': targetBalanceCent,
    'effective_date': effectiveDate,
    'reason': reason,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'last_seq': lastSeq,
  };
}

class TransactionDto {
  const TransactionDto({
    required this.id,
    required this.scope,
    required this.ownerUserId,
    required this.ledgerId,
    required this.authorDetached,
    required this.accountMasked,
    required this.type,
    required this.amountCent,
    required this.accountId,
    required this.toAccountId,
    required this.categoryId,
    required this.originalTransactionId,
    required this.recurringTaskId,
    required this.plannedOccurrence,
    required this.savingPlanId,
    required this.originLedgerId,
    required this.originTransactionId,
    required this.detachedLedgerName,
    required this.detachedCategoryName,
    required this.detachedAt,
    required this.note,
    required this.source,
    required this.importSourceId,
    required this.bizDate,
    required this.bizTime,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.lastSeq,
  });

  final String id;
  final String scope;
  final String ownerUserId;
  final String? ledgerId;
  final bool authorDetached;
  final bool accountMasked;
  final String type;
  final int amountCent;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? originalTransactionId;
  final String? recurringTaskId;
  final String? plannedOccurrence;
  final String? savingPlanId;
  final String? originLedgerId;
  final String? originTransactionId;
  final String? detachedLedgerName;
  final String? detachedCategoryName;
  final String? detachedAt;
  final String? note;
  final String source;
  final String? importSourceId;
  final String bizDate;
  final String? bizTime;
  final String createdBy;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;

  factory TransactionDto.fromJson(Map<String, dynamic> json) {
    return TransactionDto(
      id: json['id'] as String,
      scope: json['scope'] as String,
      ownerUserId: json['owner_user_id'] as String,
      ledgerId: json['ledger_id'] as String?,
      authorDetached: json['author_detached'] as bool,
      accountMasked: json['account_masked'] as bool,
      type: json['type'] as String,
      amountCent: json['amount_cent'] as int,
      accountId: json['account_id'] as String?,
      toAccountId: json['to_account_id'] as String?,
      categoryId: json['category_id'] as String?,
      originalTransactionId: json['original_transaction_id'] as String?,
      recurringTaskId: json['recurring_task_id'] as String?,
      plannedOccurrence: json['planned_occurrence'] as String?,
      savingPlanId: json['saving_plan_id'] as String?,
      originLedgerId: json['origin_ledger_id'] as String?,
      originTransactionId: json['origin_transaction_id'] as String?,
      detachedLedgerName: json['detached_ledger_name'] as String?,
      detachedCategoryName: json['detached_category_name'] as String?,
      detachedAt: json['detached_at'] as String?,
      note: json['note'] as String?,
      source: json['source'] as String,
      importSourceId: json['import_source_id'] as String?,
      bizDate: json['biz_date'] as String,
      bizTime: json['biz_time'] as String?,
      createdBy: json['created_by'] as String,
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
      lastSeq: Uint64String.requireValid(
        json['last_seq'] as String,
        fieldName: 'last_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'scope': scope,
    'owner_user_id': ownerUserId,
    'ledger_id': ledgerId,
    'author_detached': authorDetached,
    'account_masked': accountMasked,
    'type': type,
    'amount_cent': amountCent,
    'account_id': accountId,
    'to_account_id': toAccountId,
    'category_id': categoryId,
    'original_transaction_id': originalTransactionId,
    'recurring_task_id': recurringTaskId,
    'planned_occurrence': plannedOccurrence,
    'saving_plan_id': savingPlanId,
    'origin_ledger_id': originLedgerId,
    'origin_transaction_id': originTransactionId,
    'detached_ledger_name': detachedLedgerName,
    'detached_category_name': detachedCategoryName,
    'detached_at': detachedAt,
    'note': note,
    'source': source,
    'import_source_id': importSourceId,
    'biz_date': bizDate,
    'biz_time': bizTime,
    'created_by': createdBy,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'last_seq': lastSeq,
  };
}

class SavingPlanDto {
  const SavingPlanDto({
    required this.id,
    required this.userId,
    required this.name,
    required this.icon,
    required this.targetAmountCent,
    required this.accountId,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.lastSeq,
  });

  final String id;
  final String userId;
  final String name;
  final String icon;
  final int targetAmountCent;
  final String? accountId;
  final String startDate;
  final String? endDate;
  final String status;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;

  factory SavingPlanDto.fromJson(Map<String, dynamic> json) {
    return SavingPlanDto(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      name: json['name'] as String,
      icon: json['icon'] as String,
      targetAmountCent: json['target_amount_cent'] as int,
      accountId: json['account_id'] as String?,
      startDate: json['start_date'] as String,
      endDate: json['end_date'] as String?,
      status: json['status'] as String,
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
      lastSeq: Uint64String.requireValid(
        json['last_seq'] as String,
        fieldName: 'last_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'name': name,
    'icon': icon,
    'target_amount_cent': targetAmountCent,
    'account_id': accountId,
    'start_date': startDate,
    'end_date': endDate,
    'status': status,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'last_seq': lastSeq,
  };
}

class RecurringTxnTemplate {
  const RecurringTxnTemplate({
    required this.type,
    required this.amountCent,
    required this.accountId,
    required this.toAccountId,
    required this.categoryId,
    required this.note,
  });

  final String type;
  final int amountCent;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? note;

  factory RecurringTxnTemplate.fromJson(Map<String, dynamic> json) {
    return RecurringTxnTemplate(
      type: json['type'] as String,
      amountCent: json['amount_cent'] as int,
      accountId: json['account_id'] as String,
      toAccountId: json['to_account_id'] as String?,
      categoryId: json['category_id'] as String?,
      note: json['note'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'amount_cent': amountCent,
    'account_id': accountId,
    'to_account_id': toAccountId,
    'category_id': categoryId,
    'note': note,
  };
}

class RecurringRule {
  const RecurringRule({
    required this.frequency,
    required this.dayOfWeek,
    required this.dayOfMonth,
    required this.monthOfYear,
    required this.dayOfYearMonth,
    this.executionTime = defaultExecutionTime,
  });

  static const String defaultExecutionTime = '00:00';
  static final RegExp _executionTimePattern = RegExp(
    r'^([01][0-9]|2[0-3]):[0-5][0-9]$',
  );

  final String frequency;
  final int? dayOfWeek;
  final int? dayOfMonth;
  final int? monthOfYear;
  final int? dayOfYearMonth;

  /// Local execution time (`HH:mm`, Asia/Shanghai); defaults to `00:00`.
  final String executionTime;

  static bool isValidExecutionTime(String value) =>
      _executionTimePattern.hasMatch(value);

  factory RecurringRule.fromJson(Map<String, dynamic> json) {
    final rawTime = json['execution_time'];
    return RecurringRule(
      frequency: json['frequency'] as String,
      dayOfWeek: json['day_of_week'] as int?,
      dayOfMonth: json['day_of_month'] as int?,
      monthOfYear: json['month_of_year'] as int?,
      dayOfYearMonth: json['day_of_year_month'] as int?,
      executionTime: rawTime is String && isValidExecutionTime(rawTime)
          ? rawTime
          : defaultExecutionTime,
    );
  }

  Map<String, dynamic> toJson() => {
    'frequency': frequency,
    'day_of_week': dayOfWeek,
    'day_of_month': dayOfMonth,
    'month_of_year': monthOfYear,
    'day_of_year_month': dayOfYearMonth,
    'execution_time': executionTime,
  };
}

class RecurringTaskDto {
  const RecurringTaskDto({
    required this.id,
    required this.userId,
    required this.name,
    required this.ledgerId,
    required this.detachedLedgerName,
    required this.detachedCategoryName,
    required this.txnTemplate,
    required this.rule,
    required this.startDate,
    required this.endDate,
    required this.enabled,
    required this.nextRunAt,
    required this.lastGeneratedOccurrence,
    required this.pausedReason,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.lastSeq,
  });

  final String id;
  final String userId;
  final String name;
  final String? ledgerId;
  final String? detachedLedgerName;
  final String? detachedCategoryName;
  final RecurringTxnTemplate txnTemplate;
  final RecurringRule rule;
  final String startDate;
  final String? endDate;
  final bool enabled;
  final String? nextRunAt;
  final String? lastGeneratedOccurrence;
  final String? pausedReason;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;

  factory RecurringTaskDto.fromJson(Map<String, dynamic> json) {
    return RecurringTaskDto(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      name: json['name'] as String,
      ledgerId: json['ledger_id'] as String?,
      detachedLedgerName: json['detached_ledger_name'] as String?,
      detachedCategoryName: json['detached_category_name'] as String?,
      txnTemplate: RecurringTxnTemplate.fromJson(
        Map<String, dynamic>.from(
          json['txn_template'] as Map<dynamic, dynamic>,
        ),
      ),
      rule: RecurringRule.fromJson(
        Map<String, dynamic>.from(json['rule'] as Map<dynamic, dynamic>),
      ),
      startDate: json['start_date'] as String,
      endDate: json['end_date'] as String?,
      enabled: json['enabled'] as bool,
      nextRunAt: json['next_run_at'] as String?,
      lastGeneratedOccurrence: json['last_generated_occurrence'] as String?,
      pausedReason: json['paused_reason'] as String?,
      createdAt: json['created_at'] as String,
      updatedAt: json['updated_at'] as String,
      deletedAt: json['deleted_at'] as String?,
      lastSeq: Uint64String.requireValid(
        json['last_seq'] as String,
        fieldName: 'last_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'name': name,
    'ledger_id': ledgerId,
    'detached_ledger_name': detachedLedgerName,
    'detached_category_name': detachedCategoryName,
    'txn_template': txnTemplate.toJson(),
    'rule': rule.toJson(),
    'start_date': startDate,
    'end_date': endDate,
    'enabled': enabled,
    'next_run_at': nextRunAt,
    'last_generated_occurrence': lastGeneratedOccurrence,
    'paused_reason': pausedReason,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'last_seq': lastSeq,
  };
}
