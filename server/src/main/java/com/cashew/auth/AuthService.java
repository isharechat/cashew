package com.cashew.auth;

import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.config.CashewProperties;
import com.cashew.ledger.InitialLedgerSeeder;
import com.cashew.ledger.LedgerDtos;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Instant;
import java.util.Locale;
import java.util.UUID;
import java.util.regex.Pattern;

@Service
public class AuthService {

    private static final Pattern SIMPLE_EMAIL_PATTERN =
            Pattern.compile("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$");

    private final UserRepository userRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final RegistrationInviteRepository inviteRepository;
    private final AppMetaRepository appMetaRepository;
    private final InitialLedgerSeeder initialLedgerSeeder;
    private final JwtTokenService jwtTokenService;
    private final PasswordEncoder passwordEncoder;
    private final CashewProperties properties;
    private final Clock clock;
    private final String dummyPasswordHash;

    public AuthService(
            UserRepository userRepository,
            RefreshTokenRepository refreshTokenRepository,
            RegistrationInviteRepository inviteRepository,
            AppMetaRepository appMetaRepository,
            InitialLedgerSeeder initialLedgerSeeder,
            JwtTokenService jwtTokenService,
            PasswordEncoder passwordEncoder,
            CashewProperties properties,
            Clock clock
    ) {
        this.userRepository = userRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.inviteRepository = inviteRepository;
        this.appMetaRepository = appMetaRepository;
        this.initialLedgerSeeder = initialLedgerSeeder;
        this.jwtTokenService = jwtTokenService;
        this.passwordEncoder = passwordEncoder;
        this.properties = properties;
        this.clock = clock;
        this.dummyPasswordHash = passwordEncoder.encode("cashew-dummy-timing-guard");
    }

    @Transactional
    public AuthDtos.AuthRegisterResponse register(AuthDtos.RegisterRequest request) {
        String normalizedEmail = normalizeAndValidateEmail(request.email());
        String nickname = request.nickname().trim();
        if (nickname.isEmpty() || nickname.length() > 64) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Nickname must be 1 to 64 non-whitespace characters");
        }
        String rawInviteCode = request.inviteCode() != null ? request.inviteCode().trim() : null;
        if (rawInviteCode != null && rawInviteCode.isEmpty()) {
            rawInviteCode = null;
        }

