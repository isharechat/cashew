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
            boolean openRegistration
    ) {
    }

    public record BootstrapProperties(
            String adminEmail,
            String adminPassword,
            String adminNickname
    ) {
    }
}
