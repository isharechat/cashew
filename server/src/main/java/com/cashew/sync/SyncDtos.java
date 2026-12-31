package com.cashew.sync;

import com.cashew.common.ErrorCode;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import tools.jackson.databind.JsonNode;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;
import java.util.UUID;

public final class SyncDtos {

    private SyncDtos() {
    }

    public record SyncHandshakeRequest(
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("client_protocol_version") @NotNull @Min(1) Integer clientProtocolVersion,
            @JsonProperty("client_version") @NotBlank String clientVersion,
            @JsonProperty("client_sync_epoch") @NotBlank String clientSyncEpoch,
            @JsonProperty("known_ledger_ids") @Size(max = 500) List<UUID> knownLedgerIds
    ) {
    }

    public record LedgerManifestEntry(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("name") String name,
            @JsonProperty("role") String role,
            @JsonProperty("membership_epoch") String membershipEpoch,
            @JsonProperty("ledger_version") String ledgerVersion,
            @JsonProperty("content_epoch") String contentEpoch,
            @JsonProperty("hidden_at") OffsetDateTime hiddenAt,
            @JsonProperty("latest_seq") String latestSeq
    ) {
    }

    public record SyncHandshakeResponse(
            @JsonProperty("instance_id") UUID instanceId,
            @JsonProperty("protocol_version") int protocolVersion,
            @JsonProperty("minimum_client_version") String minimumClientVersion,
            @JsonProperty("sync_epoch") String syncEpoch,
            @JsonProperty("auth_epoch") String authEpoch,
            @JsonProperty("server_time") OffsetDateTime serverTime,
            @JsonProperty("sync_epoch_changed") boolean syncEpochChanged,
            @JsonProperty("user_latest_seq") String userLatestSeq,
            @JsonProperty("ledgers") List<LedgerManifestEntry> ledgers,
            @JsonProperty("revoked_ledger_ids") List<UUID> revokedLedgerIds
    ) {
    }

    public record SyncMutationItem(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("scope") @NotBlank String scope,
            @JsonProperty("entity_type") @NotBlank String entityType,
            @JsonProperty("operation") @NotBlank String operation,
            @JsonProperty("entity_id") @NotNull UUID entityId,
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("base_seq") String baseSeq,
            @JsonProperty("membership_epoch") String membershipEpoch,
            @JsonProperty("content_epoch") String contentEpoch,
            @JsonProperty("referenced_ledger_id") UUID referencedLedgerId,
            @JsonProperty("referenced_ledger_membership_epoch") String referencedLedgerMembershipEpoch,
            @JsonProperty("referenced_ledger_content_epoch") String referencedLedgerContentEpoch,
            @JsonProperty("payload") @NotNull JsonNode payload
    ) {
    }

    public record SyncPushRequest(
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("mutations") @NotEmpty @Size(min = 1, max = 100) List<@Valid SyncMutationItem> mutations
    ) {
    }

    public record SyncPushReceiptItem(
            @JsonProperty("mutation_id") UUID mutationId,
            @JsonProperty("entity_type") String entityType,
            @JsonProperty("entity_id") UUID entityId,
            @JsonProperty("status") String status,
            @JsonProperty("assigned_seq") String assignedSeq,
            @JsonProperty("account_balance_versions") Map<UUID, String> accountBalanceVersions,
            @JsonProperty("error_code") ErrorCode errorCode,
            @JsonProperty("message") String message,
            @JsonProperty("retryable") Boolean retryable,
            @JsonProperty("server_deleted") Boolean serverDeleted,
            @JsonProperty("server_record") JsonNode serverRecord
    ) {
    }

    public record SyncPushResponse(
            @JsonProperty("instance_id") UUID instanceId,
            @JsonProperty("sync_epoch") String syncEpoch,
            @JsonProperty("results") List<SyncPushReceiptItem> results
    ) {
    }

