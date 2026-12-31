package com.cashew.transaction;

import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

public record TransactionRecord(
        UUID id,
        String scope,
        UUID ownerUserId,
        UUID ledgerId,
        boolean authorDetached,
        String type,
        long amountCent,
        UUID accountId,
        UUID toAccountId,
        UUID categoryId,
        UUID originalTransactionId,
        UUID recurringTaskId,
        LocalDate plannedOccurrence,
        UUID savingPlanId,
        UUID originLedgerId,
        UUID originTransactionId,
        String detachedLedgerName,
        String detachedCategoryName,
        Instant detachedAt,
        String note,
        String source,
        String importSourceId,
        LocalDate bizDate,
        String bizTime,
        UUID createdBy,
        Instant createdAt,
        Instant updatedAt,
        Instant deletedAt,
        long lastSeq
) {
}
