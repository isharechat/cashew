package com.cashew.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "cashew")
public record CashewProperties(
        int protocolVersion,
        String minimumClientVersion,
        AuthProperties auth,
        BootstrapProperties bootstrap
) {
    public record AuthProperties(
            String jwtSecret,
            long accessTokenTtlSeconds,
            long refreshTokenTtlSeconds,
            boolean openRegistration,
            Boolean rateLimitEnabled,
            Integer rateLimitMaxPerMinute
    ) {
        public boolean isRateLimitEnabled() {
            return rateLimitEnabled == null || rateLimitEnabled;
        }

        public int effectiveRateLimitMaxPerMinute() {
            return (rateLimitMaxPerMinute == null || rateLimitMaxPerMinute <= 0) ? 30 : rateLimitMaxPerMinute;
        }
    }

    public record BootstrapProperties(
            String adminEmail,
            String adminPassword,
            String adminNickname
    ) {
    }
}
