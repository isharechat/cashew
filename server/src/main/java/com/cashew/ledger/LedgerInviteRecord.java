package com.cashew.ledger;

import java.time.Instant;
import java.util.UUID;

public record LedgerInviteRecord(
        UUID id,
        UUID ledgerId,
        String code,
        UUID createdBy,
        Instant createdAt,
        Instant expiresAt,
        Instant revokedAt,
        int usedCount
) {
}
