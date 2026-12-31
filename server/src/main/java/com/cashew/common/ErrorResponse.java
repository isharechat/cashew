package com.cashew.common;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;

import java.time.OffsetDateTime;
import java.util.Map;

@JsonInclude(JsonInclude.Include.ALWAYS)
public record ErrorResponse(
        @JsonProperty("error_code") ErrorCode errorCode,
        @JsonProperty("message") String message,
        @JsonProperty("retryable") boolean retryable,
        @JsonProperty("request_id") String requestId,
        @JsonProperty("timestamp") OffsetDateTime timestamp,
        @JsonProperty("details") Map<String, Object> details
) {
}