        Instant now = clock.instant();
        RegistrationInviteRecord usedInvite = null;
        if (!properties.auth().openRegistration()) {
            if (rawInviteCode == null) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_REGISTRATION_CLOSED,
                        "Registration requires a valid invite code");
            }
            usedInvite = validateAndLockInvite(rawInviteCode, now);
        } else if (rawInviteCode != null) {
            usedInvite = validateAndLockInvite(rawInviteCode, now);
        }

        if (userRepository.findByNormalizedEmail(normalizedEmail).isPresent()) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.AUTH_EMAIL_ALREADY_EXISTS,
                    "Email is already registered");
        }

        String passwordHash = passwordEncoder.encode(request.password());
        UserRecord createdUser;
        try {
            createdUser = userRepository.insertUserWithSeqCounter(
                    UUID.randomUUID(),
                    normalizedEmail,
                    passwordHash,
                    nickname,
                    false,
                    now
            );
        } catch (DataIntegrityViolationException ex) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.AUTH_EMAIL_ALREADY_EXISTS,
                    "Email is already registered");
        }

        if (usedInvite != null) {
            inviteRepository.incrementUsedCount(usedInvite.id());
        }

        LedgerDtos.LedgerSummaryDto initialLedger = initialLedgerSeeder.seedInitialDailyLedger(createdUser, now);
        AppMeta meta = appMetaRepository.getMeta();
        IssuedTokens tokens = issueSessionTokens(createdUser, meta, now);

        return new AuthDtos.AuthRegisterResponse(
                tokens.accessToken(),
                tokens.refreshToken(),
                "Bearer",
                properties.auth().accessTokenTtlSeconds(),
                meta.instanceId(),
                Uint64Strings.format(meta.syncEpoch()),
                Uint64Strings.format(meta.authEpoch()),
                toUserProfileDto(createdUser),
                initialLedger
        );
    }

    @Transactional
    public AuthDtos.AuthTokenResponse login(AuthDtos.LoginRequest request) {
        String normalizedEmail = request.email() != null
                ? request.email().trim().toLowerCase(Locale.ROOT)
                : "";
        UserRecord user = userRepository.findByNormalizedEmail(normalizedEmail).orElse(null);
        if (user == null) {
            passwordEncoder.matches(request.password(), dummyPasswordHash);
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                    "Invalid email or password");
        }
        if (!passwordEncoder.matches(request.password(), user.passwordHash())) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                    "Invalid email or password");
        }

        Instant now = clock.instant();
        AppMeta meta = appMetaRepository.getMeta();
        IssuedTokens tokens = issueSessionTokens(user, meta, now);

        return new AuthDtos.AuthTokenResponse(
                tokens.accessToken(),
                tokens.refreshToken(),
                "Bearer",
                properties.auth().accessTokenTtlSeconds(),
                meta.instanceId(),
                Uint64Strings.format(meta.syncEpoch()),
                Uint64Strings.format(meta.authEpoch()),
                toUserProfileDto(user)
        );
    }

    @Transactional
    public AuthDtos.AuthTokenResponse refresh(AuthDtos.RefreshTokenRequest request) {
        String tokenHash = jwtTokenService.sha256Hex(request.refreshToken());
        RefreshTokenRecord existing = refreshTokenRepository.findByTokenHashForUpdate(tokenHash)
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_REFRESH_REVOKED,
                        "Refresh token is invalid or revoked"));
        if (existing.revokedAt() != null) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_REFRESH_REVOKED,
                    "Refresh token has already been revoked");
        }

        Instant now = clock.instant();
        if (!existing.expiresAt().isAfter(now)) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_TOKEN_EXPIRED,
                    "Refresh token expired");
        }

        AppMeta meta = appMetaRepository.getMeta();
        if (existing.authEpoch() != meta.authEpoch()) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_EPOCH_MISMATCH,
                    "Refresh token invalidated due to auth_epoch rotation");
        }

        UserRecord user = userRepository.findById(existing.userId())
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_REFRESH_REVOKED,
                        "User no longer exists"));

        refreshTokenRepository.revokeById(existing.id(), now);
        IssuedTokens rotated = issueSessionTokens(user, meta, now);

        return new AuthDtos.AuthTokenResponse(
                rotated.accessToken(),
                rotated.refreshToken(),
                "Bearer",
                properties.auth().accessTokenTtlSeconds(),
                meta.instanceId(),
                Uint64Strings.format(meta.syncEpoch()),
                Uint64Strings.format(meta.authEpoch()),
                toUserProfileDto(user)
        );
    }

    @Transactional
    public void logout(AuthenticatedUser actor, AuthDtos.LogoutRequest request) {
        String tokenHash = jwtTokenService.sha256Hex(request.refreshToken());
        refreshTokenRepository.revokeByTokenHashAndUserId(tokenHash, actor.user().id(), clock.instant());
    }

    public AuthDtos.UserProfileResponse getCurrentUserProfile(AuthenticatedUser actor) {
        AppMeta meta = actor.appMeta();
        return new AuthDtos.UserProfileResponse(
                toUserProfileDto(actor.user()),
                Uint64Strings.format(meta.authEpoch()),
                meta.instanceId(),
                Uint64Strings.format(meta.syncEpoch())
        );
    }

    @Transactional
    public AuthDtos.ChangePasswordResponse changePassword(
            AuthenticatedUser actor,
            AuthDtos.ChangePasswordRequest request
    ) {
        UserRecord user = userRepository.findById(actor.user().id())
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                        "Authenticated user no longer exists"));

        if (!passwordEncoder.matches(request.currentPassword(), user.passwordHash())) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                    "Current password is incorrect");
        }

        Instant now = clock.instant();
        String newHash = passwordEncoder.encode(request.newPassword());
        userRepository.updatePasswordHash(user.id(), newHash, now);
        refreshTokenRepository.revokeAllActiveByUserId(user.id(), now);

        return new AuthDtos.ChangePasswordResponse(true, true);
    }

    private RegistrationInviteRecord validateAndLockInvite(String code, Instant now) {
        RegistrationInviteRecord invite = inviteRepository.findByCodeForUpdate(code)
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_INVITE_INVALID,
                        "Invalid registration invite code"));
        if (invite.revokedAt() != null) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_INVITE_INVALID,
                    "Registration invite code has been revoked");
        }
        if (invite.expiresAt() != null && !invite.expiresAt().isAfter(now)) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_INVITE_INVALID,
                    "Registration invite code has expired");
        }
        return invite;
    }

    private record IssuedTokens(String accessToken, String refreshToken) {
    }

    private IssuedTokens issueSessionTokens(UserRecord user, AppMeta meta, Instant now) {
        String accessToken = jwtTokenService.issueAccessToken(user, meta);
        String rawRefreshToken = jwtTokenService.generateOpaqueRefreshToken();
        String refreshHash = jwtTokenService.sha256Hex(rawRefreshToken);
        Instant refreshExpiresAt = now.plusSeconds(properties.auth().refreshTokenTtlSeconds());
        refreshTokenRepository.insert(
                UUID.randomUUID(),
                user.id(),
                refreshHash,
                meta.authEpoch(),
                refreshExpiresAt,
                now
        );
        return new IssuedTokens(accessToken, rawRefreshToken);
    }

    private static String normalizeAndValidateEmail(String email) {
        if (email == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Email is required");
        }
        String normalized = email.trim().toLowerCase(Locale.ROOT);
        if (normalized.isEmpty() || normalized.length() > 254 || !SIMPLE_EMAIL_PATTERN.matcher(normalized).matches()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid email format");
        }
        return normalized;
    }

    static AuthDtos.UserProfileDto toUserProfileDto(UserRecord user) {
        return new AuthDtos.UserProfileDto(
                user.id(),
                user.email(),
                user.nickname(),
                user.admin(),
                TimeFormatters.toBizOffsetDateTime(user.createdAt())
        );
    }
}
