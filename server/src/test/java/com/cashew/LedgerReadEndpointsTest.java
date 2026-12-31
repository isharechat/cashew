package com.cashew;

import com.cashew.auth.UserRepository;
import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.crypto.password.PasswordEncoder;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

class LedgerReadEndpointsTest extends AbstractIntegrationTest {

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Test
    void authenticatedMemberCanListInitialLedgerAndPresetTwoLevelCategories() throws Exception {
        String inviteCode = createAdminAndInvite();

        HttpResponse<String> registerResp = postJson("/api/v1/auth/register", bodyMap(
                "email", "alice@example.com",
                "password", "StrongPass!2026",
                "nickname", "小满",
                "invite_code", inviteCode
        ), null);
        assertThat(registerResp.statusCode()).isEqualTo(201);
        JsonNode registerBody = validateResponse(registerResp, "AuthRegisterResponse");
        String accessToken = registerBody.get("access_token").stringValue();
        String initialLedgerId = registerBody.get("initial_ledger").get("ledger").get("id").stringValue();

        HttpResponse<String> ledgersResp = get("/api/v1/ledgers", accessToken);
        assertThat(ledgersResp.statusCode()).isEqualTo(200);
        JsonNode ledgersBody = validateResponse(ledgersResp, "LedgerListResponse");
        assertThat(ledgersBody.get("ledgers").size()).isEqualTo(1);
        JsonNode first = ledgersBody.get("ledgers").get(0);
        assertThat(first.get("ledger").get("id").stringValue()).isEqualTo(initialLedgerId);
        assertThat(first.get("ledger").get("name").stringValue()).isEqualTo("日常账本");
        assertThat(first.get("ledger").get("is_initial").booleanValue()).isTrue();
        assertThat(first.get("membership").get("role").stringValue()).isEqualTo("owner");

        HttpResponse<String> categoriesResp = get("/api/v1/ledgers/" + initialLedgerId + "/categories", accessToken);
        assertThat(categoriesResp.statusCode()).isEqualTo(200);
        JsonNode categoriesBody = validateResponse(categoriesResp, "CategoryListResponse");
        JsonNode categories = categoriesBody.get("categories");
        assertThat(categories.size()).isGreaterThanOrEqualTo(20);

        List<String> rootExpenseNames = new ArrayList<>();
        List<String> childNames = new ArrayList<>();
        for (JsonNode cat : categories) {
            if (cat.get("parent_id").isNull() && "expense".equals(cat.get("kind").stringValue())) {
                rootExpenseNames.add(cat.get("name").stringValue());
            } else if (!cat.get("parent_id").isNull()) {
                childNames.add(cat.get("name").stringValue());
            }
        }
        assertThat(rootExpenseNames).contains("餐饮", "交通", "购物", "住房");
        assertThat(childNames).contains("堂食", "外卖", "咖啡", "月薪");
    }

    @Test
    void nonMemberIsForbiddenFromReadingAnotherUsersLedgerCategoriesWithoutLeakingDetails() throws Exception {
        String inviteCode = createAdminAndInvite();

        HttpResponse<String> aliceResp = postJson("/api/v1/auth/register", bodyMap(
                "email", "alice@example.com",
                "password", "StrongPass!2026",
                "nickname", "Alice",
                "invite_code", inviteCode
        ), null);
        String aliceLedgerId = parseJson(aliceResp.body())
                .get("initial_ledger").get("ledger").get("id").stringValue();

        HttpResponse<String> bobResp = postJson("/api/v1/auth/register", bodyMap(
                "email", "bob@example.com",
                "password", "StrongPass!2026",
                "nickname", "Bob",
                "invite_code", inviteCode
        ), null);
        String bobToken = parseJson(bobResp.body()).get("access_token").stringValue();

        HttpResponse<String> forbiddenResp = get("/api/v1/ledgers/" + aliceLedgerId + "/categories", bobToken);
        assertThat(forbiddenResp.statusCode()).isEqualTo(403);
        JsonNode err = validateResponse(forbiddenResp, "ErrorResponse");
        assertThat(err.get("error_code").stringValue()).isEqualTo("AUTH_FORBIDDEN");
        assertThat(err.get("details").isNull()).isTrue();
    }

    @Test
    void unauthenticatedRequestsToLedgersAndCategoriesReturn401() throws Exception {
        HttpResponse<String> ledgersResp = get("/api/v1/ledgers", null);
        assertThat(ledgersResp.statusCode()).isEqualTo(401);

        HttpResponse<String> catsResp = get("/api/v1/ledgers/" + UUID.randomUUID() + "/categories", null);
        assertThat(catsResp.statusCode()).isEqualTo(401);
    }

    private String createAdminAndInvite() throws Exception {
        userRepository.insertUserWithSeqCounter(
                UUID.randomUUID(),
                "admin@example.com",
                passwordEncoder.encode("AdminPass!2026"),
                "管理员",
                true,
                mutableClock.instant()
        );
        HttpResponse<String> loginResp = postJson("/api/v1/auth/login", bodyMap(
                "email", "admin@example.com",
                "password", "AdminPass!2026"
        ), null);
        assertThat(loginResp.statusCode()).isEqualTo(200);
        String adminToken = parseJson(loginResp.body()).get("access_token").stringValue();

        HttpResponse<String> inviteResp = postJson("/api/v1/admin/registration-invites", bodyMap(
                "expires_at", null,
                "note", "e2e-read-test"
        ), adminToken);
        assertThat(inviteResp.statusCode()).isEqualTo(201);
        return parseJson(inviteResp.body()).get("code").stringValue();
    }
}
