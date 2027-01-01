package com.cashew.account;

import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public final class AccountDtos {

    private AccountDtos() {}

    public record CreditCardDueDayRuleDto(
            @JsonProperty("rule_type") @NotBlank String ruleType,
            @JsonProperty("value") @NotNull @Min(1) @Max(31) Integer value
    ) {}

    public record AccountDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("user_id") UUID userId,
            @JsonProperty("account_group") String accountGroup,
            @JsonProperty("sub_type") String subType,
            @JsonProperty("icon_key") String iconKey,
            @JsonProperty("name") String name,
            @JsonProperty("note") String note,
            @JsonProperty("include_in_net_worth") boolean includeInNetWorth,
            @JsonProperty("opening_balance_cent") long openingBalanceCent,
            @JsonProperty("opening_effective_date") LocalDate openingEffectiveDate,
            @JsonProperty("account_balance_version") String accountBalanceVersion,
            @JsonProperty("sort") int sort,
            @JsonProperty("credit_limit_cent") Long creditLimitCent,
            @JsonProperty("statement_day") Integer statementDay,
            @JsonProperty("due_day_rule") CreditCardDueDayRuleDto dueDayRule,
            @JsonProperty("statement_day_inclusion") String statementDayInclusion,
            @JsonProperty("debt_baseline_state") String debtBaselineState,
            @JsonProperty("baseline_statement_date") LocalDate baselineStatementDate,
            @JsonProperty("opening_billed_debt_cent") Long openingBilledDebtCent,
            @JsonProperty("archived_at") OffsetDateTime archivedAt,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("updated_at") OffsetDateTime updatedAt,
            @JsonProperty("deleted_at") OffsetDateTime deletedAt,
            @JsonProperty("last_seq") String lastSeq
    ) {}

    public record AccountListResponse(
            @JsonProperty("accounts") List<AccountDto> accounts
    ) {}

    public record CreateAccountRequest(
            @JsonProperty("id") @NotNull UUID id,
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("account_group") @NotBlank String accountGroup,
            @JsonProperty("sub_type") @NotBlank String subType,
            @JsonProperty("icon_key") @NotBlank @Size(max = 64) String iconKey,
            @JsonProperty("name") @NotBlank @Size(max = 64) String name,
            @JsonProperty("note") @Size(max = 200) String note,
            @JsonProperty("include_in_net_worth") @NotNull Boolean includeInNetWorth,
            @JsonProperty("opening_balance_cent") @NotNull Long openingBalanceCent,
            @JsonProperty("opening_effective_date") LocalDate openingEffectiveDate,
            @JsonProperty("sort") Integer sort,
            @JsonProperty("credit_limit_cent") Long creditLimitCent,
            @JsonProperty("statement_day") Integer statementDay,
            @JsonProperty("due_day_rule") @Valid CreditCardDueDayRuleDto dueDayRule,
            @JsonProperty("statement_day_inclusion") String statementDayInclusion,
            @JsonProperty("opening_billed_debt_cent") Long openingBilledDebtCent,
            @JsonProperty("baseline_statement_date") LocalDate baselineStatementDate
    ) {}

    public record UpdateAccountRequest(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq,
            @JsonProperty("name") @NotBlank @Size(max = 64) String name,
            @JsonProperty("icon_key") @NotBlank @Size(max = 64) String iconKey,
            @JsonProperty("note") @Size(max = 200) String note,
            @JsonProperty("include_in_net_worth") @NotNull Boolean includeInNetWorth,
            @JsonProperty("opening_balance_cent") @NotNull Long openingBalanceCent,
            @JsonProperty("opening_effective_date") LocalDate openingEffectiveDate,
            @JsonProperty("sort") @NotNull Integer sort,
            @JsonProperty("credit_limit_cent") Long creditLimitCent,
            @JsonProperty("statement_day") Integer statementDay,
            @JsonProperty("due_day_rule") @Valid CreditCardDueDayRuleDto dueDayRule,
            @JsonProperty("statement_day_inclusion") String statementDayInclusion,
            @JsonProperty("opening_billed_debt_cent") Long openingBilledDebtCent,
            @JsonProperty("baseline_statement_date") LocalDate baselineStatementDate,
            @JsonProperty("initialization_only") Boolean initializationOnly,
            @JsonProperty("expected_account_balance_version") String expectedAccountBalanceVersion
    ) {}

    public record ArchiveEntityRequest(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq,
            @JsonProperty("archive_bound_saving_plans") Boolean archiveBoundSavingPlans
    ) {
        public ArchiveEntityRequest(UUID mutationId, UUID instanceId, String syncEpoch, String baseSeq) {
            this(mutationId, instanceId, syncEpoch, baseSeq, false);
        }
    }

    public record OptimisticDeleteRequest(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq
    ) {}
}
