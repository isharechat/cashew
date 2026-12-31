package com.cashew.common;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.MDC;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.UUID;
import java.util.regex.Pattern;

@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
public class RequestIdFilter extends OncePerRequestFilter {

    public static final String HEADER_NAME = "X-Request-Id";
    public static final String ATTR_NAME = "cashew.requestId";
    private static final Pattern SAFE_REQUEST_ID = Pattern.compile("^[A-Za-z0-9._-]{1,64}$");

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        String incoming = request.getHeader(HEADER_NAME);
        String trimmed = incoming == null ? null : incoming.trim();
        String requestId = (trimmed != null && SAFE_REQUEST_ID.matcher(trimmed).matches())
                ? trimmed
                : "req-" + UUID.randomUUID();
        request.setAttribute(ATTR_NAME, requestId);
        response.setHeader(HEADER_NAME, requestId);
        MDC.put("request_id", requestId);
        try {
            filterChain.doFilter(request, response);
        } finally {
            MDC.remove("request_id");
        }
    }

    public static String currentRequestId(HttpServletRequest request) {
        if (request != null) {
            Object attr = request.getAttribute(ATTR_NAME);
            if (attr instanceof String s && !s.isBlank()) {
                return s;
            }
        }
        return "req-" + UUID.randomUUID();
    }
}
