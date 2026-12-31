package com.cashew.auth;

import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

@Service
public class RegistrationInviteService {

    private static final String CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

    private final RegistrationInviteRepository inviteRepository;
    private final Clock clock;
    private final SecureRandom secureRandom = new SecureRandom();

    public RegistrationInviteService(RegistrationInviteRepository inviteRepository, Clock clock) {
        this.inviteRepository = inviteRepository;
        this.clock = clock;
    }

    public AuthDtos.RegistrationInviteListResponse listInvites(AuthenticatedUser actor) {
        requireAdmin(actor);
        List<AuthDtos.RegistrationInviteDto> dtos = inviteRepository.findAllOrderByCreatedAtDesc()
                .stream()
                .map(RegistrationInviteService::toDto)
                .toList();
        return new AuthDtos.RegistrationInviteListResponse(dtos);
    }

    @Transactional
    public AuthDtos.RegistrationInviteDto createInvite(
            AuthenticatedUser actor,
            AuthDtos.CreateRegistrationInviteRequest request
    ) {
        requireAdmin(actor);
        Instant now = clock.instant();
        Instant expiresAt = request != null && request.expiresAt() != null ? request.expiresAt().toInstant() : null;
        if (expiresAt != null && !expiresAt.isAfter(now)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "expires_at must be in the future");
        }
        String note = request != null && request.note() != null ? request.note().trim() : null;
        if (note != null && note.isEmpty()) {
            note = null;
        }
        String code = generateInviteCode();
        RegistrationInviteRecord saved = inviteRepository.insert(
                UUID.randomUUID(),
                code,
                note,
                actor.user().id(),
                now,
                expiresAt
        );
        return toDto(saved);
    }

    @Transactional
    public AuthDtos.RegistrationInviteDto revokeInvite(AuthenticatedUser actor, UUID inviteId) {
        requireAdmin(actor);
        RegistrationInviteRecord existing = inviteRepository.findByIdForUpdate(inviteId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                        "Registration invite not found"));
        Instant now = clock.instant();
        if (existing.revokedAt() == null) {
            inviteRepository.revoke(inviteId, now);
            existing = new RegistrationInviteRecord(
                    existing.id(),
                    existing.code(),
                    existing.note(),
                    existing.createdBy(),
                    existing.createdAt(),
                    existing.expiresAt(),
                    now,
                    existing.usedCount()
            );
        }
        return toDto(existing);
    }

    private static void requireAdmin(AuthenticatedUser actor) {
        if (actor == null || actor.user() == null || !actor.user().admin()) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Administrator role required");
        }
    }

    private String generateInviteCode() {
        StringBuilder sb = new StringBuilder("CASHEW-");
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

    private static AuthDtos.RegistrationInviteDto toDto(RegistrationInviteRecord rec) {
        return new AuthDtos.RegistrationInviteDto(
                rec.id(),
                rec.code(),
                rec.note(),
                rec.createdBy(),
                TimeFormatters.toBizOffsetDateTime(rec.createdAt()),
                TimeFormatters.toBizOffsetDateTime(rec.expiresAt()),
                TimeFormatters.toBizOffsetDateTime(rec.revokedAt()),
                rec.usedCount()
        );
    }
}
