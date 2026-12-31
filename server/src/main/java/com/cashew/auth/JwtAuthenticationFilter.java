package com.cashew.auth;

import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.config.SecurityConfig;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;
import tools.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.time.Clock;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.Set;

/**
 * Verifies Bearer access JWT signature/expiry AND enforces live PostgreSQL auth_epoch,
 * instance_id, user existence, and live role checks on every protected request.
 */
@Component
public class JwtAuthenticationFilter extends OncePerRequestFilter {

    private static final Set<String> PUBLIC_PATHS = Set.of(
            "/api/v1/meta",
            "/actuator/health",
            "/api/v1/auth/register",
            "/api/v1/auth/login",
            "/api/v1/auth/refresh"
    );

    private final JwtTokenService jwtTokenService;
    private final AppMetaRepository appMetaRepository;
    private final UserRepository userRepository;
    private final ObjectMapper objectMapper;
    private final Clock clock;

    public JwtAuthenticationFilter(
            JwtTokenService jwtTokenService,
            AppMetaRepository appMetaRepository,
            UserRepository userRepository,
            ObjectMapper objectMapper,
            Clock clock
    ) {
        this.jwtTokenService = jwtTokenService;
        this.appMetaRepository = appMetaRepository;
        this.userRepository = userRepository;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return PUBLIC_PATHS.contains(request.getRequestURI());
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        String authHeader = request.getHeader("Authorization");
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            filterChain.doFilter(request, response);
            return;
        }

        String rawToken = authHeader.substring("Bearer ".length()).trim();
        if (rawToken.isEmpty()) {
            SecurityConfig.writeError(request, response, objectMapper, clock,
                    HttpServletResponse.SC_UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS, "Missing bearer token");
            return;
        }

        JwtTokenService.DecodedAccessToken decoded;
        try {
            decoded = jwtTokenService.decodeAccessToken(rawToken);
        } catch (ApiException ex) {
            SecurityConfig.writeError(request, response, objectMapper, clock,
                    ex.getStatus().value(), ex.getErrorCode(), ex.getMessage());
            return;
        }

        AppMeta liveMeta = appMetaRepository.getMeta();
        if (!liveMeta.instanceId().equals(decoded.instanceId()) || liveMeta.authEpoch() != decoded.authEpoch()) {
            SecurityConfig.writeError(request, response, objectMapper, clock,
                    HttpServletResponse.SC_UNAUTHORIZED, ErrorCode.AUTH_EPOCH_MISMATCH,
                    "Session invalidated due to auth_epoch or instance rotation");
            return;
        }

        Optional<UserRecord> userOpt = userRepository.findById(decoded.userId());
        if (userOpt.isEmpty()) {
            SecurityConfig.writeError(request, response, objectMapper, clock,
                    HttpServletResponse.SC_UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                    "Authenticated user no longer exists");
            return;
        }

        UserRecord liveUser = userOpt.get();
        if (liveUser.tokenVersion() != decoded.tokenVersion()) {
            SecurityConfig.writeError(request, response, objectMapper, clock,
                    HttpServletResponse.SC_UNAUTHORIZED, ErrorCode.AUTH_INVALID_CREDENTIALS,
                    "Session invalidated after credential update");
            return;
        }
        List<GrantedAuthority> authorities = new ArrayList<>();
        authorities.add(new SimpleGrantedAuthority("ROLE_USER"));
        if (liveUser.admin()) {
            authorities.add(new SimpleGrantedAuthority("ROLE_ADMIN"));
        }

        UsernamePasswordAuthenticationToken auth = new UsernamePasswordAuthenticationToken(
                new AuthenticatedUser(liveUser, liveMeta),
                null,
                authorities
        );
        SecurityContextHolder.getContext().setAuthentication(auth);
        filterChain.doFilter(request, response);
    }
}
