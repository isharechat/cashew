package com.cashew.transaction;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import java.sql.Date;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public class TransactionRepository {

    private static final String BASE_COLUMNS = """
            id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
            account_id, to_account_id, category_id, original_transaction_id,
            recurring_task_id, planned_occurrence, saving_plan_id,
            origin_ledger_id, origin_transaction_id,
            detached_ledger_name, detached_category_name, detached_at,
            note, source, import_source_id, biz_date, biz_time,
            created_by, created_at, updated_at, deleted_at, last_seq
            """;

    private static final RowMapper<TransactionRecord> ROW_MAPPER = (rs, rowNum) -> mapRow(rs);

    private final JdbcClient jdbcClient;

    public TransactionRepository(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public void insert(TransactionRecord r) {
        jdbcClient.sql("""
                INSERT INTO transactions (
                    id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, to_account_id, category_id, original_transaction_id,
                    recurring_task_id, planned_occurrence, saving_plan_id,
                    origin_ledger_id, origin_transaction_id,
                    detached_ledger_name, detached_category_name, detached_at,
                    note, source, import_source_id, biz_date, biz_time,
                    created_by, created_at, updated_at, deleted_at, last_seq
                ) VALUES (
                    :id, :scope, :ownerUserId, :ledgerId, :authorDetached, :type, :amountCent,
                    :accountId, :toAccountId, :categoryId, :originalTransactionId,
                    :recurringTaskId, :plannedOccurrence, :savingPlanId,
                    :originLedgerId, :originTransactionId,
                    :detachedLedgerName, :detachedCategoryName, :detachedAt,
                    :note, :source, :importSourceId, :bizDate, :bizTime,
                    :createdBy, :createdAt, :updatedAt, :deletedAt, :lastSeq
                )
                """)
                .param("id", r.id())
                .param("scope", r.scope())
                .param("ownerUserId", r.ownerUserId())
                .param("ledgerId", r.ledgerId())
                .param("authorDetached", r.authorDetached())
                .param("type", r.type())
                .param("amountCent", r.amountCent())
                .param("accountId", r.accountId())
                .param("toAccountId", r.toAccountId())
                .param("categoryId", r.categoryId())
                .param("originalTransactionId", r.originalTransactionId())
                .param("recurringTaskId", r.recurringTaskId())
                .param("plannedOccurrence", toSqlDate(r.plannedOccurrence()))
                .param("savingPlanId", r.savingPlanId())
                .param("originLedgerId", r.originLedgerId())
                .param("originTransactionId", r.originTransactionId())
                .param("detachedLedgerName", r.detachedLedgerName())
                .param("detachedCategoryName", r.detachedCategoryName())
                .param("detachedAt", toTimestamp(r.detachedAt()))
                .param("note", r.note())
                .param("source", r.source())
                .param("importSourceId", r.importSourceId())
                .param("bizDate", Date.valueOf(r.bizDate()))
                .param("bizTime", r.bizTime())
                .param("createdBy", r.createdBy())
                .param("createdAt", Timestamp.from(r.createdAt()))
                .param("updatedAt", Timestamp.from(r.updatedAt()))
                .param("deletedAt", toTimestamp(r.deletedAt()))
                .param("lastSeq", r.lastSeq())
                .update();
    }

    public Optional<TransactionRecord> findById(UUID id) {
        return jdbcClient.sql("SELECT " + BASE_COLUMNS + """
                FROM transactions
                WHERE id = :id
                """)
                .param("id", id)
                .query(ROW_MAPPER)
                .optional();
    }

    public void update(TransactionRecord r) {
        jdbcClient.sql("""
                UPDATE transactions
                SET ledger_id = :ledgerId,
                    amount_cent = :amountCent,
                    account_id = :accountId,
                    to_account_id = :toAccountId,
                    category_id = :categoryId,
                    saving_plan_id = :savingPlanId,
                    detached_ledger_name = :detachedLedgerName,
                    detached_at = :detachedAt,
                    note = :note,
                    biz_date = :bizDate,
                    biz_time = :bizTime,
                    updated_at = :updatedAt,
                    deleted_at = :deletedAt,
                    last_seq = :lastSeq
                WHERE id = :id
                """)
                .param("ledgerId", r.ledgerId())
                .param("amountCent", r.amountCent())
                .param("accountId", r.accountId())
                .param("toAccountId", r.toAccountId())
                .param("categoryId", r.categoryId())
                .param("savingPlanId", r.savingPlanId())
                .param("detachedLedgerName", r.detachedLedgerName())
                .param("detachedAt", toTimestamp(r.detachedAt()))
                .param("note", r.note())
                .param("bizDate", Date.valueOf(r.bizDate()))
                .param("bizTime", r.bizTime())
                .param("updatedAt", Timestamp.from(r.updatedAt()))
                .param("deletedAt", toTimestamp(r.deletedAt()))
                .param("lastSeq", r.lastSeq())
                .param("id", r.id())
                .update();
    }

    public List<TransactionRecord> findActiveByLedgerId(UUID ledgerId) {
        return findActiveByLedgerId(ledgerId, null, null);
    }

    public List<TransactionRecord> findActiveByLedgerId(UUID ledgerId, Integer limit, Integer offset) {
        if (limit != null) {
            int safeOffset = offset == null ? 0 : offset;
            return jdbcClient.sql("SELECT " + BASE_COLUMNS + """
                    FROM transactions
                    WHERE scope = 'ledger'
                      AND ledger_id = :ledgerId
                      AND deleted_at IS NULL
                    ORDER BY biz_date DESC, biz_time DESC NULLS LAST, created_at DESC, id DESC
                    LIMIT :limit OFFSET :offset
                    """)
                    .param("ledgerId", ledgerId)
                    .param("limit", limit)
                    .param("offset", safeOffset)
                    .query(ROW_MAPPER)
                    .list();
        }
        return jdbcClient.sql("SELECT " + BASE_COLUMNS + """
                FROM transactions
                WHERE scope = 'ledger'
                  AND ledger_id = :ledgerId
                  AND deleted_at IS NULL
                ORDER BY biz_date DESC, biz_time DESC NULLS LAST, created_at DESC, id DESC
                """)
                .param("ledgerId", ledgerId)
                .query(ROW_MAPPER)
                .list();
    }

    public Optional<LedgerMembershipSnapshot> findActiveLedgerMembership(UUID ledgerId, UUID userId) {
        return jdbcClient.sql("""
                SELECT
                    l.id AS ledger_id,
                    l.ledger_version AS ledger_version,
                    l.content_epoch AS content_epoch,
                    lm.role AS role,
                    lm.membership_epoch AS membership_epoch
                FROM ledgers l
                JOIN ledger_members lm ON lm.ledger_id = l.id
                WHERE l.id = :ledgerId
                  AND l.deleted_at IS NULL
                  AND lm.user_id = :userId
                  AND lm.status = 'active'
                """)
                .param("ledgerId", ledgerId)
                .param("userId", userId)
                .query((rs, rowNum) -> new LedgerMembershipSnapshot(
                        rs.getObject("ledger_id", UUID.class),
                        rs.getLong("ledger_version"),
                        rs.getLong("content_epoch"),
                        rs.getString("role"),
                        rs.getLong("membership_epoch")
                ))
                .optional();
    }

    public Optional<CategorySnapshot> findCategoryById(UUID categoryId) {
        return jdbcClient.sql("""
                SELECT id, ledger_id, kind, archived_at, deleted_at
                FROM categories
                WHERE id = :id
                """)
                .param("id", categoryId)
                .query((rs, rowNum) -> {
                    Timestamp archived = rs.getTimestamp("archived_at");
                    Timestamp deleted = rs.getTimestamp("deleted_at");
                    return new CategorySnapshot(
                            rs.getObject("id", UUID.class),
                            rs.getObject("ledger_id", UUID.class),
                            rs.getString("kind"),
                            archived == null ? null : archived.toInstant(),
                            deleted == null ? null : deleted.toInstant()
                    );
                })
                .optional();
    }

    public void incrementLedgerVersion(UUID ledgerId, Instant now) {
        jdbcClient.sql("""
                UPDATE ledgers
                SET ledger_version = ledger_version + 1, updated_at = :now
                WHERE id = :ledgerId
                """)
                .param("now", Timestamp.from(now))
                .param("ledgerId", ledgerId)
                .update();
    }

    public long sumActiveRefundsForOriginal(UUID originalTransactionId) {
        Long sum = jdbcClient.sql("""
                SELECT COALESCE(SUM(amount_cent), 0)
                FROM transactions
                WHERE scope = 'ledger'
                  AND type = 'refund'
                  AND original_transaction_id = :origId
                  AND deleted_at IS NULL
                """)
                .param("origId", originalTransactionId)
                .query(Long.class)
                .single();
        return sum == null ? 0L : sum;
    }

    public long sumActiveRefundsForOriginalExcluding(UUID originalTransactionId, UUID excludeRefundId) {
        Long sum = jdbcClient.sql("""
                SELECT COALESCE(SUM(amount_cent), 0)
                FROM transactions
                WHERE scope = 'ledger'
                  AND type = 'refund'
                  AND original_transaction_id = :origId
                  AND id <> :excludeId
                  AND deleted_at IS NULL
                """)
                .param("origId", originalTransactionId)
                .param("excludeId", excludeRefundId)
                .query(Long.class)
                .single();
        return sum == null ? 0L : sum;
    }

    public List<TransactionRecord> findActiveRefundsForOriginal(UUID originalTransactionId) {
        return jdbcClient.sql("""
                SELECT id, scope, owner_user_id, ledger_id, author_detached,
                       type, amount_cent, account_id, to_account_id, category_id,
                       original_transaction_id, recurring_task_id, planned_occurrence,
                       saving_plan_id, origin_ledger_id, origin_transaction_id,
                       detached_ledger_name, detached_category_name, detached_at,
                       note, source, import_source_id, biz_date, biz_time,
                       created_by, created_at, updated_at, deleted_at, last_seq
                FROM transactions
                WHERE scope = 'ledger'
                  AND type = 'refund'
                  AND original_transaction_id = :origId
                  AND deleted_at IS NULL
                ORDER BY created_at ASC, id ASC
                """)
                .param("origId", originalTransactionId)
                .query(ROW_MAPPER)
                .list();
    }

    public long countActiveRefundsForOriginal(UUID originalTransactionId) {
        Long count = jdbcClient.sql("""
                SELECT COUNT(*)
                FROM transactions
                WHERE scope = 'ledger'
                  AND type = 'refund'
                  AND original_transaction_id = :origId
                  AND deleted_at IS NULL
                """)
                .param("origId", originalTransactionId)
                .query(Long.class)
                .single();
        return count == null ? 0L : count;
    }

    public Optional<LocalDate> findEarliestActiveRefundDate(UUID originalTransactionId) {
        return jdbcClient.sql("""
                SELECT MIN(biz_date)
                FROM transactions
                WHERE scope = 'ledger'
                  AND type = 'refund'
                  AND original_transaction_id = :origId
                  AND deleted_at IS NULL
                """)
                .param("origId", originalTransactionId)
                .query((rs, rowNum) -> {
                    Date d = rs.getDate(1);
                    return d == null ? null : d.toLocalDate();
                })
                .optional()
                .flatMap(Optional::ofNullable);
    }

    public record LedgerMembershipSnapshot(
            UUID ledgerId,
            long ledgerVersion,
            long contentEpoch,
            String role,
            long membershipEpoch
    ) {
    }

    public record CategorySnapshot(
            UUID id,
            UUID ledgerId,
            String kind,
            Instant archivedAt,
            Instant deletedAt
    ) {
    }

    private static Date toSqlDate(LocalDate d) {
        return d == null ? null : Date.valueOf(d);
    }

    private static Timestamp toTimestamp(Instant i) {
        return i == null ? null : Timestamp.from(i);
    }

    private static TransactionRecord mapRow(ResultSet rs) throws SQLException {
        Date planned = rs.getDate("planned_occurrence");
        Timestamp detachedAt = rs.getTimestamp("detached_at");
        Timestamp createdAt = rs.getTimestamp("created_at");
        Timestamp updatedAt = rs.getTimestamp("updated_at");
        Timestamp deletedAt = rs.getTimestamp("deleted_at");
        return new TransactionRecord(
                rs.getObject("id", UUID.class),
                rs.getString("scope"),
                rs.getObject("owner_user_id", UUID.class),
                rs.getObject("ledger_id", UUID.class),
                rs.getBoolean("author_detached"),
                rs.getString("type"),
                rs.getLong("amount_cent"),
                rs.getObject("account_id", UUID.class),
                rs.getObject("to_account_id", UUID.class),
                rs.getObject("category_id", UUID.class),
                rs.getObject("original_transaction_id", UUID.class),
                rs.getObject("recurring_task_id", UUID.class),
                planned == null ? null : planned.toLocalDate(),
                rs.getObject("saving_plan_id", UUID.class),
                rs.getObject("origin_ledger_id", UUID.class),
                rs.getObject("origin_transaction_id", UUID.class),
                rs.getString("detached_ledger_name"),
                rs.getString("detached_category_name"),
                detachedAt == null ? null : detachedAt.toInstant(),
                rs.getString("note"),
                rs.getString("source"),
                rs.getString("import_source_id"),
                rs.getDate("biz_date").toLocalDate(),
                rs.getString("biz_time"),
                rs.getObject("created_by", UUID.class),
                createdAt.toInstant(),
                updatedAt.toInstant(),
                deletedAt == null ? null : deletedAt.toInstant(),
                rs.getLong("last_seq")
        );
    }
}
