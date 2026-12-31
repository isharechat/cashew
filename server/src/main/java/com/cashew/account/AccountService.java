package com.cashew.account;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;

@Service
public class AccountService {

    public static final long MAX_SINGLE_AMOUNT_CENT = 99_999_999_999L;

    private final AccountRepository accountRepository;
    private final AccountReferenceInspector referenceInspector;
    private final AppMetaRepository appMetaRepository;
    private final JdbcClient jdbcClient;
    private final Clock clock;

    public AccountService(
            AccountRepository accountRepository,
            AccountReferenceInspector referenceInspector,
            AppMetaRepository appMetaRepository,
            JdbcClient jdbcClient,
            Clock clock
    ) {
        this.accountRepository = accountRepository;
        this.referenceInspector = referenceInspector;
        this.appMetaRepository = appMetaRepository;
        this.jdbcClient = jdbcClient;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public AccountDtos.AccountListResponse listAccounts(AuthenticatedUser actor) {
        List<AccountDtos.AccountDto> dtos = accountRepository.findActiveByUserId(actor.user().id())
                .stream()
                .map(AccountService::toDto)
                .toList();
        return new AccountDtos.AccountListResponse(dtos);
    }

    @Transactional
    public AccountDtos.AccountDto createAccount(AuthenticatedUser actor, AccountDtos.CreateAccountRequest req) {
        validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());

        if (!AccountGroupSubTypeCatalog.isValidGroup(req.accountGroup())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid account_group");
        }
        if (!AccountGroupSubTypeCatalog.isValidSubTypeForGroup(req.accountGroup(), req.subType())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "sub_type does not match account_group");
        }

        String trimmedName = normalizeRequiredText(req.name(), "name", 64);
        String trimmedIconKey = normalizeRequiredText(req.iconKey(), "icon_key", 64);
        String normalizedNote = normalizeOptionalNote(req.note());
        long openingBalanceCent = validateSignedAmount(req.openingBalanceCent());

        validateCreditCardFields(
                req.accountGroup(),
                req.creditLimitCent(),
                req.statementDay(),
                req.dueDayRule(),
                req.statementDayInclusion()
        );

