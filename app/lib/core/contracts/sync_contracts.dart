import 'command_and_csv_contracts.dart';
import 'domain_contracts.dart';
import 'primitives.dart';

class SyncHandshakeRequest {
  const SyncHandshakeRequest({
    required this.instanceId,
    required this.clientProtocolVersion,
    required this.clientVersion,
    required this.clientSyncEpoch,
    this.knownLedgerIds = const [],
  });

  final String instanceId;
  final int clientProtocolVersion;
  final String clientVersion;
  final String clientSyncEpoch;
  final List<String> knownLedgerIds;

  factory SyncHandshakeRequest.fromJson(Map<String, dynamic> json) {
    final rawKnown = json['known_ledger_ids'] as List<dynamic>? ?? const [];
    return SyncHandshakeRequest(
      instanceId: json['instance_id'] as String,
      clientProtocolVersion: json['client_protocol_version'] as int,
      clientVersion: json['client_version'] as String,
      clientSyncEpoch: Uint64String.requireValid(
        json['client_sync_epoch'] as String,
        fieldName: 'client_sync_epoch',
      ),
      knownLedgerIds: rawKnown.map((e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'instance_id': instanceId,
    'client_protocol_version': clientProtocolVersion,
    'client_version': clientVersion,
    'client_sync_epoch': clientSyncEpoch,
    'known_ledger_ids': knownLedgerIds,
  };
}

class LedgerManifestEntry {
  const LedgerManifestEntry({
    required this.ledgerId,
    required this.name,
    required this.role,
    required this.membershipEpoch,
    required this.ledgerVersion,
    required this.contentEpoch,
    required this.hiddenAt,
    required this.latestSeq,
  });

  final String ledgerId;
  final String name;
  final String role;
  final String membershipEpoch;
  final String ledgerVersion;
  final String contentEpoch;
  final String? hiddenAt;
  final String latestSeq;

  factory LedgerManifestEntry.fromJson(Map<String, dynamic> json) {
    return LedgerManifestEntry(
      ledgerId: json['ledger_id'] as String,
      name: json['name'] as String,
      role: json['role'] as String,
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
        fieldName: 'membership_epoch',
      ),
      ledgerVersion: Uint64String.requireValid(
        json['ledger_version'] as String,
        fieldName: 'ledger_version',
      ),
      contentEpoch: Uint64String.requireValid(
        json['content_epoch'] as String,
        fieldName: 'content_epoch',
      ),
      hiddenAt: json['hidden_at'] as String?,
      latestSeq: Uint64String.requireValid(
        json['latest_seq'] as String,
        fieldName: 'latest_seq',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'ledger_id': ledgerId,
    'name': name,
    'role': role,
    'membership_epoch': membershipEpoch,
    'ledger_version': ledgerVersion,
    'content_epoch': contentEpoch,
    'hidden_at': hiddenAt,
    'latest_seq': latestSeq,
  };
}

class SyncHandshakeResponse {
  const SyncHandshakeResponse({
    required this.instanceId,
    required this.protocolVersion,
    required this.minimumClientVersion,
    required this.syncEpoch,
    required this.authEpoch,
    required this.serverTime,
    required this.syncEpochChanged,
    required this.userLatestSeq,
    required this.ledgers,
    required this.revokedLedgerIds,
  });

  final String instanceId;
  final int protocolVersion;
  final String minimumClientVersion;
  final String syncEpoch;
  final String authEpoch;
  final String serverTime;
  final bool syncEpochChanged;
  final String userLatestSeq;
  final List<LedgerManifestEntry> ledgers;
  final List<String> revokedLedgerIds;

  factory SyncHandshakeResponse.fromJson(Map<String, dynamic> json) {
    final rawLedgers = json['ledgers'] as List<dynamic>;
    final rawRevoked = json['revoked_ledger_ids'] as List<dynamic>;
    return SyncHandshakeResponse(
      instanceId: json['instance_id'] as String,
      protocolVersion: json['protocol_version'] as int,
      minimumClientVersion: json['minimum_client_version'] as String,
      syncEpoch: Uint64String.requireValid(
        json['sync_epoch'] as String,
        fieldName: 'sync_epoch',
      ),
      authEpoch: Uint64String.requireValid(
        json['auth_epoch'] as String,
        fieldName: 'auth_epoch',
      ),
      serverTime: json['server_time'] as String,
      syncEpochChanged: json['sync_epoch_changed'] as bool,
      userLatestSeq: Uint64String.requireValid(
        json['user_latest_seq'] as String,
        fieldName: 'user_latest_seq',
      ),
      ledgers: rawLedgers
          .map(
            (e) => LedgerManifestEntry.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
      revokedLedgerIds: rawRevoked.map((e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'instance_id': instanceId,
    'protocol_version': protocolVersion,
    'minimum_client_version': minimumClientVersion,
    'sync_epoch': syncEpoch,
    'auth_epoch': authEpoch,
    'server_time': serverTime,
    'sync_epoch_changed': syncEpochChanged,
    'user_latest_seq': userLatestSeq,
    'ledgers': ledgers.map((e) => e.toJson()).toList(),
    'revoked_ledger_ids': revokedLedgerIds,
  };
}

class SyncMutationItem {
  const SyncMutationItem({
    required this.mutationId,
    required this.scope,
    required this.entityType,
    required this.operation,
    required this.entityId,
    required this.payload,
    this.ledgerId,
    this.baseSeq,
    this.membershipEpoch,
    this.contentEpoch,
    this.referencedLedgerId,
    this.referencedLedgerMembershipEpoch,
    this.referencedLedgerContentEpoch,
  });

  final String mutationId;
  final String scope;
  final String entityType;
  final String operation;
  final String entityId;
  final String? ledgerId;
  final String? baseSeq;
  final String? membershipEpoch;
  final String? contentEpoch;
  final String? referencedLedgerId;
  final String? referencedLedgerMembershipEpoch;
  final String? referencedLedgerContentEpoch;
  final Map<String, dynamic> payload;

  factory SyncMutationItem.fromJson(Map<String, dynamic> json) {
    return SyncMutationItem(
      mutationId: json['mutation_id'] as String,
      scope: json['scope'] as String,
      entityType: json['entity_type'] as String,
      operation: json['operation'] as String,
      entityId: json['entity_id'] as String,
      ledgerId: json['ledger_id'] as String?,
      baseSeq: json['base_seq'] == null
          ? null
          : Uint64String.requireValid(json['base_seq'] as String),
      membershipEpoch: json['membership_epoch'] == null
          ? null
          : Uint64String.requireValid(json['membership_epoch'] as String),
      contentEpoch: json['content_epoch'] == null
          ? null
          : Uint64String.requireValid(json['content_epoch'] as String),
      referencedLedgerId: json['referenced_ledger_id'] as String?,
      referencedLedgerMembershipEpoch:
          json['referenced_ledger_membership_epoch'] == null
          ? null
          : Uint64String.requireValid(
              json['referenced_ledger_membership_epoch'] as String,
            ),
      referencedLedgerContentEpoch:
          json['referenced_ledger_content_epoch'] == null
          ? null
          : Uint64String.requireValid(
              json['referenced_ledger_content_epoch'] as String,
            ),
      payload: Map<String, dynamic>.from(
        json['payload'] as Map<dynamic, dynamic>,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'mutation_id': mutationId,
    'scope': scope,
    'entity_type': entityType,
    'operation': operation,
    'entity_id': entityId,
    'ledger_id': ledgerId,
    'base_seq': baseSeq,
    'membership_epoch': membershipEpoch,
    'content_epoch': contentEpoch,
    'referenced_ledger_id': referencedLedgerId,
    'referenced_ledger_membership_epoch': referencedLedgerMembershipEpoch,
    'referenced_ledger_content_epoch': referencedLedgerContentEpoch,
    'payload': payload,
  };
}

class SyncPushRequest {
  const SyncPushRequest({
    required this.instanceId,
    required this.syncEpoch,
    required this.mutations,
  });

  final String instanceId;
  final String syncEpoch;
  final List<SyncMutationItem> mutations;

  factory SyncPushRequest.fromJson(Map<String, dynamic> json) {
    final raw = json['mutations'] as List<dynamic>;
    return SyncPushRequest(
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      mutations: raw
          .map(
            (e) => SyncMutationItem.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'mutations': mutations.map((e) => e.toJson()).toList(),
  };
}

class SyncPushReceiptItem {
  const SyncPushReceiptItem({
    required this.mutationId,
    required this.entityType,
    required this.entityId,
    required this.status,
    this.assignedSeq,
    this.accountBalanceVersions,
    this.errorCode,
    this.message,
    this.retryable,
    this.serverDeleted,
    this.serverRecord,
  });

  final String mutationId;
  final String entityType;
  final String entityId;
  final String status;
  final String? assignedSeq;
  final Map<String, String>? accountBalanceVersions;
  final CashewErrorCode? errorCode;
  final String? message;
  final bool? retryable;
  final bool? serverDeleted;
  final Map<String, dynamic>? serverRecord;

  factory SyncPushReceiptItem.fromJson(Map<String, dynamic> json) {
    final rawAbv = json['account_balance_versions'] as Map<dynamic, dynamic>?;
    return SyncPushReceiptItem(
      mutationId: json['mutation_id'] as String,
      entityType: json['entity_type'] as String,
      entityId: json['entity_id'] as String,
      status: json['status'] as String,
      assignedSeq: json['assigned_seq'] == null
          ? null
          : Uint64String.requireValid(json['assigned_seq'] as String),
      accountBalanceVersions: rawAbv?.map(
        (k, v) => MapEntry(k as String, Uint64String.requireValid(v as String)),
      ),
      errorCode: json['error_code'] == null
          ? null
          : CashewErrorCode.fromWire(json['error_code'] as String),
      message: json['message'] as String?,
      retryable: json['retryable'] as bool?,
      serverDeleted: json['server_deleted'] as bool?,
      serverRecord: json['server_record'] == null
          ? null
          : Map<String, dynamic>.from(
              json['server_record'] as Map<dynamic, dynamic>,
            ),
    );
  }

  Map<String, dynamic> toJson() => {
    'mutation_id': mutationId,
    'entity_type': entityType,
    'entity_id': entityId,
    'status': status,
    'assigned_seq': assignedSeq,
    'account_balance_versions': accountBalanceVersions,
    'error_code': errorCode?.wireValue,
    'message': message,
    'retryable': retryable,
    'server_deleted': serverDeleted,
    'server_record': serverRecord,
  };
}

class SyncPushResponse {
  const SyncPushResponse({
    required this.instanceId,
    required this.syncEpoch,
    required this.results,
  });

  final String instanceId;
  final String syncEpoch;
  final List<SyncPushReceiptItem> results;

  factory SyncPushResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['results'] as List<dynamic>;
    return SyncPushResponse(
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      results: raw
          .map(
            (e) => SyncPushReceiptItem.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'results': results.map((e) => e.toJson()).toList(),
  };
}

class SyncRoundLedgerVector {
  const SyncRoundLedgerVector({
    required this.ledgerId,
    required this.membershipEpoch,
    required this.contentEpoch,
    required this.ledgerVersion,
    required this.highWatermark,
  });

  final String ledgerId;
  final String membershipEpoch;
  final String contentEpoch;
  final String ledgerVersion;
  final String highWatermark;

  factory SyncRoundLedgerVector.fromJson(Map<String, dynamic> json) {
    return SyncRoundLedgerVector(
      ledgerId: json['ledger_id'] as String,
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
      ),
      contentEpoch: Uint64String.requireValid(json['content_epoch'] as String),
      ledgerVersion: Uint64String.requireValid(
        json['ledger_version'] as String,
      ),
      highWatermark: Uint64String.requireValid(
        json['high_watermark'] as String,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'ledger_id': ledgerId,
    'membership_epoch': membershipEpoch,
    'content_epoch': contentEpoch,
    'ledger_version': ledgerVersion,
    'high_watermark': highWatermark,
  };
}

class SyncRoundResponse {
  const SyncRoundResponse({
    required this.syncRoundId,
    required this.instanceId,
    required this.syncEpoch,
    required this.userHighWatermark,
    required this.ledgers,
    required this.accountBalanceVersions,
    required this.expiresAt,
  });

  final String syncRoundId;
  final String instanceId;
  final String syncEpoch;
  final String userHighWatermark;
  final List<SyncRoundLedgerVector> ledgers;
  final Map<String, String> accountBalanceVersions;
  final String expiresAt;

  factory SyncRoundResponse.fromJson(Map<String, dynamic> json) {
    final rawLedgers = json['ledgers'] as List<dynamic>;
    final rawAbv = json['account_balance_versions'] as Map<dynamic, dynamic>;
    return SyncRoundResponse(
      syncRoundId: json['sync_round_id'] as String,
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      userHighWatermark: Uint64String.requireValid(
        json['user_high_watermark'] as String,
      ),
      ledgers: rawLedgers
          .map(
            (e) => SyncRoundLedgerVector.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
      accountBalanceVersions: rawAbv.map(
        (k, v) => MapEntry(k as String, Uint64String.requireValid(v as String)),
      ),
      expiresAt: json['expires_at'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'sync_round_id': syncRoundId,
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'user_high_watermark': userHighWatermark,
    'ledgers': ledgers.map((e) => e.toJson()).toList(),
    'account_balance_versions': accountBalanceVersions,
    'expires_at': expiresAt,
  };
}

class SyncUserDeltaItem {
  const SyncUserDeltaItem({
    required this.entityType,
    required this.seq,
    required this.deleted,
    required this.record,
  });

  final String entityType;
  final String seq;
  final bool deleted;
  final Object record;

  factory SyncUserDeltaItem.fromJson(Map<String, dynamic> json) {
    final entityType = json['entity_type'] as String;
    final rawRecord = Map<String, dynamic>.from(
      json['record'] as Map<dynamic, dynamic>,
    );
    final Object parsedRecord = switch (entityType) {
      'account' => AccountDto.fromJson(rawRecord),
      'account_valuation' => AccountValuationDto.fromJson(rawRecord),
      'account_adjustment' => AccountAdjustmentDto.fromJson(rawRecord),
      'saving_plan' => SavingPlanDto.fromJson(rawRecord),
      'recurring_task' => RecurringTaskDto.fromJson(rawRecord),
      'transaction' => TransactionDto.fromJson(rawRecord),
      _ => throw FormatException('Unknown user delta entity_type: $entityType'),
    };
    return SyncUserDeltaItem(
      entityType: entityType,
      seq: Uint64String.requireValid(json['seq'] as String),
      deleted: json['deleted'] as bool,
      record: parsedRecord,
    );
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> serializedRecord = switch (record) {
      final AccountDto r => r.toJson(),
      final AccountValuationDto r => r.toJson(),
      final AccountAdjustmentDto r => r.toJson(),
      final SavingPlanDto r => r.toJson(),
      final RecurringTaskDto r => r.toJson(),
      final TransactionDto r => r.toJson(),
      _ => throw StateError('Unsupported user delta record type'),
    };
    return {
      'entity_type': entityType,
      'seq': seq,
      'deleted': deleted,
      'record': serializedRecord,
    };
  }
}

class SyncPullUserResponse {
  const SyncPullUserResponse({
    required this.snapshotId,
    required this.syncRoundId,
    required this.scope,
    required this.syncEpoch,
    required this.highWatermark,
    required this.latestSeq,
    required this.expiresAt,
    required this.hasMore,
    required this.nextPageToken,
    required this.accountBalanceVersions,
    required this.items,
  });

  final String snapshotId;
  final String syncRoundId;
  final String scope;
  final String syncEpoch;
  final String highWatermark;
  final String latestSeq;
  final String expiresAt;
  final bool hasMore;
  final String? nextPageToken;
  final Map<String, String> accountBalanceVersions;
  final List<SyncUserDeltaItem> items;

  factory SyncPullUserResponse.fromJson(Map<String, dynamic> json) {
    final rawAbv = json['account_balance_versions'] as Map<dynamic, dynamic>;
    final rawItems = json['items'] as List<dynamic>;
    return SyncPullUserResponse(
      snapshotId: json['snapshot_id'] as String,
      syncRoundId: json['sync_round_id'] as String,
      scope: json['scope'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      highWatermark: Uint64String.requireValid(
        json['high_watermark'] as String,
      ),
      latestSeq: Uint64String.requireValid(json['latest_seq'] as String),
      expiresAt: json['expires_at'] as String,
      hasMore: json['has_more'] as bool,
      nextPageToken: json['next_page_token'] as String?,
      accountBalanceVersions: rawAbv.map(
        (k, v) => MapEntry(k as String, Uint64String.requireValid(v as String)),
      ),
      items: rawItems
          .map(
            (e) => SyncUserDeltaItem.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'snapshot_id': snapshotId,
    'sync_round_id': syncRoundId,
    'scope': scope,
    'sync_epoch': syncEpoch,
    'high_watermark': highWatermark,
    'latest_seq': latestSeq,
    'expires_at': expiresAt,
    'has_more': hasMore,
    'next_page_token': nextPageToken,
    'account_balance_versions': accountBalanceVersions,
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class SyncLedgerDeltaItem {
  const SyncLedgerDeltaItem({
    required this.entityType,
    required this.seq,
    required this.deleted,
    required this.record,
  });

  final String entityType;
  final String seq;
  final bool deleted;
  final Object record;

  factory SyncLedgerDeltaItem.fromJson(Map<String, dynamic> json) {
    final entityType = json['entity_type'] as String;
    final rawRecord = Map<String, dynamic>.from(
      json['record'] as Map<dynamic, dynamic>,
    );
    final Object parsedRecord = switch (entityType) {
      'ledger' => LedgerDto.fromJson(rawRecord),
      'ledger_member' => LedgerMemberDto.fromJson(rawRecord),
      'category' => CategoryDto.fromJson(rawRecord),
      'transaction' => TransactionDto.fromJson(rawRecord),
      _ => throw FormatException(
        'Unknown ledger delta entity_type: $entityType',
      ),
    };
    return SyncLedgerDeltaItem(
      entityType: entityType,
      seq: Uint64String.requireValid(json['seq'] as String),
      deleted: json['deleted'] as bool,
      record: parsedRecord,
    );
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> serializedRecord = switch (record) {
      final LedgerDto r => r.toJson(),
      final LedgerMemberDto r => r.toJson(),
      final CategoryDto r => r.toJson(),
      final TransactionDto r => r.toJson(),
      _ => throw StateError('Unsupported ledger delta record type'),
    };
    return {
      'entity_type': entityType,
      'seq': seq,
      'deleted': deleted,
      'record': serializedRecord,
    };
  }
}

class SyncPullLedgerResponse {
  const SyncPullLedgerResponse({
    required this.snapshotId,
    required this.syncRoundId,
    required this.scope,
    required this.ledgerId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.contentEpoch,
    required this.ledgerVersion,
    required this.highWatermark,
    required this.latestSeq,
    required this.expiresAt,
    required this.hasMore,
    required this.nextPageToken,
    required this.items,
    this.boundAccounts,
  });

  final String snapshotId;
  final String syncRoundId;
  final String scope;
  final String ledgerId;
  final String syncEpoch;
  final String membershipEpoch;
  final String contentEpoch;
  final String ledgerVersion;
  final String highWatermark;
  final String latestSeq;
  final String expiresAt;
  final bool hasMore;
  final String? nextPageToken;
  final List<SyncLedgerDeltaItem> items;
  final List<LedgerBoundAccountDto>? boundAccounts;

  factory SyncPullLedgerResponse.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>;
    final rawBound = json['bound_accounts'] as List<dynamic>?;
    return SyncPullLedgerResponse(
      snapshotId: json['snapshot_id'] as String,
      syncRoundId: json['sync_round_id'] as String,
      scope: json['scope'] as String,
      ledgerId: json['ledger_id'] as String,
      syncEpoch: Uint64String.requireValid(json['sync_epoch'] as String),
      membershipEpoch: Uint64String.requireValid(
        json['membership_epoch'] as String,
      ),
      contentEpoch: Uint64String.requireValid(json['content_epoch'] as String),
      ledgerVersion: Uint64String.requireValid(
        json['ledger_version'] as String,
      ),
      highWatermark: Uint64String.requireValid(
        json['high_watermark'] as String,
      ),
      latestSeq: Uint64String.requireValid(json['latest_seq'] as String),
      expiresAt: json['expires_at'] as String,
      hasMore: json['has_more'] as bool,
      nextPageToken: json['next_page_token'] as String?,
      items: rawItems
          .map(
            (e) => SyncLedgerDeltaItem.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
      boundAccounts: rawBound
          ?.map(
            (e) => LedgerBoundAccountDto.fromJson(
              Map<String, dynamic>.from(e as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'snapshot_id': snapshotId,
    'sync_round_id': syncRoundId,
    'scope': scope,
    'ledger_id': ledgerId,
    'sync_epoch': syncEpoch,
    'membership_epoch': membershipEpoch,
    'content_epoch': contentEpoch,
    'ledger_version': ledgerVersion,
    'high_watermark': highWatermark,
    'latest_seq': latestSeq,
    'expires_at': expiresAt,
    'has_more': hasMore,
    'next_page_token': nextPageToken,
    'items': items.map((e) => e.toJson()).toList(),
    if (boundAccounts != null)
      'bound_accounts': boundAccounts!.map((e) => e.toJson()).toList(),
  };
}
