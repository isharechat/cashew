package com.cashew.account;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.command.OnlineCommandIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.sql.Date;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.format.DateTimeParseException;
import java.util.List;
import java.util.UUID;

/**
 * Online endpoints for Credit Card Opening Split (§8.1) and Target-Balance Reconciliation Adjustments (§5.5 / §8.2).
 */
@Service
public class AccountAdjustmentAndSplitService {

    private final JdbcClient db;
    private final AccountRepository accountRepository;
    private final AppMetaRepository appMetaRepository;
    private final WriteTransactionLockOrderer locks;
    private final OnlineCommandIdempotencyService commands;
    private final Clock clock;

    public AccountAdjustmentAndSplitService(
            JdbcClient db,
            AccountRepository accountRepository,
            AppMetaRepository appMetaRepository,
            WriteTransactionLockOrderer locks,
            OnlineCommandIdempotencyService commands,
            Clock clock
    ) {
        this.db = db;
        this.accountRepository = accountRepository;
        this.appMetaRepository = appMetaRepository;
        this.locks = locks;
        this.commands = commands;
        this.clock = clock;
    }

    public record ConfirmCreditCardSplitRequest(
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq,
            @JsonProperty("baseline_statement_date") @NotBlank String baselineStatementDate,
            @JsonProperty("opening_billed_debt_cent") @NotNull Long openingBilledDebtCent
    ) {}

