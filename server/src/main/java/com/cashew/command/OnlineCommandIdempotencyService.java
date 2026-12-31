package com.cashew.command;

import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.sync.CanonicalJsonHasher;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;

/**
 * Online command idempotency store keyed strictly by (user_id, command_id) per docs/design.md §6.5.
 *
 * - Same (user_id, command_id) + identical canonical payload_hash -> safe replay of response_summary
 * - Same (user_id, command_id) + different canonical payload_hash -> 409 IDEMPOTENCY_PAYLOAD_MISMATCH
 */
@Service
public class OnlineCommandIdempotencyService {

    private final JdbcClient jdbcClient;
    private final ObjectMapper objectMapper;

    public OnlineCommandIdempotencyService(JdbcClient jdbcClient, ObjectMapper objectMapper) {
        this.jdbcClient = jdbcClient;
        this.objectMapper = objectMapper;
    }

    public String computePayloadHash(Object canonicalPayload) {
        return CanonicalJsonHasher.sha256Hex(objectMapper, canonicalPayload);
    }

    public Optional<StoredCommand> find(UUID userId, UUID commandId) {
        return jdbcClient.sql("""
                        SELECT payload_hash, response_summary::text AS response_summary
                        FROM online_command_idempotency
                        WHERE user_id = :userId AND command_id = :commandId
                        """)
                .param("userId", userId)
                .param("commandId", commandId)
                .query((rs, rowNum) -> new StoredCommand(
                        rs.getString("payload_hash"),
                        rs.getString("response_summary")
                ))
                .optional();
    }

    public <T> Optional<T> findReplayOrThrowMismatch(
            UUID userId,
            UUID commandId,
            String payloadHash,
            Class<T> responseType
    ) {
        Optional<StoredCommand> existing = find(userId, commandId);
        if (existing.isEmpty()) {
            return Optional.empty();
        }
        StoredCommand stored = existing.get();
        if (!stored.payloadHash().equals(payloadHash)) {
            throw new ApiException(
                    HttpStatus.CONFLICT,
                    ErrorCode.IDEMPOTENCY_PAYLOAD_MISMATCH,
                    "command_id was already used with a different payload"
            );
        }
        return Optional.of(objectMapper.readValue(stored.responseSummaryJson(), responseType));
    }

    public void save(UUID userId, UUID commandId, String payloadHash, Object responseSummary, Instant now) {
        String json = objectMapper.writeValueAsString(responseSummary);
        jdbcClient.sql("""
                        INSERT INTO online_command_idempotency (
                            user_id, command_id, payload_hash, response_summary, created_at
                        ) VALUES (
                            :userId, :commandId, :payloadHash, CAST(:responseSummary AS jsonb), :createdAt
                        )
                        """)
                .param("userId", userId)
                .param("commandId", commandId)
                .param("payloadHash", payloadHash)
                .param("responseSummary", json)
                .param("createdAt", Timestamp.from(now))
                .update();
    }

    public record StoredCommand(String payloadHash, String responseSummaryJson) {
    }
}
