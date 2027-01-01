package com.cashew.recurring;

import com.cashew.account.AccountRecord;
import com.cashew.auth.AuthenticatedUser;
import com.cashew.command.SyncMutationIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.LedgerAccountService;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.cashew.sync.SyncDtos;
import com.cashew.transaction.TransactionRepository;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.node.ObjectNode;

import java.sql.Date;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.YearMonth;
import java.time.ZoneId;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

/**
 * Personal-domain Recurring Tasks CRUD & execution-position logic (docs/design.md §5.6 & §9).
 */
@Service
public class RecurringTaskService {

    public static final ZoneId BIZ_ZONE = ZoneId.of("Asia/Shanghai");
    public static final long MAX_AMOUNT_CENT = 99_999_999_999L;
    public static final String DEFAULT_EXECUTION_TIME = "00:00";
    private static final java.util.regex.Pattern EXECUTION_TIME_PATTERN =
            java.util.regex.Pattern.compile("^([01][0-9]|2[0-3]):[0-5][0-9]$");

    private final JdbcClient db;
    private final TransactionRepository transactionRepository;
    private final LedgerAccountService ledgerAccountService;
    private final AppMetaRepository appMetaRepository;
    private final WriteTransactionLockOrderer locks;
    private final SyncMutationIdempotencyService mutationIdempotency;
    private final ObjectMapper objectMapper;
    private final Clock clock;

    public RecurringTaskService(
            JdbcClient db,
            TransactionRepository transactionRepository,
            LedgerAccountService ledgerAccountService,
            AppMetaRepository appMetaRepository,
            WriteTransactionLockOrderer locks,
            SyncMutationIdempotencyService mutationIdempotency,
            ObjectMapper objectMapper,
            Clock clock
    ) {
        this.db = db;
        this.transactionRepository = transactionRepository;
        this.ledgerAccountService = ledgerAccountService;
        this.appMetaRepository = appMetaRepository;
        this.locks = locks;
        this.mutationIdempotency = mutationIdempotency;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    public record RecurringTaskDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("user_id") UUID userId,
            @JsonProperty("name") String name,
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("detached_ledger_name") String detachedLedgerName,
            @JsonProperty("detached_category_name") String detachedCategoryName,
            @JsonProperty("txn_template") JsonNode txnTemplate,
            @JsonProperty("rule") JsonNode rule,
            @JsonProperty("start_date") String startDate,
            @JsonProperty("end_date") String endDate,
            @JsonProperty("enabled") boolean enabled,
            @JsonProperty("next_run_at") String nextRunAt,
            @JsonProperty("last_generated_occurrence") String lastGeneratedOccurrence,
            @JsonProperty("paused_reason") String pausedReason,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("updated_at") OffsetDateTime updatedAt,
            @JsonProperty("deleted_at") OffsetDateTime deletedAt,
            @JsonProperty("last_seq") String lastSeq
    ) {}

    public record RecurringTaskListResponse(
            @JsonProperty("recurring_tasks") List<RecurringTaskDto> recurringTasks
    ) {}

    public record CreateRecurringTaskRequest(
            @JsonProperty("id") @NotNull UUID id,
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("name") @NotBlank String name,
            @JsonProperty("ledger_id") @NotNull UUID ledgerId,
            @JsonProperty("referenced_ledger_membership_epoch") String referencedLedgerMembershipEpoch,
            @JsonProperty("referenced_ledger_content_epoch") String referencedLedgerContentEpoch,
            @JsonProperty("txn_template") @NotNull JsonNode txnTemplate,
            @JsonProperty("rule") @NotNull JsonNode rule,
            @JsonProperty("start_date") @NotBlank String startDate,
            @JsonProperty("end_date") String endDate
    ) {}

    public record UpdateRecurringTaskRequest(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq,
            @JsonProperty("name") @NotBlank String name,
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("referenced_ledger_membership_epoch") String referencedLedgerMembershipEpoch,
            @JsonProperty("referenced_ledger_content_epoch") String referencedLedgerContentEpoch,
            @JsonProperty("txn_template") @NotNull JsonNode txnTemplate,
            @JsonProperty("rule") @NotNull JsonNode rule,
            @JsonProperty("start_date") @NotBlank String startDate,
            @JsonProperty("end_date") String endDate
    ) {}

    public record StateChangeRequest(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq,
            @JsonProperty("referenced_ledger_membership_epoch") String referencedLedgerMembershipEpoch,
            @JsonProperty("referenced_ledger_content_epoch") String referencedLedgerContentEpoch
    ) {}

