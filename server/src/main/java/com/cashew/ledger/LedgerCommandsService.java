package com.cashew.ledger;

import com.cashew.command.OnlineCommandIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.meta.AppMetaRepository;
import com.cashew.transaction.TransactionRepository;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

import java.sql.Date;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.*;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Online ledger commands for Clear Transactions, Delete Preview, and Migrate Ledger (docs/design.md §6.5 & §7.4).
 */
@Service
public class LedgerCommandsService {

    private final JdbcClient db;
    private final JdbcTemplate jdbcTemplate;
    private final TransactionRepository transactions;
    private final AppMetaRepository meta;
    private final WriteTransactionLockOrderer locks;
    private final OnlineCommandIdempotencyService commands;
    private final Clock clock;

    public LedgerCommandsService(
            JdbcClient db,
            JdbcTemplate jdbcTemplate,
            TransactionRepository transactions,
            AppMetaRepository meta,
            WriteTransactionLockOrderer locks,
            OnlineCommandIdempotencyService commands,
            Clock clock
    ) {
        this.db = db;
        this.jdbcTemplate = jdbcTemplate;
        this.transactions = transactions;
        this.meta = meta;
        this.locks = locks;
        this.commands = commands;
        this.clock = clock;
    }

    public record ClearLedgerPreviewResponse(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("can_execute") boolean canExecute,
            @JsonProperty("blocked_reason") ErrorCode blockedReason,
            @JsonProperty("membership_epoch") String membershipEpoch,
            @JsonProperty("expected_ledger_version") String expectedLedgerVersion,
            @JsonProperty("content_epoch") String contentEpoch,
            @JsonProperty("transaction_count") int transactionCount,
            @JsonProperty("detached_transfer_count") int detachedTransferCount,
            @JsonProperty("affected_account_count") int affectedAccountCount,
            @JsonProperty("balance_recalculation_warning") boolean balanceRecalculationWarning
    ) {}

    public record ClearLedgerCommandResponse(
            @JsonProperty("command_id") UUID commandId,
            @JsonProperty("idempotent_replay") boolean idempotentReplay,
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("new_ledger_version") String newLedgerVersion,
            @JsonProperty("new_content_epoch") String newContentEpoch,
            @JsonProperty("cleared_transaction_count") int clearedTransactionCount,
            @JsonProperty("detached_transfer_count") int detachedTransferCount,
            @JsonProperty("account_balance_versions") Map<String, String> accountBalanceVersions
    ) {}

    public record DeleteLedgerPreviewResponse(
            @JsonProperty("ledger_id") UUID ledgerId,
            @JsonProperty("can_execute") boolean canExecute,
            @JsonProperty("membership_epoch") String membershipEpoch,
            @JsonProperty("expected_ledger_version") String expectedLedgerVersion,
            @JsonProperty("content_epoch") String contentEpoch,
            @JsonProperty("member_count") int memberCount,
            @JsonProperty("transaction_count") int transactionCount,
            @JsonProperty("affected_transfer_count") int affectedTransferCount,
            @JsonProperty("affected_recurring_task_count") int affectedRecurringTaskCount
    ) {}

    public record MigrateLedgerPreviewRequest(
            @JsonProperty("target_ledger_id") @NotNull UUID targetLedgerId
    ) {}

    public record MigrateLedgerCommandRequest(
            @JsonProperty("command_id") @NotNull UUID commandId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("target_ledger_id") @NotNull UUID targetLedgerId,
            @JsonProperty("source_membership_epoch") @NotBlank String sourceMembershipEpoch,
            @JsonProperty("source_expected_ledger_version") @NotBlank String sourceExpectedLedgerVersion,
            @JsonProperty("source_content_epoch") @NotBlank String sourceContentEpoch,
            @JsonProperty("target_membership_epoch") @NotBlank String targetMembershipEpoch,
            @JsonProperty("target_expected_ledger_version") @NotBlank String targetExpectedLedgerVersion,
            @JsonProperty("target_content_epoch") @NotBlank String targetContentEpoch,
            @JsonProperty("unarchive_matching_target_categories") Boolean unarchiveMatchingTargetCategories
    ) {}

    public record MigrateLedgerPreviewResponse(
            @JsonProperty("source_ledger_id") UUID sourceLedgerId,
            @JsonProperty("target_ledger_id") UUID targetLedgerId,
            @JsonProperty("can_execute") boolean canExecute,
            @JsonProperty("blocked_reason") ErrorCode blockedReason,
            @JsonProperty("source_membership_epoch") String sourceMembershipEpoch,
            @JsonProperty("source_expected_ledger_version") String sourceExpectedLedgerVersion,
            @JsonProperty("source_content_epoch") String sourceContentEpoch,
            @JsonProperty("target_membership_epoch") String targetMembershipEpoch,
            @JsonProperty("target_expected_ledger_version") String targetExpectedLedgerVersion,
            @JsonProperty("target_content_epoch") String targetContentEpoch,
            @JsonProperty("transaction_count") int transactionCount,
            @JsonProperty("categories_to_create_count") int categoriesToCreateCount,
            @JsonProperty("categories_to_unarchive_count") int categoriesToUnarchiveCount,
            @JsonProperty("operator_transfers_to_repoint_count") int operatorTransfersToRepointCount,
            @JsonProperty("recurring_tasks_to_pause_count") int recurringTasksToPauseCount,
            @JsonProperty("net_balance_delta_cent") String netBalanceDeltaCent
    ) {}

