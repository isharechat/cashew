package com.cashew;

import com.cashew.auth.BootstrapAdminRunner;
import com.cashew.common.TimeFormatters;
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
        "cashew.bootstrap.admin-nickname=系统管理员",
        "cashew.auth.open-registration=false"
})
class RegistrationInviteTest extends AbstractIntegrationTest {

    @Autowired
    private BootstrapAdminRunner bootstrapAdminRunner;

    @BeforeEach
    void ensureBootstrapAdmin() {
        bootstrapAdminRunner.run(null);
    }

    private String loginAsAdmin() throws Exception {
        HttpResponse<String> loginRes = postJson("/api/v1/auth/login", bodyMap(
                "email", "Admin@Cashew.Local",
                "password", "AdminStrong!2026"
        ), null);
        assertThat(loginRes.statusCode()).isEqualTo(200);
        JsonNode loginBody = validateResponse(loginRes, "AuthTokenResponse");
        return loginBody.get("access_token").stringValue();
    }

    @Test
    void closedRegistrationRejectsMissingInvalidRevokedAndExpiredInviteCodes() throws Exception {
        String adminToken = loginAsAdmin();

        // 1. Missing invite code -> 403 AUTH_REGISTRATION_CLOSED
        HttpResponse<String> noInviteRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "alice@example.com",
                "password", "StrongPassword!2026",
                "nickname", "Alice"
        ), null);
        assertThat(noInviteRes.statusCode()).isEqualTo(403);
        JsonNode noInviteErr = validateResponse(noInviteRes, "ErrorResponse");
        assertThat(noInviteErr.get("error_code").stringValue()).isEqualTo("AUTH_REGISTRATION_CLOSED");
        assertThat(noInviteErr.get("retryable").booleanValue()).isFalse();

        // 2. Nonexistent invite code -> 403 AUTH_INVITE_INVALID
        HttpResponse<String> badInviteRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "alice@example.com",
                "password", "StrongPassword!2026",
                "nickname", "Alice",
                "invite_code", "NON-EXISTENT-CODE"
        ), null);
        assertThat(badInviteRes.statusCode()).isEqualTo(403);
        JsonNode badInviteErr = validateResponse(badInviteRes, "ErrorResponse");
        assertThat(badInviteErr.get("error_code").stringValue()).isEqualTo("AUTH_INVITE_INVALID");

        // 3. Admin creates invite, lists it, revokes it -> register with revoked invite rejected
        HttpResponse<String> createRes = postJson("/api/v1/admin/registration-invites", bodyMap(
                "note", "家庭成员邀请",
                "expires_at", null
        ), adminToken);
        assertThat(createRes.statusCode()).isEqualTo(201);
        JsonNode createdInvite = validateResponse(createRes, "RegistrationInviteDto");
        String inviteId = createdInvite.get("id").stringValue();
        String inviteCode = createdInvite.get("code").stringValue();
        assertThat(createdInvite.get("used_count").intValue()).isEqualTo(0);
        assertThat(createdInvite.get("revoked_at").isNull()).isTrue();

        HttpResponse<String> listRes = get("/api/v1/admin/registration-invites", adminToken);
        assertThat(listRes.statusCode()).isEqualTo(200);
        JsonNode listBody = validateResponse(listRes, "RegistrationInviteListResponse");
        assertThat(listBody.get("invites")).hasSize(1);
        assertThat(listBody.get("invites").get(0).get("code").stringValue()).isEqualTo(inviteCode);

        HttpResponse<String> revokeRes = postEmpty("/api/v1/admin/registration-invites/" + inviteId + "/revoke", adminToken);
        assertThat(revokeRes.statusCode()).isEqualTo(200);
        JsonNode revokedInvite = validateResponse(revokeRes, "RegistrationInviteDto");
        assertThat(revokedInvite.get("revoked_at").isNull()).isFalse();

        HttpResponse<String> revokedRegRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "alice@example.com",
                "password", "StrongPassword!2026",
                "nickname", "Alice",
                "invite_code", inviteCode
        ), null);
        assertThat(revokedRegRes.statusCode()).isEqualTo(403);
        assertThat(validateResponse(revokedRegRes, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_INVITE_INVALID");

        // 4. Expiring invite becomes invalid after expiration timestamp
        Instant now = Instant.parse("2026-03-01T08:00:00Z");
        mutableClock.freezeAt(now);
        String freshAdminToken = loginAsAdmin();
        HttpResponse<String> expCreateRes = postJson("/api/v1/admin/registration-invites", bodyMap(
                "note", "短期邀请",
                "expires_at", TimeFormatters.toBizOffsetDateTime(now.plus(Duration.ofHours(1))).toString()
        ), freshAdminToken);
        assertThat(expCreateRes.statusCode()).isEqualTo(201);
        String expCode = validateResponse(expCreateRes, "RegistrationInviteDto").get("code").stringValue();

        mutableClock.advanceBy(Duration.ofHours(2));
        HttpResponse<String> expiredRegRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "alice@example.com",
                "password", "StrongPassword!2026",
                "nickname", "Alice",
                "invite_code", expCode
        ), null);
        assertThat(expiredRegRes.statusCode()).isEqualTo(403);
        assertThat(validateResponse(expiredRegRes, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_INVITE_INVALID");
    }

    @Test
    void validInviteRegistersUserAtomicallyWithInitialLedgerPresetCategoriesAndRemainsReusable() throws Exception {
        String adminToken = loginAsAdmin();
        HttpResponse<String> createRes = postJson("/api/v1/admin/registration-invites", bodyMap(
                "note", "可复用邀请码"
        ), adminToken);
        assertThat(createRes.statusCode()).isEqualTo(201);
        String inviteCode = validateResponse(createRes, "RegistrationInviteDto").get("code").stringValue();

        // Register Alice with mixed-case email and surrounding whitespace
        HttpResponse<String> aliceRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "  Alice@Example.com  ",
                "password", "AlicePass!2026",
                "nickname", "钱小满用户",
                "invite_code", inviteCode
        ), null);
        assertThat(aliceRes.statusCode()).isEqualTo(201);
        assertThat(aliceRes.body()).doesNotContain("AlicePass!2026").doesNotContain("password_hash").doesNotContain("{bcrypt}");
        JsonNode aliceBody = validateResponse(aliceRes, "AuthRegisterResponse");

        assertThat(aliceBody.get("token_type").stringValue()).isEqualTo("Bearer");
        assertThat(aliceBody.get("sync_epoch").stringValue()).isEqualTo("1");
        assertThat(aliceBody.get("auth_epoch").stringValue()).isEqualTo("1");
        assertThat(aliceBody.get("user").get("email").stringValue()).isEqualTo("alice@example.com");
        assertThat(aliceBody.get("user").get("is_admin").booleanValue()).isFalse();

        JsonNode initialLedger = aliceBody.get("initial_ledger");
        UUID ledgerId = UUID.fromString(initialLedger.get("ledger").get("id").stringValue());
        assertThat(initialLedger.get("ledger").get("name").stringValue()).isEqualTo("日常账本");
        assertThat(initialLedger.get("ledger").get("ledger_type").stringValue()).isEqualTo("daily");
        assertThat(initialLedger.get("ledger").get("cover_key").stringValue()).isEqualTo("cover_electric_blue");
        assertThat(initialLedger.get("ledger").get("is_initial").booleanValue()).isTrue();
        assertThat(initialLedger.get("ledger").get("ledger_version").stringValue()).isEqualTo("1");
        assertThat(initialLedger.get("ledger").get("content_epoch").stringValue()).isEqualTo("1");
        assertThat(initialLedger.get("membership").get("role").stringValue()).isEqualTo("owner");
        assertThat(initialLedger.get("membership").get("status").stringValue()).isEqualTo("active");
        assertThat(initialLedger.get("membership").get("membership_epoch").stringValue()).isEqualTo("1");

        // Verify preset 2-level categories were atomically seeded for Alice's initial ledger
        Long rootCount = jdbcClient.sql("SELECT COUNT(*) FROM categories WHERE ledger_id = :id AND parent_id IS NULL")
                .param("id", ledgerId).query(Long.class).single();
        Long childCount = jdbcClient.sql("SELECT COUNT(*) FROM categories WHERE ledger_id = :id AND parent_id IS NOT NULL")
                .param("id", ledgerId).query(Long.class).single();
        assertThat(rootCount).isGreaterThanOrEqualTo(8L);
        assertThat(childCount).isGreaterThanOrEqualTo(8L);

        // Duplicate email (case-insensitive) -> 409 AUTH_EMAIL_ALREADY_EXISTS and invite used_count NOT incremented
        HttpResponse<String> dupRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "ALICE@EXAMPLE.COM",
                "password", "AnotherPass!2026",
                "nickname", "Duplicate",
                "invite_code", inviteCode
        ), null);
        assertThat(dupRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(dupRes, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_EMAIL_ALREADY_EXISTS");

        // Same invite code is reusable by Bob
        HttpResponse<String> bobRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "bob@example.com",
                "password", "BobPass!2026",
                "nickname", "Bob",
                "invite_code", inviteCode
        ), null);
        assertThat(bobRes.statusCode()).isEqualTo(201);
        validateResponse(bobRes, "AuthRegisterResponse");

        // Verify used_count == 2 (not 3!)
        HttpResponse<String> listRes = get("/api/v1/admin/registration-invites", adminToken);
        JsonNode listBody = validateResponse(listRes, "RegistrationInviteListResponse");
        assertThat(listBody.get("invites").get(0).get("used_count").intValue()).isEqualTo(2);
    }

    @Test
    void nonAdminCannotAccessRegistrationInviteAdminEndpoints() throws Exception {
        String adminToken = loginAsAdmin();
        HttpResponse<String> createRes = postJson("/api/v1/admin/registration-invites", bodyMap(), adminToken);
        JsonNode invite = validateResponse(createRes, "RegistrationInviteDto");
        String inviteId = invite.get("id").stringValue();
        String inviteCode = invite.get("code").stringValue();

        HttpResponse<String> regRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "member@example.com",
                "password", "MemberPass!2026",
                "nickname", "普通成员",
                "invite_code", inviteCode
        ), null);
        assertThat(regRes.statusCode()).isEqualTo(201);
        String userToken = validateResponse(regRes, "AuthRegisterResponse").get("access_token").stringValue();

        HttpResponse<String> listForbidden = get("/api/v1/admin/registration-invites", userToken);
        assertThat(listForbidden.statusCode()).isEqualTo(403);
        JsonNode err1 = validateResponse(listForbidden, "ErrorResponse");
        assertThat(err1.get("error_code").stringValue()).isEqualTo("AUTH_FORBIDDEN");
        assertThat(err1.get("details").isNull()).isTrue();

        HttpResponse<String> createForbidden = postJson("/api/v1/admin/registration-invites", bodyMap(), userToken);
        assertThat(createForbidden.statusCode()).isEqualTo(403);
        assertThat(validateResponse(createForbidden, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_FORBIDDEN");

        HttpResponse<String> revokeForbidden = postEmpty("/api/v1/admin/registration-invites/" + inviteId + "/revoke", userToken);
        assertThat(revokeForbidden.statusCode()).isEqualTo(403);
        assertThat(validateResponse(revokeForbidden, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("AUTH_FORBIDDEN");

        // Admin revoking non-existent invite returns 404 RESOURCE_NOT_FOUND
        HttpResponse<String> notFoundRevoke = postEmpty(
                "/api/v1/admin/registration-invites/" + UUID.randomUUID() + "/revoke", adminToken);
        assertThat(notFoundRevoke.statusCode()).isEqualTo(404);
        assertThat(validateResponse(notFoundRevoke, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("RESOURCE_NOT_FOUND");
    }

    @Test
    void invalidPayloadAndUnknownPropertiesReturn400ValidationFailed() throws Exception {
        // Password too short (< 8 chars)
        HttpResponse<String> shortPwd = postJson("/api/v1/auth/register", bodyMap(
                "email", "short@example.com",
                "password", "1234567",
                "nickname", "Short"
        ), null);
        assertThat(shortPwd.statusCode()).isEqualTo(400);
        assertThat(validateResponse(shortPwd, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("VALIDATION_FAILED");

        // Extra unknown property rejected (OpenAPI additionalProperties: false)
        HttpResponse<String> extraField = postJson("/api/v1/auth/register", bodyMap(
                "email", "extra@example.com",
                "password", "ValidPass!2026",
                "nickname", "Extra",
                "is_admin", true
        ), null);
        assertThat(extraField.statusCode()).isEqualTo(400);
        assertThat(validateResponse(extraField, "ErrorResponse").get("error_code").stringValue())
                .isEqualTo("VALIDATION_FAILED");
    }
}