    public record OpenSyncRoundRequest(
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("ledger_ids") @Size(max = 500) List<UUID> ledgerIds,
            @JsonProperty("user_since_seq") String userSinceSeq,
            @JsonProperty("ledger_since_seqs") Map<UUID, String> ledgerSinceSeqs
    ) {
    }

    public record SyncRoundLedgerVector(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("membership_epoch") String membershipEpoch,
            @JsonProperty("content_epoch") String contentEpoch,
            @JsonProperty("ledger_version") String ledgerVersion,
            @JsonProperty("high_watermark") String highWatermark
    ) {
    }

    public record SyncRoundResponse(
            @JsonProperty("sync_round_id") UUID syncRoundId,
            @JsonProperty("instance_id") UUID instanceId,
            @JsonProperty("sync_epoch") String syncEpoch,
            @JsonProperty("user_high_watermark") String userHighWatermark,
            @JsonProperty("ledgers") List<SyncRoundLedgerVector> ledgers,
            @JsonProperty("account_balance_versions") Map<UUID, String> accountBalanceVersions,
            @JsonProperty("expires_at") OffsetDateTime expiresAt
    ) {
    }

    public record SyncPullUserRequest(
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("sync_round_id") @NotNull UUID syncRoundId,
            @JsonProperty("since_seq") @NotBlank String sinceSeq,
            @JsonProperty("snapshot_id") UUID snapshotId,
            @JsonProperty("page_token") String pageToken,
            @JsonProperty("page_size") @Min(1) @Max(500) Integer pageSize
    ) {
    }

    public record SyncDeltaItem(
            @JsonProperty("entity_type") String entityType,
            @JsonProperty("seq") String seq,
            @JsonProperty("deleted") boolean deleted,
            @JsonProperty("record") JsonNode record
    ) {
    }

    public record SyncPullUserResponse(
            @JsonProperty("snapshot_id") UUID snapshotId,
            @JsonProperty("sync_round_id") UUID syncRoundId,
            @JsonProperty("scope") String scope,
            @JsonProperty("sync_epoch") String syncEpoch,
            @JsonProperty("high_watermark") String highWatermark,
            @JsonProperty("latest_seq") String latestSeq,
            @JsonProperty("expires_at") OffsetDateTime expiresAt,
            @JsonProperty("has_more") boolean hasMore,
            @JsonProperty("next_page_token") String nextPageToken,
            @JsonProperty("account_balance_versions") Map<UUID, String> accountBalanceVersions,
            @JsonProperty("items") List<SyncDeltaItem> items
    ) {
    }

    public record SyncPullLedgerRequest(
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("sync_round_id") @NotNull UUID syncRoundId,
            @JsonProperty("ledger_id") @NotNull UUID ledgerId,
            @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
            @JsonProperty("content_epoch") @NotBlank String contentEpoch,
            @JsonProperty("since_seq") @NotBlank String sinceSeq,
            @JsonProperty("snapshot_id") UUID snapshotId,
            @JsonProperty("page_token") String pageToken,
            @JsonProperty("page_size") @Min(1) @Max(500) Integer pageSize
    ) {
    }

    public record SyncPullLedgerResponse(
            @JsonProperty("snapshot_id") UUID snapshotId,
            @JsonProperty("sync_round_id") UUID syncRoundId,
            @JsonProperty("scope") String scope,
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("sync_epoch") String syncEpoch,
            @JsonProperty("membership_epoch") String membershipEpoch,
            @JsonProperty("content_epoch") String contentEpoch,
            @JsonProperty("ledger_version") String ledgerVersion,
            @JsonProperty("high_watermark") String highWatermark,
            @JsonProperty("latest_seq") String latestSeq,
            @JsonProperty("expires_at") OffsetDateTime expiresAt,
            @JsonProperty("has_more") boolean hasMore,
            @JsonProperty("next_page_token") String nextPageToken,
            @JsonProperty("items") List<SyncDeltaItem> items,
            @JsonProperty("bound_accounts") List<com.cashew.ledger.LedgerDtos.LedgerBoundAccountDto> boundAccounts
    ) {
    }
}
