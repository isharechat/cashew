package com.cashew.meta;

import com.fasterxml.jackson.annotation.JsonProperty;

import java.util.UUID;

public record MetaResponse(
        @JsonProperty("instance_id") UUID instanceId,
        @JsonProperty("protocol_version") int protocolVersion,
        @JsonProperty("minimum_client_version") String minimumClientVersion,
        @JsonProperty("sync_epoch") String syncEpoch,
        @JsonProperty("health") String health,
        @JsonProperty("timezone") String timezone,
        @JsonProperty("currency") String currency,
        @JsonProperty("open_registration") boolean openRegistration
) {
}
