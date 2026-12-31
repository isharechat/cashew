package com.cashew.common;

import org.springframework.http.HttpStatus;

import java.util.Map;

public class ApiException extends RuntimeException {

    private final HttpStatus status;
    private final ErrorCode errorCode;
    private final boolean retryable;
    private final Map<String, Object> details;

    public ApiException(HttpStatus status, ErrorCode errorCode, String message) {
        this(status, errorCode, message, false, null);
    }

    public ApiException(HttpStatus status, ErrorCode errorCode, String message, boolean retryable) {
        this(status, errorCode, message, retryable, null);
    }

    public ApiException(HttpStatus status, ErrorCode errorCode, String message, boolean retryable, Map<String, Object> details) {
        super(message);
        this.status = status;
        this.errorCode = errorCode;
        this.retryable = retryable;
        this.details = details;
    }

    public HttpStatus getStatus() {
        return status;
    }

    public ErrorCode getErrorCode() {
        return errorCode;
    }

    public boolean isRetryable() {
        return retryable;
    }

    public Map<String, Object> getDetails() {
        return details;
    }
}
