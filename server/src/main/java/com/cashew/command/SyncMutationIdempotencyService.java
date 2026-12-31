package com.cashew.command;

import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.sync.CanonicalJsonHasher;
import com.cashew.sync.SyncDtos;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

/**
 * Shared mutation_id idempotency helper over sync_user_idempotency and sync_ledger_idempotency
 * so direct REST write endpoints and /api/v1/sync/push share identical idempotency guarantees (§6.5).
 */
@Service
public class SyncMutationIdempotencyService {

    public static final String FIELD_RECEIPT = "receipt";
    public static final String FIELD_REST_RESPONSE = "rest_response";

    private final JdbcClient jdbcClient;
    private final ObjectMapper objectMapper;

    public SyncMutationIdempotencyService(JdbcClient jdbcClient, ObjectMapper objectMapper) {
        this.jdbcClient = jdbcClient;
        this.objectMapper = objectMapper;
    }

    public String computePayloadHash(Object canonicalPayload) {
        return CanonicalJsonHasher.sha256Hex(objectMapper, canonicalPayload);
    }

    public <T> Optional<T> findUserReplay(
            UUID userId,
            long syncEpoch,
            UUID mutationId,
            String payloadHash,
            Class<T> responseType
    ) {
        Optional<StoredRow> existing = jdbcClient.sql("""
                        SELECT payload_hash, receipt_json::text AS receipt_json
                        FROM sync_user_idempotency
                        WHERE user_id = :userId AND sync_epoch = :syncEpoch AND mutation_id = :mutationId
                        """)
                .param("userId", userId)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .query((rs, rowNum) -> new StoredRow(rs.getString("payload_hash"), rs.getString("receipt_json")))
                .optional();
        return unwrapRestResponse(existing, payloadHash, responseType);
    }

    public void saveUserReplay(
            UUID userId,
            long syncEpoch,
            UUID mutationId,
            String payloadHash,
            SyncDtos.SyncPushReceiptItem receipt,
            Object restResponse
    ) {
        String envelopeJson = encodeEnvelope(receipt, restResponse);
        jdbcClient.sql("""
                        INSERT INTO sync_user_idempotency (user_id, sync_epoch, mutation_id, payload_hash, receipt_json)
                        VALUES (:userId, :syncEpoch, :mutationId, :payloadHash, CAST(:receiptJson AS jsonb))
                        """)
                .param("userId", userId)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .param("payloadHash", payloadHash)
                .param("receiptJson", envelopeJson)
                .update();
    }

    public <T> Optional<T> findLedgerReplay(
            UUID userId,
            UUID ledgerId,
            long membershipEpoch,
            long syncEpoch,
            UUID mutationId,
            String payloadHash,
            Class<T> responseType
    ) {
        Optional<StoredRow> existing = jdbcClient.sql("""
                        SELECT payload_hash, receipt_json::text AS receipt_json
                        FROM sync_ledger_idempotency
                        WHERE user_id = :userId AND ledger_id = :ledgerId
                          AND membership_epoch = :membershipEpoch AND sync_epoch = :syncEpoch
                          AND mutation_id = :mutationId
                        """)
                .param("userId", userId)
                .param("ledgerId", ledgerId)
                .param("membershipEpoch", membershipEpoch)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .query((rs, rowNum) -> new StoredRow(rs.getString("payload_hash"), rs.getString("receipt_json")))
                .optional();
        return unwrapRestResponse(existing, payloadHash, responseType);
    }

    public void saveLedgerReplay(
            UUID userId,
            UUID ledgerId,
            long membershipEpoch,
            long syncEpoch,
            UUID mutationId,
            String payloadHash,
            SyncDtos.SyncPushReceiptItem receipt,
            Object restResponse
    ) {
        String envelopeJson = encodeEnvelope(receipt, restResponse);
        jdbcClient.sql("""
                        INSERT INTO sync_ledger_idempotency
                            (user_id, ledger_id, membership_epoch, sync_epoch, mutation_id, payload_hash, receipt_json)
                        VALUES (:userId, :ledgerId, :membershipEpoch, :syncEpoch, :mutationId, :payloadHash, CAST(:receiptJson AS jsonb))
                        """)
                .param("userId", userId)
                .param("ledgerId", ledgerId)
                .param("membershipEpoch", membershipEpoch)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .param("payloadHash", payloadHash)
                .param("receiptJson", envelopeJson)
                .update();
    }

    private String encodeEnvelope(SyncDtos.SyncPushReceiptItem receipt, Object restResponse) {
        Map<String, Object> envelope = new LinkedHashMap<>();
        envelope.put(FIELD_RECEIPT, receipt);
        envelope.put(FIELD_REST_RESPONSE, restResponse);
        return objectMapper.writeValueAsString(envelope);
    }

    private <T> Optional<T> unwrapRestResponse(
            Optional<StoredRow> existing,
            String payloadHash,
            Class<T> responseType
    ) {
        if (existing.isEmpty()) {
            return Optional.empty();
        }
        StoredRow stored = existing.get();
        if (!stored.payloadHash().equals(payloadHash)) {
            throw new ApiException(
                    HttpStatus.CONFLICT,
                    ErrorCode.IDEMPOTENCY_PAYLOAD_MISMATCH,
                    "mutation_id was already used with a different payload"
            );
        }
        JsonNode root = objectMapper.readTree(stored.receiptJson());
        JsonNode target = root.has(FIELD_REST_RESPONSE) ? root.get(FIELD_REST_RESPONSE) : root;
        return Optional.of(objectMapper.treeToValue(target, responseType));
    }

    private record StoredRow(String payloadHash, String receiptJson) {
    }
}
