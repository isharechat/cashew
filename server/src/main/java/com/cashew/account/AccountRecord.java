package com.cashew.account;

import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

public record AccountRecord(
        UUID id,
        UUID userId,
        String accountGroup,
        String subType,
        String iconKey,
        String name,
        String note,
        boolean includeInNetWorth,
        long openingBalanceCent,
        LocalDate openingEffectiveDate,
        long accountBalanceVersion,
        int sort,
        Long creditLimitCent,
        Integer statementDay,
        String dueDayRuleType,
        Integer dueDayRuleValue,
        String statementDayInclusion,
        String debtBaselineState,
        LocalDate baselineStatementDate,
        Long openingBilledDebtCent,
        Instant archivedAt,
        Instant createdAt,
        Instant updatedAt,
        Instant deletedAt,
        long lastSeq
) {}
