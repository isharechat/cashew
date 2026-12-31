package com.cashew.transaction;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;
import java.util.UUID;

public final class TransactionDtos {

    private TransactionDtos() {
    }

    public record TransactionDto(
            UUID id,
            String scope,
            UUID ownerUserId,
            UUID ledgerId,
            boolean authorDetached,
            boolean accountMasked,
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
            OffsetDateTime detachedAt,
            String note,
            String source,
            String importSourceId,
            LocalDate bizDate,
            String bizTime,
            UUID createdBy,
            OffsetDateTime createdAt,
            OffsetDateTime updatedAt,
            OffsetDateTime deletedAt,
            String lastSeq
    ) {
    }

    public record TransactionListResponse(List<TransactionDto> transactions) {
    }

    public record CreateTransactionRequest(
            @NotNull UUID id,
            @NotNull UUID mutationId,
            @NotNull UUID instanceId,
            @NotBlank String syncEpoch,
            @NotBlank String scope,
            UUID ledgerId,
            String membershipEpoch,
            String contentEpoch,
            @NotBlank String type,
            @NotNull Long amountCent,
            @NotNull UUID accountId,
            UUID toAccountId,
            UUID categoryId,
            UUID originalTransactionId,
            UUID savingPlanId,
            String note,
            @NotNull LocalDate bizDate,
            String bizTime
    ) {
    }

    public record UpdateTransactionRequest(
            @NotNull UUID mutationId,
            @NotNull UUID instanceId,
            @NotBlank String syncEpoch,
            @NotBlank String baseSeq,
            String membershipEpoch,
            String contentEpoch,
            UUID ledgerId,
            String type,
            @NotNull Long amountCent,
            @NotNull UUID accountId,
            UUID toAccountId,
            UUID categoryId,
            UUID originalTransactionId,
            UUID savingPlanId,
            String note,
            @NotNull LocalDate bizDate,
            String bizTime
    ) {
    }

    public record DeleteTransactionRequest(
            @NotNull UUID mutationId,
            @NotNull UUID instanceId,
            @NotBlank String syncEpoch,
            @NotBlank String baseSeq,
            String membershipEpoch,
            String contentEpoch
    ) {
    }

    public record TransactionMutationResponse(
            TransactionDto transaction,
            Map<UUID, String> accountBalanceVersions
    ) {
    }
}
