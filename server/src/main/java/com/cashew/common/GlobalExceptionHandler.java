package com.cashew.common;

import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.CannotAcquireLockException;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.dao.QueryTimeoutException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.servlet.resource.NoResourceFoundException;

import java.time.Clock;
import java.util.LinkedHashMap;
import java.util.Map;

@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    private final Clock clock;

    public GlobalExceptionHandler(Clock clock) {
        this.clock = clock;
    }

    @ExceptionHandler(ApiException.class)
    public ResponseEntity<ErrorResponse> handleApiException(ApiException ex, HttpServletRequest request) {
        Map<String, Object> safeDetails = ex.getErrorCode() == ErrorCode.AUTH_FORBIDDEN ? null : ex.getDetails();
        return ResponseEntity.status(ex.getStatus())
                .body(errorBody(ex.getErrorCode(), ex.getMessage(), ex.isRetryable(), request, safeDetails));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ErrorResponse> handleValidation(MethodArgumentNotValidException ex, HttpServletRequest request) {
        Map<String, Object> fieldErrors = new LinkedHashMap<>();
        for (FieldError err : ex.getBindingResult().getFieldErrors()) {
            fieldErrors.putIfAbsent(err.getField(), err.getDefaultMessage());
        }
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(errorBody(ErrorCode.VALIDATION_FAILED, "Request validation failed", false, request,
                        fieldErrors.isEmpty() ? null : fieldErrors));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<ErrorResponse> handleUnreadable(HttpMessageNotReadableException ex, HttpServletRequest request) {
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(errorBody(ErrorCode.VALIDATION_FAILED, "Invalid JSON request body", false, request, null));
    }

    @ExceptionHandler(MethodArgumentTypeMismatchException.class)
    public ResponseEntity<ErrorResponse> handleTypeMismatch(MethodArgumentTypeMismatchException ex, HttpServletRequest request) {
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(errorBody(ErrorCode.VALIDATION_FAILED, "Invalid parameter format: " + ex.getName(), false, request, null));
    }

    @ExceptionHandler(NoResourceFoundException.class)
    public ResponseEntity<ErrorResponse> handleNotFound(NoResourceFoundException ex, HttpServletRequest request) {
        return ResponseEntity.status(HttpStatus.NOT_FOUND)
                .body(errorBody(ErrorCode.RESOURCE_NOT_FOUND, "Resource not found", false, request, null));
    }

    @ExceptionHandler({CannotAcquireLockException.class, QueryTimeoutException.class})
    public ResponseEntity<ErrorResponse> handleLockTimeout(Exception ex, HttpServletRequest request) {
        log.warn("Transient lock/query timeout on {}: {}", request.getRequestURI(), ex.getMessage());
        return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                .body(errorBody(ErrorCode.LOCK_TIMEOUT, "Concurrent write lock timeout, please retry", true, request, null));
    }

    @ExceptionHandler(DataAccessResourceFailureException.class)
    public ResponseEntity<ErrorResponse> handleDbUnavailable(DataAccessResourceFailureException ex, HttpServletRequest request) {
        log.error("Database unavailable on {}", request.getRequestURI(), ex);
        return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                .body(errorBody(ErrorCode.SERVICE_UNAVAILABLE, "Database temporarily unavailable", true, request, null));
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ErrorResponse> handleUnexpected(Exception ex, HttpServletRequest request) {
        log.error("Unhandled exception on {}", request.getRequestURI(), ex);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(errorBody(ErrorCode.SERVICE_UNAVAILABLE, "Internal server error", true, request, null));
    }

    private ErrorResponse errorBody(
            ErrorCode code,
            String message,
            boolean retryable,
            HttpServletRequest request,
            Map<String, Object> details
    ) {
        return new ErrorResponse(
                code,
                message,
                retryable,
                RequestIdFilter.currentRequestId(request),
                TimeFormatters.toBizOffsetDateTime(clock.instant()),
                details
        );
    }
}
