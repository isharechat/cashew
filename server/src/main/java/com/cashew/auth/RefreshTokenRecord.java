package com.cashew.auth;

import java.time.Instant;
import java.util.UUID;

public record RefreshTokenRecord(
        UUID id,
        UUID userId,
        String tokenHash,
        long authEpoch,
        Instant expiresAt,
        Instant revokedAt,
        Instant createdAt
) {
}
