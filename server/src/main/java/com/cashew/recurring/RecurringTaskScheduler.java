package com.cashew.recurring;

import com.cashew.account.AccountRecord;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.LedgerAccountService;
import com.cashew.transaction.TransactionRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

/**
 * Authoritative server-side Recurring Task scheduler (docs/design.md §9).
 *
 * - Fires every minute in Asia/Shanghai; each task runs at its rule.execution_time (default 00:00)
 * - Permanent deduplication in recurring_occurrence_log(recurring_task_id, planned_occurrence)
 * - Catch-up capped at 31 occurrences per batch
 * - Auto-pauses tasks if account/category archived or ledger deleted/revoked
 */
@Service
public class RecurringTaskScheduler {

    private static final Logger log = LoggerFactory.getLogger(RecurringTaskScheduler.class);
    public static final int MAX_CATCHUP_PER_BATCH = 31;
    private static final long MIDNIGHT_ADVISORY_LOCK_KEY = 728391045L;
    private static final LocalTime END_OF_DAY = LocalTime.of(23, 59, 59);
    private static final DateTimeFormatter HH_MM = DateTimeFormatter.ofPattern("HH:mm");

    private final JdbcClient db;
    private final JdbcTemplate jdbcTemplate;
    private final TransactionRepository transactionRepository;
    private final LedgerAccountService ledgerAccountService;
    private final WriteTransactionLockOrderer locks;
    private final ObjectMapper objectMapper;
    private final Clock clock;

