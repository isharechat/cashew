package com.cashew.ledger;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public final class LedgerDtos {

    private LedgerDtos() {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("name") String name,
            @JsonProperty("ledger_type") String ledgerType,
            @JsonProperty("cover_key") String coverKey,
            @JsonProperty("is_initial") boolean isInitial,
            @JsonProperty("ledger_version") String ledgerVersion,
            @JsonProperty("content_epoch") String contentEpoch,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("updated_at") OffsetDateTime updatedAt,
            @JsonProperty("deleted_at") OffsetDateTime deletedAt
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerMemberDto(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("user_id") UUID userId,
            @JsonProperty("nickname") String nickname,
            @JsonProperty("role") String role,
            @JsonProperty("status") String status,
            @JsonProperty("membership_epoch") String membershipEpoch,
            @JsonProperty("hidden_at") OffsetDateTime hiddenAt,
            @JsonProperty("joined_at") OffsetDateTime joinedAt
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerSummaryDto(
            @JsonProperty("ledger") LedgerDto ledger,
            @JsonProperty("membership") LedgerMemberDto membership
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerListResponse(
            @JsonProperty("ledgers") List<LedgerSummaryDto> ledgers
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerMemberListResponse(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("ledger_version") String ledgerVersion,
            @JsonProperty("members") List<LedgerMemberDto> members
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerBoundAccountDto(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("account_id") UUID accountId,
            @JsonProperty("owner_user_id") UUID ownerUserId,
            @JsonProperty("owner_nickname") String ownerNickname,
            @JsonProperty("bound_by_user_id") UUID boundByUserId,
            @JsonProperty("account_group") String accountGroup,
            @JsonProperty("sub_type") String subType,
            @JsonProperty("icon_key") String iconKey,
            @JsonProperty("name") String name,
            @JsonProperty("note") String note,
            @JsonProperty("current_balance_cent") long currentBalanceCent,
            @JsonProperty("credit_limit_cent") Long creditLimitCent,
            @JsonProperty("archived_at") OffsetDateTime archivedAt,
            @JsonProperty("created_at") OffsetDateTime createdAt
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerBoundAccountListResponse(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("ledger_version") String ledgerVersion,
            @JsonProperty("accounts") List<LedgerBoundAccountDto> accounts
    ) {
    }

    public record BindLedgerAccountCommandRequest(
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
            @JsonProperty("expected_ledger_version") @NotBlank String expectedLedgerVersion,
            @JsonProperty("account_id") @NotNull UUID accountId
    ) {
    }

    public record UnbindLedgerAccountCommandRequest(
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
            @JsonProperty("expected_ledger_version") @NotBlank String expectedLedgerVersion
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerBoundAccountCommandResponse(
            @JsonProperty("command_id") UUID commandId,
            @JsonProperty("idempotent_replay") boolean idempotentReplay,
            @JsonProperty("ledger") LedgerDto ledger,
            @JsonProperty("accounts") List<LedgerBoundAccountDto> accounts
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerInviteDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("code") String code,
            @JsonProperty("created_by") UUID createdBy,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("expires_at") OffsetDateTime expiresAt,
            @JsonProperty("revoked_at") OffsetDateTime revokedAt,
            @JsonProperty("used_count") int usedCount
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerInviteListResponse(
            @JsonProperty("invites") List<LedgerInviteDto> invites
    ) {
    }

    public record StandardLedgerCommandBase(
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
            @JsonProperty("expected_ledger_version") @NotBlank String expectedLedgerVersion
    ) {
    }

    public record CreateLedgerInviteCommandRequest(
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("membership_epoch") @NotBlank String membershipEpoch,
            @JsonProperty("expected_ledger_version") @NotBlank String expectedLedgerVersion,
            @JsonProperty("expires_at") OffsetDateTime expiresAt
    ) {
    }

    public record JoinLedgerCommandRequest(
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("invite_code") @NotBlank @Size(min = 1, max = 64) String inviteCode
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerInviteCommandResponse(
            @JsonProperty("command_id") UUID commandId,
            @JsonProperty("idempotent_replay") boolean idempotentReplay,
            @JsonProperty("ledger_version") String ledgerVersion,
            @JsonProperty("invite") LedgerInviteDto invite
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record LedgerCommandResponse(
            @JsonProperty("command_id") UUID commandId,
            @JsonProperty("idempotent_replay") boolean idempotentReplay,
            @JsonProperty("ledger") LedgerDto ledger,
            @JsonProperty("membership") LedgerMemberDto membership
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record CategoryDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("kind") String kind,
            @JsonProperty("parent_id") UUID parentId,
            @JsonProperty("name") String name,
            @JsonProperty("icon") String icon,
            @JsonProperty("sort") int sort,
            @JsonProperty("archived_at") OffsetDateTime archivedAt,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("updated_at") OffsetDateTime updatedAt,
            @JsonProperty("deleted_at") OffsetDateTime deletedAt,
            @JsonProperty("last_seq") String lastSeq
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record CategoryListResponse(
            @JsonProperty("categories") List<CategoryDto> categories
    ) {
    }
}