    public record MigrateLedgerCommandResponse(
            @JsonProperty("command_id") UUID commandId,
            @JsonProperty("idempotent_replay") boolean idempotentReplay,
            @JsonProperty("source_ledger_id") UUID sourceLedgerId,
            @JsonProperty("target_ledger_id") UUID targetLedgerId,
            @JsonProperty("source_new_ledger_version") String sourceNewLedgerVersion,
            @JsonProperty("source_new_content_epoch") String sourceNewContentEpoch,
            @JsonProperty("target_new_ledger_version") String targetNewLedgerVersion,
            @JsonProperty("migrated_transaction_count") int migratedTransactionCount,
            @JsonProperty("created_category_count") int createdCategoryCount,
            @JsonProperty("repointed_transfer_count") int repointedTransferCount,
            @JsonProperty("paused_recurring_task_count") int pausedRecurringTaskCount,
            @JsonProperty("updated_occurrence_log_count") int updatedOccurrenceLogCount,
            @JsonProperty("net_balance_delta_cent") String netBalanceDeltaCent
    ) {}

    public ClearLedgerPreviewResponse previewClear(UUID actor, UUID ledgerId) {
        var member = requireOwner(actor, ledgerId);
        boolean hasOthers = hasOtherMembersActiveTransactions(ledgerId, actor);
        int txCount = countActiveLedgerTransactions(ledgerId);
        int transferCount = countOperatorLinkedTransfers(ledgerId, actor);
        int affectedAccounts = countAffectedAccountsInLedger(ledgerId);
        return new ClearLedgerPreviewResponse(
                ledgerId,
                !hasOthers,
                hasOthers ? ErrorCode.SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS : null,
                Uint64Strings.format(member.membershipEpoch()),
                Uint64Strings.format(member.ledgerVersion()),
                Uint64Strings.format(member.contentEpoch()),
                txCount,
                transferCount,
                affectedAccounts,
                txCount > 0
        );
    }