    public RecurringTaskScheduler(
            JdbcClient db,
            JdbcTemplate jdbcTemplate,
            TransactionRepository transactionRepository,
            LedgerAccountService ledgerAccountService,
            WriteTransactionLockOrderer locks,
            ObjectMapper objectMapper,
            Clock clock
    ) {
        this.db = db;
        this.jdbcTemplate = jdbcTemplate;
        this.transactionRepository = transactionRepository;
        this.ledgerAccountService = ledgerAccountService;
        this.locks = locks;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    @Scheduled(cron = "0 * * * * *", zone = "Asia/Shanghai")
    public void scheduledMinutelyRun() {
        ZonedDateTime now = clock.instant().atZone(RecurringTaskService.BIZ_ZONE);
        LocalDate today = now.toLocalDate();
        LocalTime cutoff = now.toLocalTime().withSecond(0).withNano(0);
        jdbcTemplate.execute((ConnectionCallback<Void>) conn -> {
            boolean acquired = false;
            try (PreparedStatement lockStmt = conn.prepareStatement("SELECT pg_try_advisory_lock(?)")) {
                lockStmt.setLong(1, MIDNIGHT_ADVISORY_LOCK_KEY);
                try (ResultSet rs = lockStmt.executeQuery()) {
                    acquired = rs.next() && rs.getBoolean(1);
                }
            }
            if (!acquired) {
                log.info("Skipping recurring run: another instance holds the scheduler advisory lock");
                return null;
            }
            try {
                runAllDueTasks(today, cutoff);
            } finally {
                try (PreparedStatement unlockStmt = conn.prepareStatement("SELECT pg_advisory_unlock(?)")) {
                    unlockStmt.setLong(1, MIDNIGHT_ADVISORY_LOCK_KEY);
                    unlockStmt.execute();
                }
            }
            return null;
        });
    }

    /**
     * Drains all due recurring tasks across consecutive <=31-occurrence batches until no due tasks remain (§9).
     * Returns total number of newly generated transactions across all drained batches.
     */
    public int runAllDueTasks(LocalDate today) {
        return runAllDueTasks(today, END_OF_DAY);
    }

    /**
     * Drains all due recurring tasks up to {@code cutoffTime} on {@code today} (Asia/Shanghai).
     */
    public int runAllDueTasks(LocalDate today, LocalTime cutoffTime) {
        int totalGenerated = 0;
        for (int round = 0; round < 512; round++) {
            BatchStats stats = runDueTasksBatch(today, cutoffTime);
            totalGenerated += stats.generated();
            if (stats.processed() == 0) {
                break;
            }
        }
        return totalGenerated;
    }

    /**
     * Runs one catch-up batch (at most 31 occurrences per task) for all tasks due on or before {@code today}.
     * Returns total number of newly generated transactions.
     */
    public int runDueTasks(LocalDate today) {
        return runDueTasks(today, END_OF_DAY);
    }

    /**
     * Runs one catch-up batch for tasks due on or before {@code today} at {@code cutoffTime}.
     */
    public int runDueTasks(LocalDate today, LocalTime cutoffTime) {
        return runDueTasksBatch(today, cutoffTime).generated();
    }

    private record BatchStats(int generated, int processed) {}

    private BatchStats runDueTasksBatch(LocalDate today, LocalTime cutoffTime) {
        List<UUID> dueTaskIds = db.sql("""
                SELECT id FROM recurring_tasks
                WHERE deleted_at IS NULL
                  AND enabled = TRUE
                  AND next_run_at IS NOT NULL
                  AND (next_run_at < :today
                       OR (next_run_at = :today
                           AND COALESCE(NULLIF(rule->>'execution_time', ''), '00:00') <= :cutoff))
                ORDER BY next_run_at ASC, id ASC
                """)
                .param("today", Date.valueOf(today))
                .param("cutoff", cutoffTime.format(HH_MM))
                .query(UUID.class).list();

        int generated = 0;
        int processed = 0;
        for (UUID taskId : dueTaskIds) {
            try {
                BatchStats one = runSingleTaskBatchStats(taskId, today, cutoffTime);
                generated += one.generated();
                processed += one.processed();
            } catch (Exception ex) {
                // Isolate per-task failures so one corrupted/failing task never blocks other users' due tasks
                log.error("Recurring task {} failed during due-task batch for {}: {}", taskId, today, ex.getMessage(), ex);
            }
        }
        return new BatchStats(generated, processed);
    }

    public int runSingleTaskBatch(UUID taskId, LocalDate today) {
        return runSingleTaskBatchStats(taskId, today, END_OF_DAY).generated();
    }

    private static LocalTime executionLocalTime(JsonNode rule) {
        return LocalTime.parse(RecurringTaskService.executionTimeOf(rule), HH_MM);
    }

    private static boolean isDueOn(TaskRow task, LocalDate today, LocalTime cutoffTime) {
        LocalDate next = task.nextRunAt();
        if (next == null || next.isAfter(today)) return false;
        if (next.isBefore(today)) return true;
        return !executionLocalTime(task.rule()).isAfter(cutoffTime);
    }

    private BatchStats runSingleTaskBatchStats(UUID taskId, LocalDate today, LocalTime cutoffTime) {
        int generated = 0;
        int processed = 0;
        for (int step = 0; step < MAX_CATCHUP_PER_BATCH; step++) {
            TaskRow peek = loadTask(taskId);
            if (peek == null || peek.deleted() || !peek.enabled() || !isDueOn(peek, today, cutoffTime)) {
                break;
            }
            if (peek.endDate() != null && peek.nextRunAt().isAfter(peek.endDate())) {
                clearNextRunAt(peek);
                processed++;
                break;
            }

            Outcome outcome = executeOneOccurrence(taskId, peek.nextRunAt(), today, cutoffTime);
            if (outcome == Outcome.GENERATED) {
                generated++;
                processed++;
            } else if (outcome == Outcome.ALREADY_LOGGED_ADVANCED) {
                processed++;
            } else if (outcome == Outcome.PAUSED) {
                processed++;
                break;
            } else {
                break;
            }
        }
        return new BatchStats(generated, processed);
    }

    private enum Outcome { GENERATED, ALREADY_LOGGED_ADVANCED, PAUSED, SKIPPED_DONE }

    private Outcome executeOneOccurrence(UUID taskId, LocalDate plannedOccurrence, LocalDate today, LocalTime cutoffTime) {
        return locks.execute(() -> {
            TaskRow t = loadTask(taskId);
            if (t == null) return WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(), List.of());
            List<UUID> accs = new ArrayList<>();
            UUID accId = optUuid(t.txnTemplate(), "account_id");
            UUID toAccId = optUuid(t.txnTemplate(), "to_account_id");
            if (accId != null) accs.add(accId);
            if (toAccId != null) accs.add(toAccId);
            List<UUID> ledgers = t.ledgerId() == null ? List.of() : List.of(t.ledgerId());
            return WriteTransactionLockOrderer.LockPlan.of(accs, List.of(t.userId()), ledgers);
        }, locked -> {
            TaskRow t = loadTask(taskId);
            if (t == null || t.deleted() || !t.enabled() || t.nextRunAt() == null
                    || !t.nextRunAt().equals(plannedOccurrence)
                    || plannedOccurrence.isAfter(today)
                    || (plannedOccurrence.equals(today) && executionLocalTime(t.rule()).isAfter(cutoffTime))) {
                return Outcome.SKIPPED_DONE;
            }

            Instant now = clock.instant();
            String type = t.txnTemplate().path("type").asText("");
            Long parsedAmountCent = parseAmountCentStrict(t.txnTemplate());
            if (parsedAmountCent == null) {
                log.warn("Recurring task {} has invalid amount_cent template; pausing", taskId);
                autoPause(locked, t.userId(), taskId, "invalid_template", now);
                return Outcome.PAUSED;
            }
            long amountCent = parsedAmountCent;
            UUID accountId = optUuid(t.txnTemplate(), "account_id");
            UUID toAccountId = optUuid(t.txnTemplate(), "to_account_id");
            UUID categoryId = optUuid(t.txnTemplate(), "category_id");
            String note;
            JsonNode noteNode = t.txnTemplate().get("note");
            if (noteNode == null || noteNode.isNull()) {
                note = null;
            } else if (!noteNode.isTextual()) {
                log.warn("Recurring task {} has non-text note template; pausing", taskId);
                autoPause(locked, t.userId(), taskId, "invalid_template", now);
                return Outcome.PAUSED;
            } else {
                note = noteNode.asText().trim();
                if (note.length() > 500) {
                    log.warn("Recurring task {} has note exceeding 500 characters; pausing", taskId);
                    autoPause(locked, t.userId(), taskId, "invalid_template", now);
                    return Outcome.PAUSED;
                }
            }

            // Verify lock plan covers all referenced entities (avoid falsely auto-pausing on concurrent template edit)
            if (accountId != null && !locked.wasAccountPlanned(accountId)) {
                throw new WriteTransactionLockOrderer.LockSetChangedException("Recurring task account changed before lock");
            }
            if (toAccountId != null && !locked.wasAccountPlanned(toAccountId)) {
                throw new WriteTransactionLockOrderer.LockSetChangedException("Recurring task to_account changed before lock");
            }
            if (t.ledgerId() != null && !locked.wasLedgerPlanned(t.ledgerId())) {
                throw new WriteTransactionLockOrderer.LockSetChangedException("Recurring task ledger changed before lock");
            }

            // Validate ledger membership first (detached/revoked ledger requires clearing ledger_id & category_id!)
            if (t.ledgerId() != null && transactionRepository.findActiveLedgerMembership(t.ledgerId(), t.userId()).isEmpty()) {
                autoPauseDetachedLedger(locked, t.userId(), taskId, t.ledgerId(), "ledger_revoked", now);
                return Outcome.PAUSED;
            }
            if (!"transfer".equals(type) && t.ledgerId() == null) {
                autoPauseDetachedLedger(locked, t.userId(), taskId, null, "ledger_revoked", now);
                return Outcome.PAUSED;
            }

            boolean ledgerHasBindings = t.ledgerId() != null && ledgerAccountService.hasAnyBoundAccounts(t.ledgerId());

            // Validate accounts active, bound, ownership, and opening_effective_date
            AccountRecord acc = accountId == null ? null : locked.account(accountId);
            if (acc == null || acc.deletedAt() != null || acc.archivedAt() != null) {
                autoPause(locked, t.userId(), taskId, "account_archived", now);
                return Outcome.PAUSED;
            }
            boolean accIsOwn = acc.userId().equals(t.userId());
            boolean accIsBound = ledgerHasBindings && ledgerAccountService.isAccountBoundToLedger(t.ledgerId(), acc.id());
            if (!accIsOwn) {
                if (!"income".equals(type) || !accIsBound) {
                    autoPause(locked, t.userId(), taskId, "account_unbound", now);
                    return Outcome.PAUSED;
                }
            } else if (ledgerHasBindings && !accIsBound) {
                autoPause(locked, t.userId(), taskId, "account_unbound", now);
                return Outcome.PAUSED;
            }
            if (acc.openingEffectiveDate() != null && plannedOccurrence.isBefore(acc.openingEffectiveDate())) {
                autoPause(locked, t.userId(), taskId, "account_archived", now);
                return Outcome.PAUSED;
            }

            AccountRecord toAcc = null;
            if ("transfer".equals(type)) {
                toAcc = toAccountId == null ? null : locked.account(toAccountId);
                if (toAcc == null || toAcc.deletedAt() != null || toAcc.archivedAt() != null) {
                    autoPause(locked, t.userId(), taskId, "account_archived", now);
                    return Outcome.PAUSED;
                }
                boolean toIsOwn = toAcc.userId().equals(t.userId());
                boolean toIsBound = ledgerHasBindings && ledgerAccountService.isAccountBoundToLedger(t.ledgerId(), toAcc.id());
                if ((!toIsOwn && !toIsBound) || (toIsOwn && ledgerHasBindings && !toIsBound)) {
                    autoPause(locked, t.userId(), taskId, "account_unbound", now);
                    return Outcome.PAUSED;
                }
                if (toAcc.openingEffectiveDate() != null && plannedOccurrence.isBefore(toAcc.openingEffectiveDate())) {
                    autoPause(locked, t.userId(), taskId, "account_archived", now);
                    return Outcome.PAUSED;
                }
            }

            // Validate category for expense/income
            if (!"transfer".equals(type)) {
                Boolean catValid = categoryId != null && Boolean.TRUE.equals(db.sql("""
                        SELECT EXISTS (
                            SELECT 1 FROM categories
                            WHERE id = :cid AND ledger_id = :lid AND deleted_at IS NULL AND archived_at IS NULL
                        )
                        """).param("cid", categoryId).param("lid", t.ledgerId()).query(Boolean.class).single());
                if (!catValid) {
                    autoPause(locked, t.userId(), taskId, "category_archived", now);
                    return Outcome.PAUSED;
                }
            }

            // Compute next run date
            LocalDate nextRun = RecurringTaskService.nextOccurrenceAfter(t.rule(), plannedOccurrence);
            if (t.endDate() != null && nextRun.isAfter(t.endDate())) {
                nextRun = null;
            }

            // Permanent occurrence deduplication guard (§5.6 & §9)
            int claimed = db.sql("""
                    INSERT INTO recurring_occurrence_log (recurring_task_id, planned_occurrence, current_transaction_id, created_at)
                    VALUES (:tid, :occ, NULL, :now)
                    ON CONFLICT (recurring_task_id, planned_occurrence) DO NOTHING
                    """).param("tid", taskId).param("occ", Date.valueOf(plannedOccurrence))
                    .param("now", Timestamp.from(now)).update();

            if (claimed == 0) {
                long uSeq = locked.incrementUserSeq(t.userId(), now);
                db.sql("""
                        UPDATE recurring_tasks
                        SET next_run_at = :nextRun, last_generated_occurrence = GREATEST(COALESCE(last_generated_occurrence, :occ), :occ),
                            updated_at = :now, last_seq = :seq
                        WHERE id = :id
                        """)
                        .param("nextRun", nextRun == null ? null : Date.valueOf(nextRun))
                        .param("occ", Date.valueOf(plannedOccurrence))
                        .param("now", Timestamp.from(now))
                        .param("seq", uSeq)
                        .param("id", taskId)
                        .update();
                return Outcome.ALREADY_LOGGED_ADVANCED;
            }

            UUID txId = UUID.randomUUID();
            boolean isTransfer = "transfer".equals(type);
            boolean isCrossUserTransfer = isTransfer && toAcc != null && !toAcc.userId().equals(t.userId());
            boolean isLedgerScopeTx = !isTransfer || isCrossUserTransfer;
            long txSeq = isLedgerScopeTx
                    ? locked.incrementLedgerSeq(t.ledgerId(), now)
                    : locked.incrementUserSeq(t.userId(), now);

            db.sql("""
                    INSERT INTO transactions (
                        id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                        account_id, to_account_id, category_id, original_transaction_id,
                        recurring_task_id, planned_occurrence, saving_plan_id,
                        note, source, import_source_id, biz_date, biz_time,
                        created_by, created_at, updated_at, deleted_at, last_seq
                    ) VALUES (
                        :id, :scope, :uid, :lid, FALSE, :type, :amt,
                        :acc, :toAcc, :cat, NULL,
                        :rtid, :pocc, NULL,
                        :note, 'recurring', NULL, :bdate, :bizTime,
                        :uid, :now, :now, NULL, :seq
                    )
                    """)
                    .param("id", txId)
                    .param("scope", isLedgerScopeTx ? "ledger" : "user")
                    .param("uid", t.userId())
                    .param("lid", t.ledgerId())
                    .param("type", type)
                    .param("amt", amountCent)
                    .param("acc", accountId)
                    .param("toAcc", isTransfer ? toAccountId : null)
                    .param("cat", isTransfer ? null : categoryId)
                    .param("rtid", taskId)
                    .param("pocc", Date.valueOf(plannedOccurrence))
                    .param("note", note)
                    .param("bdate", Date.valueOf(plannedOccurrence))
                    .param("bizTime", RecurringTaskService.executionTimeOf(t.rule()))
                    .param("now", Timestamp.from(now))
                    .param("seq", txSeq)
                    .update();

            db.sql("""
                    UPDATE recurring_occurrence_log
                    SET current_transaction_id = :txId
                    WHERE recurring_task_id = :tid AND planned_occurrence = :occ
                    """).param("txId", txId).param("tid", taskId).param("occ", Date.valueOf(plannedOccurrence)).update();

            locked.incrementAccountBalanceVersion(accountId, now);
            if (isTransfer && toAccountId != null) {
                locked.incrementAccountBalanceVersion(toAccountId, now);
            }
            if (isLedgerScopeTx && t.ledgerId() != null) {
                transactionRepository.incrementLedgerVersion(t.ledgerId(), now);
            }

            long taskSeq = locked.incrementUserSeq(t.userId(), now);
            db.sql("""
                    UPDATE recurring_tasks
                    SET next_run_at = :nextRun, last_generated_occurrence = :occ,
                        updated_at = :now, last_seq = :seq
                    WHERE id = :id
                    """)
                    .param("nextRun", nextRun == null ? null : Date.valueOf(nextRun))
                    .param("occ", Date.valueOf(plannedOccurrence))
                    .param("now", Timestamp.from(now))
                    .param("seq", taskSeq)
                    .param("id", taskId)
                    .update();

            return Outcome.GENERATED;
        });
    }

