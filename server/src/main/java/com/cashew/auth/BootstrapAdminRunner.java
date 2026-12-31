package com.cashew.auth;

import com.cashew.config.CashewProperties;
import com.cashew.ledger.InitialLedgerSeeder;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Instant;
import java.util.Locale;
import java.util.UUID;

/**
 * Idempotently bootstraps the initial administrator account (along with its initial daily ledger
 * and preset 2-level categories) on first empty-database startup when bootstrap env vars are set.
 */
@Component
public class BootstrapAdminRunner implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(BootstrapAdminRunner.class);
    private static final long BOOTSTRAP_ADVISORY_LOCK_KEY = 7283910421L;

    private final CashewProperties properties;
    private final JdbcClient jdbcClient;
    private final UserRepository userRepository;
    private final InitialLedgerSeeder initialLedgerSeeder;
    private final PasswordEncoder passwordEncoder;
    private final Clock clock;

    public BootstrapAdminRunner(
            CashewProperties properties,
            JdbcClient jdbcClient,
            UserRepository userRepository,
            InitialLedgerSeeder initialLedgerSeeder,
            PasswordEncoder passwordEncoder,
            Clock clock
    ) {
        this.properties = properties;
        this.jdbcClient = jdbcClient;
        this.userRepository = userRepository;
        this.initialLedgerSeeder = initialLedgerSeeder;
        this.passwordEncoder = passwordEncoder;
        this.clock = clock;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        CashewProperties.BootstrapProperties bootstrap = properties.bootstrap();
        if (bootstrap == null
                || bootstrap.adminEmail() == null || bootstrap.adminEmail().isBlank()
                || bootstrap.adminPassword() == null || bootstrap.adminPassword().isBlank()) {
            return;
        }

        jdbcClient.sql("SELECT pg_advisory_xact_lock(:lockKey)")
                .param("lockKey", BOOTSTRAP_ADVISORY_LOCK_KEY)
                .query(Object.class)
                .single();

        if (userRepository.countAll() > 0) {
            log.info("Bootstrap admin skipped: database already contains users");
            return;
        }

        String normalizedEmail = bootstrap.adminEmail().trim().toLowerCase(Locale.ROOT);
        if (normalizedEmail.isEmpty() || normalizedEmail.length() > 254
                || !AuthService.SIMPLE_EMAIL_PATTERN.matcher(normalizedEmail).matches()) {
            throw new IllegalStateException("CASHEW_BOOTSTRAP_ADMIN_EMAIL must be a valid email address");
        }
        String rawPassword = bootstrap.adminPassword();
        if (rawPassword.isBlank() || rawPassword.length() < 8 || rawPassword.length() > 128) {
            throw new IllegalStateException("CASHEW_BOOTSTRAP_ADMIN_PASSWORD length must be between 8 and 128");
        }
        if (rawPassword.trim().toUpperCase(Locale.ROOT).startsWith("CHANGE_ME")) {
            throw new IllegalStateException("CASHEW_BOOTSTRAP_ADMIN_PASSWORD must not use the CHANGE_ME placeholder");
        }
        String nickname = (bootstrap.adminNickname() == null || bootstrap.adminNickname().isBlank())
                ? "管理员"
                : bootstrap.adminNickname().trim();
        if (nickname.length() > 64) {
            nickname = nickname.substring(0, 64);
        }

        Instant now = clock.instant();
        String passwordHash = passwordEncoder.encode(rawPassword);
        UserRecord admin = userRepository.insertUserWithSeqCounter(
                UUID.randomUUID(),
                normalizedEmail,
                passwordHash,
                nickname,
                true,
                now
        );
        initialLedgerSeeder.seedInitialDailyLedger(admin, now);
        log.info("Bootstrapped initial admin user id={} email={}", admin.id(), admin.email());
    }
}
