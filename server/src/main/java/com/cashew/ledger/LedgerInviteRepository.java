package com.cashew.ledger;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public class LedgerInviteRepository {

    private static final RowMapper<LedgerInviteRecord> MAPPER = LedgerInviteRepository::mapRow;

    private final JdbcClient jdbcClient;

    public LedgerInviteRepository(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public List<LedgerInviteRecord> findByLedgerIdOrderByCreatedAtDesc(UUID ledgerId) {
        return jdbcClient.sql("""
                        SELECT id, ledger_id, code, created_by, created_at, expires_at, revoked_at, used_count
                        FROM ledger_invite_codes
                        WHERE ledger_id = :ledgerId
                        ORDER BY created_at DESC, id DESC
                        """)
                .param("ledgerId", ledgerId)
                .query(MAPPER)
                .list();
    }

    public Optional<LedgerInviteRecord> findByIdAndLedgerIdForUpdate(UUID inviteId, UUID ledgerId) {
        return jdbcClient.sql("""
                        SELECT id, ledger_id, code, created_by, created_at, expires_at, revoked_at, used_count
                        FROM ledger_invite_codes
                        WHERE id = :id AND ledger_id = :ledgerId
                        FOR UPDATE
                        """)
                .param("id", inviteId)
                .param("ledgerId", ledgerId)
                .query(MAPPER)
                .optional();
    }

    public Optional<LedgerInviteRecord> findByCode(String code) {
        return jdbcClient.sql("""
                        SELECT id, ledger_id, code, created_by, created_at, expires_at, revoked_at, used_count
                        FROM ledger_invite_codes
                        WHERE code = :code
                        """)
                .param("code", code)
                .query(MAPPER)
                .optional();
    }

    public Optional<LedgerInviteRecord> findByCodeForUpdate(String code) {
        return jdbcClient.sql("""
                        SELECT id, ledger_id, code, created_by, created_at, expires_at, revoked_at, used_count
                        FROM ledger_invite_codes
                        WHERE code = :code
                        FOR UPDATE
                        """)
                .param("code", code)
                .query(MAPPER)
                .optional();
    }

    public LedgerInviteRecord insert(
            UUID id,
            UUID ledgerId,
            String code,
            UUID createdBy,
            Instant createdAt,
            Instant expiresAt
    ) {
        jdbcClient.sql("""
                        INSERT INTO ledger_invite_codes (
                            id, ledger_id, code, created_by, created_at, expires_at, used_count
                        ) VALUES (
                            :id, :ledgerId, :code, :createdBy, :createdAt, :expiresAt, 0
                        )
                        """)
                .param("id", id)
                .param("ledgerId", ledgerId)
                .param("code", code)
                .param("createdBy", createdBy)
                .param("createdAt", Timestamp.from(createdAt))
                .param("expiresAt", expiresAt == null ? null : Timestamp.from(expiresAt))
                .update();
        return new LedgerInviteRecord(id, ledgerId, code, createdBy, createdAt, expiresAt, null, 0);
    }

    public void revoke(UUID inviteId, Instant revokedAt) {
        jdbcClient.sql("""
                        UPDATE ledger_invite_codes
                        SET revoked_at = :revokedAt
                        WHERE id = :id AND revoked_at IS NULL
                        """)
                .param("revokedAt", Timestamp.from(revokedAt))
                .param("id", inviteId)
                .update();
    }

    public void incrementUsedCount(UUID inviteId) {
        jdbcClient.sql("""
                        UPDATE ledger_invite_codes
                        SET used_count = used_count + 1
                        WHERE id = :id
                        """)
                .param("id", inviteId)
                .update();
    }

    private static LedgerInviteRecord mapRow(ResultSet rs, int rowNum) throws SQLException {
        Timestamp createdAt = rs.getTimestamp("created_at");
        Timestamp expiresAt = rs.getTimestamp("expires_at");
        Timestamp revokedAt = rs.getTimestamp("revoked_at");
        return new LedgerInviteRecord(
                rs.getObject("id", UUID.class),
                rs.getObject("ledger_id", UUID.class),
                rs.getString("code"),
                rs.getObject("created_by", UUID.class),
                createdAt.toInstant(),
                expiresAt == null ? null : expiresAt.toInstant(),
                revokedAt == null ? null : revokedAt.toInstant(),
                rs.getInt("used_count")
        );
    }
}
