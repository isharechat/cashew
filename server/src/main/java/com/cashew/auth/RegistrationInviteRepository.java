package com.cashew.auth;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public class RegistrationInviteRepository {

    private final JdbcClient jdbcClient;

    public RegistrationInviteRepository(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public RegistrationInviteRecord insert(
            UUID id,
            String code,
            String note,
            UUID createdBy,
            Instant createdAt,
            Instant expiresAt
    ) {
        jdbcClient.sql("""
                        INSERT INTO registration_invite_codes (
                            id, code, note, created_by, created_at, expires_at, revoked_at, used_count
                        )
                        VALUES (
                            :id, :code, :note, :createdBy, :createdAt, :expiresAt, NULL, 0
                        )
                        """)
                .param("id", id)
                .param("code", code)
                .param("note", note)
                .param("createdBy", createdBy)
                .param("createdAt", OffsetDateTime.ofInstant(createdAt, ZoneOffset.UTC))
                .param("expiresAt", expiresAt != null ? OffsetDateTime.ofInstant(expiresAt, ZoneOffset.UTC) : null)
                .update();

        return new RegistrationInviteRecord(id, code, note, createdBy, createdAt, expiresAt, null, 0);
    }

    public List<RegistrationInviteRecord> findAllOrderByCreatedAtDesc() {
        return jdbcClient.sql("""
                        SELECT id, code, note, created_by, created_at, expires_at, revoked_at, used_count
                        FROM registration_invite_codes
                        ORDER BY created_at DESC, id DESC
                        """)
                .query(RegistrationInviteRepository::mapRow)
                .list();
    }

    public Optional<RegistrationInviteRecord> findByIdForUpdate(UUID id) {
        return jdbcClient.sql("""
                        SELECT id, code, note, created_by, created_at, expires_at, revoked_at, used_count
                        FROM registration_invite_codes
                        WHERE id = :id
                        FOR UPDATE
                        """)
                .param("id", id)
                .query(RegistrationInviteRepository::mapRow)
                .optional();
    }

    public Optional<RegistrationInviteRecord> findByCodeForUpdate(String code) {
        return jdbcClient.sql("""
                        SELECT id, code, note, created_by, created_at, expires_at, revoked_at, used_count
                        FROM registration_invite_codes
                        WHERE code = :code
                        FOR UPDATE
                        """)
                .param("code", code)
                .query(RegistrationInviteRepository::mapRow)
                .optional();
    }

    public void incrementUsedCount(UUID id) {
        jdbcClient.sql("""
                        UPDATE registration_invite_codes
                        SET used_count = used_count + 1
                        WHERE id = :id
                        """)
                .param("id", id)
                .update();
    }

    public void revoke(UUID id, Instant revokedAt) {
        jdbcClient.sql("""
                        UPDATE registration_invite_codes
                        SET revoked_at = :revokedAt
                        WHERE id = :id AND revoked_at IS NULL
                        """)
                .param("revokedAt", OffsetDateTime.ofInstant(revokedAt, ZoneOffset.UTC))
                .param("id", id)
                .update();
    }

    private static RegistrationInviteRecord mapRow(ResultSet rs, int rowNum) throws SQLException {
        OffsetDateTime expiresAt = rs.getObject("expires_at", OffsetDateTime.class);
        OffsetDateTime revokedAt = rs.getObject("revoked_at", OffsetDateTime.class);
        return new RegistrationInviteRecord(
                rs.getObject("id", UUID.class),
                rs.getString("code"),
                rs.getString("note"),
                rs.getObject("created_by", UUID.class),
                rs.getObject("created_at", OffsetDateTime.class).toInstant(),
                expiresAt != null ? expiresAt.toInstant() : null,
                revokedAt != null ? revokedAt.toInstant() : null,
                rs.getInt("used_count")
        );
    }
}
