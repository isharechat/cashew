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
public class UserRepository {

    private final JdbcClient jdbcClient;

    public UserRepository(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public long countAll() {
        return jdbcClient.sql("SELECT COUNT(*) FROM users")
                .query(Long.class)
                .single();
    }

    public Optional<UserRecord> findByNormalizedEmail(String normalizedEmail) {
        return jdbcClient.sql("""
                        SELECT id, email, password_hash, nickname, is_admin, created_at, updated_at
                        FROM users
                        WHERE lower(email) = :email
                        """)
                .param("email", normalizedEmail)
                .query(UserRepository::mapRow)
                .optional();
    }

    public Optional<UserRecord> findById(UUID id) {
        return jdbcClient.sql("""
                        SELECT id, email, password_hash, nickname, is_admin, created_at, updated_at
                        FROM users
                        WHERE id = :id
                        """)
                .param("id", id)
                .query(UserRepository::mapRow)
                .optional();
    }

    public UserRecord insertUserWithSeqCounter(
            UUID id,
            String normalizedEmail,
            String passwordHash,
            String trimmedNickname,
            boolean admin,
            Instant now
    ) {
        OffsetDateTime ts = OffsetDateTime.ofInstant(now, ZoneOffset.UTC);
        jdbcClient.sql("""
                        INSERT INTO users (id, email, password_hash, nickname, is_admin, created_at, updated_at)
                        VALUES (:id, :email, :passwordHash, :nickname, :isAdmin, :createdAt, :updatedAt)
                        """)
                .param("id", id)
                .param("email", normalizedEmail)
                .param("passwordHash", passwordHash)
                .param("nickname", trimmedNickname)
                .param("isAdmin", admin)
                .param("createdAt", ts)
                .param("updatedAt", ts)
                .update();

        jdbcClient.sql("""
                        INSERT INTO user_seq_counters (user_id, current_seq, updated_at)
                        VALUES (:userId, 0, :updatedAt)
                        """)
                .param("userId", id)
                .param("updatedAt", ts)
                .update();

        return new UserRecord(id, normalizedEmail, passwordHash, trimmedNickname, admin, now, now);
    }

    public void updatePasswordHash(UUID userId, String newPasswordHash, Instant now) {
        OffsetDateTime ts = OffsetDateTime.ofInstant(now, ZoneOffset.UTC);
        jdbcClient.sql("""
                        UPDATE users
                        SET password_hash = :passwordHash, updated_at = :updatedAt
                        WHERE id = :userId
                        """)
                .param("passwordHash", newPasswordHash)
                .param("updatedAt", ts)
                .param("userId", userId)
                .update();
    }

    private static UserRecord mapRow(ResultSet rs, int rowNum) throws SQLException {
        return new UserRecord(
                rs.getObject("id", UUID.class),
                rs.getString("email"),
                rs.getString("password_hash"),
                rs.getString("nickname"),
                rs.getBoolean("is_admin"),
                rs.getObject("created_at", OffsetDateTime.class).toInstant(),
                rs.getObject("updated_at", OffsetDateTime.class).toInstant()
        );
    }
}
