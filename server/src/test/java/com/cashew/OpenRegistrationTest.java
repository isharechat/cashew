package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;

import static org.assertj.core.api.Assertions.assertThat;

@TestPropertySource(properties = {
        "cashew.auth.open-registration=true"
})
class OpenRegistrationTest extends AbstractIntegrationTest {

    @Test
    void openRegistrationAllowsSignupWithoutInviteCodeAndAdvertisesFlagInMeta() throws Exception {
        HttpResponse<String> metaRes = get("/api/v1/meta", null);
        assertThat(metaRes.statusCode()).isEqualTo(200);
        JsonNode metaBody = validateResponse(metaRes, "MetaResponse");
        assertThat(metaBody.get("open_registration").booleanValue()).isTrue();

        HttpResponse<String> regRes = postJson("/api/v1/auth/register", bodyMap(
                "email", "openuser@example.com",
                "password", "OpenPass!2026",
                "nickname", "开放注册用户"
        ), null);
        assertThat(regRes.statusCode()).isEqualTo(201);
        JsonNode regBody = validateResponse(regRes, "AuthRegisterResponse");
        assertThat(regBody.get("user").get("email").stringValue()).isEqualTo("openuser@example.com");
        assertThat(regBody.get("initial_ledger").get("ledger").get("is_initial").booleanValue()).isTrue();
    }
}
