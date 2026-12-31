package com.cashew.common;

import com.fasterxml.jackson.annotation.JsonProperty;

public record SimpleSuccessResponse(
        @JsonProperty("ok") boolean ok
) {
    public static SimpleSuccessResponse success() {
        return new SimpleSuccessResponse(true);
    }
}
