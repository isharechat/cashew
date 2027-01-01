package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

class MetaEndpointTest extends AbstractIntegrationTest {

    @Test
    void getMetaWithoutAuthReturnsHealthyInstanceMetadataMatchingOpenApiSchema() throws Exception {
        UUID dbInstanceId = jdbcClient.sql("SELECT instance_id FROM app_meta WHERE singleton_id = 1")
                .query(UUID.class)
                .single();

        HttpResponse<String> response = get("/api/v1/meta", null);

        assertThat(response.statusCode()).isEqualTo(200);
        JsonNode body = validateResponse(response, "MetaResponse");
        assertThat(body.get("instance_id").stringValue()).isEqualTo(dbInstanceId.toString());
        assertThat(body.get("protocol_version").intValue()).isEqualTo(1);
        assertThat(body.get("minimum_client_version").stringValue()).isEqualTo("1.1.0");
        assertThat(body.get("sync_epoch").isString()).isTrue();
        assertThat(body.get("sync_epoch").stringValue()).isEqualTo("1");
        assertThat(body.get("health").stringValue()).isEqualTo("ok");
        assertThat(body.get("timezone").stringValue()).isEqualTo("Asia/Shanghai");
        assertThat(body.get("currency").stringValue()).isEqualTo("CNY");
        assertThat(body.get("open_registration").booleanValue()).isFalse();
    }

    @Test
    void getMetaSerializesMaxInt64SyncEpochAsCanonicalDecimalString() throws Exception {
        jdbcClient.sql("UPDATE app_meta SET sync_epoch = 9223372036854775807 WHERE singleton_id = 1")
                .update();

        HttpResponse<String> response = get("/api/v1/meta", null);

        assertThat(response.statusCode()).isEqualTo(200);
        JsonNode body = validateResponse(response, "MetaResponse");
        assertThat(body.get("sync_epoch").isString()).isTrue();
        assertThat(body.get("sync_epoch").stringValue()).isEqualTo("9223372036854775807");
    }
}
