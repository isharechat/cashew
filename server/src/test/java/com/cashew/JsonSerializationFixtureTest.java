package com.cashew;

import com.cashew.auth.AuthDtos;
import com.cashew.common.ErrorResponse;
import com.cashew.meta.MetaResponse;
import com.cashew.support.AbstractIntegrationTest;
import com.cashew.support.OpenApiSchemaValidator;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Verifies Spring Boot Jackson 3 DTO serialization/deserialization against the shared
 * docs/contracts/fixtures/json-serialization-fixtures.json baseline (zero wire-format drift).
 */
class JsonSerializationFixtureTest extends AbstractIntegrationTest {

    @Test
    void ticket02SharedJsonFixturesRoundTripLosslesslyAndConformToOpenApi() throws Exception {
        Path fixturePath = Path.of("..", "docs", "contracts", "fixtures", "json-serialization-fixtures.json")
                .toAbsolutePath()
                .normalize();
        JsonNode root = objectMapper.readTree(Files.readString(fixturePath));
        Map<String, JsonNode> byId = new LinkedHashMap<>();
        for (JsonNode sample : root.get("samples")) {
            byId.put(sample.get("id").stringValue(), sample);
        }

        assertRoundTrip(byId.get("meta_ok"), MetaResponse.class);
        assertRoundTrip(byId.get("auth_register_request"), AuthDtos.RegisterRequest.class);
        assertRoundTrip(byId.get("auth_register_response"), AuthDtos.AuthRegisterResponse.class);
        assertRoundTrip(byId.get("error_non_retryable_reconcile_mismatch"), ErrorResponse.class);
        assertRoundTrip(byId.get("error_retryable_lock_timeout"), ErrorResponse.class);
    }

    private <T> void assertRoundTrip(JsonNode sample, Class<T> dtoClass) {
        assertThat(sample).isNotNull();
        String schemaName = sample.get("schema").stringValue();
        JsonNode expectedPayload = sample.get("payload");

        T dto = objectMapper.treeToValue(expectedPayload, dtoClass);
        String serialized = objectMapper.writeValueAsString(dto);
        JsonNode actualPayload = objectMapper.readTree(serialized);

        OpenApiSchemaValidator.assertMatchesSchema(actualPayload, schemaName);
        assertThat(actualPayload).isEqualTo(expectedPayload);
    }
}
