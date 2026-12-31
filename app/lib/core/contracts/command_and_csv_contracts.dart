import 'domain_contracts.dart';
import 'primitives.dart';

class CreateLedgerCommandRequest {
  const CreateLedgerCommandRequest({
    required this.instanceId,
    required this.syncEpoch,
    required this.commandId,
    required this.name,
    required this.ledgerType,
    required this.coverKey,
  });

  final String instanceId;
  final String syncEpoch;
  final String commandId;
  final String name;
  final String ledgerType;
  final String coverKey;

  factory CreateLedgerCommandRequest.fromJson(Map<String, dynamic> json) {
    return CreateLedgerCommandRequest(
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      commandId: json['command_id'] as String,
      name: json['name'] as String,
      ledgerType: json['ledger_type'] as String,
      coverKey: json['cover_key'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'command_id': commandId,
    'name': name,
    'ledger_type': ledgerType,
    'cover_key': coverKey,
  };
}

class JoinLedgerCommandRequest {
  const JoinLedgerCommandRequest({
    required this.syncEpoch,
    required this.commandId,
    required this.inviteCode,
  });

  final String syncEpoch;
  final String commandId;
  final String inviteCode;

  factory JoinLedgerCommandRequest.fromJson(Map<String, dynamic> json) {
    return JoinLedgerCommandRequest(
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      commandId: json['command_id'] as String,
      inviteCode: json['invite_code'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'sync_epoch': syncEpoch,
    'command_id': commandId,
    'invite_code': inviteCode,
  };
}

class UpdateLedgerCommandRequest {
  const UpdateLedgerCommandRequest({
    required this.commandId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.expectedLedgerVersion,
    this.name,
    this.coverKey,
    this.ledgerType,
  });

  final String commandId;
  final String syncEpoch;
  final String membershipEpoch;
  final String expectedLedgerVersion;
  final String? name;
  final String? coverKey;
  final String? ledgerType;

  factory UpdateLedgerCommandRequest.fromJson(Map<String, dynamic> json) {
    return UpdateLedgerCommandRequest(
      commandId: json['command_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
      ),
      expectedLedgerVersion: Uint64String.requireValid(
        json['expected_ledger_version'] as String,
      ),
      name: json['name'] as String?,
      coverKey: json['cover_key'] as String?,
      ledgerType: json['ledger_type'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'expected_ledger_version': expectedLedgerVersion,
    if (name != null) 'name': name,
    if (coverKey != null) 'cover_key': coverKey,
    if (ledgerType != null) 'ledger_type': ledgerType,
  };
}

class HideLedgerCommandRequest {
  const HideLedgerCommandRequest({
    required this.commandId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.expectedLedgerVersion,
    required this.hidden,
  });

  final String commandId;
  final String syncEpoch;
  final String membershipEpoch;
  final String expectedLedgerVersion;
  final bool hidden;

  factory HideLedgerCommandRequest.fromJson(Map<String, dynamic> json) {
    return HideLedgerCommandRequest(
      commandId: json['command_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
      ),
      expectedLedgerVersion: Uint64String.requireValid(
        json['expected_ledger_version'] as String,
      ),
      hidden: json['hidden'] as bool,
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'expected_ledger_version': expectedLedgerVersion,
    'hidden': hidden,
  };
}

class LedgerBoundAccountDto {
  const LedgerBoundAccountDto({
    required this.ledgerId,
    required this.accountId,
    required this.ownerUserId,
    required this.ownerNickname,
    required this.boundByUserId,
    required this.accountGroup,
    required this.subType,
    required this.iconKey,
    required this.name,
    this.note,
    required this.currentBalanceCent,
    this.creditLimitCent,
    this.archivedAt,
    required this.createdAt,
  });

  final String ledgerId;
  final String accountId;
  final String ownerUserId;
  final String ownerNickname;
  final String boundByUserId;
  final String accountGroup;
  final String subType;
  final String iconKey;
  final String name;
  final String? note;
  final int currentBalanceCent;
  final int? creditLimitCent;
  final String? archivedAt;
  final String createdAt;

  factory LedgerBoundAccountDto.fromJson(Map<String, dynamic> json) {
    return LedgerBoundAccountDto(
      ledgerId: json['ledger_id'] as String,
      accountId: json['account_id'] as String,
      ownerUserId: json['owner_user_id'] as String,
      ownerNickname: json['owner_nickname'] as String,
      boundByUserId: json['bound_by_user_id'] as String,
      accountGroup: json['account_group'] as String,
      subType: json['sub_type'] as String,
      iconKey: json['icon_key'] as String,
      name: json['name'] as String,
      note: json['note'] as String?,
      currentBalanceCent: (json['current_balance_cent'] as num).toInt(),
      creditLimitCent: (json['credit_limit_cent'] as num?)?.toInt(),
      archivedAt: json['archived_at'] as String?,
      createdAt: json['created_at'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'ledger_id': ledgerId,
    'account_id': accountId,
    'owner_user_id': ownerUserId,
    'owner_nickname': ownerNickname,
    'bound_by_user_id': boundByUserId,
    'account_group': accountGroup,
    'sub_type': subType,
    'icon_key': iconKey,
    'name': name,
    'note': note,
    'current_balance_cent': currentBalanceCent,
    'credit_limit_cent': creditLimitCent,
    'archived_at': archivedAt,
    'created_at': createdAt,
  };
}

class LedgerBoundAccountListResponse {
  const LedgerBoundAccountListResponse({
    required this.ledgerId,
    required this.ledgerVersion,
    required this.accounts,
  });

  final String ledgerId;
  final String ledgerVersion;
  final List<LedgerBoundAccountDto> accounts;

  factory LedgerBoundAccountListResponse.fromJson(Map<String, dynamic> json) {
    final raw = (json['accounts'] as List<dynamic>? ?? const []);
    return LedgerBoundAccountListResponse(
      ledgerId: json['ledger_id'] as String,
      ledgerVersion: Uint64String.requireValid(json['ledger_version'] as String),
      accounts: raw
          .map(
            (e) => LedgerBoundAccountDto.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }
}

class BindLedgerAccountCommandRequest {
  const BindLedgerAccountCommandRequest({
    required this.commandId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.expectedLedgerVersion,
    required this.accountId,
  });

  final String commandId;
  final String syncEpoch;
  final String membershipEpoch;
  final String expectedLedgerVersion;
  final String accountId;

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'expected_ledger_version': expectedLedgerVersion,
    'account_id': accountId,
  };
}

class UnbindLedgerAccountCommandRequest {
  const UnbindLedgerAccountCommandRequest({
    required this.commandId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.expectedLedgerVersion,
  });

  final String commandId;
  final String syncEpoch;
  final String membershipEpoch;
  final String expectedLedgerVersion;

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'expected_ledger_version': expectedLedgerVersion,
  };
}

class LedgerBoundAccountCommandResponse {
  const LedgerBoundAccountCommandResponse({
    required this.commandId,
    required this.idempotentReplay,
    required this.ledger,
    required this.accounts,
  });

  final String commandId;
  final bool idempotentReplay;
  final LedgerDto ledger;
  final List<LedgerBoundAccountDto> accounts;

  factory LedgerBoundAccountCommandResponse.fromJson(
    Map<String, dynamic> json,
  ) {
    final raw = (json['accounts'] as List<dynamic>? ?? const []);
    return LedgerBoundAccountCommandResponse(
      commandId: json['command_id'] as String,
      idempotentReplay: json['idempotent_replay'] as bool,
      ledger: LedgerDto.fromJson(
        Map<String, dynamic>.from(json['ledger'] as Map<dynamic, dynamic>),
      ),
      accounts: raw
          .map(
            (e) => LedgerBoundAccountDto.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }
}

class DestructiveLedgerCommandRequest {
  const DestructiveLedgerCommandRequest({
    required this.commandId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.expectedLedgerVersion,
    required this.contentEpoch,
  });

  final String commandId;
  final String syncEpoch;
  final String membershipEpoch;
  final String expectedLedgerVersion;
  final String contentEpoch;

  factory DestructiveLedgerCommandRequest.fromJson(Map<String, dynamic> json) {
    return DestructiveLedgerCommandRequest(
      commandId: json['command_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
      ),
      expectedLedgerVersion: Uint64String.requireValid(
        json['expected_ledger_version'] as String,
      ),
      contentEpoch: Uint64String.requireValid(json['content_epoch'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'expected_ledger_version': expectedLedgerVersion,
    'content_epoch': contentEpoch,
  };
}

class MigrateLedgerCommandRequest {
  const MigrateLedgerCommandRequest({
    required this.commandId,
    required this.syncEpoch,
    required this.targetLedgerId,
    required this.sourceMembershipEpoch,
    required this.sourceExpectedLedgerVersion,
    required this.sourceContentEpoch,
    required this.targetMembershipEpoch,
    required this.targetExpectedLedgerVersion,
    required this.targetContentEpoch,
    this.unarchiveMatchingTargetCategories = true,
  });

  final String commandId;
  final String syncEpoch;
  final String targetLedgerId;
  final String sourceMembershipEpoch;
  final String sourceExpectedLedgerVersion;
  final String sourceContentEpoch;
  final String targetMembershipEpoch;
  final String targetExpectedLedgerVersion;
  final String targetContentEpoch;
  final bool unarchiveMatchingTargetCategories;

  factory MigrateLedgerCommandRequest.fromJson(Map<String, dynamic> json) {
    return MigrateLedgerCommandRequest(
      commandId: json['command_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      targetLedgerId: json['target_ledger_id'] as String,
      sourceMembershipEpoch: Uint64String.requireValid(
        json['source_membership_epoch'] as String,
      ),
      sourceExpectedLedgerVersion: Uint64String.requireValid(
        json['source_expected_ledger_version'] as String,
      ),
      sourceContentEpoch: Uint64String.requireValid(
        json['source_content_epoch'] as String,
      ),
      targetMembershipEpoch: Uint64String.requireValid(
        json['target_membership_epoch'] as String,
      ),
      targetExpectedLedgerVersion: Uint64String.requireValid(
        json['target_expected_ledger_version'] as String,
      ),
      targetContentEpoch: Uint64String.requireValid(
        json['target_content_epoch'] as String,
      ),
      unarchiveMatchingTargetCategories:
          json['unarchive_matching_target_categories'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'target_ledger_id': targetLedgerId,
    'source_membership_epoch': sourceMembershipEpoch,
    'source_expected_ledger_version': sourceExpectedLedgerVersion,
    'source_content_epoch': sourceContentEpoch,
    'target_membership_epoch': targetMembershipEpoch,
    'target_expected_ledger_version': targetExpectedLedgerVersion,
    'target_content_epoch': targetContentEpoch,
    'unarchive_matching_target_categories': unarchiveMatchingTargetCategories,
  };
}

class CreateAccountAdjustmentRequest {
  const CreateAccountAdjustmentRequest({
    required this.id,
    required this.commandId,
    required this.instanceId,
    required this.syncEpoch,
    required this.syncRoundId,
    required this.targetBalanceCent,
    required this.effectiveDate,
    required this.baselineAccountVersion,
    this.reason,
  });

  final String id;
  final String commandId;
  final String instanceId;
  final String syncEpoch;
  final String syncRoundId;
  final String targetBalanceCent;
  final String effectiveDate;
  final String? reason;
  final String baselineAccountVersion;

  factory CreateAccountAdjustmentRequest.fromJson(Map<String, dynamic> json) {
    return CreateAccountAdjustmentRequest(
      id: json['id'] as String,
      commandId: json['command_id'] as String,
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      syncRoundId: json['sync_round_id'] as String,
      targetBalanceCent: SignedInt64String.requireValid(
        json['target_balance_cent'] as String,
      ),
      effectiveDate: json['effective_date'] as String,
      reason: json['reason'] as String?,
      baselineAccountVersion: Uint64String.requireValid(
        json['baseline_account_version'] as String,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'command_id': commandId,
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'sync_round_id': syncRoundId,
    'target_balance_cent': targetBalanceCent,
    'effective_date': effectiveDate,
    'reason': reason,
    'baseline_account_version': baselineAccountVersion,
  };
}

class AccountAdjustmentResponse {
  const AccountAdjustmentResponse({
    required this.adjustment,
    required this.newAccountBalanceVersion,
  });

  final AccountAdjustmentDto adjustment;
  final String newAccountBalanceVersion;

  factory AccountAdjustmentResponse.fromJson(Map<String, dynamic> json) {
    return AccountAdjustmentResponse(
      adjustment: AccountAdjustmentDto.fromJson(
        Map<String, dynamic>.from(json['adjustment'] as Map<dynamic, dynamic>),
      ),
      newAccountBalanceVersion: Uint64String.requireValid(
        json['new_account_balance_version'] as String,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'adjustment': adjustment.toJson(),
    'new_account_balance_version': newAccountBalanceVersion,
  };
}

class CsvOpeningDateWarning {
  const CsvOpeningDateWarning({
    required this.accountId,
    required this.accountName,
    required this.currentOpeningEffectiveDate,
    required this.earliestImportBizDate,
    required this.currentOpeningBalanceCent,
    required this.affectedLineNumbers,
    required this.balanceBeforeShiftCent,
    required this.balanceIfKeepOpeningCent,
    required this.suggestedOpeningBalanceCent,
    required this.csvRowsDeltaCent,
  });

  final String accountId;
  final String accountName;
  final String currentOpeningEffectiveDate;
  final String earliestImportBizDate;
  final int currentOpeningBalanceCent;
  final List<int> affectedLineNumbers;

  /// Account balance as of today BEFORE the opening effective date is moved (§5.3).
  final int balanceBeforeShiftCent;

  /// Account balance as of today AFTER the shift, with the opening balance kept.
  final int balanceIfKeepOpeningCent;

  /// Opening balance that offsets the newly included historical entries.
  final int suggestedOpeningBalanceCent;

  /// Signed effect of the imported rows that the shift newly admits.
  final int csvRowsDeltaCent;

  factory CsvOpeningDateWarning.fromJson(Map<String, dynamic> json) {
    final rawLines = json['affected_line_numbers'] as List<dynamic>;
    return CsvOpeningDateWarning(
      accountId: json['account_id'] as String,
      accountName: json['account_name'] as String,
      currentOpeningEffectiveDate:
          json['current_opening_effective_date'] as String,
      earliestImportBizDate: json['earliest_import_biz_date'] as String,
      currentOpeningBalanceCent: json['current_opening_balance_cent'] as int,
      affectedLineNumbers: rawLines.map((e) => e as int).toList(),
      balanceBeforeShiftCent: int.parse(
        SignedInt64String.requireValid(
          json['balance_before_shift_cent'] as String,
        ),
      ),
      balanceIfKeepOpeningCent: int.parse(
        SignedInt64String.requireValid(
          json['balance_if_keep_opening_cent'] as String,
        ),
      ),
      suggestedOpeningBalanceCent: int.parse(
        SignedInt64String.requireValid(
          json['suggested_opening_balance_cent'] as String,
        ),
      ),
      csvRowsDeltaCent: int.parse(
        SignedInt64String.requireValid(json['csv_rows_delta_cent'] as String),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'account_id': accountId,
    'account_name': accountName,
    'current_opening_effective_date': currentOpeningEffectiveDate,
    'earliest_import_biz_date': earliestImportBizDate,
    'current_opening_balance_cent': currentOpeningBalanceCent,
    'affected_line_numbers': affectedLineNumbers,
    'balance_before_shift_cent': balanceBeforeShiftCent.toString(),
    'balance_if_keep_opening_cent': balanceIfKeepOpeningCent.toString(),
    'suggested_opening_balance_cent': suggestedOpeningBalanceCent.toString(),
    'csv_rows_delta_cent': csvRowsDeltaCent.toString(),
  };
}

class CsvLineError {
  const CsvLineError({
    required this.lineNumber,
    required this.field,
    required this.errorCode,
    required this.message,
  });

  final int lineNumber;
  final String? field;
  final CashewErrorCode errorCode;
  final String message;

  factory CsvLineError.fromJson(Map<String, dynamic> json) {
    return CsvLineError(
      lineNumber: json['line_number'] as int,
      field: json['field'] as String?,
      errorCode: CashewErrorCode.fromWire(json['error_code'] as String),
      message: json['message'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'line_number': lineNumber,
    'field': field,
    'error_code': errorCode.wireValue,
    'message': message,
  };
}

class CsvPrecheckResponse {
  const CsvPrecheckResponse({
    this.previewId,
    required this.canImport,
    required this.totalDataRows,
    required this.insertCount,
    required this.skipDuplicateCount,
    required this.errorCount,
    required this.requiresUnkeyedConfirmation,
    required this.unkeyedRowCount,
    required this.openingDateWarnings,
    required this.errors,
  });

  final String? previewId;
  final bool canImport;
  final int totalDataRows;
  final int insertCount;
  final int skipDuplicateCount;
  final int errorCount;
  final bool requiresUnkeyedConfirmation;
  final int unkeyedRowCount;
  final List<CsvOpeningDateWarning> openingDateWarnings;
  final List<CsvLineError> errors;

  factory CsvPrecheckResponse.fromJson(Map<String, dynamic> json) {
    final rawWarnings = json['opening_date_warnings'] as List<dynamic>;
    final rawErrors = json['errors'] as List<dynamic>;
    return CsvPrecheckResponse(
      previewId: json['preview_id'] as String?,
      canImport: json['can_import'] as bool,
      totalDataRows: json['total_data_rows'] as int,
      insertCount: json['insert_count'] as int,
      skipDuplicateCount: json['skip_duplicate_count'] as int,
      errorCount: json['error_count'] as int,
      requiresUnkeyedConfirmation:
          json['requires_unkeyed_confirmation'] as bool,
      unkeyedRowCount: json['unkeyed_row_count'] as int,
      openingDateWarnings: rawWarnings
          .map(
            (e) => CsvOpeningDateWarning.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
      errors: rawErrors
          .map(
            (e) => CsvLineError.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (previewId != null) 'preview_id': previewId,
    'can_import': canImport,
    'total_data_rows': totalDataRows,
    'insert_count': insertCount,
    'skip_duplicate_count': skipDuplicateCount,
    'error_count': errorCount,
    'requires_unkeyed_confirmation': requiresUnkeyedConfirmation,
    'unkeyed_row_count': unkeyedRowCount,
    'opening_date_warnings': openingDateWarnings
        .map((e) => e.toJson())
        .toList(),
    'errors': errors.map((e) => e.toJson()).toList(),
  };
}

class CsvImportResponse {
  const CsvImportResponse({
    required this.commandId,
    required this.idempotentReplay,
    required this.insertedCount,
    required this.skippedDuplicateCount,
    required this.assignedSeqStart,
    required this.assignedSeqEnd,
    required this.newLedgerVersion,
    required this.accountBalanceVersions,
  });

  final String commandId;
  final bool idempotentReplay;
  final int insertedCount;
  final int skippedDuplicateCount;
  final String? assignedSeqStart;
  final String? assignedSeqEnd;
  final String? newLedgerVersion;
  final Map<String, String> accountBalanceVersions;

  factory CsvImportResponse.fromJson(Map<String, dynamic> json) {
    final rawAbv = json['account_balance_versions'] as Map<dynamic, dynamic>;
    return CsvImportResponse(
      commandId: json['command_id'] as String,
      idempotentReplay: json['idempotent_replay'] as bool,
      insertedCount: json['inserted_count'] as int,
      skippedDuplicateCount: json['skipped_duplicate_count'] as int,
      assignedSeqStart: json['assigned_seq_start'] == null
          ? null
          : Uint64String.requireValid(json['assigned_seq_start'] as String),
      assignedSeqEnd: json['assigned_seq_end'] == null
          ? null
          : Uint64String.requireValid(json['assigned_seq_end'] as String),
      newLedgerVersion: json['new_ledger_version'] == null
          ? null
          : Uint64String.requireValid(json['new_ledger_version'] as String),
      accountBalanceVersions: rawAbv.map(
        (k, v) => MapEntry(k as String, Uint64String.requireValid(v as String)),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'idempotent_replay': idempotentReplay,
    'inserted_count': insertedCount,
    'skipped_duplicate_count': skippedDuplicateCount,
    'assigned_seq_start': assignedSeqStart,
    'assigned_seq_end': assignedSeqEnd,
    'new_ledger_version': newLedgerVersion,
    'account_balance_versions': accountBalanceVersions,
  };
}

class StandardLedgerCommandBase {
  const StandardLedgerCommandBase({
    required this.commandId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.expectedLedgerVersion,
  });

  final String commandId;
  final String syncEpoch;
  final String membershipEpoch;
  final String expectedLedgerVersion;

  factory StandardLedgerCommandBase.fromJson(Map<String, dynamic> json) {
    return StandardLedgerCommandBase(
      commandId: json['command_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
      ),
      expectedLedgerVersion: Uint64String.requireValid(
        json['expected_ledger_version'] as String,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'expected_ledger_version': expectedLedgerVersion,
  };
}

class CreateLedgerInviteCommandRequest {
  const CreateLedgerInviteCommandRequest({
    required this.commandId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.expectedLedgerVersion,
    this.expiresAt,
  });

  final String commandId;
  final String syncEpoch;
  final String membershipEpoch;
  final String expectedLedgerVersion;
  final String? expiresAt;

  factory CreateLedgerInviteCommandRequest.fromJson(Map<String, dynamic> json) {
    return CreateLedgerInviteCommandRequest(
      commandId: json['command_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
      ),
      expectedLedgerVersion: Uint64String.requireValid(
        json['expected_ledger_version'] as String,
      ),
      expiresAt: json['expires_at'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'expected_ledger_version': expectedLedgerVersion,
    if (expiresAt != null) 'expires_at': expiresAt,
  };
}

class LedgerInviteDto {
  const LedgerInviteDto({
    required this.id,
    required this.ledgerId,
    required this.code,
    required this.createdBy,
    required this.createdAt,
    required this.expiresAt,
    required this.revokedAt,
    required this.usedCount,
  });

  final String id;
  final String ledgerId;
  final String code;
  final String createdBy;
  final String createdAt;
  final String? expiresAt;
  final String? revokedAt;
  final int usedCount;

  factory LedgerInviteDto.fromJson(Map<String, dynamic> json) {
    return LedgerInviteDto(
      id: json['id'] as String,
      ledgerId: json['ledger_id'] as String,
      code: json['code'] as String,
      createdBy: json['created_by'] as String,
      createdAt: json['created_at'] as String,
      expiresAt: json['expires_at'] as String?,
      revokedAt: json['revoked_at'] as String?,
      usedCount: json['used_count'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'ledger_id': ledgerId,
    'code': code,
    'created_by': createdBy,
    'created_at': createdAt,
    'expires_at': expiresAt,
    'revoked_at': revokedAt,
    'used_count': usedCount,
  };
}

class LedgerInviteCommandResponse {
  const LedgerInviteCommandResponse({
    required this.commandId,
    required this.idempotentReplay,
    required this.ledgerVersion,
    required this.invite,
  });

  final String commandId;
  final bool idempotentReplay;
  final String ledgerVersion;
  final LedgerInviteDto invite;

  factory LedgerInviteCommandResponse.fromJson(Map<String, dynamic> json) {
    return LedgerInviteCommandResponse(
      commandId: json['command_id'] as String,
      idempotentReplay: json['idempotent_replay'] as bool,
      ledgerVersion: Uint64String.requireValid(
        json['ledger_version'] as String,
      ),
      invite: LedgerInviteDto.fromJson(
        Map<String, dynamic>.from(json['invite'] as Map<dynamic, dynamic>),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'idempotent_replay': idempotentReplay,
    'ledger_version': ledgerVersion,
    'invite': invite.toJson(),
  };
}

class LedgerCommandResponse {
  const LedgerCommandResponse({
    required this.commandId,
    required this.idempotentReplay,
    required this.ledger,
    required this.membership,
  });

  final String commandId;
  final bool idempotentReplay;
  final LedgerDto ledger;
  final LedgerMemberDto membership;

  factory LedgerCommandResponse.fromJson(Map<String, dynamic> json) {
    return LedgerCommandResponse(
      commandId: json['command_id'] as String,
      idempotentReplay: json['idempotent_replay'] as bool,
      ledger: LedgerDto.fromJson(
        Map<String, dynamic>.from(json['ledger'] as Map<dynamic, dynamic>),
      ),
      membership: LedgerMemberDto.fromJson(
        Map<String, dynamic>.from(json['membership'] as Map<dynamic, dynamic>),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'idempotent_replay': idempotentReplay,
    'ledger': ledger.toJson(),
    'membership': membership.toJson(),
  };
}

class LedgerExitSummary {
  const LedgerExitSummary({
    required this.commandId,
    required this.ledgerId,
    required this.idempotentReplay,
    required this.archivedTransactionCount,
    required this.detachedTransferCount,
    required this.pausedRecurringTaskCount,
    this.targetUserId,
    this.ledgerVersion,
    this.deleted,
  });

  final String commandId;
  final String ledgerId;
  final bool idempotentReplay;
  final int archivedTransactionCount;
  final int detachedTransferCount;
  final int pausedRecurringTaskCount;
  final String? targetUserId;
  final String? ledgerVersion;
  final bool? deleted;

  factory LedgerExitSummary.fromJson(
    Map<String, dynamic> json, {
    required bool deletion,
  }) {
    int count(String key) {
      final value = json[key] as int;
      if (value < 0) throw FormatException('Negative $key');
      return value;
    }

    final version = deletion ? null : json['ledger_version'] as String?;
    return LedgerExitSummary(
      ledgerVersion: version == null
          ? null
          : Uint64String.requireValid(version),
      commandId: json['command_id'] as String,
      ledgerId: json['ledger_id'] as String,
      idempotentReplay: json['idempotent_replay'] as bool,
      archivedTransactionCount: count('archived_transaction_count'),
      detachedTransferCount: count('detached_transfer_count'),
      pausedRecurringTaskCount: count('paused_recurring_task_count'),
      targetUserId: deletion ? null : json['target_user_id'] as String,
      deleted: deletion ? json['deleted'] as bool : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'command_id': commandId,
    'ledger_id': ledgerId,
    'idempotent_replay': idempotentReplay,
    'archived_transaction_count': archivedTransactionCount,
    'detached_transfer_count': detachedTransferCount,
    'paused_recurring_task_count': pausedRecurringTaskCount,
    'target_user_id': ?targetUserId,
    'ledger_version': ?ledgerVersion,
    'deleted': ?deleted,
  };
}

class LedgerMemberListResponse {
  const LedgerMemberListResponse({
    required this.ledgerId,
    required this.ledgerVersion,
    required this.members,
  });

  final String ledgerId;
  final String ledgerVersion;
  final List<LedgerMemberDto> members;

  factory LedgerMemberListResponse.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] as List<dynamic>;
    return LedgerMemberListResponse(
      ledgerId: json['ledger_id'] as String,
      ledgerVersion: Uint64String.requireValid(
        json['ledger_version'] as String,
      ),
      members: rawMembers
          .map(
            (e) => LedgerMemberDto.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
    'ledger_id': ledgerId,
    'ledger_version': ledgerVersion,
    'members': members.map((m) => m.toJson()).toList(growable: false),
  };
}
