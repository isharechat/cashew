package com.cashew.auth;

import java.time.Instant;
import java.util.UUID;

public record RegistrationInviteRecord(
        UUID id,
        String code,
        String note,
        UUID createdBy,
        Instant createdAt,
        Instant expiresAt,
        Instant revokedAt,
        int usedCount
) {
}