    public ClearLedgerCommandResponse clearTransactions(
            UUID actor,
            UUID ledgerId,
            UUID commandId,
            String syncEpoch,
            String membershipEpoch,
            String expectedLedgerVersion,
            String contentEpoch
    ) {
        String hash = commands.computePayloadHash(List.of(
                "clear-transactions", ledgerId, syncEpoch, membershipEpoch, expectedLedgerVersion, contentEpoch));

        return locks.execute(() -> {
            Set<UUID> accounts = new LinkedHashSet<>(findAffectedAccountIds(ledgerId));
            return WriteTransactionLockOrderer.LockPlan.of(accounts, List.of(actor), List.of(ledgerId));
        }, locked -> {
            check(syncEpoch, meta.getMeta().syncEpoch(), ErrorCode.SYNC_EPOCH_MISMATCH);
            var replay = commands.findReplayOrThrowMismatch(actor, commandId, hash, ClearLedgerCommandResponse.class);
            if (replay.isPresent()) {
                var r = replay.get();
                return new ClearLedgerCommandResponse(
                        r.commandId(), true, r.ledgerId(), r.newLedgerVersion(), r.newContentEpoch(),
                        r.clearedTransactionCount(), r.detachedTransferCount(), r.accountBalanceVersions());
            }

            var member = requireOwner(actor, ledgerId);
            check(membershipEpoch, member.membershipEpoch(), ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
            check(expectedLedgerVersion, member.ledgerVersion(), ErrorCode.LEDGER_VERSION_MISMATCH);
            check(contentEpoch, member.contentEpoch(), ErrorCode.CONTENT_EPOCH_MISMATCH);

            if (hasOtherMembersActiveTransactions(ledgerId, actor)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS,
                        "Cannot clear a shared ledger containing other members' active transactions");
            }

            List<UUID> affectedAccounts = findAffectedAccountIds(ledgerId);
            for (UUID accId : affectedAccounts) {
                if (!locked.hasLockedAccount(accId)) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Account set changed during clear");
                }
            }

            Instant now = clock.instant();
            String ledgerName = findLedgerName(ledgerId);

            // Soft-delete all active scope='ledger' transactions in a single seq block + batch update
            List<UUID> txIds = db.sql("""
                    SELECT id FROM transactions
                    WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL
                    ORDER BY id ASC
                    """).param("lid", ledgerId).query(UUID.class).list();

            if (!txIds.isEmpty()) {
                long seqStart = locked.reserveLedgerSeqBlock(ledgerId, txIds.size(), now);
                AtomicLong nextSeq = new AtomicLong(seqStart);
                Timestamp tsNow = Timestamp.from(now);
                jdbcTemplate.batchUpdate("""
                        UPDATE transactions
                        SET deleted_at = ?, updated_at = ?, last_seq = ?
                        WHERE id = ?
                        """, txIds, 500, (ps, txId) -> {
                    ps.setTimestamp(1, tsNow);
                    ps.setTimestamp(2, tsNow);
                    ps.setLong(3, nextSeq.getAndIncrement());
                    ps.setObject(4, txId);
                });
            }

            // Unlink operator's personal transfers linked to this ledger in a single seq block + batch update
            List<UUID> transferIds = db.sql("""
                    SELECT id FROM transactions
                    WHERE scope = 'user' AND type = 'transfer'
                      AND owner_user_id = :uid AND ledger_id = :lid AND deleted_at IS NULL
                    ORDER BY id ASC
                    """).param("uid", actor).param("lid", ledgerId).query(UUID.class).list();

            if (!transferIds.isEmpty()) {
                long seqStart = locked.reserveUserSeqBlock(actor, transferIds.size(), now);
                AtomicLong nextSeq = new AtomicLong(seqStart);
                Timestamp tsNow = Timestamp.from(now);
                jdbcTemplate.batchUpdate("""
                        UPDATE transactions
                        SET ledger_id = NULL, detached_ledger_name = ?, updated_at = ?, last_seq = ?
                        WHERE id = ?
                        """, transferIds, 500, (ps, txId) -> {
                    ps.setString(1, ledgerName);
                    ps.setTimestamp(2, tsNow);
                    ps.setLong(3, nextSeq.getAndIncrement());
                    ps.setObject(4, txId);
                });
            }

            // Increment account_balance_version for all affected accounts
            Map<String, String> abvMap = new LinkedHashMap<>();
            for (UUID accId : affectedAccounts) {
                long newVer = locked.incrementAccountBalanceVersion(accId, now);
                abvMap.put(accId.toString(), Uint64Strings.format(newVer));
            }

            // Increment ledger_version and content_epoch
            long newLedgerVer = member.ledgerVersion() + 1;
            long newContentEpoch = member.contentEpoch() + 1;
            db.sql("""
                    UPDATE ledgers
                    SET ledger_version = :ver, content_epoch = :ce, updated_at = :now
                    WHERE id = :lid
                    """).param("ver", newLedgerVer).param("ce", newContentEpoch)
                    .param("now", Timestamp.from(now)).param("lid", ledgerId).update();

            var response = new ClearLedgerCommandResponse(
                    commandId,
                    false,
                    ledgerId,
                    Uint64Strings.format(newLedgerVer),
                    Uint64Strings.format(newContentEpoch),
                    txIds.size(),
                    transferIds.size(),
                    abvMap
            );
            commands.save(actor, commandId, hash, response, now);
            return response;
        });
    }

    public DeleteLedgerPreviewResponse previewDelete(UUID actor, UUID ledgerId) {
        var member = requireOwner(actor, ledgerId);
        int memberCount = db.sql("SELECT COUNT(*) FROM ledger_members WHERE ledger_id = :lid AND status = 'active'")
                .param("lid", ledgerId).query(Integer.class).single();
        int txCount = countActiveLedgerTransactions(ledgerId);
        int transferCount = db.sql("""
                SELECT COUNT(*) FROM transactions
                WHERE scope = 'user' AND type = 'transfer' AND ledger_id = :lid AND deleted_at IS NULL
                """).param("lid", ledgerId).query(Integer.class).single();
        int recurringCount = db.sql("""
                SELECT COUNT(*) FROM recurring_tasks
                WHERE ledger_id = :lid AND deleted_at IS NULL
                """).param("lid", ledgerId).query(Integer.class).single();
        return new DeleteLedgerPreviewResponse(
                ledgerId,
                true,
                Uint64Strings.format(member.membershipEpoch()),
                Uint64Strings.format(member.ledgerVersion()),
                Uint64Strings.format(member.contentEpoch()),
                Math.max(1, memberCount),
                txCount,
                transferCount,
                recurringCount
        );
    }

    public MigrateLedgerPreviewResponse previewMigrate(UUID actor, UUID sourceLedgerId, UUID targetLedgerId) {
        if (sourceLedgerId.equals(targetLedgerId)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.LEDGER_MIGRATE_SAME_LEDGER,
                    "Source and target ledgers must be different");
        }
        var srcMember = requireOwner(actor, sourceLedgerId);
        var tgtMember = requireOwner(actor, targetLedgerId);

        boolean hasOthers = hasOtherMembersActiveTransactions(sourceLedgerId, actor);
        int txCount = countActiveLedgerTransactions(sourceLedgerId);
        int transfers = countOperatorLinkedTransfers(sourceLedgerId, actor);
        int tasks = db.sql("""
                SELECT COUNT(*) FROM recurring_tasks
                WHERE ledger_id = :lid AND deleted_at IS NULL AND enabled = TRUE
                """).param("lid", sourceLedgerId).query(Integer.class).single();

        CategoryMappingPlan catPlan = computeCategoryMappingPlan(sourceLedgerId, targetLedgerId);

        return new MigrateLedgerPreviewResponse(
                sourceLedgerId,
                targetLedgerId,
                !hasOthers,
                hasOthers ? ErrorCode.SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS : null,
                Uint64Strings.format(srcMember.membershipEpoch()),
                Uint64Strings.format(srcMember.ledgerVersion()),
                Uint64Strings.format(srcMember.contentEpoch()),
                Uint64Strings.format(tgtMember.membershipEpoch()),
                Uint64Strings.format(tgtMember.ledgerVersion()),
                Uint64Strings.format(tgtMember.contentEpoch()),
                txCount,
                catPlan.toCreateCount(),
                catPlan.toUnarchiveCount(),
                transfers,
                tasks,
                "0"
        );
    }

    public MigrateLedgerCommandResponse migrateLedger(UUID actor, UUID sourceLedgerId, MigrateLedgerCommandRequest req) {
        UUID targetLedgerId = req.targetLedgerId();
        if (sourceLedgerId.equals(targetLedgerId)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.LEDGER_MIGRATE_SAME_LEDGER,
                    "Source and target ledgers must be different");
        }
        boolean unarchiveMatching = req.unarchiveMatchingTargetCategories() == null || req.unarchiveMatchingTargetCategories();
        String hash = commands.computePayloadHash(List.of(
                "migrate-ledger", sourceLedgerId, targetLedgerId, req.syncEpoch(),
                req.sourceMembershipEpoch(), req.sourceExpectedLedgerVersion(), req.sourceContentEpoch(),
                req.targetMembershipEpoch(), req.targetExpectedLedgerVersion(), req.targetContentEpoch(),
                unarchiveMatching));

        return locks.execute(() -> {
            Set<UUID> accounts = new LinkedHashSet<>(findAffectedAccountIds(sourceLedgerId));
            Set<UUID> users = new LinkedHashSet<>();
            users.add(actor);
            users.addAll(db.sql("""
                    SELECT DISTINCT user_id FROM recurring_tasks
                    WHERE ledger_id = :src AND deleted_at IS NULL AND enabled = TRUE
                    """).param("src", sourceLedgerId).query(UUID.class).list());
            return WriteTransactionLockOrderer.LockPlan.of(
                    accounts,
                    users,
                    List.of(sourceLedgerId, targetLedgerId)
            );
        }, locked -> {
            check(req.syncEpoch(), meta.getMeta().syncEpoch(), ErrorCode.SYNC_EPOCH_MISMATCH);
            var replay = commands.findReplayOrThrowMismatch(actor, req.commandId(), hash, MigrateLedgerCommandResponse.class);
            if (replay.isPresent()) {
                var r = replay.get();
                return new MigrateLedgerCommandResponse(
                        r.commandId(), true, r.sourceLedgerId(), r.targetLedgerId(),
                        r.sourceNewLedgerVersion(), r.sourceNewContentEpoch(), r.targetNewLedgerVersion(),
                        r.migratedTransactionCount(), r.createdCategoryCount(), r.repointedTransferCount(),
                        r.pausedRecurringTaskCount(), r.updatedOccurrenceLogCount(), r.netBalanceDeltaCent());
            }

            var srcMember = requireOwner(actor, sourceLedgerId);
            var tgtMember = requireOwner(actor, targetLedgerId);
            check(req.sourceMembershipEpoch(), srcMember.membershipEpoch(), ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
            check(req.sourceExpectedLedgerVersion(), srcMember.ledgerVersion(), ErrorCode.LEDGER_VERSION_MISMATCH);
            check(req.sourceContentEpoch(), srcMember.contentEpoch(), ErrorCode.CONTENT_EPOCH_MISMATCH);
            check(req.targetMembershipEpoch(), tgtMember.membershipEpoch(), ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
            check(req.targetExpectedLedgerVersion(), tgtMember.ledgerVersion(), ErrorCode.LEDGER_VERSION_MISMATCH);
            check(req.targetContentEpoch(), tgtMember.contentEpoch(), ErrorCode.CONTENT_EPOCH_MISMATCH);

            if (hasOtherMembersActiveTransactions(sourceLedgerId, actor)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS,
                        "Cannot migrate a shared ledger containing other members' active transactions");
            }

            List<UUID> affectedAccounts = findAffectedAccountIds(sourceLedgerId);
            for (UUID accId : affectedAccounts) {
                if (!locked.hasLockedAccount(accId)) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Account set changed during migrate");
                }
            }

            Instant now = clock.instant();

            // 1. Category mapping (root first, then child)
            Map<UUID, UUID> catIdMap = new HashMap<>();
            int createdCatCount = mapAndEnsureCategories(sourceLedgerId, targetLedgerId, unarchiveMatching, locked, now, catIdMap);

            // 2. Migrate scope='ledger' transactions (non-refunds first, then refunds so original_transaction_id remaps cleanly)
            List<MigrateTxRow> srcTxns = db.sql("""
                    SELECT id, owner_user_id, type, amount_cent, account_id, category_id,
                           original_transaction_id, recurring_task_id, planned_occurrence,
                           saving_plan_id, note, source, import_source_id, biz_date, biz_time,
                           created_by, created_at
                    FROM transactions
                    WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL
                    ORDER BY (type = 'refund') ASC, created_at ASC, id ASC
                    """).param("lid", sourceLedgerId).query((rs, row) -> new MigrateTxRow(
                    rs.getObject("id", UUID.class),
                    rs.getObject("owner_user_id", UUID.class),
                    rs.getString("type"),
                    rs.getLong("amount_cent"),
                    rs.getObject("account_id", UUID.class),
                    rs.getObject("category_id", UUID.class),
                    rs.getObject("original_transaction_id", UUID.class),
                    rs.getObject("recurring_task_id", UUID.class),
                    rs.getObject("planned_occurrence", LocalDate.class),
                    rs.getObject("saving_plan_id", UUID.class),
                    rs.getString("note"),
                    rs.getString("source"),
                    rs.getString("import_source_id"),
                    rs.getObject("biz_date", LocalDate.class),
                    rs.getString("biz_time"),
                    rs.getObject("created_by", UUID.class),
                    rs.getTimestamp("created_at").toInstant()
            )).list();

            Map<UUID, UUID> txIdMap = new HashMap<>();
            int updatedOccurrenceLogs = 0;

            if (!srcTxns.isEmpty()) {
                long srcSeqStart = locked.reserveLedgerSeqBlock(sourceLedgerId, srcTxns.size(), now);
                long tgtSeqStart = locked.reserveLedgerSeqBlock(targetLedgerId, srcTxns.size(), now);
                long nextSrcSeq = srcSeqStart;
                long nextTgtSeq = tgtSeqStart;

                Set<String> targetImportSourceIds = new HashSet<>(db.sql("""
                        SELECT import_source_id FROM transactions
                        WHERE scope = 'ledger' AND ledger_id = :tgt AND import_source_id IS NOT NULL
                        """).param("tgt", targetLedgerId).query(String.class).list());

                record PreparedMigration(MigrateTxRow src, UUID newId, UUID newCatId, UUID newOrigId, long srcSeq, long tgtSeq) {}
                List<PreparedMigration> prepared = new ArrayList<>(srcTxns.size());
                for (MigrateTxRow tx : srcTxns) {
                    if (tx.importSourceId() != null && !tx.importSourceId().isBlank()
                            && !targetImportSourceIds.add(tx.importSourceId())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CSV_DUPLICATE_KEY_FIELD_MISMATCH,
                                "Target ledger already contains import_source_id: " + tx.importSourceId());
                    }
                    UUID newId = UUID.randomUUID();
                    txIdMap.put(tx.id(), newId);
                    UUID newCatId = tx.categoryId() == null ? null : catIdMap.get(tx.categoryId());
                    UUID newOrigId = tx.originalTransactionId() == null ? null : txIdMap.get(tx.originalTransactionId());
                    prepared.add(new PreparedMigration(tx, newId, newCatId, newOrigId, nextSrcSeq++, nextTgtSeq++));
                }

                Timestamp tsNow = Timestamp.from(now);
                jdbcTemplate.batchUpdate("""
                        UPDATE transactions SET deleted_at = ?, updated_at = ?, last_seq = ?
                        WHERE id = ?
                        """, prepared, 500, (ps, item) -> {
                    ps.setTimestamp(1, tsNow);
                    ps.setTimestamp(2, tsNow);
                    ps.setLong(3, item.srcSeq());
                    ps.setObject(4, item.src().id());
                });

                jdbcTemplate.batchUpdate("""
                        INSERT INTO transactions (
                            id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                            account_id, to_account_id, category_id, original_transaction_id,
                            recurring_task_id, planned_occurrence, saving_plan_id,
                            note, source, import_source_id, biz_date, biz_time,
                            created_by, created_at, updated_at, deleted_at, last_seq
                        ) VALUES (
                            ?, 'ledger', ?, ?, FALSE, ?, ?,
                            ?, NULL, ?, ?,
                            ?, ?, ?,
                            ?, ?, ?, ?, ?,
                            ?, ?, ?, NULL, ?
                        )
                        """, prepared, 500, (ps, item) -> {
                    MigrateTxRow tx = item.src();
                    ps.setObject(1, item.newId());
                    ps.setObject(2, tx.ownerUserId());
                    ps.setObject(3, targetLedgerId);
                    ps.setString(4, tx.type());
                    ps.setLong(5, tx.amountCent());
                    ps.setObject(6, tx.accountId());
                    ps.setObject(7, item.newCatId());
                    ps.setObject(8, item.newOrigId());
                    ps.setObject(9, tx.recurringTaskId());
                    ps.setDate(10, tx.plannedOccurrence() == null ? null : Date.valueOf(tx.plannedOccurrence()));
                    ps.setObject(11, tx.savingPlanId());
                    ps.setString(12, tx.note());
                    ps.setString(13, tx.source());
                    ps.setString(14, tx.importSourceId());
                    ps.setDate(15, Date.valueOf(tx.bizDate()));
                    ps.setString(16, tx.bizTime());
                    ps.setObject(17, tx.createdBy());
                    ps.setTimestamp(18, Timestamp.from(tx.createdAt()));
                    ps.setTimestamp(19, tsNow);
                    ps.setLong(20, item.tgtSeq());
                });

                for (PreparedMigration item : prepared) {
                    if (item.src().recurringTaskId() != null) {
                        updatedOccurrenceLogs += db.sql("""
                                UPDATE recurring_occurrence_log
                                SET current_transaction_id = :newId
                                WHERE current_transaction_id = :oldId
                                """).param("newId", item.newId()).param("oldId", item.src().id()).update();
                    }
                }
            }

            // 3. Repoint ONLY operator's personal transfers linked to source ledger -> target ledger
            List<UUID> opTransfers = db.sql("""
                    SELECT id FROM transactions
                    WHERE scope = 'user' AND type = 'transfer'
                      AND owner_user_id = :uid AND ledger_id = :src AND deleted_at IS NULL
                    ORDER BY id ASC
                    """).param("uid", actor).param("src", sourceLedgerId).query(UUID.class).list();
            if (!opTransfers.isEmpty()) {
                long uSeqStart = locked.reserveUserSeqBlock(actor, opTransfers.size(), now);
                AtomicLong nextUSeq = new AtomicLong(uSeqStart);
                Timestamp tsNow = Timestamp.from(now);
                jdbcTemplate.batchUpdate("""
                        UPDATE transactions
                        SET ledger_id = ?, detached_ledger_name = NULL, detached_at = NULL, updated_at = ?, last_seq = ?
                        WHERE id = ?
                        """, opTransfers, 500, (ps, txId) -> {
                    ps.setObject(1, targetLedgerId);
                    ps.setTimestamp(2, tsNow);
                    ps.setLong(3, nextUSeq.getAndIncrement());
                    ps.setObject(4, txId);
                });
            }

            // 4. Pause ALL active recurring tasks targeting source ledger across all members (§7.4)
            record TaskOwner(UUID id, UUID userId) {}
            List<TaskOwner> tasksToPause = db.sql("""
                    SELECT id, user_id FROM recurring_tasks
                    WHERE ledger_id = :src AND deleted_at IS NULL AND enabled = TRUE
                    ORDER BY id ASC
                    """).param("src", sourceLedgerId).query((rs, r) -> new TaskOwner(
                    rs.getObject("id", UUID.class), rs.getObject("user_id", UUID.class))).list();
            for (TaskOwner t : tasksToPause) {
                if (!locked.hasLockedUser(t.userId())) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Recurring task owner added during migrate");
                }
                long uSeq = locked.incrementUserSeq(t.userId(), now);
                db.sql("""
                        UPDATE recurring_tasks
                        SET enabled = FALSE, paused_reason = 'ledger_migrated', next_run_at = NULL,
                            updated_at = :now, last_seq = :seq
                        WHERE id = :id
                        """).param("now", Timestamp.from(now)).param("seq", uSeq).param("id", t.id()).update();
            }

            // 4b. Auto-merge active bound personal accounts ONLY when target ledger is also solo (1 active member)
            // so migrating from a private solo ledger into a shared ledger never silently exposes personal accounts.
            int targetActiveMembers = db.sql("""
                    SELECT COUNT(*) FROM ledger_members
                    WHERE ledger_id = :tgt AND status = 'active'
                    """).param("tgt", targetLedgerId).query(Integer.class).single();
            if (targetActiveMembers <= 1) {
                db.sql("""
                        INSERT INTO ledger_accounts (ledger_id, account_id, bound_by_user_id, created_at)
                        SELECT :tgt, la.account_id, la.bound_by_user_id, :now
                        FROM ledger_accounts la
                        JOIN accounts a ON a.id = la.account_id
                        WHERE la.ledger_id = :src
                          AND a.user_id = :actor
                          AND a.deleted_at IS NULL
                          AND a.archived_at IS NULL
                        ON CONFLICT (ledger_id, account_id) DO NOTHING
                        """)
                        .param("tgt", targetLedgerId)
                        .param("src", sourceLedgerId)
                        .param("actor", actor)
                        .param("now", Timestamp.from(now))
                        .update();
            }

            // 5. Increment versions & source content_epoch
            long srcNewVer = srcMember.ledgerVersion() + 1;
            long srcNewContentEpoch = srcMember.contentEpoch() + 1;
            long tgtNewVer = tgtMember.ledgerVersion() + 1;

            db.sql("UPDATE ledgers SET ledger_version = :ver, content_epoch = :ce, updated_at = :now WHERE id = :lid")
                    .param("ver", srcNewVer).param("ce", srcNewContentEpoch)
                    .param("now", Timestamp.from(now)).param("lid", sourceLedgerId).update();
            db.sql("UPDATE ledgers SET ledger_version = :ver, updated_at = :now WHERE id = :lid")
                    .param("ver", tgtNewVer).param("now", Timestamp.from(now)).param("lid", targetLedgerId).update();

            var response = new MigrateLedgerCommandResponse(
                    req.commandId(),
                    false,
                    sourceLedgerId,
                    targetLedgerId,
                    Uint64Strings.format(srcNewVer),
                    Uint64Strings.format(srcNewContentEpoch),
                    Uint64Strings.format(tgtNewVer),
                    srcTxns.size(),
                    createdCatCount,
                    opTransfers.size(),
                    tasksToPause.size(),
                    updatedOccurrenceLogs,
                    "0"
            );
            commands.save(actor, req.commandId(), hash, response, now);
            return response;
        });
    }

    private record CatRow(UUID id, String kind, UUID parentId, String name, String icon, int sort, Instant archivedAt) {}
    private record CategoryPathKey(String kind, String parentName, String name) {}
    private record CategoryMappingPlan(int toCreateCount, int toUnarchiveCount) {}
    private record MigrateTxRow(
            UUID id, UUID ownerUserId, String type, long amountCent, UUID accountId, UUID categoryId,
            UUID originalTransactionId, UUID recurringTaskId, LocalDate plannedOccurrence, UUID savingPlanId,
            String note, String source, String importSourceId, LocalDate bizDate, String bizTime,
            UUID createdBy, Instant createdAt
    ) {}

    private List<CatRow> loadLedgerCategories(UUID ledgerId) {
        return db.sql("""
                SELECT id, kind, parent_id, name, icon, sort, archived_at
                FROM categories
                WHERE ledger_id = :lid AND deleted_at IS NULL
                ORDER BY (parent_id IS NOT NULL) ASC, sort ASC, id ASC
                """).param("lid", ledgerId).query((rs, row) -> new CatRow(
                rs.getObject("id", UUID.class),
                rs.getString("kind"),
                rs.getObject("parent_id", UUID.class),
                rs.getString("name"),
                rs.getString("icon"),
                rs.getInt("sort"),
                rs.getTimestamp("archived_at") == null ? null : rs.getTimestamp("archived_at").toInstant()
        )).list();
    }

    private CategoryMappingPlan computeCategoryMappingPlan(UUID sourceLedgerId, UUID targetLedgerId) {
        Set<UUID> usedCatIds = new HashSet<>(db.sql("""
                SELECT DISTINCT category_id FROM transactions
                WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL AND category_id IS NOT NULL
                """).param("lid", sourceLedgerId).query(UUID.class).list());
        if (usedCatIds.isEmpty()) return new CategoryMappingPlan(0, 0);

        List<CatRow> srcCats = loadLedgerCategories(sourceLedgerId);
        Map<UUID, CatRow> srcById = new HashMap<>();
        for (CatRow c : srcCats) srcById.put(c.id(), c);
        // Include parent of any used child
        Set<UUID> neededIds = new LinkedHashSet<>(usedCatIds);
        for (UUID id : new ArrayList<>(usedCatIds)) {
            CatRow c = srcById.get(id);
            if (c != null && c.parentId() != null) neededIds.add(c.parentId());
        }

        List<CatRow> tgtCats = loadLedgerCategories(targetLedgerId);
        Map<UUID, CatRow> tgtById = new HashMap<>();
        for (CatRow c : tgtCats) tgtById.put(c.id(), c);
        Map<CategoryPathKey, CatRow> tgtByKey = new HashMap<>();
        for (CatRow c : tgtCats) {
            String pName = c.parentId() == null ? null : (tgtById.get(c.parentId()) == null ? null : tgtById.get(c.parentId()).name());
            tgtByKey.put(new CategoryPathKey(c.kind(), pName, c.name()), c);
        }

        int createCount = 0;
        int unarchiveCount = 0;
        for (UUID id : neededIds) {
            CatRow c = srcById.get(id);
            if (c == null) continue;
            String pName = c.parentId() == null ? null : (srcById.get(c.parentId()) == null ? null : srcById.get(c.parentId()).name());
            CatRow match = tgtByKey.get(new CategoryPathKey(c.kind(), pName, c.name()));
            if (match == null) {
                createCount++;
            } else if (match.archivedAt() != null) {
                unarchiveCount++;
            }
        }
        return new CategoryMappingPlan(createCount, unarchiveCount);
    }

    private int mapAndEnsureCategories(
            UUID sourceLedgerId,
            UUID targetLedgerId,
            boolean unarchiveMatching,
            WriteTransactionLockOrderer.LockedResources locked,
            Instant now,
            Map<UUID, UUID> outMap
    ) {
        Set<UUID> usedCatIds = new HashSet<>(db.sql("""
                SELECT DISTINCT category_id FROM transactions
                WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL AND category_id IS NOT NULL
                """).param("lid", sourceLedgerId).query(UUID.class).list());
        if (usedCatIds.isEmpty()) return 0;

        List<CatRow> srcCats = loadLedgerCategories(sourceLedgerId);
        Map<UUID, CatRow> srcById = new HashMap<>();
        for (CatRow c : srcCats) srcById.put(c.id(), c);

        Set<UUID> neededIds = new LinkedHashSet<>();
        for (UUID id : usedCatIds) {
            CatRow c = srcById.get(id);
            if (c != null && c.parentId() != null) neededIds.add(c.parentId());
        }
        neededIds.addAll(usedCatIds);

        List<CatRow> tgtCats = loadLedgerCategories(targetLedgerId);
        Map<UUID, CatRow> tgtById = new HashMap<>();
        for (CatRow c : tgtCats) tgtById.put(c.id(), c);
        Map<CategoryPathKey, CatRow> tgtByKey = new HashMap<>();
        for (CatRow c : tgtCats) {
            String pName = c.parentId() == null ? null : (tgtById.get(c.parentId()) == null ? null : tgtById.get(c.parentId()).name());
            tgtByKey.put(new CategoryPathKey(c.kind(), pName, c.name()), c);
        }

        int created = 0;
        // Process roots first, then children
        List<CatRow> ordered = neededIds.stream()
                .map(srcById::get)
                .filter(Objects::nonNull)
                .sorted(Comparator.comparing(c -> c.parentId() != null))
                .toList();

        for (CatRow c : ordered) {
            String pName = c.parentId() == null ? null : (srcById.get(c.parentId()) == null ? null : srcById.get(c.parentId()).name());
            CategoryPathKey key = new CategoryPathKey(c.kind(), pName, c.name());
            CatRow match = tgtByKey.get(key);
            if (match != null) {
                if (match.archivedAt() != null) {
                    if (!unarchiveMatching) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CATEGORY_ARCHIVED,
                                "Matching target category is archived: " + c.name());
                    }
                    long seq = locked.incrementLedgerSeq(targetLedgerId, now);
                    db.sql("UPDATE categories SET archived_at = NULL, updated_at = :now, last_seq = :seq WHERE id = :id")
                            .param("now", Timestamp.from(now)).param("seq", seq).param("id", match.id()).update();
                }
                outMap.put(c.id(), match.id());
            } else {
                UUID newCatId = UUID.randomUUID();
                UUID newParentId = c.parentId() == null ? null : outMap.get(c.parentId());
                long seq = locked.incrementLedgerSeq(targetLedgerId, now);
                db.sql("""
                        INSERT INTO categories (
                            id, ledger_id, kind, parent_id, name, icon, sort,
                            archived_at, created_at, updated_at, deleted_at, last_seq
                        ) VALUES (
                            :id, :lid, :kind, :pid, :name, :icon, :sort,
                            NULL, :now, :now, NULL, :seq
                        )
                        """)
                        .param("id", newCatId)
                        .param("lid", targetLedgerId)
                        .param("kind", c.kind())
                        .param("pid", newParentId)
                        .param("name", c.name())
                        .param("icon", c.icon())
                        .param("sort", c.sort())
                        .param("now", Timestamp.from(now))
                        .param("seq", seq)
                        .update();
                CatRow createdRow = new CatRow(newCatId, c.kind(), newParentId, c.name(), c.icon(), c.sort(), null);
                tgtById.put(newCatId, createdRow);
                tgtByKey.put(key, createdRow);
                outMap.put(c.id(), newCatId);
                created++;
            }
        }
        return created;
    }

    private TransactionRepository.LedgerMembershipSnapshot requireOwner(UUID actor, UUID ledgerId) {
        var member = transactions.findActiveLedgerMembership(ledgerId, actor)
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Insufficient permissions"));
        if (!"owner".equals(member.role())) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Owner role required");
        }
        return member;
    }

    private boolean hasOtherMembersActiveTransactions(UUID ledgerId, UUID actor) {
        return Boolean.TRUE.equals(db.sql("""
                SELECT EXISTS (
                    SELECT 1 FROM transactions t
                    LEFT JOIN accounts a_from ON a_from.id = t.account_id
                    LEFT JOIN accounts a_to ON a_to.id = t.to_account_id
                    WHERE t.scope = 'ledger' AND t.ledger_id = :lid AND t.deleted_at IS NULL
                      AND (
                          t.created_by <> :actor
                          OR t.author_detached = TRUE
                          OR (a_from.user_id IS NOT NULL AND a_from.user_id <> :actor)
                          OR (a_to.user_id IS NOT NULL AND a_to.user_id <> :actor)
                      )
                )
                """).param("lid", ledgerId).param("actor", actor).query(Boolean.class).single());
    }

    private int countActiveLedgerTransactions(UUID ledgerId) {
        return db.sql("SELECT COUNT(*) FROM transactions WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL")
                .param("lid", ledgerId).query(Integer.class).single();
    }

    private int countOperatorLinkedTransfers(UUID ledgerId, UUID actor) {
        return db.sql("""
                SELECT COUNT(*) FROM transactions
                WHERE scope = 'user' AND type = 'transfer'
                  AND owner_user_id = :uid AND ledger_id = :lid AND deleted_at IS NULL
                """).param("uid", actor).param("lid", ledgerId).query(Integer.class).single();
    }

    private int countAffectedAccountsInLedger(UUID ledgerId) {
        return findAffectedAccountIds(ledgerId).size();
    }

    private List<UUID> findAffectedAccountIds(UUID ledgerId) {
        return db.sql("""
                SELECT DISTINCT aid FROM (
                    SELECT account_id AS aid FROM transactions
                    WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL AND account_id IS NOT NULL
                    UNION
                    SELECT to_account_id AS aid FROM transactions
                    WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL AND to_account_id IS NOT NULL
                ) affected
                ORDER BY aid ASC
                """).param("lid", ledgerId).query(UUID.class).list();
    }

    private String findLedgerName(UUID ledgerId) {
        return db.sql("SELECT name FROM ledgers WHERE id = :lid")
                .param("lid", ledgerId).query(String.class).optional().orElse("账本");
    }

    private void check(String supplied, long expected, ErrorCode error) {
        if (!Long.toString(expected).equals(supplied)) {
            throw new ApiException(HttpStatus.CONFLICT, error, "Version mismatch");
        }
    }
}
