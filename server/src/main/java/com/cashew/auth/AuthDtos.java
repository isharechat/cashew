package com.cashew.auth;

import com.cashew.ledger.LedgerDtos;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public final class AuthDtos {

    private AuthDtos() {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record UserProfileDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("email") String email,
            @JsonProperty("nickname") String nickname,
            @JsonProperty("is_admin") boolean isAdmin,
            @JsonProperty("created_at") OffsetDateTime createdAt
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record UserProfileResponse(
            @JsonProperty("user") UserProfileDto user,
            @JsonProperty("auth_epoch") String authEpoch,
            @JsonProperty("instance_id") UUID instanceId,
            @JsonProperty("sync_epoch") String syncEpoch
    ) {
    }

    public record RegisterRequest(
            @JsonProperty("email") @NotBlank @Size(max = 254) String email,
            @JsonProperty("password") @NotBlank @Size(min = 8, max = 128) String password,
            @JsonProperty("nickname") @NotBlank @Size(min = 1, max = 64) String nickname,
            @JsonProperty("invite_code") @Size(max = 64) String inviteCode
    ) {
    }

    public record LoginRequest(
            @JsonProperty("email") @NotBlank @Size(max = 254) String email,
            @JsonProperty("password") @NotBlank @Size(max = 128) String password
    ) {
    }

    public record RefreshTokenRequest(
            @JsonProperty("refresh_token") @NotBlank String refreshToken
    ) {
    }

    public record LogoutRequest(
            @JsonProperty("refresh_token") @NotBlank String refreshToken
    ) {
    }

    public record ChangePasswordRequest(
            @JsonProperty("current_password") @NotBlank @Size(max = 128) String currentPassword,
            @JsonProperty("new_password") @NotBlank @Size(min = 8, max = 128) String newPassword
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record ChangePasswordResponse(
            @JsonProperty("ok") boolean ok,
            @JsonProperty("revoked_all_sessions") boolean revokedAllSessions
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record AuthTokenResponse(
            @JsonProperty("access_token") String accessToken,
            @JsonProperty("refresh_token") String refreshToken,
            @JsonProperty("token_type") String tokenType,
            @JsonProperty("expires_in_seconds") long expiresInSeconds,
            @JsonProperty("instance_id") UUID instanceId,
            @JsonProperty("sync_epoch") String syncEpoch,
            @JsonProperty("auth_epoch") String authEpoch,
            @JsonProperty("user") UserProfileDto user
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record AuthRegisterResponse(
            @JsonProperty("access_token") String accessToken,
            @JsonProperty("refresh_token") String refreshToken,
            @JsonProperty("token_type") String tokenType,
            @JsonProperty("expires_in_seconds") long expiresInSeconds,
            @JsonProperty("instance_id") UUID instanceId,
            @JsonProperty("sync_epoch") String syncEpoch,
            @JsonProperty("auth_epoch") String authEpoch,
            @JsonProperty("user") UserProfileDto user,
            @JsonProperty("initial_ledger") LedgerDtos.LedgerSummaryDto initialLedger
    ) {
    }

    public record CreateRegistrationInviteRequest(
            @JsonProperty("expires_at") OffsetDateTime expiresAt,
            @JsonProperty("note") @Size(max = 120) String note
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record RegistrationInviteDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("code") String code,
            @JsonProperty("note") String note,
            @JsonProperty("created_by") UUID createdBy,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("expires_at") OffsetDateTime expiresAt,
            @JsonProperty("revoked_at") OffsetDateTime revokedAt,
            @JsonProperty("used_count") int usedCount
    ) {
    }

    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record RegistrationInviteListResponse(
            @JsonProperty("invites") List<RegistrationInviteDto> invites
    ) {
    }
}
