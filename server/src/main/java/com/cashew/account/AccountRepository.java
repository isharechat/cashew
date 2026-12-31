package com.cashew.account;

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
public class AccountRepository {

    private static final String BASE_COLUMNS = """
            id, user_id, account_group, sub_type, icon_key, name, note,
            include_in_net_worth, opening_balance_cent, opening_effective_date,
            account_balance_version, sort,
            credit_limit_cent, statement_day, due_day_rule_type, due_day_rule_value,
            statement_day_inclusion, debt_baseline_state, baseline_statement_date, opening_billed_debt_cent,
            archived_at, created_at, updated_at, deleted_at, last_seq
            """;

    private static final RowMapper<AccountRecord> ROW_MAPPER = (rs, rowNum) -> mapRow(rs);

    private final JdbcClient jdbcClient;

    public AccountRepository(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public void applyLockTimeout() {
        jdbcClient.sql("SET LOCAL lock_timeout = '5s'").update();
    }

    public long lockAndIncrementUserSeq(UUID userId, Instant now) {
        jdbcClient.sql("""
                INSERT INTO user_seq_counters (user_id, current_seq, updated_at)
                VALUES (:userId, 0, :now)
                ON CONFLICT (user_id) DO NOTHING
                """).param("userId", userId).param("now", Timestamp.from(now)).update();

        long current = jdbcClient.sql("""
                SELECT current_seq FROM user_seq_counters
                WHERE user_id = :userId
                FOR UPDATE
                """).param("userId", userId).query(Long.class).single();

        long next = current + 1;
        jdbcClient.sql("""
                UPDATE user_seq_counters
                SET current_seq = :next, updated_at = :now
                WHERE user_id = :userId
                """).param("next", next).param("now", Timestamp.from(now)).param("userId", userId).update();
        return next;
    }

    public List<AccountRecord> findActiveByUserId(UUID userId) {
        return jdbcClient.sql("SELECT " + BASE_COLUMNS + """
                FROM accounts
                WHERE user_id = :userId AND deleted_at IS NULL
                ORDER BY sort ASC, created_at ASC, id ASC
                """)
                .param("userId", userId)
                .query(ROW_MAPPER)
                .list();
    }

    public List<AccountRecord> findAllByUserId(UUID userId) {
        return jdbcClient.sql("SELECT " + BASE_COLUMNS + """
                FROM accounts
                WHERE user_id = :userId
                ORDER BY sort ASC, created_at ASC, id ASC
                """)
                .param("userId", userId)
                .query(ROW_MAPPER)
                .list();
    }

    public Optional<AccountRecord> findById(UUID accountId) {
        return jdbcClient.sql("SELECT " + BASE_COLUMNS + """
                FROM accounts
                WHERE id = :id
                """)
                .param("id", accountId)
                .query(ROW_MAPPER)
                .optional();
    }

    public Optional<AccountRecord> findByIdForUpdate(UUID accountId) {
        return jdbcClient.sql("SELECT " + BASE_COLUMNS + """
                FROM accounts
                WHERE id = :id
                FOR UPDATE
                """)
                .param("id", accountId)
                .query(ROW_MAPPER)
                .optional();
    }

    public boolean existsActiveName(UUID userId, String trimmedName, UUID excludeAccountId) {
        if (excludeAccountId == null) {
            Boolean exists = jdbcClient.sql("""
                    SELECT EXISTS (
                        SELECT 1 FROM accounts
                        WHERE user_id = :userId AND name = :name AND deleted_at IS NULL
                    )
                    """).param("userId", userId).param("name", trimmedName).query(Boolean.class).single();
            return Boolean.TRUE.equals(exists);
        }
        Boolean exists = jdbcClient.sql("""
                SELECT EXISTS (
                    SELECT 1 FROM accounts
                    WHERE user_id = :userId AND name = :name AND deleted_at IS NULL AND id <> :excludeId
                )
                """).param("userId", userId).param("name", trimmedName).param("excludeId", excludeAccountId)
                .query(Boolean.class).single();
        return Boolean.TRUE.equals(exists);
    }

    public void insert(AccountRecord record) {
        jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name, note,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort,
                    credit_limit_cent, statement_day, due_day_rule_type, due_day_rule_value,
                    statement_day_inclusion, debt_baseline_state, baseline_statement_date, opening_billed_debt_cent,
                    archived_at, created_at, updated_at, deleted_at, last_seq
                ) VALUES (
                    :id, :userId, :accountGroup, :subType, :iconKey, :name, :note,
                    :includeInNetWorth, :openingBalanceCent, :openingEffectiveDate,
                    :accountBalanceVersion, :sort,
                    :creditLimitCent, :statementDay, :dueDayRuleType, :dueDayRuleValue,
                    :statementDayInclusion, :debtBaselineState, :baselineStatementDate, :openingBilledDebtCent,
                    :archivedAt, :createdAt, :updatedAt, :deletedAt, :lastSeq
                )
                """)
                .param("id", record.id())
                .param("userId", record.userId())
                .param("accountGroup", record.accountGroup())
                .param("subType", record.subType())
                .param("iconKey", record.iconKey())
                .param("name", record.name())
                .param("note", record.note())
                .param("includeInNetWorth", record.includeInNetWorth())
                .param("openingBalanceCent", record.openingBalanceCent())
                .param("openingEffectiveDate", toSqlDate(record.openingEffectiveDate()))
                .param("accountBalanceVersion", record.accountBalanceVersion())
                .param("sort", record.sort())
                .param("creditLimitCent", record.creditLimitCent())
                .param("statementDay", record.statementDay())
                .param("dueDayRuleType", record.dueDayRuleType())
                .param("dueDayRuleValue", record.dueDayRuleValue())
                .param("statementDayInclusion", record.statementDayInclusion())
                .param("debtBaselineState", record.debtBaselineState())
                .param("baselineStatementDate", toSqlDate(record.baselineStatementDate()))
                .param("openingBilledDebtCent", record.openingBilledDebtCent())
                .param("archivedAt", toTimestamp(record.archivedAt()))
                .param("createdAt", Timestamp.from(record.createdAt()))
                .param("updatedAt", Timestamp.from(record.updatedAt()))
                .param("deletedAt", toTimestamp(record.deletedAt()))
                .param("lastSeq", record.lastSeq())
                .update();
    }

    public void update(AccountRecord record) {
        jdbcClient.sql("""
                UPDATE accounts SET
                    icon_key = :iconKey,
                    name = :name,
                    note = :note,
                    include_in_net_worth = :includeInNetWorth,
                    opening_balance_cent = :openingBalanceCent,
                    opening_effective_date = :openingEffectiveDate,
                    account_balance_version = :accountBalanceVersion,
                    sort = :sort,
                    credit_limit_cent = :creditLimitCent,
                    statement_day = :statementDay,
                    due_day_rule_type = :dueDayRuleType,
                    due_day_rule_value = :dueDayRuleValue,
                    statement_day_inclusion = :statementDayInclusion,
                    debt_baseline_state = :debtBaselineState,
                    baseline_statement_date = :baselineStatementDate,
                    opening_billed_debt_cent = :openingBilledDebtCent,
                    archived_at = :archivedAt,
                    updated_at = :updatedAt,
                    deleted_at = :deletedAt,
                    last_seq = :lastSeq
                WHERE id = :id
                """)
                .param("id", record.id())
                .param("iconKey", record.iconKey())
                .param("name", record.name())
                .param("note", record.note())
                .param("includeInNetWorth", record.includeInNetWorth())
                .param("openingBalanceCent", record.openingBalanceCent())
                .param("openingEffectiveDate", toSqlDate(record.openingEffectiveDate()))
                .param("accountBalanceVersion", record.accountBalanceVersion())
                .param("sort", record.sort())
                .param("creditLimitCent", record.creditLimitCent())
                .param("statementDay", record.statementDay())
                .param("dueDayRuleType", record.dueDayRuleType())
                .param("dueDayRuleValue", record.dueDayRuleValue())
                .param("statementDayInclusion", record.statementDayInclusion())
                .param("debtBaselineState", record.debtBaselineState())
                .param("baselineStatementDate", toSqlDate(record.baselineStatementDate()))
                .param("openingBilledDebtCent", record.openingBilledDebtCent())
                .param("archivedAt", toTimestamp(record.archivedAt()))
                .param("updatedAt", Timestamp.from(record.updatedAt()))
                .param("deletedAt", toTimestamp(record.deletedAt()))
                .param("lastSeq", record.lastSeq())
                .update();
    }

    private static Date toSqlDate(LocalDate d) {
        return d == null ? null : Date.valueOf(d);
    }

    private static Timestamp toTimestamp(Instant i) {
        return i == null ? null : Timestamp.from(i);
    }

    private static AccountRecord mapRow(ResultSet rs) throws SQLException {
        Date openingDate = rs.getDate("opening_effective_date");
        Date baselineDate = rs.getDate("baseline_statement_date");
        Timestamp archivedAt = rs.getTimestamp("archived_at");
        Timestamp createdAt = rs.getTimestamp("created_at");
        Timestamp updatedAt = rs.getTimestamp("updated_at");
        Timestamp deletedAt = rs.getTimestamp("deleted_at");

        long creditLimitRaw = rs.getLong("credit_limit_cent");
        Long creditLimitCent = rs.wasNull() ? null : creditLimitRaw;

        int statementDayRaw = rs.getInt("statement_day");
        Integer statementDay = rs.wasNull() ? null : statementDayRaw;

        int dueRuleValRaw = rs.getInt("due_day_rule_value");
        Integer dueDayRuleValue = rs.wasNull() ? null : dueRuleValRaw;

        long openingBilledRaw = rs.getLong("opening_billed_debt_cent");
        Long openingBilledDebtCent = rs.wasNull() ? null : openingBilledRaw;

        return new AccountRecord(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getString("account_group"),
                rs.getString("sub_type"),
                rs.getString("icon_key"),
                rs.getString("name"),
                rs.getString("note"),
                rs.getBoolean("include_in_net_worth"),
                rs.getLong("opening_balance_cent"),
                openingDate == null ? null : openingDate.toLocalDate(),
                rs.getLong("account_balance_version"),
                rs.getInt("sort"),
                creditLimitCent,
                statementDay,
                rs.getString("due_day_rule_type"),
                dueDayRuleValue,
                rs.getString("statement_day_inclusion"),
                rs.getString("debt_baseline_state"),
                baselineDate == null ? null : baselineDate.toLocalDate(),
                openingBilledDebtCent,
                archivedAt == null ? null : archivedAt.toInstant(),
                createdAt.toInstant(),
                updatedAt.toInstant(),
                deletedAt == null ? null : deletedAt.toInstant(),
                rs.getLong("last_seq")
        );
    }
}
