package com.cashew.auth;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;

@Repository
public class RefreshTokenRepository {

    private final JdbcClient jdbcClient;

    public RefreshTokenRepository(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public void insert(
            UUID id,
            UUID userId,
            String tokenHash,
            long authEpoch,
            Instant expiresAt,
            Instant createdAt
    ) {
        jdbcClient.sql("""
                        INSERT INTO refresh_tokens (id, user_id, token_hash, auth_epoch, expires_at, revoked_at, created_at)
                        VALUES (:id, :userId, :tokenHash, :authEpoch, :expiresAt, NULL, :createdAt)
                        """)
                .param("id", id)
                .param("userId", userId)
                .param("tokenHash", tokenHash)
                .param("authEpoch", authEpoch)
                .param("expiresAt", OffsetDateTime.ofInstant(expiresAt, ZoneOffset.UTC))
                .param("createdAt", OffsetDateTime.ofInstant(createdAt, ZoneOffset.UTC))
                .update();
    }

    public Optional<RefreshTokenRecord> findByTokenHash(String tokenHash) {
        return jdbcClient.sql("""
                        SELECT id, user_id, token_hash, auth_epoch, expires_at, revoked_at, created_at
                        FROM refresh_tokens
                        WHERE token_hash = :tokenHash
                        """)
                .param("tokenHash", tokenHash)
                .query(RefreshTokenRepository::mapRow)
                .optional();
    }

    public Optional<RefreshTokenRecord> findByTokenHashForUpdate(String tokenHash) {
        return jdbcClient.sql("""
                        SELECT id, user_id, token_hash, auth_epoch, expires_at, revoked_at, created_at
                        FROM refresh_tokens
                        WHERE token_hash = :tokenHash
                        FOR UPDATE
                        """)
                .param("tokenHash", tokenHash)
                .query(RefreshTokenRepository::mapRow)
                .optional();
    }

    public int deleteExpiredOrRevokedBefore(Instant cutoff) {
        return jdbcClient.sql("""
                        DELETE FROM refresh_tokens
                        WHERE expires_at < :cutoff
                           OR (revoked_at IS NOT NULL AND revoked_at < :cutoff)
                        """)
                .param("cutoff", OffsetDateTime.ofInstant(cutoff, ZoneOffset.UTC))
                .update();
    }

    public void revokeById(UUID id, Instant revokedAt) {
        jdbcClient.sql("""
                        UPDATE refresh_tokens
                        SET revoked_at = :revokedAt
                        WHERE id = :id AND revoked_at IS NULL
                        """)
                .param("revokedAt", OffsetDateTime.ofInstant(revokedAt, ZoneOffset.UTC))
                .param("id", id)
                .update();
    }

    public int revokeByTokenHashAndUserId(String tokenHash, UUID userId, Instant revokedAt) {
        return jdbcClient.sql("""
                        UPDATE refresh_tokens
                        SET revoked_at = :revokedAt
                        WHERE token_hash = :tokenHash AND user_id = :userId AND revoked_at IS NULL
                        """)
                .param("revokedAt", OffsetDateTime.ofInstant(revokedAt, ZoneOffset.UTC))
                .param("tokenHash", tokenHash)
                .param("userId", userId)
                .update();
    }

    public int revokeAllActiveByUserId(UUID userId, Instant revokedAt) {
        return jdbcClient.sql("""
                        UPDATE refresh_tokens
                        SET revoked_at = :revokedAt
                        WHERE user_id = :userId AND revoked_at IS NULL
                        """)
                .param("revokedAt", OffsetDateTime.ofInstant(revokedAt, ZoneOffset.UTC))
                .param("userId", userId)
                .update();
    }

    private static RefreshTokenRecord mapRow(ResultSet rs, int rowNum) throws SQLException {
        OffsetDateTime revoked = rs.getObject("revoked_at", OffsetDateTime.class);
        return new RefreshTokenRecord(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getString("token_hash"),
                rs.getLong("auth_epoch"),
                rs.getObject("expires_at", OffsetDateTime.class).toInstant(),
                revoked != null ? revoked.toInstant() : null,
                rs.getObject("created_at", OffsetDateTime.class).toInstant()
        );
    }
}
