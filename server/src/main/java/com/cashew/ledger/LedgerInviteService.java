package com.cashew.ledger;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.command.OnlineCommandIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.cashew.transaction.TransactionRepository;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

@Service
public class LedgerInviteService {

    private static final String CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

    private final LedgerInviteRepository inviteRepository;
    private final TransactionRepository transactionRepository;
    private final AppMetaRepository appMetaRepository;
    private final OnlineCommandIdempotencyService idempotencyService;
    private final WriteTransactionLockOrderer lockOrderer;
    private final JdbcClient jdbcClient;
    private final Clock clock;
    private final SecureRandom secureRandom = new SecureRandom();

    public LedgerInviteService(
            LedgerInviteRepository inviteRepository,
            TransactionRepository transactionRepository,
            AppMetaRepository appMetaRepository,
            OnlineCommandIdempotencyService idempotencyService,
            WriteTransactionLockOrderer lockOrderer,
            JdbcClient jdbcClient,
            Clock clock
    ) {
        this.inviteRepository = inviteRepository;
        this.transactionRepository = transactionRepository;
        this.appMetaRepository = appMetaRepository;
        this.idempotencyService = idempotencyService;
        this.lockOrderer = lockOrderer;
        this.jdbcClient = jdbcClient;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public LedgerDtos.LedgerInviteListResponse listInvites(AuthenticatedUser actor, UUID ledgerId) {
        TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                .findActiveLedgerMembership(ledgerId, actor.user().id())
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                        "Insufficient permissions"));
        if (!"owner".equals(membership.role())) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                    "Insufficient permissions");
        }
        List<LedgerDtos.LedgerInviteDto> dtos = inviteRepository.findByLedgerIdOrderByCreatedAtDesc(ledgerId)
                .stream()
                .map(LedgerInviteService::toDto)
                .toList();
        return new LedgerDtos.LedgerInviteListResponse(dtos);
    }

    public LedgerDtos.LedgerInviteCommandResponse createInvite(
            AuthenticatedUser actor,
            UUID ledgerId,
            LedgerDtos.CreateLedgerInviteCommandRequest req
    ) {
        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedMembershipEpoch = parseUint64(req.membershipEpoch(), "membership_epoch");
        long expectedLedgerVersion = parseUint64(req.expectedLedgerVersion(), "expected_ledger_version");
        Instant expiresAt = req.expiresAt() == null ? null : req.expiresAt().toInstant();

        Map<String, Object> canonicalPayload = new LinkedHashMap<>();
        canonicalPayload.put("command_type", "create_ledger_invite");
        canonicalPayload.put("ledger_id", ledgerId.toString());
        canonicalPayload.put("sync_epoch", req.syncEpoch());
        canonicalPayload.put("membership_epoch", req.membershipEpoch());
        canonicalPayload.put("expected_ledger_version", req.expectedLedgerVersion());
        canonicalPayload.put("expires_at", expiresAt == null ? null : expiresAt.toString());
        String payloadHash = idempotencyService.computePayloadHash(canonicalPayload);

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        List.of(),
                        List.of(actor.user().id()),
                        List.of(ledgerId)
                ),
                locked -> {
                    validateSyncEpoch(expectedSyncEpoch);

                    // Real-time DB owner authorization BEFORE idempotency replay (zero object leakage)
                    TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                            .findActiveLedgerMembership(ledgerId, actor.user().id())
                            .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                    "Insufficient permissions"));
                    if (!"owner".equals(membership.role())) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                "Insufficient permissions");
                    }

                    Optional<LedgerDtos.LedgerInviteCommandResponse> replay = idempotencyService
                            .findReplayOrThrowMismatch(
                                    actor.user().id(),
                                    req.commandId(),
                                    payloadHash,
                                    LedgerDtos.LedgerInviteCommandResponse.class
                            );
                    if (replay.isPresent()) {
                        LedgerDtos.LedgerInviteCommandResponse stored = replay.get();
                        return new LedgerDtos.LedgerInviteCommandResponse(
                                stored.commandId(),
                                true,
                                stored.ledgerVersion(),
                                stored.invite()
                        );
                    }

                    if (membership.membershipEpoch() != expectedMembershipEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                                "membership_epoch mismatch");
                    }
                    if (membership.ledgerVersion() != expectedLedgerVersion) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.LEDGER_VERSION_MISMATCH,
                                "expected_ledger_version mismatch");
                    }

                    Instant now = clock.instant();
                    if (expiresAt != null && !expiresAt.isAfter(now)) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "expires_at must be in the future");
                    }

                    String code = generateInviteCode();
                    LedgerInviteRecord saved = inviteRepository.insert(
                            UUID.randomUUID(),
                            ledgerId,
                            code,
                            actor.user().id(),
                            now,
                            expiresAt
                    );
                    long newLedgerVersion = incrementLedgerVersionAndReturn(ledgerId, now);

                    LedgerDtos.LedgerInviteCommandResponse response = new LedgerDtos.LedgerInviteCommandResponse(
                            req.commandId(),
                            false,
                            Uint64Strings.format(newLedgerVersion),
                            toDto(saved)
                    );
                    idempotencyService.save(actor.user().id(), req.commandId(), payloadHash, response, now);
                    return response;
                }
        );
    }

    public LedgerDtos.LedgerInviteCommandResponse revokeInvite(
            AuthenticatedUser actor,
            UUID ledgerId,
            UUID inviteId,
            LedgerDtos.StandardLedgerCommandBase req
    ) {
        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedMembershipEpoch = parseUint64(req.membershipEpoch(), "membership_epoch");
        long expectedLedgerVersion = parseUint64(req.expectedLedgerVersion(), "expected_ledger_version");

        Map<String, Object> canonicalPayload = new LinkedHashMap<>();
        canonicalPayload.put("command_type", "revoke_ledger_invite");
        canonicalPayload.put("ledger_id", ledgerId.toString());
        canonicalPayload.put("invite_id", inviteId.toString());
        canonicalPayload.put("sync_epoch", req.syncEpoch());
        canonicalPayload.put("membership_epoch", req.membershipEpoch());
        canonicalPayload.put("expected_ledger_version", req.expectedLedgerVersion());
        String payloadHash = idempotencyService.computePayloadHash(canonicalPayload);

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        List.of(),
                        List.of(actor.user().id()),
                        List.of(ledgerId)
                ),
                locked -> {
                    validateSyncEpoch(expectedSyncEpoch);

                    TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                            .findActiveLedgerMembership(ledgerId, actor.user().id())
                            .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                    "Insufficient permissions"));
                    if (!"owner".equals(membership.role())) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                "Insufficient permissions");
                    }

                    Optional<LedgerDtos.LedgerInviteCommandResponse> replay = idempotencyService
                            .findReplayOrThrowMismatch(
                                    actor.user().id(),
                                    req.commandId(),
                                    payloadHash,
                                    LedgerDtos.LedgerInviteCommandResponse.class
                            );
                    if (replay.isPresent()) {
                        LedgerDtos.LedgerInviteCommandResponse stored = replay.get();
                        return new LedgerDtos.LedgerInviteCommandResponse(
                                stored.commandId(),
                                true,
                                stored.ledgerVersion(),
                                stored.invite()
                        );
                    }

                    if (membership.membershipEpoch() != expectedMembershipEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                                "membership_epoch mismatch");
                    }
                    if (membership.ledgerVersion() != expectedLedgerVersion) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.LEDGER_VERSION_MISMATCH,
                                "expected_ledger_version mismatch");
                    }

                    LedgerInviteRecord existing = inviteRepository.findByIdAndLedgerIdForUpdate(inviteId, ledgerId)
                            .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                    "Ledger invite not found"));

                    Instant now = clock.instant();
                    Instant effectiveRevokedAt = existing.revokedAt();
                    if (effectiveRevokedAt == null) {
                        inviteRepository.revoke(inviteId, now);
                        effectiveRevokedAt = now;
                    }
                    long newLedgerVersion = incrementLedgerVersionAndReturn(ledgerId, now);

                    LedgerInviteRecord updated = new LedgerInviteRecord(
                            existing.id(),
                            existing.ledgerId(),
                            existing.code(),
                            existing.createdBy(),
                            existing.createdAt(),
                            existing.expiresAt(),
                            effectiveRevokedAt,
                            existing.usedCount()
                    );

                    LedgerDtos.LedgerInviteCommandResponse response = new LedgerDtos.LedgerInviteCommandResponse(
                            req.commandId(),
                            false,
                            Uint64Strings.format(newLedgerVersion),
                            toDto(updated)
                    );
                    idempotencyService.save(actor.user().id(), req.commandId(), payloadHash, response, now);
                    return response;
                }
        );
    }

    public LedgerDtos.LedgerCommandResponse joinLedger(
            AuthenticatedUser actor,
            LedgerDtos.JoinLedgerCommandRequest req
    ) {
        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String trimmedCode = req.inviteCode().trim();
        if (trimmedCode.isEmpty()) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.LEDGER_INVITE_INVALID,
                    "Ledger invite code is invalid");
        }

        Map<String, Object> canonicalPayload = new LinkedHashMap<>();
        canonicalPayload.put("command_type", "join_ledger");
        canonicalPayload.put("sync_epoch", req.syncEpoch());
        canonicalPayload.put("invite_code", trimmedCode);
        String payloadHash = idempotencyService.computePayloadHash(canonicalPayload);

        return lockOrderer.execute(
                () -> {
                    Optional<UUID> targetLedgerId = inviteRepository.findByCode(trimmedCode)
                            .map(LedgerInviteRecord::ledgerId);
                    return WriteTransactionLockOrderer.LockPlan.of(
                            List.of(),
                            List.of(actor.user().id()),
                            targetLedgerId.map(List::of).orElseGet(List::of)
                    );
                },
                locked -> {
                    validateSyncEpoch(expectedSyncEpoch);

                    Optional<LedgerDtos.LedgerCommandResponse> replay = idempotencyService
                            .findReplayOrThrowMismatch(
                                    actor.user().id(),
                                    req.commandId(),
                                    payloadHash,
                                    LedgerDtos.LedgerCommandResponse.class
                            );
                    if (replay.isPresent()) {
                        LedgerDtos.LedgerCommandResponse stored = replay.get();
                        // Real-time re-auth & membership_epoch verification before returning ledger details on replay
                        var activeMember = transactionRepository
                                .findActiveLedgerMembership(stored.ledger().id(), actor.user().id())
                                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                        "Insufficient permissions"));
                        if (stored.membership() == null
                                || !Long.toString(activeMember.membershipEpoch()).equals(stored.membership().membershipEpoch())) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                                    "membership_epoch mismatch on idempotent replay");
                        }
                        return new LedgerDtos.LedgerCommandResponse(
                                stored.commandId(),
                                true,
                                stored.ledger(),
                                stored.membership()
                        );
                    }

                    LedgerInviteRecord invite = inviteRepository.findByCodeForUpdate(trimmedCode)
                            .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.LEDGER_INVITE_INVALID,
                                    "Ledger invite code is invalid"));

                    Instant now = clock.instant();
                    if (invite.revokedAt() != null
                            || (invite.expiresAt() != null && !invite.expiresAt().isAfter(now))) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.LEDGER_INVITE_INVALID,
                                "Ledger invite code is expired or revoked");
                    }

                    UUID ledgerId = invite.ledgerId();
                    if (!locked.hasLockedLedger(ledgerId)) {
                        throw new WriteTransactionLockOrderer.LockSetChangedException(
                                "Missing ledger lock for invite ledger " + ledgerId);
                    }

                    boolean ledgerActive = jdbcClient.sql("""
                                    SELECT EXISTS (
                                        SELECT 1 FROM ledgers WHERE id = :ledgerId AND deleted_at IS NULL
                                    )
                                    """)
                            .param("ledgerId", ledgerId)
                            .query(Boolean.class)
                            .single();
                    if (!ledgerActive) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.LEDGER_INVITE_INVALID,
                                "Ledger invite code is invalid");
                    }

                    if (transactionRepository.findActiveLedgerMembership(ledgerId, actor.user().id()).isPresent()) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.VALIDATION_FAILED,
                                "User is already an active member of this ledger");
                    }

                    long nextMembershipEpoch = jdbcClient.sql("""
                                    SELECT COALESCE(MAX(membership_epoch), 0) + 1
                                    FROM ledger_members
                                    WHERE ledger_id = :ledgerId AND user_id = :userId
                                    """)
                            .param("ledgerId", ledgerId)
                            .param("userId", actor.user().id())
                            .query(Long.class)
                            .single();

                    jdbcClient.sql("""
                                    INSERT INTO ledger_members (
                                        id, ledger_id, user_id, role, status, membership_epoch,
                                        hidden_at, joined_at, updated_at
                                    ) VALUES (
                                        :id, :ledgerId, :userId, 'member', 'active', :membershipEpoch,
                                        NULL, :now, :now
                                    )
                                    """)
                            .param("id", UUID.randomUUID())
                            .param("ledgerId", ledgerId)
                            .param("userId", actor.user().id())
                            .param("membershipEpoch", nextMembershipEpoch)
                            .param("now", Timestamp.from(now))
                            .update();

                    inviteRepository.incrementUsedCount(invite.id());
                    incrementLedgerVersionAndReturn(ledgerId, now);

                    LedgerDtos.LedgerSummaryDto summary = loadLedgerSummary(ledgerId, actor.user().id());
                    LedgerDtos.LedgerCommandResponse response = new LedgerDtos.LedgerCommandResponse(
                            req.commandId(),
                            false,
                            summary.ledger(),
                            summary.membership()
                    );
                    idempotencyService.save(actor.user().id(), req.commandId(), payloadHash, response, now);
                    return response;
                }
        );
    }

    private void validateSyncEpoch(long expectedSyncEpoch) {
        AppMeta meta = appMetaRepository.getMeta();
        if (meta.syncEpoch() != expectedSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH,
                    "sync_epoch does not match current server sync_epoch");
        }
    }

    private long incrementLedgerVersionAndReturn(UUID ledgerId, Instant now) {
        return jdbcClient.sql("""
                        UPDATE ledgers
                        SET ledger_version = ledger_version + 1, updated_at = :now
                        WHERE id = :ledgerId
                        RETURNING ledger_version
                        """)
                .param("now", Timestamp.from(now))
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();
    }

    private LedgerDtos.LedgerSummaryDto loadLedgerSummary(UUID ledgerId, UUID userId) {
        return jdbcClient.sql("""
                        SELECT
                            l.id AS l_id,
                            l.name AS l_name,
                            l.ledger_type AS l_type,
                            l.cover_key AS l_cover_key,
                            l.is_initial AS l_is_initial,
                            l.ledger_version AS l_version,
                            l.content_epoch AS l_content_epoch,
                            l.created_at AS l_created_at,
                            l.updated_at AS l_updated_at,
                            l.deleted_at AS l_deleted_at,
                            lm.ledger_id AS m_ledger_id,
                            lm.user_id AS m_user_id,
                            u.nickname AS m_nickname,
                            lm.role AS m_role,
                            lm.status AS m_status,
                            lm.membership_epoch AS m_membership_epoch,
                            lm.hidden_at AS m_hidden_at,
                            lm.joined_at AS m_joined_at
                        FROM ledger_members lm
                        JOIN ledgers l ON l.id = lm.ledger_id
                        JOIN users u ON u.id = lm.user_id
                        WHERE lm.ledger_id = :ledgerId
                          AND lm.user_id = :userId
                          AND lm.status = 'active'
                          AND l.deleted_at IS NULL
                        """)
                .param("ledgerId", ledgerId)
                .param("userId", userId)
                .query((rs, rowNum) -> new LedgerDtos.LedgerSummaryDto(
                        new LedgerDtos.LedgerDto(
                                rs.getObject("l_id", UUID.class),
                                rs.getString("l_name"),
                                rs.getString("l_type"),
                                rs.getString("l_cover_key"),
                                rs.getBoolean("l_is_initial"),
                                Uint64Strings.format(rs.getLong("l_version")),
                                Uint64Strings.format(rs.getLong("l_content_epoch")),
                                toBizOffset(rs.getObject("l_created_at", OffsetDateTime.class)),
                                toBizOffset(rs.getObject("l_updated_at", OffsetDateTime.class)),
                                toBizOffset(rs.getObject("l_deleted_at", OffsetDateTime.class))
                        ),
                        new LedgerDtos.LedgerMemberDto(
                                rs.getObject("m_ledger_id", UUID.class),
                                rs.getObject("m_user_id", UUID.class),
                                rs.getString("m_nickname"),
                                rs.getString("m_role"),
                                rs.getString("m_status"),
                                Uint64Strings.format(rs.getLong("m_membership_epoch")),
                                toBizOffset(rs.getObject("m_hidden_at", OffsetDateTime.class)),
                                toBizOffset(rs.getObject("m_joined_at", OffsetDateTime.class))
                        )
                ))
                .single();
    }

    private String generateInviteCode() {
        StringBuilder sb = new StringBuilder("LEDGER-");
        for (int group = 0; group < 3; group++) {
            if (group > 0) {
                sb.append('-');
            }
            for (int i = 0; i < 4; i++) {
                sb.append(CODE_ALPHABET.charAt(secureRandom.nextInt(CODE_ALPHABET.length())));
            }
        }
        return sb.toString();
    }

    private static long parseUint64(String raw, String fieldName) {
        try {
            long value = Long.parseLong(raw);
            if (value < 0L) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        fieldName + " must be a non-negative uint64 string");
            }
            return value;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    fieldName + " must be a valid uint64 string");
        }
    }

    private static LedgerDtos.LedgerInviteDto toDto(LedgerInviteRecord rec) {
        return new LedgerDtos.LedgerInviteDto(
                rec.id(),
                rec.ledgerId(),
                rec.code(),
                rec.createdBy(),
                TimeFormatters.toBizOffsetDateTime(rec.createdAt()),
                TimeFormatters.toBizOffsetDateTime(rec.expiresAt()),
                TimeFormatters.toBizOffsetDateTime(rec.revokedAt()),
                rec.usedCount()
        );
    }

    private static OffsetDateTime toBizOffset(OffsetDateTime raw) {
        return raw == null ? null : TimeFormatters.toBizOffsetDateTime(raw.toInstant());
    }
}
