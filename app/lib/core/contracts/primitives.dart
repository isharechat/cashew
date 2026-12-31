/// Wire-level numeric and error primitives shared with `docs/contracts/openapi.yaml`.
library;

final class Uint64String {
  Uint64String._();

  static final RegExp _pattern = RegExp(r'^(0|[1-9][0-9]{0,18})$');
  static final BigInt _maxSignedInt64 = BigInt.parse('9223372036854775807');

  static bool isValid(String value) {
    if (!_pattern.hasMatch(value)) return false;
    final parsed = BigInt.parse(value);
    return parsed >= BigInt.zero && parsed <= _maxSignedInt64;
  }

  static String requireValid(String value, {String fieldName = 'uint64'}) {
    if (!isValid(value)) {
      throw FormatException('Invalid Uint64String for $fieldName: "$value"');
    }
    return value;
  }

  static BigInt parse(String value) {
    requireValid(value);
    return BigInt.parse(value);
  }
}

final class SignedInt64String {
  SignedInt64String._();

  static final RegExp _pattern = RegExp(r'^(0|-?[1-9][0-9]{0,18})$');
  static final BigInt _minSignedInt64 = BigInt.parse('-9223372036854775808');
  static final BigInt _maxSignedInt64 = BigInt.parse('9223372036854775807');

  static bool isValid(String value) {
    if (!_pattern.hasMatch(value)) return false;
    final parsed = BigInt.parse(value);
    return parsed >= _minSignedInt64 && parsed <= _maxSignedInt64;
  }

  static String requireValid(String value, {String fieldName = 'int64'}) {
    if (!isValid(value)) {
      throw FormatException(
        'Invalid SignedInt64String for $fieldName: "$value"',
      );
    }
    return value;
  }

  static BigInt parse(String value) {
    requireValid(value);
    return BigInt.parse(value);
  }
}

/// Stable error codes strictly matching `#/components/schemas/ErrorCode`.
enum CashewErrorCode {
  authInvalidCredentials('AUTH_INVALID_CREDENTIALS'),
  authTokenExpired('AUTH_TOKEN_EXPIRED'),
  authEpochMismatch('AUTH_EPOCH_MISMATCH'),
  authRefreshRevoked('AUTH_REFRESH_REVOKED'),
  authRegistrationClosed('AUTH_REGISTRATION_CLOSED'),
  authInviteInvalid('AUTH_INVITE_INVALID'),
  authEmailAlreadyExists('AUTH_EMAIL_ALREADY_EXISTS'),
  authForbidden('AUTH_FORBIDDEN'),
  protocolVersionUnsupported('PROTOCOL_VERSION_UNSUPPORTED'),
  instanceIdMismatch('INSTANCE_ID_MISMATCH'),
  syncEpochMismatch('SYNC_EPOCH_MISMATCH'),
  membershipEpochMismatch('MEMBERSHIP_EPOCH_MISMATCH'),
  contentEpochMismatch('CONTENT_EPOCH_MISMATCH'),
  ledgerVersionMismatch('LEDGER_VERSION_MISMATCH'),
  baseSeqConflict('BASE_SEQ_CONFLICT'),
  tombstoneConflict('TOMBSTONE_CONFLICT'),
  idempotencyPayloadMismatch('IDEMPOTENCY_PAYLOAD_MISMATCH'),
  snapshotExpired('SNAPSHOT_EXPIRED'),
  syncRoundInconsistent('SYNC_ROUND_INCONSISTENT'),
  lockTimeout('LOCK_TIMEOUT'),
  serviceUnavailable('SERVICE_UNAVAILABLE'),
  resourceNotFound('RESOURCE_NOT_FOUND'),
  validationFailed('VALIDATION_FAILED'),
  amountOutOfRange('AMOUNT_OUT_OF_RANGE'),
  summaryOverflow('SUMMARY_OVERFLOW'),
  openingEffectiveDateViolation('OPENING_EFFECTIVE_DATE_VIOLATION'),
  accountNameConflict('ACCOUNT_NAME_CONFLICT'),
  entityReferencedArchiveOnly('ENTITY_REFERENCED_ARCHIVE_ONLY'),
  accountArchived('ACCOUNT_ARCHIVED'),
  categoryArchived('CATEGORY_ARCHIVED'),
  categoryNameConflict('CATEGORY_NAME_CONFLICT'),
  categoryDepthExceeded('CATEGORY_DEPTH_EXCEEDED'),
  categoryCycleForbidden('CATEGORY_CYCLE_FORBIDDEN'),
  categoryHasActiveChildren('CATEGORY_HAS_ACTIVE_CHILDREN'),
  crossLedgerReferenceForbidden('CROSS_LEDGER_REFERENCE_FORBIDDEN'),
  foreignAccountForbidden('FOREIGN_ACCOUNT_FORBIDDEN'),
  accountNotBoundToLedger('ACCOUNT_NOT_BOUND_TO_LEDGER'),
  accountInflowOnly('ACCOUNT_INFLOW_ONLY'),
  sameAccountTransferForbidden('SAME_ACCOUNT_TRANSFER_FORBIDDEN'),
  refundAmountExceedsOriginal('REFUND_AMOUNT_EXCEEDS_ORIGINAL'),
  refundCountLimitReached('REFUND_COUNT_LIMIT_REACHED'),
  refundOriginalHasActiveRefunds('REFUND_ORIGINAL_HAS_ACTIVE_REFUNDS'),
  refundOriginalInvalid('REFUND_ORIGINAL_INVALID'),
  refundDateBeforeOriginal('REFUND_DATE_BEFORE_ORIGINAL'),
  refundOriginalImmutable('REFUND_ORIGINAL_IMMUTABLE'),
  transactionTypeImmutable('TRANSACTION_TYPE_IMMUTABLE'),
  transactionFrozenReadOnly('TRANSACTION_FROZEN_READ_ONLY'),
  transactionCreatorOnly('TRANSACTION_CREATOR_ONLY'),
  accountBalanceVersionMismatch('ACCOUNT_BALANCE_VERSION_MISMATCH'),
  adjustmentZeroDelta('ADJUSTMENT_ZERO_DELTA'),
  adjustmentImmutable('ADJUSTMENT_IMMUTABLE'),
  invalidOpeningBilledDebt('INVALID_OPENING_BILLED_DEBT'),
  creditCardRuleIncomplete('CREDIT_CARD_RULE_INCOMPLETE'),
  savingPlanNameConflict('SAVING_PLAN_NAME_CONFLICT'),
  savingPlanInactive('SAVING_PLAN_INACTIVE'),
  savingPlanBindingMismatch('SAVING_PLAN_BINDING_MISMATCH'),
  savingPlanExistingDepositMismatch('SAVING_PLAN_EXISTING_DEPOSIT_MISMATCH'),
  recurringRefundForbidden('RECURRING_REFUND_FORBIDDEN'),
  recurringSavingPlanForbidden('RECURRING_SAVING_PLAN_FORBIDDEN'),
  recurringTargetDetached('RECURRING_TARGET_DETACHED'),
  lastOwnerProtected('LAST_OWNER_PROTECTED'),
  sharedLedgerContainsOtherMembersTxns(
    'SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS',
  ),
  ledgerMigrateSameLedger('LEDGER_MIGRATE_SAME_LEDGER'),
  ledgerInviteInvalid('LEDGER_INVITE_INVALID'),
  csvRowLimitExceeded('CSV_ROW_LIMIT_EXCEEDED'),
  csvHeaderInvalid('CSV_HEADER_INVALID'),
  csvSyntaxError('CSV_SYNTAX_ERROR'),
  csvDuplicateKeyFieldMismatch('CSV_DUPLICATE_KEY_FIELD_MISMATCH'),
  csvMissingReference('CSV_MISSING_REFERENCE'),
  csvAmbiguousLedgerName('CSV_AMBIGUOUS_LEDGER_NAME'),
  csvSharedMaskedExportNotImportable('CSV_SHARED_MASKED_EXPORT_NOT_IMPORTABLE'),
  csvCategoryPathInvalid('CSV_CATEGORY_PATH_INVALID'),
  csvOpeningEffectiveDateConflict('CSV_OPENING_EFFECTIVE_DATE_CONFLICT'),
  csvUnkeyedConfirmationRequired('CSV_UNKEYED_CONFIRMATION_REQUIRED');