    private void autoPauseDetachedLedger(
            WriteTransactionLockOrderer.LockedResources locked,
            UUID userId,
            UUID taskId,
            UUID ledgerId,
            String reason,
            Instant now
    ) {
        long uSeq = locked.incrementUserSeq(userId, now);
        String ledgerName = ledgerId == null ? "已移除账本"
                : db.sql("SELECT name FROM ledgers WHERE id = :lid").param("lid", ledgerId)
                .query(String.class).optional().orElse("已移除账本");
        db.sql("""
                UPDATE recurring_tasks t
                SET ledger_id = NULL,
                    enabled = FALSE,
                    paused_reason = :reason,
                    next_run_at = NULL,
                    detached_ledger_name = COALESCE(t.detached_ledger_name, :lname),
                    detached_category_name = COALESCE(
                        t.detached_category_name,
                        (SELECT c.name FROM categories c
                         WHERE c.id::text = t.txn_template->>'category_id'
                           AND c.ledger_id = t.ledger_id)
                    ),
                    txn_template = t.txn_template - 'category_id',
                    updated_at = :now,
                    last_seq = :seq
                WHERE id = :id
                """)
                .param("reason", reason)
                .param("lname", ledgerName)
                .param("now", Timestamp.from(now))
                .param("seq", uSeq)
                .param("id", taskId)
                .update();
    }

