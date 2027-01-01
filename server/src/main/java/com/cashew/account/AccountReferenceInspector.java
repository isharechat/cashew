package com.cashew.account;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import java.time.LocalDate;
import java.util.Optional;
import java.util.UUID;

/**
 * Inspects real PostgreSQL referencing tables (transactions, account_adjustments, saving_plans, recurring_tasks)
 * to enforce soft-delete protection and opening_effective_date earliest-date invariants (§5.3).
 *
 * Gracefully checks table existence via to_regclass so Ticket 04 operates cleanly before downstream
 * migrations add those tables, and automatically enforces them once present.
 */
@Component
public class AccountReferenceInspector {

    private final JdbcClient jdbcClient;

    public AccountReferenceInspector(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public boolean isAccountReferenced(UUID accountId) {
        if (tableExists("transactions")) {
            Boolean referenced = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM transactions
                        WHERE account_id = :accountId OR to_account_id = :accountId
                    )
                    """).param("accountId", accountId).query(Boolean.class).single();
            if (Boolean.TRUE.equals(referenced)) {
                return true;
            }
        }
        if (tableExists("account_adjustments")) {
            Boolean referenced = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM account_adjustments
                        WHERE account_id = :accountId
                    )
                    """).param("accountId", accountId).query(Boolean.class).single();
            if (Boolean.TRUE.equals(referenced)) {
                return true;
            }
        }
        if (tableExists("saving_plans")) {
            Boolean referenced = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM saving_plans
                        WHERE account_id = :accountId
                    )
                    """).param("accountId", accountId).query(Boolean.class).single();
            if (Boolean.TRUE.equals(referenced)) {
                return true;
            }
        }
        if (tableExists("recurring_tasks")) {
            Boolean referenced = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM recurring_tasks
                        WHERE (txn_template ->> 'account_id') = :accountIdStr
                           OR (txn_template ->> 'to_account_id') = :accountIdStr
                    )
                    """).param("accountIdStr", accountId.toString()).query(Boolean.class).single();
            if (Boolean.TRUE.equals(referenced)) {
                return true;
            }
        }
        if (tableExists("account_valuations")) {
            Boolean referenced = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM account_valuations
                        WHERE account_id = :accountId
                    )
                    """).param("accountId", accountId).query(Boolean.class).single();
            if (Boolean.TRUE.equals(referenced)) {
                return true;
            }
        }
        return false;
    }

    /**
     * True when the account already carries bookkeeping records (active transactions or adjustments).
     * Soft-deleted rows are ignored, so an account whose only records were deleted can still be re-initialized.
     */
    public boolean hasActiveBookkeepingRecords(UUID accountId) {
        if (tableExists("transactions")) {
            Boolean found = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM transactions
                        WHERE deleted_at IS NULL
                          AND (account_id = :accountId OR to_account_id = :accountId)
                    )
                    """).param("accountId", accountId).query(Boolean.class).single();
            if (Boolean.TRUE.equals(found)) {
                return true;
            }
        }
        if (tableExists("account_adjustments")) {
            Boolean found = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM account_adjustments
                        WHERE deleted_at IS NULL
                          AND account_id = :accountId
                    )
                    """).param("accountId", accountId).query(Boolean.class).single();
            if (Boolean.TRUE.equals(found)) {
                return true;
            }
        }
        return false;
    }

    public Optional<LocalDate> findEarliestActiveEffectiveDate(UUID accountId) {
        LocalDate earliest = null;
        if (tableExists("transactions")) {
            LocalDate minTxDate = jdbcClient.sql("""
                    SELECT MIN(biz_date) FROM transactions
                    WHERE deleted_at IS NULL
                      AND (account_id = :accountId OR to_account_id = :accountId)
                    """).param("accountId", accountId).query(LocalDate.class).optional().orElse(null);
            if (minTxDate != null) {
                earliest = minTxDate;
            }
        }
        if (tableExists("account_adjustments")) {
            LocalDate minAdjDate = jdbcClient.sql("""
                    SELECT MIN(effective_date) FROM account_adjustments
                    WHERE deleted_at IS NULL
                      AND account_id = :accountId
                    """).param("accountId", accountId).query(LocalDate.class).optional().orElse(null);
            if (minAdjDate != null && (earliest == null || minAdjDate.isBefore(earliest))) {
                earliest = minAdjDate;
            }
        }
        if (tableExists("account_valuations")) {
            LocalDate minValDate = jdbcClient.sql("""
                    SELECT MIN(effective_date) FROM account_valuations
                    WHERE deleted_at IS NULL
                      AND account_id = :accountId
                    """).param("accountId", accountId).query(LocalDate.class).optional().orElse(null);
            if (minValDate != null && (earliest == null || minValDate.isBefore(earliest))) {
                earliest = minValDate;
            }
        }
        return Optional.ofNullable(earliest);
    }

    private boolean tableExists(String tableName) {
        String regclass = jdbcClient.sql("SELECT to_regclass(:name)::text")
                .param("name", tableName)
                .query(String.class)
                .optional()
                .orElse(null);
        return regclass != null;
    }
}
