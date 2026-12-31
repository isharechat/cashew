package com.cashew;

import com.cashew.auth.BootstrapAdminRunner;
import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

@TestPropertySource(properties = {
        "cashew.bootstrap.admin-email=admin@cashew.local",
        "cashew.bootstrap.admin-password=AdminStrong!2026",
        "cashew.bootstrap.admin-nickname=管理员"
})
class AuthEpochRevocationTest extends AbstractIntegrationTest {

    @Autowired
    private BootstrapAdminRunner bootstrapAdminRunner;

    @BeforeEach
    void ensureAdmin() {
        bootstrapAdminRunner.run(null);
    }

    @Test
    void authEpochRotationImmediatelyRejectsUnexpiredAccessAndRefreshTokensWith401() throws Exception {
        Instant t0 = Instant.parse("2026-03-10T10:00:00Z");
        mutableClock.freezeAt(t0);

        HttpResponse<String> loginRes = postJson("/api/v1/auth/login", bodyMap(
                "email", "admin@cashew.local",
                "password", "AdminStrong!2026"
        ), null);
        assertThat(loginRes.statusCode()).isEqualTo(200);
        JsonNode loginBody = validateResponse(loginRes, "AuthTokenResponse");
        String oldAccess = loginBody.get("access_token").stringValue();
        String oldRefresh = loginBody.get("refresh_token").stringValue();
        assertThat(loginBody.get("auth_epoch").stringValue()).isEqualTo("1");

        // Works before auth_epoch rotation
        assertThat(get("/api/v1/auth/me", oldAccess).statusCode()).isEqualTo(200);

        // Rotate auth_epoch in PostgreSQL (backup-restore / emergency key-epoch rotation per §6.6)
        jdbcClient.sql("UPDATE app_meta SET auth_epoch = auth_epoch + 1, updated_at = NOW() WHERE singleton_id = 1")
                .update();

        // Unexpired old access token MUST immediately fail 401 AUTH_EPOCH_MISMATCH on ANY protected endpoint
        HttpResponse<String> meAfterRotate = get("/api/v1/auth/me", oldAccess);
        assertThat(meAfterRotate.statusCode()).isEqualTo(401);
        JsonNode meErr = validateResponse(meAfterRotate, "ErrorResponse");
        assertThat(meErr.get("error_code").stringValue()).isEqualTo("AUTH_EPOCH_MISMATCH");
        assertThat(meErr.get("retryable").booleanValue()).isFalse();

        HttpResponse<String> adminAfterRotate = get("/api/v1/admin/registration-invites", oldAccess);
        assertThat(adminAfterRotate.statusCode()).isEqualTo(401);
        assertThat(validateResponse(adminAfterRotate, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_EPOCH_MISMATCH");

        // Unexpired old refresh token MUST ALSO immediately fail 401 AUTH_EPOCH_MISMATCH
        HttpResponse<String> refreshAfterRotate = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", oldRefresh
        ), null);
        assertThat(refreshAfterRotate.statusCode()).isEqualTo(401);
        assertThat(validateResponse(refreshAfterRotate, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_EPOCH_MISMATCH");

        // Fresh login gets auth_epoch = "2" and works immediately
        HttpResponse<String> reloginRes = postJson("/api/v1/auth/login", bodyMap(
                "email", "admin@cashew.local",
                "password", "AdminStrong!2026"
        ), null);
        assertThat(reloginRes.statusCode()).isEqualTo(200);
        JsonNode reloginBody = validateResponse(reloginRes, "AuthTokenResponse");
        assertThat(reloginBody.get("auth_epoch").stringValue()).isEqualTo("2");

        HttpResponse<String> meFresh = get("/api/v1/auth/me", reloginBody.get("access_token").stringValue());
        assertThat(meFresh.statusCode()).isEqualTo(200);
        assertThat(validateResponse(meFresh, "UserProfileResponse").get("auth_epoch").stringValue()).isEqualTo("2");
    }

    @Test
    void expiredAccessTokenReturns401AuthTokenExpired() throws Exception {
        Instant t0 = Instant.parse("2026-03-10T10:00:00Z");
        mutableClock.freezeAt(t0);

        HttpResponse<String> loginRes = postJson("/api/v1/auth/login", bodyMap(
                "email", "admin@cashew.local",
                "password", "AdminStrong!2026"
        ), null);
        String access = validateResponse(loginRes, "AuthTokenResponse").get("access_token").stringValue();

        // Advance past default 900s access TTL
        mutableClock.advanceBy(Duration.ofSeconds(901));

        HttpResponse<String> meRes = get("/api/v1/auth/me", access);
        assertThat(meRes.statusCode()).isEqualTo(401);
        JsonNode err = validateResponse(meRes, "ErrorResponse");
        assertThat(err.get("error_code").stringValue()).isEqualTo("AUTH_TOKEN_EXPIRED");
        assertThat(err.get("retryable").booleanValue()).isFalse();
    }

    @Test
    void liveDatabaseRoleCheckImmediatelyBlocksDemotedAdminWithoutWaitingForJwtExpiry() throws Exception {
        HttpResponse<String> loginRes = postJson("/api/v1/auth/login", bodyMap(
                "email", "admin@cashew.local",
                "password", "AdminStrong!2026"
        ), null);
        JsonNode loginBody = validateResponse(loginRes, "AuthTokenResponse");
        String access = loginBody.get("access_token").stringValue();
        UUID adminId = UUID.fromString(loginBody.get("user").get("id").stringValue());

        assertThat(get("/api/v1/admin/registration-invites", access).statusCode()).isEqualTo(200);

        // Demote user in DB directly — JWT has no role trust; next request MUST immediately fail 403
        jdbcClient.sql("UPDATE users SET is_admin = false WHERE id = :id")
                .param("id", adminId)
                .update();

        HttpResponse<String> afterDemote = get("/api/v1/admin/registration-invites", access);
        assertThat(afterDemote.statusCode()).isEqualTo(403);
        JsonNode err = validateResponse(afterDemote, "ErrorResponse");
        assertThat(err.get("error_code").stringValue()).isEqualTo("AUTH_FORBIDDEN");
        assertThat(err.get("details").isNull()).isTrue();
    }
}
