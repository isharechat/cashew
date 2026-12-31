package com.cashew.auth;

import com.cashew.common.ErrorCode;
import com.cashew.config.CashewProperties;
import com.cashew.config.SecurityConfig;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;
import tools.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.time.Clock;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;

/**
 * In-memory bounded fixed-window rate limiter for brute-force sensitive endpoints
 * (login, register, refresh, ledger invite join).
 */
@Component
public class AuthRateLimitFilter extends OncePerRequestFilter {

    private static final long WINDOW_MILLIS = 60_000L;
    private static final int MAX_TRACKED_KEYS = 10_000;
    private static final Set<String> RATE_LIMITED_POST_PATHS = Set.of(
            "/api/v1/auth/login",
            "/api/v1/auth/register",
            "/api/v1/auth/refresh",
            "/api/v1/ledgers/join"
    );

    private final CashewProperties properties;
    private final ObjectMapper objectMapper;
    private final Clock clock;
    private final ConcurrentHashMap<String, WindowBucket> buckets = new ConcurrentHashMap<>();
    private final AtomicLong lastEvictAt = new AtomicLong(0L);

    public AuthRateLimitFilter(CashewProperties properties, ObjectMapper objectMapper, Clock clock) {
        this.properties = properties;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        if (properties.auth() == null || !properties.auth().isRateLimitEnabled()) {
            return true;
        }
        return !"POST".equalsIgnoreCase(request.getMethod())
                || !RATE_LIMITED_POST_PATHS.contains(request.getRequestURI());
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        long nowMs = clock.millis();
        long windowStart = nowMs / WINDOW_MILLIS;
        evictIfNeeded(nowMs, windowStart);

        String clientIp = request.getRemoteAddr() != null ? request.getRemoteAddr() : "unknown";
        String key = clientIp + "|" + request.getRequestURI();
        int limit = properties.auth().effectiveRateLimitMaxPerMinute();

        WindowBucket bucket = buckets.compute(key, (k, existing) -> {
            if (existing == null || existing.windowStart != windowStart) {
                return new WindowBucket(windowStart);
            }
            return existing;
        });

        if (bucket.count.incrementAndGet() > limit) {
            response.setHeader("Retry-After", "60");
            SecurityConfig.writeError(
                    request,
                    response,
                    objectMapper,
                    clock,
                    429,
                    ErrorCode.SERVICE_UNAVAILABLE,
                    "Too many authentication or invite requests, please retry later"
            );
            return;
        }
        filterChain.doFilter(request, response);
    }

    private void evictIfNeeded(long nowMs, long currentWindow) {
        if (buckets.size() < MAX_TRACKED_KEYS && nowMs - lastEvictAt.get() < WINDOW_MILLIS) {
            return;
        }
        if (lastEvictAt.compareAndSet(lastEvictAt.get(), nowMs)) {
            for (Map.Entry<String, WindowBucket> entry : buckets.entrySet()) {
                if (entry.getValue().windowStart < currentWindow) {
                    buckets.remove(entry.getKey(), entry.getValue());
                }
            }
            if (buckets.size() >= MAX_TRACKED_KEYS) {
                buckets.clear();
            }
        }
    }

    private static final class WindowBucket {
        final long windowStart;
        final AtomicInteger count = new AtomicInteger(0);

        WindowBucket(long windowStart) {
            this.windowStart = windowStart;
        }
    }
}