    public RecurringTaskListResponse list(AuthenticatedUser actor) {
        List<RecurringTaskDto> rows = db.sql("""
                SELECT id, user_id, name, ledger_id, detached_ledger_name, detached_category_name,
                       txn_template::text AS txn_template, rule::text AS rule,
                       start_date, end_date, enabled, next_run_at, last_generated_occurrence,
                       paused_reason, created_at, updated_at, deleted_at, last_seq
                FROM recurring_tasks
                WHERE user_id = :uid AND deleted_at IS NULL
                ORDER BY enabled DESC, created_at DESC, id ASC
                """).param("uid", actor.user().id()).query((rs, row) -> mapDto(rs, objectMapper)).list();
        return new RecurringTaskListResponse(rows);
    }

    public RecurringTaskDto create(AuthenticatedUser actor, CreateRecurringTaskRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-recurring-create", req));
        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        templateAccountIds(req.txnTemplate()), List.of(userId),
                        req.ledgerId() == null ? List.of() : List.of(req.ledgerId())),
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, RecurringTaskDto.class);
                    if (replay.isPresent()) return replay.get();
                    RecurringTaskDto dto = createInLockedTx(
                            userId, req.id(), req.name(), req.ledgerId(),
                            req.referencedLedgerMembershipEpoch(), req.referencedLedgerContentEpoch(),
                            req.txnTemplate(), req.rule(), req.startDate(), req.endDate(), true, locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedTaskReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    public RecurringTaskDto update(AuthenticatedUser actor, UUID taskId, UpdateRecurringTaskRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-recurring-update", taskId, req));
        return locks.execute(
                () -> {
                    Set<UUID> accs = new LinkedHashSet<>(templateAccountIds(req.txnTemplate()));
                    Set<UUID> ledgers = new LinkedHashSet<>();
                    if (req.ledgerId() != null) ledgers.add(req.ledgerId());
                    findById(taskId).filter(t -> t.userId().equals(userId)).ifPresent(existing -> {
                        accs.addAll(templateAccountIds(existing.txnTemplate()));
                        if (existing.ledgerId() != null) ledgers.add(existing.ledgerId());
                    });
                    return WriteTransactionLockOrderer.LockPlan.of(accs, List.of(userId), ledgers);
                },
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, RecurringTaskDto.class);
                    if (replay.isPresent()) return replay.get();
                    RecurringTaskDto dto = updateInLockedTx(
                            userId, taskId, req.baseSeq(), req.name(), req.ledgerId(),
                            req.referencedLedgerMembershipEpoch(), req.referencedLedgerContentEpoch(),
                            req.txnTemplate(), req.rule(), req.startDate(), req.endDate(), null, locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedTaskReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    /**
     * The accounts a recurring task template targets. They MUST be part of the
     * lock set (§6.1) so a concurrent archive cannot slip in between the
     * "account must be active" check and the task write (§5.6).
     */
    private List<UUID> templateAccountIds(JsonNode txnTemplate) {
        if (txnTemplate == null || !txnTemplate.isObject()) {
            return List.of();
        }
        List<UUID> ids = new ArrayList<>();
        addTemplateAccountId(ids, txnTemplate, "account_id");
        addTemplateAccountId(ids, txnTemplate, "to_account_id");
        return ids;
    }

    private void addTemplateAccountId(List<UUID> ids, JsonNode template, String field) {
        if (!template.has(field) || template.get(field).isNull()) {
            return;
        }
        try {
            ids.add(UUID.fromString(template.get(field).asText().trim()));
        } catch (IllegalArgumentException ex) {
            // Invalid UUID is reported by the template validation with a
            // field-specific error, so it must not abort the lock planning.
        }
    }

    public RecurringTaskDto pause(AuthenticatedUser actor, UUID taskId, StateChangeRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-recurring-pause", taskId, req));
        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(userId), List.of()),
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, RecurringTaskDto.class);
                    if (replay.isPresent()) return replay.get();
                    RecurringTaskDto dto = pauseInLockedTx(userId, taskId, req.baseSeq(), locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedTaskReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    public RecurringTaskDto resume(AuthenticatedUser actor, UUID taskId, StateChangeRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-recurring-resume", taskId, req));
        return locks.execute(
                () -> {
                    Set<UUID> accs = new LinkedHashSet<>();
                    Set<UUID> ledgers = new LinkedHashSet<>();
                    findById(taskId).filter(t -> t.userId().equals(userId)).ifPresent(task -> {
                        accs.addAll(templateAccountIds(task.txnTemplate()));
                        if (task.ledgerId() != null) ledgers.add(task.ledgerId());
                    });
                    return WriteTransactionLockOrderer.LockPlan.of(accs, List.of(userId), ledgers);
                },
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, RecurringTaskDto.class);
                    if (replay.isPresent()) return replay.get();
                    RecurringTaskDto dto = resumeInLockedTx(
                            userId, taskId, req.baseSeq(),
                            req.referencedLedgerMembershipEpoch(), req.referencedLedgerContentEpoch(), locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedTaskReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    public RecurringTaskDto delete(AuthenticatedUser actor, UUID taskId, StateChangeRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-recurring-delete", taskId, req));
        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(userId), List.of()),
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, RecurringTaskDto.class);
                    if (replay.isPresent()) return replay.get();
                    RecurringTaskDto dto = deleteInLockedTx(userId, taskId, req.baseSeq(), locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedTaskReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    private static SyncDtos.SyncPushReceiptItem acceptedTaskReceipt(UUID mutationId, UUID taskId, String lastSeq) {
        return new SyncDtos.SyncPushReceiptItem(
                mutationId, "recurring_task", taskId, "accepted", lastSeq, Map.of(), null, null, null, null, null);
    }

    public RecurringTaskDto createInLockedTx(
            UUID userId,
            UUID id,
            String rawName,
            UUID ledgerId,
            String refMemEpoch,
            String refContentEpoch,
            JsonNode txnTemplate,
            JsonNode rule,
            String startDateRaw,
            String endDateRaw,
            boolean enabled,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        String name = normalizeName(rawName);
        LocalDate startDate = parseDate(startDateRaw, "start_date");
        LocalDate endDate = endDateRaw == null || endDateRaw.isBlank() ? null : parseDate(endDateRaw, "end_date");
        if (endDate != null && endDate.isBefore(startDate)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "end_date cannot precede start_date");
        }
        validateRule(rule);
        if (ledgerId == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "ledger_id is required");
        }
        JsonNode normalizedTemplate = validateTemplateAndTargets(
                userId, ledgerId, refMemEpoch, refContentEpoch, txnTemplate, enabled, locked);

        LocalDate today = LocalDate.now(clock.withZone(BIZ_ZONE));
        LocalDate nextRun = enabled ? firstOccurrenceOnOrAfter(rule, startDate.isBefore(today) ? today : startDate) : null;
        if (nextRun != null && endDate != null && nextRun.isAfter(endDate)) {
            nextRun = null;
        }

        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        try {
            db.sql("""
                    INSERT INTO recurring_tasks (
                        id, user_id, name, ledger_id, detached_ledger_name, detached_category_name,
                        txn_template, rule, start_date, end_date, enabled,
                        next_run_at, last_generated_occurrence, paused_reason,
                        created_at, updated_at, deleted_at, last_seq
                    ) VALUES (
                        :id, :uid, :name, :lid, NULL, NULL,
                        CAST(:tpl AS jsonb), CAST(:rule AS jsonb), :sdate, :edate, :enabled,
                        :nextRun, NULL, :pausedReason,
                        :now, :now, NULL, :seq
                    )
                    """)
                    .param("id", id)
                    .param("uid", userId)
                    .param("name", name)
                    .param("lid", ledgerId)
                    .param("tpl", objectMapper.writeValueAsString(normalizedTemplate))
                    .param("rule", objectMapper.writeValueAsString(rule))
                    .param("sdate", Date.valueOf(startDate))
                    .param("edate", endDate == null ? null : Date.valueOf(endDate))
                    .param("enabled", enabled)
                    .param("nextRun", nextRun == null ? null : Date.valueOf(nextRun))
                    .param("pausedReason", enabled ? null : "manual_pause")
                    .param("now", Timestamp.from(now))
                    .param("seq", seq)
                    .update();
        } catch (DuplicateKeyException ex) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "Recurring task id already exists: " + id);
        }

        return findById(id).orElseThrow();
    }

    public RecurringTaskDto updateInLockedTx(
            UUID userId,
            UUID taskId,
            String baseSeq,
            String rawName,
            UUID ledgerId,
            String refMemEpoch,
            String refContentEpoch,
            JsonNode txnTemplate,
            JsonNode rule,
            String startDateRaw,
            String endDateRaw,
            Boolean requestedEnabled,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        RecurringTaskDto existing = findById(taskId)
                .filter(t -> t.userId().equals(userId))
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Recurring task not found"));
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Recurring task is deleted");
        }
        if (baseSeq != null && !existing.lastSeq().equals(baseSeq)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }

        String name = normalizeName(rawName);
        LocalDate startDate = parseDate(startDateRaw, "start_date");
        LocalDate endDate = endDateRaw == null || endDateRaw.isBlank() ? null : parseDate(endDateRaw, "end_date");
        if (endDate != null && endDate.isBefore(startDate)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "end_date cannot precede start_date");
        }
        validateRule(rule);

        boolean nextEnabled = requestedEnabled != null ? requestedEnabled : existing.enabled();
        JsonNode normalizedTemplate = validateTemplateAndTargets(
                userId, ledgerId, refMemEpoch, refContentEpoch, txnTemplate, nextEnabled, locked);

        // Only recompute next_run_at when schedule parameters or enabled state changed so metadata-only edits preserve schedule
        boolean scheduleChanged = !existing.enabled()
                || !Objects.equals(existing.rule(), rule)
                || !Objects.equals(existing.startDate(), startDate.toString())
                || !Objects.equals(existing.endDate(), endDate == null ? null : endDate.toString());
        LocalDate nextRun;
        if (!nextEnabled) {
            nextRun = null;
        } else if (!scheduleChanged && existing.nextRunAt() != null) {
            nextRun = LocalDate.parse(existing.nextRunAt());
            if (endDate != null && nextRun.isAfter(endDate)) {
                nextRun = null;
            }
        } else {
            // Server maintains execution position: never rewind behind last_generated_occurrence or today on rule change!
            LocalDate today = LocalDate.now(clock.withZone(BIZ_ZONE));
            LocalDate floor = startDate.isAfter(today) ? startDate : today;
            if (existing.lastGeneratedOccurrence() != null) {
                LocalDate afterLast = LocalDate.parse(existing.lastGeneratedOccurrence()).plusDays(1);
                if (afterLast.isAfter(floor)) floor = afterLast;
            }
            nextRun = firstOccurrenceOnOrAfter(rule, floor);
            if (endDate != null && nextRun.isAfter(endDate)) {
                nextRun = null;
            }
        }
        String pausedReason;
        if (nextEnabled) {
            pausedReason = null;
        } else if (ledgerId != null
                && ("ledger_revoked".equals(existing.pausedReason())
                    || "ledger_deleted".equals(existing.pausedReason())
                    || "ledger_migrated".equals(existing.pausedReason())
                    || "account_unbound".equals(existing.pausedReason())
                    || "account_archived".equals(existing.pausedReason())
                    || "category_archived".equals(existing.pausedReason()))) {
            // Rebinding a valid ledger/account/category while disabled satisfies chk_recurring_detached_reason
            pausedReason = "manual_pause";
        } else {
            pausedReason = existing.pausedReason() != null ? existing.pausedReason() : "manual_pause";
        }

        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        db.sql("""
                UPDATE recurring_tasks
                SET name = :name, ledger_id = :lid,
                    detached_ledger_name = CASE WHEN :lid IS NOT NULL THEN NULL ELSE detached_ledger_name END,
                    detached_category_name = CASE WHEN :lid IS NOT NULL THEN NULL ELSE detached_category_name END,
                    txn_template = CAST(:tpl AS jsonb), rule = CAST(:rule AS jsonb),
                    start_date = :sdate, end_date = :edate, enabled = :enabled,
                    next_run_at = :nextRun, paused_reason = :pausedReason,
                    updated_at = :now, last_seq = :seq
                WHERE id = :id
                """)
                .param("name", name)
                .param("lid", ledgerId)
                .param("tpl", objectMapper.writeValueAsString(normalizedTemplate))
                .param("rule", objectMapper.writeValueAsString(rule))
                .param("sdate", Date.valueOf(startDate))
                .param("edate", endDate == null ? null : Date.valueOf(endDate))
                .param("enabled", nextEnabled)
                .param("nextRun", nextRun == null ? null : Date.valueOf(nextRun))
                .param("pausedReason", pausedReason)
                .param("now", Timestamp.from(now))
                .param("seq", seq)
                .param("id", taskId)
                .update();

        return findById(taskId).orElseThrow();
    }

    public RecurringTaskDto pauseInLockedTx(
            UUID userId, UUID taskId, String baseSeq, WriteTransactionLockOrderer.LockedResources locked) {
        RecurringTaskDto existing = requireActiveTask(userId, taskId, baseSeq);
        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        db.sql("""
                UPDATE recurring_tasks
                SET enabled = FALSE, paused_reason = 'manual_pause', next_run_at = NULL,
                    updated_at = :now, last_seq = :seq
                WHERE id = :id
                """).param("now", Timestamp.from(now)).param("seq", seq).param("id", existing.id()).update();
        return findById(taskId).orElseThrow();
    }

    public RecurringTaskDto resumeInLockedTx(
            UUID userId, UUID taskId, String baseSeq, String refMemEpoch, String refContentEpoch,
            WriteTransactionLockOrderer.LockedResources locked) {
        RecurringTaskDto existing = requireActiveTask(userId, taskId, baseSeq);
        if (existing.ledgerId() == null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.RECURRING_TARGET_DETACHED,
                    "Please select a valid target ledger before resuming");
        }
        validateRule(existing.rule(), true);
        validateTemplateAndTargets(userId, existing.ledgerId(), refMemEpoch, refContentEpoch, existing.txnTemplate(), true, locked);

        // §9: Resume advances next_run_at to today or next valid occurrence without backfilling paused window!
        LocalDate today = LocalDate.now(clock.withZone(BIZ_ZONE));
        LocalDate startDate = LocalDate.parse(existing.startDate());
        LocalDate floor = startDate.isAfter(today) ? startDate : today;
        if (existing.lastGeneratedOccurrence() != null) {
            LocalDate afterLast = LocalDate.parse(existing.lastGeneratedOccurrence()).plusDays(1);
            if (afterLast.isAfter(floor)) floor = afterLast;
        }
        LocalDate nextRun = firstOccurrenceOnOrAfter(existing.rule(), floor);
        if (existing.endDate() != null && nextRun.isAfter(LocalDate.parse(existing.endDate()))) {
            nextRun = null;
        }

        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        db.sql("""
                UPDATE recurring_tasks
                SET enabled = TRUE, paused_reason = NULL, next_run_at = :nextRun,
                    updated_at = :now, last_seq = :seq
                WHERE id = :id
                """)
                .param("nextRun", nextRun == null ? null : Date.valueOf(nextRun))
                .param("now", Timestamp.from(now))
                .param("seq", seq)
                .param("id", existing.id())
                .update();
        return findById(taskId).orElseThrow();
    }

    public RecurringTaskDto deleteInLockedTx(
            UUID userId, UUID taskId, String baseSeq, WriteTransactionLockOrderer.LockedResources locked) {
        RecurringTaskDto existing = requireActiveTask(userId, taskId, baseSeq);
        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        db.sql("""
                UPDATE recurring_tasks
                SET enabled = FALSE, next_run_at = NULL, deleted_at = :now, updated_at = :now, last_seq = :seq
                WHERE id = :id
                """).param("now", Timestamp.from(now)).param("seq", seq).param("id", existing.id()).update();
        return findById(taskId).orElseThrow();
    }

    public Optional<RecurringTaskDto> findById(UUID id) {
        return db.sql("""
                SELECT id, user_id, name, ledger_id, detached_ledger_name, detached_category_name,
                       txn_template::text AS txn_template, rule::text AS rule,
                       start_date, end_date, enabled, next_run_at, last_generated_occurrence,
                       paused_reason, created_at, updated_at, deleted_at, last_seq
                FROM recurring_tasks WHERE id = :id
                """).param("id", id).query((rs, row) -> mapDto(rs, objectMapper)).optional();
    }

    public static RecurringTaskDto mapDto(java.sql.ResultSet rs, ObjectMapper om) throws java.sql.SQLException {
        return new RecurringTaskDto(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getString("name"),
                rs.getObject("ledger_id", UUID.class),
                rs.getString("detached_ledger_name"),
                rs.getString("detached_category_name"),
                om.readTree(rs.getString("txn_template")),
                om.readTree(rs.getString("rule")),
                rs.getObject("start_date", LocalDate.class).toString(),
                rs.getObject("end_date", LocalDate.class) == null ? null : rs.getObject("end_date", LocalDate.class).toString(),
                rs.getBoolean("enabled"),
                rs.getObject("next_run_at", LocalDate.class) == null ? null : rs.getObject("next_run_at", LocalDate.class).toString(),
                rs.getObject("last_generated_occurrence", LocalDate.class) == null ? null : rs.getObject("last_generated_occurrence", LocalDate.class).toString(),
                rs.getString("paused_reason"),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("created_at").toInstant()),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("updated_at").toInstant()),
                rs.getTimestamp("deleted_at") == null ? null : TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("deleted_at").toInstant()),
                Uint64Strings.format(rs.getLong("last_seq"))
        );
    }

    /**
     * Exact recurrence date calculation per docs/design.md §5.6:
     * - daily: every day
     * - weekly: ISO day_of_week (1=Mon..7=Sun)
     * - monthly: day_of_month (1..31), clamped to month length (31st -> Feb 28/29 -> Mar 31)
     * - yearly: (month, day), Feb 29 -> Feb 28 in non-leap years
     */
    public static LocalDate firstOccurrenceOnOrAfter(JsonNode rule, LocalDate fromDate) {
        String freq = rule.path("frequency").asText("monthly");
        return switch (freq) {
            case "daily" -> fromDate;
            case "weekly" -> {
                int targetDow = Math.clamp(rule.path("day_of_week").asInt(1), 1, 7);
                int diff = (targetDow - fromDate.getDayOfWeek().getValue() + 7) % 7;
                yield fromDate.plusDays(diff);
            }
            case "monthly" -> {
                int dom = Math.clamp(rule.path("day_of_month").asInt(1), 1, 31);
                YearMonth ym = YearMonth.from(fromDate);
                LocalDate candidate = ym.atDay(Math.min(dom, ym.lengthOfMonth()));
                if (candidate.isBefore(fromDate)) {
                    YearMonth nextYm = ym.plusMonths(1);
                    candidate = nextYm.atDay(Math.min(dom, nextYm.lengthOfMonth()));
                }
                yield candidate;
            }
            case "yearly" -> {
                int month = Math.clamp(readYearlyMonth(rule, 1), 1, 12);
                int day = Math.clamp(readYearlyDay(rule, 1), 1, 31);
                int year = fromDate.getYear();
                LocalDate candidate = YearMonth.of(year, month).atDay(Math.min(day, YearMonth.of(year, month).lengthOfMonth()));
                if (candidate.isBefore(fromDate)) {
                    int nextYear = year + 1;
                    candidate = YearMonth.of(nextYear, month).atDay(Math.min(day, YearMonth.of(nextYear, month).lengthOfMonth()));
                }
                yield candidate;
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Unsupported frequency: " + freq);
        };
    }

    public static LocalDate nextOccurrenceAfter(JsonNode rule, LocalDate prevOccurrence) {
        String freq = rule.path("frequency").asText("monthly");
        return switch (freq) {
            case "daily" -> prevOccurrence.plusDays(1);
            case "weekly" -> firstOccurrenceOnOrAfter(rule, prevOccurrence.plusDays(1));
            case "monthly" -> {
                int dom = Math.clamp(rule.path("day_of_month").asInt(1), 1, 31);
                YearMonth nextYm = YearMonth.from(prevOccurrence).plusMonths(1);
                yield nextYm.atDay(Math.min(dom, nextYm.lengthOfMonth()));
            }
            case "yearly" -> {
                int month = Math.clamp(readYearlyMonth(rule, 1), 1, 12);
                int day = Math.clamp(readYearlyDay(rule, 1), 1, 31);
                int nextYear = prevOccurrence.getYear() + 1;
                yield YearMonth.of(nextYear, month).atDay(Math.min(day, YearMonth.of(nextYear, month).lengthOfMonth()));
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Unsupported frequency: " + freq);
        };
    }

    private void validateRule(JsonNode rule) {
        validateRule(rule, false);
    }

    private void validateRule(JsonNode rule, boolean allowLegacyDays) {
        if (rule == null || !rule.isObject()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "rule object is required");
        }
        int maxDay = allowLegacyDays ? 31 : 28;
        String freq = rule.path("frequency").asText("");
        switch (freq) {
            case "daily" -> {}
            case "weekly" -> {
                int dow = rule.path("day_of_week").asInt(-1);
                if (dow < 1 || dow > 7) throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "day_of_week must be 1..7");
            }
            case "monthly" -> {
                int dom = rule.path("day_of_month").asInt(-1);
                if (dom < 1 || dom > maxDay) throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "day_of_month must be 1.." + maxDay);
            }
            case "yearly" -> {
                int m = readYearlyMonth(rule, -1);
                int d = readYearlyDay(rule, -1);
                if (m < 1 || m > 12 || d < 1 || d > maxDay) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "yearly month must be 1..12 and day must be 1.." + maxDay);
                }
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid recurring frequency");
        }
        if (rule.has("execution_time") && !rule.get("execution_time").isNull()) {
            JsonNode timeNode = rule.get("execution_time");
            if (!timeNode.isTextual() || !EXECUTION_TIME_PATTERN.matcher(timeNode.asText()).matches()) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "execution_time must be HH:mm (00:00..23:59)");
            }
        }
    }

    /** Local execution time of a rule; legacy rules without the field default to 00:00. */
    public static String executionTimeOf(JsonNode rule) {
        if (rule == null) return DEFAULT_EXECUTION_TIME;
        JsonNode node = rule.get("execution_time");
        if (node == null || node.isNull()) return DEFAULT_EXECUTION_TIME;
        String raw = node.isTextual() ? node.asText().trim() : "";
        return EXECUTION_TIME_PATTERN.matcher(raw).matches() ? raw : DEFAULT_EXECUTION_TIME;
    }

    private static int readYearlyMonth(JsonNode rule, int fallback) {
        if (rule.has("month_of_year") && !rule.get("month_of_year").isNull()) {
            return rule.get("month_of_year").asInt(fallback);
        }
        return rule.path("month").asInt(fallback);
    }

    private static int readYearlyDay(JsonNode rule, int fallback) {
        if (rule.has("day_of_year_month") && !rule.get("day_of_year_month").isNull()) {
            return rule.get("day_of_year_month").asInt(fallback);
        }
        return rule.path("day").asInt(fallback);
    }

    private JsonNode validateTemplateAndTargets(
            UUID userId,
            UUID ledgerId,
            String refMemEpoch,
            String refContentEpoch,
            JsonNode rawTpl,
            boolean enabled,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (rawTpl == null || !rawTpl.isObject()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "txn_template is required");
        }
        JsonNode tpl = normalizeTemplate(rawTpl);
        if (tpl.has("saving_plan_id") && !tpl.get("saving_plan_id").isNull() && !tpl.get("saving_plan_id").asText("").isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.RECURRING_SAVING_PLAN_FORBIDDEN,
                    "Recurring tasks cannot bind saving_plan_id");
        }
        String type = tpl.path("type").asText("");
        if ("refund".equals(type)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.RECURRING_REFUND_FORBIDDEN,
                    "Recurring tasks cannot generate refund transactions");
        }
        if (!"expense".equals(type) && !"income".equals(type) && !"transfer".equals(type)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Unsupported recurring transaction type");
        }
        validateAmountCent(tpl);
        if (tpl.has("note") && !tpl.get("note").isNull()) {
            JsonNode noteNode = tpl.get("note");
            if (!noteNode.isTextual() || noteNode.asText().length() > 500) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "txn_template.note must be at most 500 characters");
            }
        }
        if (!"transfer".equals(type) && tpl.has("to_account_id") && !tpl.get("to_account_id").isNull()
                && !tpl.get("to_account_id").asText("").isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "to_account_id is only allowed for transfer recurring tasks");
        }

        UUID accountId = parseUuid(tpl.path("account_id").asText(null), "txn_template.account_id");
        boolean ledgerHasBindings = ledgerId != null && ledgerAccountService.hasAnyBoundAccounts(ledgerId);
        AccountRecord acc = requireBoundTaskAccount(userId, ledgerId, accountId, ledgerHasBindings, "income".equals(type), locked);

        if ("transfer".equals(type)) {
            UUID toAccountId = parseUuid(tpl.path("to_account_id").asText(null), "txn_template.to_account_id");
            if (accountId.equals(toAccountId)) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                        "Source and destination accounts cannot be identical");
            }
            requireBoundTaskAccount(userId, ledgerId, toAccountId, ledgerHasBindings, true, locked);
            if (tpl.has("category_id") && !tpl.get("category_id").isNull() && !tpl.get("category_id").asText("").isBlank()) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Transfer cannot have category_id");
            }
            if (enabled && ledgerId == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "ledger_id is required for transfer recurring tasks");
            }
            if (ledgerId != null) {
                validateReferencedLedgerEpochs(userId, ledgerId, refMemEpoch, refContentEpoch);
            }
        } else {
            if (enabled && ledgerId == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "ledger_id is required for expense/income recurring tasks");
            }
            if (ledgerId != null) {
                validateReferencedLedgerEpochs(userId, ledgerId, refMemEpoch, refContentEpoch);
                UUID catId = parseUuid(tpl.path("category_id").asText(null), "txn_template.category_id");
                var cat = db.sql("""
                        SELECT ledger_id, kind, archived_at, deleted_at FROM categories WHERE id = :cid
                        """).param("cid", catId).query((rs, row) -> new CatCheck(
                        rs.getObject("ledger_id", UUID.class),
                        rs.getString("kind"),
                        rs.getTimestamp("archived_at") != null,
                        rs.getTimestamp("deleted_at") != null
                )).optional().orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Category not found"));
                if (!ledgerId.equals(cat.ledgerId())) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN, "Category belongs to another ledger");
                }
                if (!type.equals(cat.kind())) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Category kind mismatch");
                }
                if (cat.deleted() || cat.archived()) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CATEGORY_ARCHIVED, "Category is archived or deleted");
                }
            }
        }
        // Keep acc referenced cleanly
        if (acc.archivedAt() != null && enabled) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED, "Account is archived");
        }
        return tpl;
    }

    private static JsonNode normalizeTemplate(JsonNode rawTpl) {
        ObjectNode normalized = (ObjectNode) rawTpl.deepCopy();
        for (String field : List.of("account_id", "to_account_id", "category_id")) {
            JsonNode node = normalized.get(field);
            if (node == null || node.isNull() || !node.isTextual()) {
                continue;
            }
            String raw = node.asText().trim();
            if (raw.isEmpty()) {
                continue;
            }
            try {
                normalized.put(field, UUID.fromString(raw).toString());
            } catch (IllegalArgumentException ignored) {
                // Keep the original value so field validation reports the UUID error.
            }
        }
        JsonNode noteNode = normalized.get("note");
        if (noteNode != null && noteNode.isTextual()) {
            normalized.put("note", noteNode.asText().trim());
        }
        return normalized;
    }

    private static void validateAmountCent(JsonNode tpl) {
        JsonNode amountNode = tpl.get("amount_cent");
        if (amountNode == null || amountNode.isNull()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE, "amount_cent out of range");
        }
        if (!amountNode.isIntegralNumber()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "amount_cent must be an integer");
        }
        if (!amountNode.canConvertToLong()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE, "amount_cent out of range");
        }
        long amountCent = amountNode.longValue();
        if (amountCent < 1L || amountCent > MAX_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE, "amount_cent out of range");
        }
    }

    private record CatCheck(UUID ledgerId, String kind, boolean archived, boolean deleted) {}

    private AccountRecord requireBoundTaskAccount(
            UUID userId,
            UUID ledgerId,
            UUID accountId,
            boolean ledgerHasBindings,
            boolean allowMemberInflow,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (!locked.wasAccountPlanned(accountId)) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing account lock: " + accountId);
        }
        AccountRecord acc = locked.account(accountId);
        if (acc == null || acc.deletedAt() != null) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
        }
        boolean isOwn = acc.userId().equals(userId);
        boolean isBound = ledgerHasBindings && ledgerAccountService.isAccountBoundToLedger(ledgerId, accountId);
        if (!isOwn) {
            if (!isBound) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN,
                        "Account does not belong to current user");
            }
            if (!allowMemberInflow) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.ACCOUNT_INFLOW_ONLY,
                        "Other members' bound accounts only accept inflows");
            }
        } else if (ledgerHasBindings && !isBound) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NOT_BOUND_TO_LEDGER,
                    "Account is not bound to target ledger");
        }
        if (acc.archivedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED, "Account is archived");
        }
        if (com.cashew.account.AccountGroupSubTypeCatalog.GROUP_INVESTMENT.equals(acc.accountGroup())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Investment accounts cannot be used by recurring tasks");
        }
        return acc;
    }

    private void validateReferencedLedgerEpochs(UUID userId, UUID ledgerId, String refMemEpoch, String refContentEpoch) {
        var mem = transactionRepository.findActiveLedgerMembership(ledgerId, userId)
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "No access to referenced ledger"));
        if (refMemEpoch == null || refMemEpoch.isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "referenced_ledger_membership_epoch is required when ledger_id is set");
        }
        if (refContentEpoch == null || refContentEpoch.isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "referenced_ledger_content_epoch is required when ledger_id is set");
        }
        if (!Long.toString(mem.membershipEpoch()).equals(refMemEpoch)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH, "referenced_ledger_membership_epoch mismatch");
        }
        if (!Long.toString(mem.contentEpoch()).equals(refContentEpoch)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH, "referenced_ledger_content_epoch mismatch");
        }
    }

    /**
     * §5.6: a recurring task may only target an active, owned account.
     *
     * The account row MUST already be locked by the caller (§6.1 lock order) so a
     * concurrent archive cannot commit between this check and the task write.
     */
    private AccountRecord requireActiveOwnedAccount(
            UUID userId,
            UUID accountId,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        AccountRecord acc = locked.account(accountId);
        if (acc == null) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN, "Account not found");
        }
        if (!acc.userId().equals(userId)) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN, "Account belongs to another user");
        }
        if (acc.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Account is deleted");
        }
        if (acc.archivedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED, "Account is archived");
        }
        return acc;
    }

    private RecurringTaskDto requireActiveTask(UUID userId, UUID taskId, String baseSeq) {
        RecurringTaskDto existing = findById(taskId)
                .filter(t -> t.userId().equals(userId))
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Recurring task not found"));
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Recurring task is deleted");
        }
        if (baseSeq != null && !existing.lastSeq().equals(baseSeq)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }
        return existing;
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

    private static String normalizeName(String raw) {
        if (raw == null || raw.trim().isEmpty()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "name is required");
        }
        String trimmed = raw.trim();
        if (trimmed.length() > 64) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "name exceeds max length");
        }
        return trimmed;
    }

    private static long parseUint64(String raw, String field) {
        try {
            long value = Long.parseLong(raw.trim());
            if (value < 0) throw new NumberFormatException();
            return value;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid uint64 for " + field);
        }
    }

    private static LocalDate parseDate(String raw, String field) {
        try {
            return LocalDate.parse(raw.trim());
        } catch (DateTimeParseException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid date for " + field);
        }
    }

    private static UUID parseUuid(String raw, String field) {
        if (raw == null || raw.isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " is required");
        }
        try {
            return UUID.fromString(raw.trim());
        } catch (IllegalArgumentException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid UUID for " + field);
        }
    }
}
