package com.cashew.auth;

import java.time.Instant;
import java.util.UUID;

public record UserRecord(
        UUID id,
        String email,
        String passwordHash,
        String nickname,
        boolean admin,
        long tokenVersion,
        Instant createdAt,
        Instant updatedAt
) {
}