  const CashewErrorCode(this.wireValue);

  final String wireValue;

  static final Map<String, CashewErrorCode> _byWire = {
    for (final code in values) code.wireValue: code,
  };

  static CashewErrorCode fromWire(String raw) {
    final code = _byWire[raw];
    if (code == null) {
      throw FormatException('Unknown CashewErrorCode: "$raw"');
    }
    return code;
  }

  static CashewErrorCode? tryFromWire(String? raw) {
    if (raw == null) return null;
    return _byWire[raw];
  }
}

class ErrorResponse {
  const ErrorResponse({
    required this.errorCode,
    required this.message,
    required this.retryable,
    required this.requestId,
    required this.timestamp,
    this.details,
  });

  final CashewErrorCode errorCode;
  final String message;
  final bool retryable;
  final String requestId;
  final String timestamp;
  final Map<String, dynamic>? details;

  factory ErrorResponse.fromJson(Map<String, dynamic> json) {
    return ErrorResponse(
      errorCode: CashewErrorCode.fromWire(json['error_code'] as String),
      message: json['message'] as String,
      retryable: json['retryable'] as bool,
      requestId: json['request_id'] as String,
      timestamp: json['timestamp'] as String,
      details: json['details'] == null
          ? null
          : Map<String, dynamic>.from(json['details'] as Map<dynamic, dynamic>),
    );
  }

  Map<String, dynamic> toJson() => {
    'error_code': errorCode.wireValue,
    'message': message,
    'retryable': retryable,
    'request_id': requestId,
    'timestamp': timestamp,
    'details': details,
  };
}

class SimpleSuccessResponse {
  const SimpleSuccessResponse({required this.ok});

  final bool ok;

  factory SimpleSuccessResponse.fromJson(Map<String, dynamic> json) {
    return SimpleSuccessResponse(ok: json['ok'] as bool);
  }

  Map<String, dynamic> toJson() => {'ok': ok};
}
