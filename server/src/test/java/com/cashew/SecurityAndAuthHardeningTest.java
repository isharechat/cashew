package com.cashew;

import com.cashew.auth.JwtTokenService;
import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestMethodOrder;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.net.URI;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@TestPropertySource(properties = {
        "cashew.auth.open-registration=true",
        "cashew.auth.rate-limit-enabled=true",
        "cashew.auth.rate-limit-max-per-minute=15"
})
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class SecurityAndAuthHardeningTest extends AbstractIntegrationTest {

    @Test
    @Order(1)
    void passwordsOver72Utf8BytesWorkEndToEndWithoutBcryptCrash() throws Exception {
        // 30 Chinese characters = 90 UTF-8 bytes (> 72-byte BCrypt limit), well within 8..128 chars
        String longChinesePwd = "金小满安全记账超长中文密码测试零一二三四五六七八九十零一二三四";
        assertThat(longChinesePwd.length()).isBetween(8, 128);
        assertThat(longChinesePwd.getBytes(java.nio.charset.StandardCharsets.UTF_8).length).isGreaterThan(72);

        HttpResponse<String> reg = postJson("/api/v1/auth/register", bodyMap(
                "email", "longpwd@example.com",
                "password", longChinesePwd,
                "nickname", "超长密码用户"
        ), null);
        assertThat(reg.statusCode()).as(reg.body()).isEqualTo(201);
        JsonNode regBody = validateResponse(reg, "AuthRegisterResponse");

        HttpResponse<String> login = postJson("/api/v1/auth/login", bodyMap(
                "email", "longpwd@example.com",
                "password", longChinesePwd
        ), null);
        assertThat(login.statusCode()).isEqualTo(200);
        String access = validateResponse(login, "AuthTokenResponse").get("access_token").stringValue();

        String newLongAsciiPwd = "A".repeat(40) + "b".repeat(40) + "9!@#";
        assertThat(newLongAsciiPwd.length()).isEqualTo(84);
        HttpResponse<String> changed = postJson("/api/v1/auth/change-password", bodyMap(
                "current_password", longChinesePwd,
                "new_password", newLongAsciiPwd
        ), access);
        assertThat(changed.statusCode()).isEqualTo(200);

        // Old access token MUST be invalidated IMMEDIATELY by token_version bump (no waiting 15m TTL)
        HttpResponse<String> staleMe = get("/api/v1/auth/me", access);
        assertThat(staleMe.statusCode()).isEqualTo(401);
        validateResponse(staleMe, "ErrorResponse");

        // Fresh login with new 84-char password succeeds
        HttpResponse<String> relogin = postJson("/api/v1/auth/login", bodyMap(
                "email", "longpwd@example.com",
                "password", newLongAsciiPwd
        ), null);
        assertThat(relogin.statusCode()).isEqualTo(200);
    }

    @Test
    @Order(2)
    void concurrentRefreshAndChangePasswordNeverLeavesSurvivingRefreshToken() throws Exception {
        HttpResponse<String> reg = postJson("/api/v1/auth/register", bodyMap(
                "email", "race-pwd@example.com",
                "password", "OldPass!2026",
                "nickname", "RacePwd"
        ), null);
        assertThat(reg.statusCode()).isEqualTo(201);
        JsonNode regBody = validateResponse(reg, "AuthRegisterResponse");
        String access = regBody.get("access_token").stringValue();
        String refresh = regBody.get("refresh_token").stringValue();

        CountDownLatch ready = new CountDownLatch(2);
        CountDownLatch start = new CountDownLatch(1);
        try (ExecutorService pool = Executors.newFixedThreadPool(2)) {
            Future<HttpResponse<String>> changeFuture = pool.submit((Callable<HttpResponse<String>>) () -> {
                ready.countDown();
                start.await();
                return postJson("/api/v1/auth/change-password", bodyMap(
                        "current_password", "OldPass!2026",
                        "new_password", "NewPass!2026"
                ), access);
            });
            Future<HttpResponse<String>> refreshFuture = pool.submit((Callable<HttpResponse<String>>) () -> {
                ready.countDown();
                start.await();
                return postJson("/api/v1/auth/refresh", bodyMap("refresh_token", refresh), null);
            });
            ready.await();
            start.countDown();
            HttpResponse<String> changeRes = changeFuture.get();
            HttpResponse<String> refreshRes = refreshFuture.get();

            assertThat(changeRes.statusCode()).isEqualTo(200);
            if (refreshRes.statusCode() == 200) {
                // If refresh committed BEFORE changePassword locked users, changePassword MUST have revoked the rotated token too!
                String rotatedRefresh = parseJson(refreshRes.body()).get("refresh_token").stringValue();
                HttpResponse<String> tryRotated = postJson("/api/v1/auth/refresh", bodyMap(
                        "refresh_token", rotatedRefresh
                ), null);
                assertThat(tryRotated.statusCode()).isEqualTo(401);
            } else {
                assertThat(refreshRes.statusCode()).isEqualTo(401);
            }
        }
    }

    @Test
    @Order(3)
    void requestIdSanitizationAndMethodNotAllowedMappingAndJwtSecretValidation() throws Exception {
        // Malicious X-Request-Id with spaces / punctuation / >64 chars is replaced with safe req-<uuid>
        HttpRequest dirtyReq = HttpRequest.newBuilder()
                .uri(URI.create(baseUrl("/api/v1/meta")))
                .header("X-Request-Id", "evil space <script> injected")
                .GET()
                .build();
        HttpResponse<String> metaRes = httpClient.send(dirtyReq, HttpResponse.BodyHandlers.ofString());
        assertThat(metaRes.statusCode()).isEqualTo(200);
        String echoed = metaRes.headers().firstValue("X-Request-Id").orElse("");
        assertThat(echoed).startsWith("req-").doesNotContain("evil");

        // Authenticated wrong HTTP method returns 405 VALIDATION_FAILED (not 500)
        HttpResponse<String> reg = postJson("/api/v1/auth/register", bodyMap(
                "email", "method405@example.com",
                "password", "ValidPass!2026",
                "nickname", "Method405"
        ), null);
        assertThat(reg.statusCode()).isEqualTo(201);
        String access = parseJson(reg.body()).get("access_token").stringValue();

        HttpResponse<String> postMe = postEmpty("/api/v1/auth/me", access);
        assertThat(postMe.statusCode()).isEqualTo(405);
        JsonNode err = validateResponse(postMe, "ErrorResponse");
        assertThat(err.get("error_code").stringValue()).isEqualTo("VALIDATION_FAILED");
        assertThat(err.get("retryable").booleanValue()).isFalse();

        // Placeholder / low-entropy JWT secrets rejected at startup validation
        assertThatThrownBy(() -> JwtTokenService.validateJwtSecret("CHANGE_ME_AT_LEAST_32_BYTES_RANDOM_SECRET_KEY"))
                .isInstanceOf(IllegalStateException.class);
        assertThatThrownBy(() -> JwtTokenService.validateJwtSecret(" ".repeat(48)))
                .isInstanceOf(IllegalStateException.class);
        assertThatThrownBy(() -> JwtTokenService.validateJwtSecret("a".repeat(48)))
                .isInstanceOf(IllegalStateException.class);
    }

    @Test
    @Order(99)
    void authRateLimitReturns429AfterExceedingWindowQuota() throws Exception {
        int lastStatus = 0;
        for (int i = 0; i < 16; i++) {
            HttpResponse<String> res = postJson("/api/v1/auth/login", bodyMap(
                    "email", "ratelimit@example.com",
                    "password", "WrongPass!2026"
            ), null);
            lastStatus = res.statusCode();
            if (lastStatus == 429) {
                validateResponse(res, "ErrorResponse");
                break;
            }
        }
        assertThat(lastStatus).isEqualTo(429);
    }
}
