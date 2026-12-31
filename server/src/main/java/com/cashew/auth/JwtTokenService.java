package com.cashew.auth;

import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.Uint64Strings;
import com.cashew.config.CashewProperties;
import com.cashew.meta.AppMeta;
import com.nimbusds.jose.jwk.source.ImmutableSecret;
import org.springframework.http.HttpStatus;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwsHeader;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtClaimsSet;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoderParameters;
import org.springframework.security.oauth2.jwt.JwtException;
import org.springframework.security.oauth2.jwt.JwtIssuerValidator;
import org.springframework.security.oauth2.jwt.JwtTimestampValidator;
import org.springframework.security.oauth2.jwt.JwtValidationException;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.oauth2.jwt.NimbusJwtEncoder;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.UUID;

@Service
public class JwtTokenService {

    public static final String ISSUER = "cashew-server";
    public static final String CLAIM_INSTANCE_ID = "instance_id";
    public static final String CLAIM_AUTH_EPOCH = "auth_epoch";

    private static final int MIN_SECRET_BYTES = 32;

    private final JwtEncoder jwtEncoder;
    private final JwtDecoder jwtDecoder;
    private final CashewProperties properties;
    private final Clock clock;
    private final SecureRandom secureRandom = new SecureRandom();

    public JwtTokenService(CashewProperties properties, Clock clock) {
        this.properties = properties;
        this.clock = clock;

        String rawSecret = properties.auth() != null ? properties.auth().jwtSecret() : null;
        if (rawSecret == null || rawSecret.getBytes(StandardCharsets.UTF_8).length < MIN_SECRET_BYTES) {
            throw new IllegalStateException(
                    "CASHEW_JWT_SECRET must be configured and at least 32 bytes long for HS256 signing");
        }
        SecretKey secretKey = new SecretKeySpec(rawSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA256");
        this.jwtEncoder = new NimbusJwtEncoder(new ImmutableSecret<>(secretKey));

        NimbusJwtDecoder decoder = NimbusJwtDecoder.withSecretKey(secretKey)
                .macAlgorithm(MacAlgorithm.HS256)
                .build();
        JwtTimestampValidator timestampValidator = new JwtTimestampValidator(Duration.ZERO);
        timestampValidator.setClock(clock);
        OAuth2TokenValidator<Jwt> validator = new DelegatingOAuth2TokenValidator<>(
                timestampValidator,
                new JwtIssuerValidator(ISSUER)
        );
        decoder.setJwtValidator(validator);
        this.jwtDecoder = decoder;
    }

    public record DecodedAccessToken(
            UUID userId,
            UUID instanceId,
            long authEpoch
    ) {
    }

    public String issueAccessToken(UserRecord user, AppMeta meta) {
        Instant now = clock.instant();
        Instant expiresAt = now.plusSeconds(properties.auth().accessTokenTtlSeconds());
        JwsHeader header = JwsHeader.with(MacAlgorithm.HS256).build();
        JwtClaimsSet claims = JwtClaimsSet.builder()
                .issuer(ISSUER)
                .subject(user.id().toString())
                .id(UUID.randomUUID().toString())
                .issuedAt(now)
                .expiresAt(expiresAt)
                .claim(CLAIM_INSTANCE_ID, meta.instanceId().toString())
                .claim(CLAIM_AUTH_EPOCH, Uint64Strings.format(meta.authEpoch()))
                .build();
        return jwtEncoder.encode(JwtEncoderParameters.from(header, claims)).getTokenValue();
    }

    public DecodedAccessToken decodeAccessToken(String token) {
        try {
            Jwt jwt = jwtDecoder.decode(token);
            String sub = jwt.getSubject();
            String instanceIdClaim = jwt.getClaimAsString(CLAIM_INSTANCE_ID);
            String authEpochClaim = jwt.getClaimAsString(CLAIM_AUTH_EPOCH);
            if (sub == null || instanceIdClaim == null || authEpochClaim == null) {
                throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                        "Invalid access token claims");
            }
            return new DecodedAccessToken(
                    UUID.fromString(sub),
                    UUID.fromString(instanceIdClaim),
                    Long.parseLong(authEpochClaim)
            );
        } catch (JwtValidationException ex) {
            for (OAuth2Error err : ex.getErrors()) {
                if (err.getDescription() != null && err.getDescription().toLowerCase().contains("expired")) {
                    throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_TOKEN_EXPIRED,
                            "Access token expired");
                }
            }
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                    "Invalid access token");
        } catch (JwtException | IllegalArgumentException ex) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                    "Invalid access token");
        }
    }

    public String generateOpaqueRefreshToken() {
        byte[] bytes = new byte[32];
        secureRandom.nextBytes(bytes);
        return "rt_" + Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    public String sha256Hex(String rawToken) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hashed = digest.digest(rawToken.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(hashed);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 not available", e);
        }
    }
}