    public record AccountAdjustmentDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("user_id") UUID userId,
            @JsonProperty("account_id") UUID accountId,
            @JsonProperty("delta_cent") String deltaCent,
            @JsonProperty("target_balance_cent") String targetBalanceCent,
            @JsonProperty("effective_date") String effectiveDate,
            @JsonProperty("reason") String reason,
            @JsonProperty("baseline_account_version") String baselineAccountVersion,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("updated_at") OffsetDateTime updatedAt,
            @JsonProperty("deleted_at") OffsetDateTime deletedAt,
            @JsonProperty("last_seq") String lastSeq
    ) {}

    public record AccountAdjustmentListResponse(
            @JsonProperty("adjustments") List<AccountAdjustmentDto> adjustments
    ) {}

    public record AccountValuationDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("user_id") UUID userId,
            @JsonProperty("account_id") UUID accountId,
            @JsonProperty("delta_cent") String deltaCent,
            @JsonProperty("target_balance_cent") String targetBalanceCent,
            @JsonProperty("effective_date") String effectiveDate,
            @JsonProperty("reason") String reason,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("updated_at") OffsetDateTime updatedAt,
            @JsonProperty("deleted_at") OffsetDateTime deletedAt,
            @JsonProperty("last_seq") String lastSeq
    ) {}

    public record CreateAccountAdjustmentRequest(
            @JsonProperty("id") @NotNull UUID id,
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("sync_round_id") @NotNull UUID syncRoundId,
            @JsonProperty("target_balance_cent") @NotBlank String targetBalanceCent,
            @JsonProperty("effective_date") @NotBlank String effectiveDate,
            @JsonProperty("reason") String reason,
            @JsonProperty("baseline_account_version") @NotBlank String baselineAccountVersion
    ) {}

    public record DeleteAccountAdjustmentRequest(
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq
    ) {}

    public record AccountAdjustmentResponse(
            @JsonProperty("adjustment") AccountAdjustmentDto adjustment,
            @JsonProperty("new_account_balance_version") String newAccountBalanceVersion
    ) {}

    public AccountDtos.AccountDto confirmCreditCardSplit(
            AuthenticatedUser actor,
            UUID accountId,
            ConfirmCreditCardSplitRequest req
    ) {
        UUID userId = actor.user().id();
        LocalDate baselineStmtDate = parseDate(req.baselineStatementDate(), "baseline_statement_date");
        String hash = commands.computePayloadHash(List.of(
                "credit-card-split", accountId, req.instanceId(), req.syncEpoch(),
                req.baseSeq(), req.baselineStatementDate(), req.openingBilledDebtCent()));

        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(accountId), List.of(userId), List.of()),
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = commands.findReplayOrThrowMismatch(userId, req.commandId(), hash, AccountDtos.AccountDto.class);
                    if (replay.isPresent()) return replay.get();

                    AccountRecord acc = locked.account(accountId);
                    if (acc == null || !acc.userId().equals(userId)) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Account not accessible");
                    }
                    if (acc.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Account is deleted");
                    }
                    if (!"credit".equals(acc.accountGroup())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Only credit accounts support opening split");
                    }
                    if (!Long.toString(acc.lastSeq()).equals(req.baseSeq())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
                    }
                    long maxDebt = Math.max(0L, -acc.openingBalanceCent());
                    if (req.openingBilledDebtCent() < 0 || req.openingBilledDebtCent() > maxDebt) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.INVALID_OPENING_BILLED_DEBT,
                                "opening_billed_debt_cent must be between 0 and " + maxDebt);
                    }
                    if (acc.statementDay() != null) {
                        int expectedDay = Math.min(acc.statementDay(), baselineStmtDate.lengthOfMonth());
                        if (baselineStmtDate.getDayOfMonth() != expectedDay) {
                            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                    "baseline_statement_date day must match account statement_day (" + expectedDay + ")");
                        }
                    }

                    Instant now = clock.instant();
                    long nextSeq = locked.incrementUserSeq(userId, now);
                    db.sql("""
                            UPDATE accounts
                            SET debt_baseline_state = 'confirmed',
                                baseline_statement_date = :bdate,
                                opening_billed_debt_cent = :billed,
                                updated_at = :now,
                                last_seq = :seq
                            WHERE id = :id
                            """)
                            .param("bdate", Date.valueOf(baselineStmtDate))
                            .param("billed", req.openingBilledDebtCent())
                            .param("now", Timestamp.from(now))
                            .param("seq", nextSeq)
                            .param("id", accountId)
                            .update();

                    AccountRecord updated = accountRepository.findById(accountId).orElseThrow();
                    AccountDtos.AccountDto dto = AccountService.toDto(updated);
                    commands.save(userId, req.commandId(), hash, dto, now);
                    return dto;
                }
        );
    }

    public AccountAdjustmentListResponse listAdjustments(AuthenticatedUser actor, UUID accountId) {
        UUID userId = actor.user().id();
        AccountRecord acc = accountRepository.findById(accountId)
                .filter(a -> a.userId().equals(userId))
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Account not accessible"));
        List<AccountAdjustmentDto> items = db.sql("""
                SELECT id, user_id, account_id, delta_cent, target_balance_cent, effective_date,
                       reason, baseline_account_version, created_at, updated_at, deleted_at, last_seq
                FROM account_adjustments
                WHERE user_id = :uid AND account_id = :aid AND deleted_at IS NULL
                ORDER BY effective_date DESC, created_at DESC, id DESC
                """).param("uid", userId).param("aid", acc.id())
                .query((rs, row) -> mapAdjustmentDto(rs)).list();
        return new AccountAdjustmentListResponse(items);
    }

    public AccountAdjustmentResponse createAdjustment(
            AuthenticatedUser actor,
            UUID accountId,
            CreateAccountAdjustmentRequest req
    ) {
        UUID userId = actor.user().id();
        LocalDate effectiveDate = parseDate(req.effectiveDate(), "effective_date");
        long targetBalanceCent = parseSignedInt64(req.targetBalanceCent(), "target_balance_cent");
        if (targetBalanceCent < -AccountService.MAX_SINGLE_AMOUNT_CENT
                || targetBalanceCent > AccountService.MAX_SINGLE_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                    "target_balance_cent must be within [-99999999999, 99999999999]");
        }
        long baselineVer = parseUint64(req.baselineAccountVersion(), "baseline_account_version");
        String reason = req.reason() == null || req.reason().trim().isEmpty() ? null : req.reason().trim();
        if (reason != null && reason.length() > 200) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "reason must be at most 200 characters");
        }

        String hash = commands.computePayloadHash(List.of(
                "create-adjustment", accountId, req.id(), req.instanceId(), req.syncEpoch(),
                req.syncRoundId(), targetBalanceCent, req.effectiveDate(), reason == null ? "" : reason, baselineVer));

        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(accountId), List.of(userId), List.of()),
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = commands.findReplayOrThrowMismatch(userId, req.commandId(), hash, AccountAdjustmentResponse.class);
                    if (replay.isPresent()) return replay.get();

                    Instant now = clock.instant();
                    // §8.2: verify sync_round_id belongs to actor, is active & unexpired, and matches account_balance_version
                    Boolean roundValid = db.sql("""
                            SELECT EXISTS (
                                SELECT 1 FROM sync_rounds
                                WHERE id = :rid
                                  AND user_id = :uid
                                  AND sync_epoch = :se
                                  AND invalidated_at IS NULL
                                  AND expires_at >= :now
                                  AND (account_balance_versions_json ->> :aidStr) = :bverStr
                            )
                            """)
                            .param("rid", req.syncRoundId())
                            .param("uid", userId)
                            .param("se", Long.parseLong(req.syncEpoch()))
                            .param("now", Timestamp.from(now))
                            .param("aidStr", accountId.toString())
                            .param("bverStr", Uint64Strings.format(baselineVer))
                            .query(Boolean.class).single();
                    if (!Boolean.TRUE.equals(roundValid)) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_ROUND_INCONSISTENT,
                                "sync_round_id is invalid, expired, or does not match account balance version");
                    }

                    AccountRecord acc = locked.account(accountId);
                    if (acc == null || !acc.userId().equals(userId)) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Account not accessible");
                    }
                    if (acc.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Account is deleted");
                    }
                    if (acc.archivedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED, "Archived account cannot be adjusted");
                    }
                    if (AccountGroupSubTypeCatalog.GROUP_INVESTMENT.equals(acc.accountGroup())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "Investment accounts use offline valuation instead of reconciliation adjustments");
                    }
                    if (acc.accountBalanceVersion() != baselineVer) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_BALANCE_VERSION_MISMATCH,
                                "Account balance version changed; sync and re-verify before reconciling");
                    }
                    if (acc.openingEffectiveDate() != null && effectiveDate.isBefore(acc.openingEffectiveDate())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                                "effective_date cannot precede account opening_effective_date");
                    }

                    long currentBalance = computeAccountBalanceAsOf(acc, effectiveDate);
                    long deltaCent;
                    try {
                        deltaCent = BigDecimal.valueOf(targetBalanceCent)
                                .subtract(BigDecimal.valueOf(currentBalance))
                                .longValueExact();
                    } catch (ArithmeticException ex) {
                        throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, ErrorCode.SUMMARY_OVERFLOW,
                                "Adjustment delta exceeds signed 64-bit range");
                    }
                    if (deltaCent == 0L) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.ADJUSTMENT_ZERO_DELTA,
                                "Target balance already equals current balance as of " + effectiveDate);
                    }

                    long userSeq = locked.incrementUserSeq(userId, now);
                    long newAccVer = locked.incrementAccountBalanceVersion(accountId, now);

                    try {
                        db.sql("""
                                INSERT INTO account_adjustments (
                                    id, user_id, account_id, delta_cent, target_balance_cent, effective_date,
                                    reason, baseline_account_version, created_at, updated_at, deleted_at, last_seq
                                ) VALUES (
                                    :id, :uid, :aid, :delta, :target, :edate,
                                    :reason, :bver, :now, :now, NULL, :seq
                                )
                                """)
                                .param("id", req.id())
                                .param("uid", userId)
                                .param("aid", accountId)
                                .param("delta", deltaCent)
                                .param("target", targetBalanceCent)
                                .param("edate", Date.valueOf(effectiveDate))
                                .param("reason", reason)
                                .param("bver", baselineVer)
                                .param("now", Timestamp.from(now))
                                .param("seq", userSeq)
                                .update();
                    } catch (DuplicateKeyException ex) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                                "Adjustment id already exists: " + req.id());
                    }

                    AccountAdjustmentDto dto = db.sql("""
                            SELECT id, user_id, account_id, delta_cent, target_balance_cent, effective_date,
                                   reason, baseline_account_version, created_at, updated_at, deleted_at, last_seq
                            FROM account_adjustments WHERE id = :id
                            """).param("id", req.id()).query((rs, row) -> mapAdjustmentDto(rs)).single();

                    var resp = new AccountAdjustmentResponse(dto, Uint64Strings.format(newAccVer));
                    commands.save(userId, req.commandId(), hash, resp, now);
                    return resp;
                }
        );
    }

    public AccountAdjustmentResponse deleteAdjustment(
            AuthenticatedUser actor,
            UUID accountId,
            UUID adjustmentId,
            DeleteAccountAdjustmentRequest req
    ) {
        UUID userId = actor.user().id();
        String hash = commands.computePayloadHash(List.of(
                "delete-adjustment", accountId, adjustmentId, req.instanceId(), req.syncEpoch(), req.baseSeq()));

        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(accountId), List.of(userId), List.of()),
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = commands.findReplayOrThrowMismatch(userId, req.commandId(), hash, AccountAdjustmentResponse.class);
                    if (replay.isPresent()) return replay.get();

                    AccountRecord acc = locked.account(accountId);
                    if (acc == null || !acc.userId().equals(userId)) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Account not accessible");
                    }
                    if (acc.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Account is deleted");
                    }
                    if (acc.archivedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED, "Archived account adjustments cannot be deleted");
                    }

                    AccountAdjustmentDto existing = db.sql("""
                            SELECT id, user_id, account_id, delta_cent, target_balance_cent, effective_date,
                                   reason, baseline_account_version, created_at, updated_at, deleted_at, last_seq
                            FROM account_adjustments
                            WHERE id = :id AND account_id = :aid AND user_id = :uid
                            """).param("id", adjustmentId).param("aid", accountId).param("uid", userId)
                            .query((rs, row) -> mapAdjustmentDto(rs)).optional()
                            .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Adjustment not found"));

                    if (existing.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Adjustment already deleted");
                    }
                    if (!existing.lastSeq().equals(req.baseSeq())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
                    }

                    Instant now = clock.instant();
                    long userSeq = locked.incrementUserSeq(userId, now);
                    long newAccVer = locked.incrementAccountBalanceVersion(accountId, now);

                    db.sql("""
                            UPDATE account_adjustments
                            SET deleted_at = :now, updated_at = :now, last_seq = :seq
                            WHERE id = :id
                            """).param("now", Timestamp.from(now)).param("seq", userSeq).param("id", adjustmentId).update();

                    AccountAdjustmentDto deletedDto = db.sql("""
                            SELECT id, user_id, account_id, delta_cent, target_balance_cent, effective_date,
                                   reason, baseline_account_version, created_at, updated_at, deleted_at, last_seq
                            FROM account_adjustments WHERE id = :id
                            """).param("id", adjustmentId).query((rs, row) -> mapAdjustmentDto(rs)).single();

                    var resp = new AccountAdjustmentResponse(deletedDto, Uint64Strings.format(newAccVer));
                    commands.save(userId, req.commandId(), hash, resp, now);
                    return resp;
                }
        );
    }

    /**
     * Exact server-side balance calculation B(t) per docs/design.md §4.2 & §5.5.
     */
    public long computeAccountBalanceAsOf(AccountRecord acc, LocalDate asOfDate) {
        return computeAccountBalanceAsOf(acc, asOfDate, acc.openingEffectiveDate());
    }

    /**
     * Same as {@link #computeAccountBalanceAsOf(AccountRecord, LocalDate)} but with an
     * explicit validity-window start, so a PREVIEW of a proposed opening-date shift
     * can be computed before the shift is actually committed (§5.3).
     */
    public long computeAccountBalanceAsOf(AccountRecord acc, LocalDate asOfDate, LocalDate minDate) {
        if (minDate != null && asOfDate.isBefore(minDate)) {
            return 0L;
        }
        BigDecimal txDelta = db.sql("""
                SELECT COALESCE(SUM(
                    CASE
                        WHEN type = 'expense' AND account_id = :aid THEN -amount_cent
                        WHEN type = 'income' AND account_id = :aid THEN amount_cent
                        WHEN type = 'refund' AND account_id = :aid THEN amount_cent
                        WHEN type = 'transfer' AND account_id = :aid THEN -amount_cent
                        WHEN type = 'transfer' AND to_account_id = :aid THEN amount_cent
                        ELSE 0
                    END
                ), 0)
                FROM transactions
                WHERE deleted_at IS NULL
                  AND author_detached = FALSE
                  AND (account_id = :aid OR to_account_id = :aid)
                  AND biz_date <= :asOf
                  AND (CAST(:minDate AS DATE) IS NULL OR biz_date >= CAST(:minDate AS DATE))
                """)
                .param("aid", acc.id())
                .param("asOf", Date.valueOf(asOfDate))
                .param("minDate", minDate == null ? null : Date.valueOf(minDate))
                .query(BigDecimal.class).single();

        BigDecimal adjDelta = db.sql("""
                SELECT COALESCE(SUM(delta_cent), 0)
                FROM account_adjustments
                WHERE deleted_at IS NULL
                  AND account_id = :aid
                  AND effective_date <= :asOf
                  AND (CAST(:minDate AS DATE) IS NULL OR effective_date >= CAST(:minDate AS DATE))
                """)
                .param("aid", acc.id())
                .param("asOf", Date.valueOf(asOfDate))
                .param("minDate", minDate == null ? null : Date.valueOf(minDate))
                .query(BigDecimal.class).single();

        BigDecimal valuationDelta = db.sql("""
                SELECT COALESCE(SUM(delta_cent), 0)
                FROM account_valuations
                WHERE deleted_at IS NULL
                  AND account_id = :aid
                  AND effective_date <= :asOf
                  AND (CAST(:minDate AS DATE) IS NULL OR effective_date >= CAST(:minDate AS DATE))
                """)
                .param("aid", acc.id())
                .param("asOf", Date.valueOf(asOfDate))
                .param("minDate", minDate == null ? null : Date.valueOf(minDate))
                .query(BigDecimal.class).single();

        try {
            return BigDecimal.valueOf(acc.openingBalanceCent()).add(txDelta).add(adjDelta).add(valuationDelta).longValueExact();
        } catch (ArithmeticException ex) {
            throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, ErrorCode.SUMMARY_OVERFLOW,
                    "Account balance exceeds the signed 64-bit range");
        }
    }

    public static AccountAdjustmentDto mapAdjustmentDto(java.sql.ResultSet rs) throws java.sql.SQLException {
        return new AccountAdjustmentDto(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getObject("account_id", UUID.class),
                Long.toString(rs.getLong("delta_cent")),
                Long.toString(rs.getLong("target_balance_cent")),
                rs.getObject("effective_date", LocalDate.class).toString(),
                rs.getString("reason"),
                Uint64Strings.format(rs.getLong("baseline_account_version")),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("created_at").toInstant()),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("updated_at").toInstant()),
                rs.getTimestamp("deleted_at") == null ? null : TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("deleted_at").toInstant()),
                Uint64Strings.format(rs.getLong("last_seq"))
        );
    }

    public static AccountValuationDto mapValuationDto(java.sql.ResultSet rs) throws java.sql.SQLException {
        return new AccountValuationDto(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getObject("account_id", UUID.class),
                Long.toString(rs.getLong("delta_cent")),
                Long.toString(rs.getLong("target_balance_cent")),
                rs.getObject("effective_date", LocalDate.class).toString(),
                rs.getString("reason"),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("created_at").toInstant()),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("updated_at").toInstant()),
                rs.getTimestamp("deleted_at") == null ? null : TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("deleted_at").toInstant()),
                Uint64Strings.format(rs.getLong("last_seq"))
        );
    }

    private void validateMeta(UUID instanceId, String syncEpoch) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(instanceId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH, "instance_id mismatch");
        }
        if (!Long.toString(meta.syncEpoch()).equals(syncEpoch)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH, "sync_epoch mismatch");
        }
    }

    private static LocalDate parseDate(String text, String field) {
        try {
            return LocalDate.parse(text.trim());
        } catch (DateTimeParseException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid date for " + field);
        }
    }

    private static long parseSignedInt64(String text, String field) {
        try {
            return Long.parseLong(text.trim());
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid integer for " + field);
        }
    }

    private static long parseUint64(String text, String field) {
        try {
            long v = Long.parseLong(text.trim());
            if (v < 0) throw new NumberFormatException();
            return v;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid uint64 for " + field);
        }
    }
}
