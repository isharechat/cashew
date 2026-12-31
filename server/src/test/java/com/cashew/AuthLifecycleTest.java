package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;

@TestPropertySource(properties = {
        "cashew.auth.open-registration=true"
})
class AuthLifecycleTest extends AbstractIntegrationTest {

    private JsonNode registerUser(String email, String password, String nickname) throws Exception {
        HttpResponse<String> res = postJson("/api/v1/auth/register", bodyMap(
                "email", email,
                "password", password,
                "nickname", nickname
        ), null);
        assertThat(res.statusCode()).isEqualTo(201);
        return validateResponse(res, "AuthRegisterResponse");
    }

    private JsonNode loginUser(String email, String password) throws Exception {
        HttpResponse<String> res = postJson("/api/v1/auth/login", bodyMap(
                "email", email,
                "password", password
        ), null);
        assertThat(res.statusCode()).isEqualTo(200);
        return validateResponse(res, "AuthTokenResponse");
    }

    @Test
    void loginRejectsInvalidCredentialsAndMeReturnsUserProfileWithCreatedAt() throws Exception {
        registerUser("alice@example.com", "AliceSecret!2026", "小满Alice");

        // Wrong password -> 401 AUTH_INVALID_CREDENTIALS
        HttpResponse<String> badPwd = postJson("/api/v1/auth/login", bodyMap(
                "email", "alice@example.com",
                "password", "WrongPass!999"
        ), null);
        assertThat(badPwd.statusCode()).isEqualTo(401);
        JsonNode badPwdErr = validateResponse(badPwd, "ErrorResponse");
        assertThat(badPwdErr.get("error_code").stringValue()).isEqualTo("AUTH_INVALID_CREDENTIALS");
        assertThat(badPwdErr.get("retryable").booleanValue()).isFalse();

        // Unknown email -> 401 AUTH_INVALID_CREDENTIALS
        HttpResponse<String> badEmail = postJson("/api/v1/auth/login", bodyMap(
                "email", "nobody@example.com",
                "password", "AliceSecret!2026"
        ), null);
        assertThat(badEmail.statusCode()).isEqualTo(401);
        assertThat(validateResponse(badEmail, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_INVALID_CREDENTIALS");

        // Unauthenticated /api/v1/auth/me -> 401
        HttpResponse<String> unauthMe = get("/api/v1/auth/me", null);
        assertThat(unauthMe.statusCode()).isEqualTo(401);
        assertThat(validateResponse(unauthMe, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_INVALID_CREDENTIALS");

        // Valid login + GET /api/v1/auth/me
        JsonNode loginBody = loginUser("ALICE@Example.com", "AliceSecret!2026");
        String accessToken = loginBody.get("access_token").stringValue();

        HttpResponse<String> meRes = get("/api/v1/auth/me", accessToken);
        assertThat(meRes.statusCode()).isEqualTo(200);
        assertThat(meRes.body()).doesNotContain("AliceSecret!2026").doesNotContain("password_hash");
        JsonNode meBody = validateResponse(meRes, "UserProfileResponse");
        assertThat(meBody.get("user").get("email").stringValue()).isEqualTo("alice@example.com");
        assertThat(meBody.get("user").get("nickname").stringValue()).isEqualTo("小满Alice");
        assertThat(meBody.get("user").get("created_at").stringValue()).isNotBlank();
        assertThat(meBody.get("auth_epoch").stringValue()).isEqualTo("1");
        assertThat(meBody.get("sync_epoch").stringValue()).isEqualTo("1");
    }

    @Test
    void refreshRotatesTokenAndRejectsReusedOrExpiredRefreshTokens() throws Exception {
        Instant t0 = Instant.parse("2026-03-01T08:00:00Z");
        mutableClock.freezeAt(t0);

        JsonNode regBody = registerUser("rotate@example.com", "RotatePass!2026", "RotateUser");
        String refresh1 = regBody.get("refresh_token").stringValue();

        // First rotation succeeds and returns a brand-new refresh token
        HttpResponse<String> refreshRes = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", refresh1
        ), null);
        assertThat(refreshRes.statusCode()).isEqualTo(200);
        JsonNode rotated = validateResponse(refreshRes, "AuthTokenResponse");
        String access2 = rotated.get("access_token").stringValue();
        String refresh2 = rotated.get("refresh_token").stringValue();
        assertThat(refresh2).isNotEqualTo(refresh1);

        // New access token works on /api/v1/auth/me
        HttpResponse<String> meRes = get("/api/v1/auth/me", access2);
        assertThat(meRes.statusCode()).isEqualTo(200);
        validateResponse(meRes, "UserProfileResponse");

        // Reusing old refresh1 MUST fail with 401 AUTH_REFRESH_REVOKED
        HttpResponse<String> reuseRes = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", refresh1
        ), null);
        assertThat(reuseRes.statusCode()).isEqualTo(401);
        JsonNode reuseErr = validateResponse(reuseRes, "ErrorResponse");
        assertThat(reuseErr.get("error_code").stringValue()).isEqualTo("AUTH_REFRESH_REVOKED");
        assertThat(reuseErr.get("retryable").booleanValue()).isFalse();

        // Advancing clock past refresh TTL (30 days + 1 min) causes 401 AUTH_TOKEN_EXPIRED
        mutableClock.advanceBy(Duration.ofDays(30).plusMinutes(1));
        HttpResponse<String> expiredRefresh = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", refresh2
        ), null);
        assertThat(expiredRefresh.statusCode()).isEqualTo(401);
        assertThat(validateResponse(expiredRefresh, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_TOKEN_EXPIRED");
    }

    @Test
    void logoutRevokesOnlyCurrentDeviceRefreshTokenAndIsolatesUsers() throws Exception {
        registerUser("multi@example.com", "MultiPass!2026", "MultiDevice");
        JsonNode otherUser = registerUser("other@example.com", "OtherPass!2026", "OtherUser");

        JsonNode devA = loginUser("multi@example.com", "MultiPass!2026");
        JsonNode devB = loginUser("multi@example.com", "MultiPass!2026");

        // Other user trying to revoke Device A's refresh token must NOT revoke Device A
        HttpResponse<String> crossLogout = postJson("/api/v1/auth/logout", bodyMap(
                "refresh_token", devA.get("refresh_token").stringValue()
        ), otherUser.get("access_token").stringValue());
        assertThat(crossLogout.statusCode()).isEqualTo(200);
        validateResponse(crossLogout, "SimpleSuccessResponse");

        // Device A logs out itself
        HttpResponse<String> logoutA = postJson("/api/v1/auth/logout", bodyMap(
                "refresh_token", devA.get("refresh_token").stringValue()
        ), devA.get("access_token").stringValue());
        assertThat(logoutA.statusCode()).isEqualTo(200);
        JsonNode logoutBody = validateResponse(logoutA, "SimpleSuccessResponse");
        assertThat(logoutBody.get("ok").booleanValue()).isTrue();

        // Device A refresh is now rejected 401
        HttpResponse<String> refreshA = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", devA.get("refresh_token").stringValue()
        ), null);
        assertThat(refreshA.statusCode()).isEqualTo(401);
        assertThat(validateResponse(refreshA, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_REFRESH_REVOKED");

        // Device B refresh still succeeds
        HttpResponse<String> refreshB = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", devB.get("refresh_token").stringValue()
        ), null);
        assertThat(refreshB.statusCode()).isEqualTo(200);
        validateResponse(refreshB, "AuthTokenResponse");
    }

    @Test
    void changePasswordRevokesAllDeviceRefreshTokensAndUpdatesCredentials() throws Exception {
        registerUser("pwd@example.com", "OldPassword!2026", "PwdUser");
        JsonNode devA = loginUser("pwd@example.com", "OldPassword!2026");
        JsonNode devB = loginUser("pwd@example.com", "OldPassword!2026");

        // Wrong current_password rejected 401
        HttpResponse<String> wrongCur = postJson("/api/v1/auth/change-password", bodyMap(
                "current_password", "NotTheCurrentPwd",
                "new_password", "NewPassword!2026"
        ), devA.get("access_token").stringValue());
        assertThat(wrongCur.statusCode()).isEqualTo(401);
        assertThat(validateResponse(wrongCur, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_INVALID_CREDENTIALS");

        // Correct current_password updates hash and revokes ALL sessions
        HttpResponse<String> changeRes = postJson("/api/v1/auth/change-password", bodyMap(
                "current_password", "OldPassword!2026",
                "new_password", "NewPassword!2026"
        ), devA.get("access_token").stringValue());
        assertThat(changeRes.statusCode()).isEqualTo(200);
        JsonNode changeBody = validateResponse(changeRes, "ChangePasswordResponse");
        assertThat(changeBody.get("ok").booleanValue()).isTrue();
        assertThat(changeBody.get("revoked_all_sessions").booleanValue()).isTrue();

        // Both Device A and Device B refresh tokens are revoked
        HttpResponse<String> refreshA = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", devA.get("refresh_token").stringValue()
        ), null);
        assertThat(refreshA.statusCode()).isEqualTo(401);
        assertThat(validateResponse(refreshA, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_REFRESH_REVOKED");

        HttpResponse<String> refreshB = postJson("/api/v1/auth/refresh", bodyMap(
                "refresh_token", devB.get("refresh_token").stringValue()
        ), null);
        assertThat(refreshB.statusCode()).isEqualTo(401);
        assertThat(validateResponse(refreshB, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_REFRESH_REVOKED");

        // Old password fails, new password succeeds
        HttpResponse<String> oldLogin = postJson("/api/v1/auth/login", bodyMap(
                "email", "pwd@example.com",
                "password", "OldPassword!2026"
        ), null);
        assertThat(oldLogin.statusCode()).isEqualTo(401);

        loginUser("pwd@example.com", "NewPassword!2026");
    }

    @Test
    void concurrentRefreshTokenRotationAllowsAtMostOneWinner() throws Exception {
        JsonNode reg = registerUser("race@example.com", "RacePass!2026", "RaceUser");
        String refreshToken = reg.get("refresh_token").stringValue();

        CountDownLatch ready = new CountDownLatch(2);
        CountDownLatch start = new CountDownLatch(1);
        try (ExecutorService pool = Executors.newFixedThreadPool(2)) {
            Callable<Integer> attempt = () -> {
                ready.countDown();
                start.await();
                return postJson("/api/v1/auth/refresh", bodyMap("refresh_token", refreshToken), null).statusCode();
            };
            Future<Integer> f1 = pool.submit(attempt);
            Future<Integer> f2 = pool.submit(attempt);
            ready.await();
            start.countDown();

            List<Integer> statuses = List.of(f1.get(), f2.get());
            assertThat(statuses).containsExactlyInAnyOrder(200, 401);
        }
    }
}