    private void autoPause(
            WriteTransactionLockOrderer.LockedResources locked, UUID userId, UUID taskId, String reason, Instant now) {
        long uSeq = locked.incrementUserSeq(userId, now);
        db.sql("""
                UPDATE recurring_tasks
                SET enabled = FALSE, paused_reason = :reason, next_run_at = NULL, updated_at = :now, last_seq = :seq
                WHERE id = :id
                """).param("reason", reason).param("now", Timestamp.from(now)).param("seq", uSeq).param("id", taskId).update();
    }

    private void clearNextRunAt(TaskRow task) {
        locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(task.userId()), List.of()),
                locked -> {
                    TaskRow fresh = loadTask(task.id());
                    if (fresh == null || fresh.deleted() || !fresh.enabled() || fresh.nextRunAt() == null
                            || fresh.endDate() == null || !fresh.nextRunAt().isAfter(fresh.endDate())) {
                        return null;
                    }
                    Instant now = clock.instant();
                    long seq = locked.incrementUserSeq(fresh.userId(), now);
                    db.sql("UPDATE recurring_tasks SET next_run_at = NULL, updated_at = :now, last_seq = :seq WHERE id = :id")
                            .param("now", Timestamp.from(now)).param("seq", seq).param("id", fresh.id()).update();
                    return null;
                }
        );
    }

    private record TaskRow(
            UUID id, UUID userId, UUID ledgerId, JsonNode txnTemplate, JsonNode rule,
            LocalDate startDate, LocalDate endDate, boolean enabled, LocalDate nextRunAt, boolean deleted
    ) {}

    private TaskRow loadTask(UUID taskId) {
        return db.sql("""
                SELECT id, user_id, ledger_id, txn_template::text AS txn_template, rule::text AS rule,
                       start_date, end_date, enabled, next_run_at, deleted_at IS NOT NULL AS deleted
                FROM recurring_tasks WHERE id = :id
                """).param("id", taskId).query((rs, row) -> new TaskRow(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getObject("ledger_id", UUID.class),
                objectMapper.readTree(rs.getString("txn_template")),
                objectMapper.readTree(rs.getString("rule")),
                rs.getObject("start_date", LocalDate.class),
                rs.getObject("end_date", LocalDate.class),
                rs.getBoolean("enabled"),
                rs.getObject("next_run_at", LocalDate.class),
                rs.getBoolean("deleted")
        )).optional().orElse(null);
    }

    private static Long parseAmountCentStrict(JsonNode tpl) {
        if (tpl == null || !tpl.isObject()) return null;
        JsonNode amountNode = tpl.get("amount_cent");
        if (amountNode == null || amountNode.isNull()
                || !amountNode.isIntegralNumber() || !amountNode.canConvertToLong()) {
            return null;
        }
        long amountCent = amountNode.longValue();
        if (amountCent < 1L || amountCent > RecurringTaskService.MAX_AMOUNT_CENT) {
            return null;
        }
        return amountCent;
    }

    private static UUID optUuid(JsonNode node, String field) {
        if (node == null || !node.has(field) || node.get(field).isNull()) return null;
        String text = node.get(field).asText().trim();
        return text.isEmpty() ? null : UUID.fromString(text);
    }
}