        Instant now = clock.instant();
        LocalDate serverToday = LocalDate.ofInstant(now, TimeFormatters.BIZ_ZONE);
        LocalDate effectiveDate;
        if (openingBalanceCent == 0L) {
            if (req.openingEffectiveDate() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                        "Zero-balance account must have null opening_effective_date");
            }
            effectiveDate = null;
        } else {
            effectiveDate = req.openingEffectiveDate() != null ? req.openingEffectiveDate() : serverToday;
        }

        String debtBaselineState = null;
        if (AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(req.accountGroup())) {
            debtBaselineState = openingBalanceCent < 0L ? "pending_split" : "confirmed";
        }

        // Unified lock order (§6.1): user_seq_counter
        accountRepository.applyLockTimeout();
        long newSeq = accountRepository.lockAndIncrementUserSeq(actor.user().id(), now);

        if (accountRepository.existsActiveName(actor.user().id(), trimmedName, null)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                    "Account name already exists: " + trimmedName);
        }

        AccountRecord record = new AccountRecord(
                req.id(),
                actor.user().id(),
                req.accountGroup(),
                req.subType(),
                trimmedIconKey,
                trimmedName,
                normalizedNote,
                Boolean.TRUE.equals(req.includeInNetWorth()),
                openingBalanceCent,
                effectiveDate,
                1L,
                req.sort() == null ? 0 : req.sort(),
                req.creditLimitCent(),
                req.statementDay(),
                req.dueDayRule() == null ? null : req.dueDayRule().ruleType(),
                req.dueDayRule() == null ? null : req.dueDayRule().value(),
                req.statementDayInclusion(),
                debtBaselineState,
                null,
                null,
                null,
                now,
                now,
                null,
                newSeq
        );
        accountRepository.insert(record);
        return toDto(record);
    }

    @Transactional
    public AccountDtos.AccountDto updateAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.UpdateAccountRequest req
    ) {
        validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");

        String trimmedName = normalizeRequiredText(req.name(), "name", 64);
        String trimmedIconKey = normalizeRequiredText(req.iconKey(), "icon_key", 64);
        String normalizedNote = normalizeOptionalNote(req.note());
        long newOpeningBalanceCent = validateSignedAmount(req.openingBalanceCent());

        // Unified lock order (§6.1): ① accounts row -> ② user_seq_counter
        accountRepository.applyLockTimeout();
        AccountRecord existing = accountRepository.findByIdForUpdate(accountId)
                .filter(a -> a.userId().equals(actor.user().id()))
                .orElseThrow(() -> new ApiException(
                        HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found"));

        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Account has already been soft-deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "Account was modified concurrently (base_seq mismatch)");
        }

        validateCreditCardFields(
                existing.accountGroup(),
                req.creditLimitCent(),
                req.statementDay(),
                req.dueDayRule(),
                req.statementDayInclusion()
        );

        boolean openingBalanceChanged = existing.openingBalanceCent() != newOpeningBalanceCent;
        LocalDate newEffectiveDate;
        if (newOpeningBalanceCent == 0L) {
            if (req.openingEffectiveDate() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                        "Zero-balance account must have null opening_effective_date");
            }
            newEffectiveDate = null;
        } else {
            newEffectiveDate = req.openingEffectiveDate() != null
                    ? req.openingEffectiveDate()
                    : (existing.openingEffectiveDate() != null
                        ? existing.openingEffectiveDate()
                        : LocalDate.ofInstant(clock.instant(), TimeFormatters.BIZ_ZONE));
        }

        boolean effectiveDateChanged = !Objects.equals(existing.openingEffectiveDate(), newEffectiveDate);
        if (existing.archivedAt() != null && (openingBalanceChanged || effectiveDateChanged)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                    "Archived account cannot modify opening balance or effective date");
        }

        if (newEffectiveDate != null) {
            Optional<LocalDate> earliest = referenceInspector.findEarliestActiveEffectiveDate(accountId);
            if (earliest.isPresent() && newEffectiveDate.isAfter(earliest.get())) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                        "opening_effective_date cannot be later than earliest transaction/adjustment date " + earliest.get());
            }
        }

        Instant now = clock.instant();
        long newSeq = accountRepository.lockAndIncrementUserSeq(actor.user().id(), now);

        if (!existing.name().equals(trimmedName)
                && accountRepository.existsActiveName(actor.user().id(), trimmedName, accountId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                    "Account name already exists: " + trimmedName);
        }

        // Crucial invariant (§5.3): account_balance_version ONLY increments when opening_balance_cent changes.
        long newBalanceVersion = openingBalanceChanged || effectiveDateChanged
                ? existing.accountBalanceVersion() + 1L
                : existing.accountBalanceVersion();

        var split = openingSplit(existing, newOpeningBalanceCent, newEffectiveDate,
                req.statementDay(), req.statementDayInclusion());

        AccountRecord updated = new AccountRecord(
                existing.id(),
                existing.userId(),
                existing.accountGroup(),
                existing.subType(),
                trimmedIconKey,
                trimmedName,
                normalizedNote,
                Boolean.TRUE.equals(req.includeInNetWorth()),
                newOpeningBalanceCent,
                newEffectiveDate,
                newBalanceVersion,
                req.sort(),
                req.creditLimitCent(),
                req.statementDay(),
                req.dueDayRule() == null ? null : req.dueDayRule().ruleType(),
                req.dueDayRule() == null ? null : req.dueDayRule().value(),
                req.statementDayInclusion(),
                split.state(), split.date(), split.billedCent(),
                existing.archivedAt(),
                existing.createdAt(),
                now,
                null,
                newSeq
        );
        accountRepository.update(updated);
        return toDto(updated);
    }

    @Transactional
    public AccountDtos.AccountDto archiveAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.ArchiveEntityRequest req
    ) {
        validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");

        // Unified lock order (§6.1): ① accounts row -> ② user_seq_counter
        accountRepository.applyLockTimeout();
        AccountRecord existing = accountRepository.findByIdForUpdate(accountId)
                .filter(a -> a.userId().equals(actor.user().id()))
                .orElseThrow(() -> new ApiException(
                        HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found"));

        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Account has already been soft-deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "Account was modified concurrently (base_seq mismatch)");
        }

        Instant now = clock.instant();
        long newSeq = accountRepository.lockAndIncrementUserSeq(actor.user().id(), now);
        Instant archivedAt = existing.archivedAt() != null ? existing.archivedAt() : now;

        AccountRecord updated = new AccountRecord(
                existing.id(),
                existing.userId(),
                existing.accountGroup(),
                existing.subType(),
                existing.iconKey(),
                existing.name(),
                existing.note(),
                existing.includeInNetWorth(),
                existing.openingBalanceCent(),
                existing.openingEffectiveDate(),
                existing.accountBalanceVersion(),
                existing.sort(),
                existing.creditLimitCent(),
                existing.statementDay(),
                existing.dueDayRuleType(),
                existing.dueDayRuleValue(),
                existing.statementDayInclusion(),
                existing.debtBaselineState(),
                existing.baselineStatementDate(),
                existing.openingBilledDebtCent(),
                archivedAt,
                existing.createdAt(),
                now,
                null,
                newSeq
        );
        accountRepository.update(updated);

        // §10.3: Atomically archive active saving plans bound to this account in the same transaction when requested
        if (Boolean.TRUE.equals(req.archiveBoundSavingPlans())) {
            List<UUID> boundPlanIds = jdbcClient.sql("""
                    SELECT id FROM saving_plans
                    WHERE user_id = :uid AND account_id = :aid AND status = 'active' AND deleted_at IS NULL
                    ORDER BY id ASC
                    """).param("uid", actor.user().id()).param("aid", accountId).query(UUID.class).list();
            for (UUID planId : boundPlanIds) {
                long planSeq = accountRepository.lockAndIncrementUserSeq(actor.user().id(), now);
                jdbcClient.sql("""
                        UPDATE saving_plans
                        SET status = 'archived', updated_at = :now, last_seq = :seq
                        WHERE id = :id
                        """)
                        .param("now", Timestamp.from(now))
                        .param("seq", planSeq)
                        .param("id", planId)
                        .update();
            }
        }

        // §9: Atomically auto-pause any active recurring tasks referencing this archived account
        List<UUID> affectedTaskIds = jdbcClient.sql("""
                SELECT id FROM recurring_tasks
                WHERE user_id = :uid AND deleted_at IS NULL AND enabled = TRUE
                  AND (txn_template->>'account_id' = :aidStr OR txn_template->>'to_account_id' = :aidStr)
                ORDER BY id ASC
                """).param("uid", actor.user().id()).param("aidStr", accountId.toString()).query(UUID.class).list();
        for (UUID taskId : affectedTaskIds) {
            long taskSeq = accountRepository.lockAndIncrementUserSeq(actor.user().id(), now);
            jdbcClient.sql("""
                    UPDATE recurring_tasks
                    SET enabled = FALSE, paused_reason = 'account_archived', next_run_at = NULL,
                        updated_at = :now, last_seq = :seq
                    WHERE id = :id
                    """)
                    .param("now", Timestamp.from(now))
                    .param("seq", taskSeq)
                    .param("id", taskId)
                    .update();
        }

        return toDto(updated);
    }

    @Transactional
    public AccountDtos.AccountDto unarchiveAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.ArchiveEntityRequest req
    ) {
        validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");

        // Unified lock order (§6.1): ① accounts row -> ② user_seq_counter
        accountRepository.applyLockTimeout();
        AccountRecord existing = accountRepository.findByIdForUpdate(accountId)
                .filter(a -> a.userId().equals(actor.user().id()))
                .orElseThrow(() -> new ApiException(
                        HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found"));

        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Account has already been soft-deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "Account was modified concurrently (base_seq mismatch)");
        }

        Instant now = clock.instant();
        long newSeq = accountRepository.lockAndIncrementUserSeq(actor.user().id(), now);

        AccountRecord restored = new AccountRecord(
                existing.id(),
                existing.userId(),
                existing.accountGroup(),
                existing.subType(),
                existing.iconKey(),
                existing.name(),
                existing.note(),
                existing.includeInNetWorth(),
                existing.openingBalanceCent(),
                existing.openingEffectiveDate(),
                existing.accountBalanceVersion(),
                existing.sort(),
                existing.creditLimitCent(),
                existing.statementDay(),
                existing.dueDayRuleType(),
                existing.dueDayRuleValue(),
                existing.statementDayInclusion(),
                existing.debtBaselineState(),
                existing.baselineStatementDate(),
                existing.openingBilledDebtCent(),
                null,
                existing.createdAt(),
                now,
                null,
                newSeq
        );
        accountRepository.update(restored);
        return toDto(restored);
    }

    @Transactional
    public AccountDtos.AccountDto deleteAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.OptimisticDeleteRequest req
    ) {
        validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");

        // Unified lock order (§6.1): ① accounts row -> ② user_seq_counter
        accountRepository.applyLockTimeout();
        AccountRecord existing = accountRepository.findByIdForUpdate(accountId)
                .filter(a -> a.userId().equals(actor.user().id()))
                .orElseThrow(() -> new ApiException(
                        HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found"));

        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Account has already been soft-deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "Account was modified concurrently (base_seq mismatch)");
        }

        if (referenceInspector.isAccountReferenced(accountId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ENTITY_REFERENCED_ARCHIVE_ONLY,
                    "Account is referenced by transactions, adjustments, saving plans, or recurring tasks and can only be archived");
        }

        Instant now = clock.instant();
        long newSeq = accountRepository.lockAndIncrementUserSeq(actor.user().id(), now);

        AccountRecord deleted = new AccountRecord(
                existing.id(),
                existing.userId(),
                existing.accountGroup(),
                existing.subType(),
                existing.iconKey(),
                existing.name(),
                existing.note(),
                existing.includeInNetWorth(),
                existing.openingBalanceCent(),
                existing.openingEffectiveDate(),
                existing.accountBalanceVersion(),
                existing.sort(),
                existing.creditLimitCent(),
                existing.statementDay(),
                existing.dueDayRuleType(),
                existing.dueDayRuleValue(),
                existing.statementDayInclusion(),
                existing.debtBaselineState(),
                existing.baselineStatementDate(),
                existing.openingBilledDebtCent(),
                existing.archivedAt(),
                existing.createdAt(),
                now,
                now,
                newSeq
        );
        accountRepository.update(deleted);
        return toDto(deleted);
    }

    private void validateInstanceAndSyncEpoch(UUID instanceId, String syncEpochStr) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(instanceId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH,
                    "instance_id does not match current server instance");
        }
        long reqSyncEpoch = parseUint64(syncEpochStr, "sync_epoch");
        if (meta.syncEpoch() != reqSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH,
                    "sync_epoch does not match current server sync_epoch");
        }
    }

    private static long parseUint64(String raw, String fieldName) {
        try {
            long value = Long.parseLong(raw);
            if (value < 0L) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        fieldName + " must be a non-negative uint64 string");
            }
            return value;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    fieldName + " must be a valid uint64 string");
        }
    }

    private static String normalizeRequiredText(String raw, String fieldName, int maxLen) {
        if (raw == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, fieldName + " is required");
        }
        String trimmed = raw.trim();
        if (trimmed.isEmpty() || trimmed.length() > maxLen) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    fieldName + " must be 1.." + maxLen + " characters");
        }
        return trimmed;
    }

    private static String normalizeOptionalNote(String note) {
        if (note == null) {
            return null;
        }
        String trimmed = note.trim();
        if (trimmed.isEmpty()) {
            return null;
        }
        if (trimmed.length() > 200) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "note must be at most 200 characters");
        }
        return trimmed;
    }

    private static long validateSignedAmount(Long value) {
        if (value == null || value < -MAX_SINGLE_AMOUNT_CENT || value > MAX_SINGLE_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                    "opening_balance_cent must be within [-99999999999, 99999999999]");
        }
        return value;
    }

    public record OpeningSplit(String state, LocalDate date, Long billedCent) {}

    /** A split is valid only for the opening facts and statement boundary reviewed by the user. */
    public static OpeningSplit openingSplit(AccountRecord old, long opening, LocalDate effective,
                                             Integer statementDay, String inclusion) {
        if (!AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(old.accountGroup())) {
            return new OpeningSplit(null, null, null);
        }
        if (opening != old.openingBalanceCent() || !Objects.equals(effective, old.openingEffectiveDate())
                || !Objects.equals(statementDay, old.statementDay())
                || !Objects.equals(inclusion, old.statementDayInclusion())) {
            return new OpeningSplit(opening < 0 ? "pending_split" : "confirmed", null, null);
        }
        return new OpeningSplit(old.debtBaselineState(), old.baselineStatementDate(), old.openingBilledDebtCent());
    }

    public static void validateCreditCardFields(AccountRecord account) {
        var rule = account.dueDayRuleType() == null && account.dueDayRuleValue() == null
                ? null : new AccountDtos.CreditCardDueDayRuleDto(account.dueDayRuleType(), account.dueDayRuleValue());
        validateCreditCardFields(account.accountGroup(), account.creditLimitCent(), account.statementDay(),
                rule, account.statementDayInclusion());
    }

    private static void validateCreditCardFields(
            String accountGroup,
            Long creditLimitCent,
            Integer statementDay,
            AccountDtos.CreditCardDueDayRuleDto dueDayRule,
            String statementDayInclusion
    ) {
        boolean isCredit = AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(accountGroup);
        if (!isCredit) {
            if (creditLimitCent != null || statementDay != null || dueDayRule != null || statementDayInclusion != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "Credit card fields are only allowed for credit accounts");
            }
            return;
        }

        if (creditLimitCent != null && (creditLimitCent < 0L || creditLimitCent > MAX_SINGLE_AMOUNT_CENT)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                    "credit_limit_cent must be within [0, 99999999999]");
        }
        if ((statementDay == null) != (dueDayRule == null)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CREDIT_CARD_RULE_INCOMPLETE,
                    "statement_day and due_day_rule must be configured together");
        }
        if (statementDay != null && (statementDay < 1 || statementDay > 31)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "statement_day must be in 1..31");
        }
        if (dueDayRule != null) {
            if (dueDayRule.value() == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CREDIT_CARD_RULE_INCOMPLETE,
                        "Missing due_day_rule.value");
            }
            if ("fixed_day".equals(dueDayRule.ruleType())) {
                if (dueDayRule.value() < 1 || dueDayRule.value() > 31) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "fixed_day value must be in 1..31");
                }
            } else if ("days_after_statement".equals(dueDayRule.ruleType())) {
                if (dueDayRule.value() < 1 || dueDayRule.value() > 28) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "days_after_statement value must be in 1..28");
                }
            } else {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "Invalid due_day_rule.rule_type");
            }
        }
        if (statementDayInclusion != null
                && !"previous_cycle".equals(statementDayInclusion)
                && !"next_cycle".equals(statementDayInclusion)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Invalid statement_day_inclusion");
        }
    }

    public static AccountDtos.AccountDto toDto(AccountRecord r) {
        AccountDtos.CreditCardDueDayRuleDto dueRule = r.dueDayRuleType() == null
                ? null
                : new AccountDtos.CreditCardDueDayRuleDto(r.dueDayRuleType(), r.dueDayRuleValue());
        return new AccountDtos.AccountDto(
                r.id(),
                r.userId(),
                r.accountGroup(),
                r.subType(),
                r.iconKey(),
                r.name(),
                r.note(),
                r.includeInNetWorth(),
                r.openingBalanceCent(),
                r.openingEffectiveDate(),
                Uint64Strings.format(r.accountBalanceVersion()),
                r.sort(),
                r.creditLimitCent(),
                r.statementDay(),
                dueRule,
                r.statementDayInclusion(),
                r.debtBaselineState(),
                r.baselineStatementDate(),
                r.openingBilledDebtCent(),
                r.archivedAt() == null ? null : TimeFormatters.toBizOffsetDateTime(r.archivedAt()),
                TimeFormatters.toBizOffsetDateTime(r.createdAt()),
                TimeFormatters.toBizOffsetDateTime(r.updatedAt()),
                r.deletedAt() == null ? null : TimeFormatters.toBizOffsetDateTime(r.deletedAt()),
                Uint64Strings.format(r.lastSeq())
        );
    }
}
