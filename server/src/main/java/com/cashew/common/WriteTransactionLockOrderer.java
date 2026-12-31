package com.cashew.common;

import com.cashew.account.AccountRecord;
import com.cashew.account.AccountRepository;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.Collection;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import java.util.function.Function;
import java.util.function.Supplier;

/**
 * Unified write-transaction lock orderer enforcing docs/design.md §6.1 & dual-domain-constraints.md §4:
 *
 * 1. SET LOCAL lock_timeout = '5s'
 * 2. Lock affected accounts rows in ascending account_id order
 * 3. Lock affected user_seq_counters rows in ascending user_id order
 * 4. Lock affected ledger_seq_counters rows in ascending ledger_id order
 *
 * If lock-time revalidation discovers an earlier-order entity was missing from the lock set,
 * callers throw {@link LockSetChangedException}; this orderer rolls back the transaction
 * completely and retries from step 1 with a refreshed lock plan — NEVER acquiring locks out of order.
 */
@Component
public class WriteTransactionLockOrderer {

    public static final int MAX_RETRIES = 3;
    static final long BASE_RETRY_BACKOFF_MS = 25L;
    static final long MAX_RETRY_BACKOFF_MS = 200L;
    private static final Comparator<UUID> CANONICAL_UUID_ORDER = Comparator.comparing(UUID::toString);

    private final JdbcClient jdbcClient;
    private final AccountRepository accountRepository;
    private final TransactionTemplate requiresNewTxTemplate;

    public WriteTransactionLockOrderer(
            JdbcClient jdbcClient,
            AccountRepository accountRepository,
            PlatformTransactionManager transactionManager
    ) {
        this.jdbcClient = jdbcClient;
        this.accountRepository = accountRepository;
        this.requiresNewTxTemplate = new TransactionTemplate(transactionManager);
        this.requiresNewTxTemplate.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    public <T> T execute(Supplier<LockPlan> planSupplier, Function<LockedResources, T> work) {
        for (int attempt = 1; attempt <= MAX_RETRIES; attempt++) {
            LockPlan plan = planSupplier.get();
            try {
                return requiresNewTxTemplate.execute(status -> {
                    try {
                        LockedResources locked = acquireAll(plan);
                        return work.apply(locked);
                    } catch (LockSetChangedException ex) {
                        status.setRollbackOnly();
                        throw ex;
                    }
                });
            } catch (LockSetChangedException ex) {
                if (attempt == MAX_RETRIES) {
                    throw new ApiException(
                            org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE,
                            ErrorCode.LOCK_TIMEOUT,
                            "Concurrent lock set changed repeatedly, please retry",
                            true
                    );
                }
                // The transaction has already rolled back and released all DB locks here.
                sleepBeforeRetry(attempt);
            }
        }
        throw new IllegalStateException("Unreachable");
    }

    /**
     * Bounded randomized backoff (1..exponential cap ms) used between complete transaction attempts.
     */
    static long computeRetryDelayMillis(int failedAttempt) {
        int shift = Math.max(0, Math.min(failedAttempt - 1, 16));
        long cap = Math.min(MAX_RETRY_BACKOFF_MS, BASE_RETRY_BACKOFF_MS << shift);
        return ThreadLocalRandom.current().nextLong(1L, cap + 1L);
    }

    private static void sleepBeforeRetry(int failedAttempt) {
        long delayMillis = computeRetryDelayMillis(failedAttempt);
        try {
            Thread.sleep(delayMillis);
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            throw new ApiException(
                    org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE,
                    ErrorCode.LOCK_TIMEOUT,
                    "Interrupted while retrying after concurrent lock set change",
                    true
            );
        }
    }

    private LockedResources acquireAll(LockPlan plan) {
        jdbcClient.sql("SET LOCAL lock_timeout = '5s'").update();

        // Order ①: accounts rows ascending by canonical UUID string (matches PG UUID ordering)
        List<UUID> sortedAccountIds = plan.accountIds().stream()
                .distinct()
                .sorted(CANONICAL_UUID_ORDER)
                .toList();
        Map<UUID, AccountRecord> lockedAccounts = new LinkedHashMap<>();
        for (UUID accountId : sortedAccountIds) {
            accountRepository.findByIdForUpdate(accountId)
                    .ifPresent(acc -> lockedAccounts.put(accountId, acc));
        }

        // Order ②: user_seq_counters rows ascending by user_id
        List<UUID> sortedUserIds = plan.userIds().stream()
                .distinct()
                .sorted(CANONICAL_UUID_ORDER)
                .toList();
        Map<UUID, Long> lockedUserSeqs = new LinkedHashMap<>();
        for (UUID userId : sortedUserIds) {
            jdbcClient.sql("""
                    INSERT INTO user_seq_counters (user_id, current_seq, updated_at)
                    VALUES (:userId, 0, NOW())
                    ON CONFLICT (user_id) DO NOTHING
                    """).param("userId", userId).update();
            long current = jdbcClient.sql("""
                    SELECT current_seq FROM user_seq_counters
                    WHERE user_id = :userId
                    FOR UPDATE
                    """).param("userId", userId).query(Long.class).single();
            lockedUserSeqs.put(userId, current);
        }

        // Order ③: ledger_seq_counters rows ascending by ledger_id
        List<UUID> sortedLedgerIds = plan.ledgerIds().stream()
                .distinct()
                .sorted(CANONICAL_UUID_ORDER)
                .toList();
        Map<UUID, Long> lockedLedgerSeqs = new LinkedHashMap<>();
        for (UUID ledgerId : sortedLedgerIds) {
            jdbcClient.sql("""
                    SELECT current_seq FROM ledger_seq_counters
                    WHERE ledger_id = :ledgerId
                    FOR UPDATE
                    """).param("ledgerId", ledgerId).query(Long.class).optional()
                    .ifPresent(seq -> lockedLedgerSeqs.put(ledgerId, seq));
        }

        return new LockedResources(
                jdbcClient,
                Set.copyOf(sortedAccountIds),
                Set.copyOf(sortedLedgerIds),
                lockedAccounts,
                lockedUserSeqs,
                lockedLedgerSeqs
        );
    }

    public record LockPlan(Set<UUID> accountIds, Set<UUID> userIds, Set<UUID> ledgerIds) {
        public static LockPlan of(Collection<UUID> accounts, Collection<UUID> users, Collection<UUID> ledgers) {
            Set<UUID> accs = new LinkedHashSet<>();
            if (accounts != null) {
                for (UUID id : accounts) {
                    if (id != null) accs.add(id);
                }
            }
            Set<UUID> usrs = new LinkedHashSet<>();
            if (users != null) {
                for (UUID id : users) {
                    if (id != null) usrs.add(id);
                }
            }
            Set<UUID> ldgs = new LinkedHashSet<>();
            if (ledgers != null) {
                for (UUID id : ledgers) {
                    if (id != null) ldgs.add(id);
                }
            }
            return new LockPlan(accs, usrs, ldgs);
        }
    }

    public static final class LockSetChangedException extends RuntimeException {
        public LockSetChangedException(String message) {
            super(message);
        }
    }

    public static final class LockedResources {
        private final JdbcClient jdbcClient;
        private final Set<UUID> plannedAccountIds;
        private final Set<UUID> plannedLedgerIds;
        private final Map<UUID, AccountRecord> accounts;
        private final Map<UUID, Long> accountBalanceVersions;
        private final Map<UUID, Long> userSeqs;
        private final Map<UUID, Long> ledgerSeqs;

        LockedResources(
                JdbcClient jdbcClient,
                Set<UUID> plannedAccountIds,
                Set<UUID> plannedLedgerIds,
                Map<UUID, AccountRecord> accounts,
                Map<UUID, Long> userSeqs,
                Map<UUID, Long> ledgerSeqs
        ) {
            this.jdbcClient = jdbcClient;
            this.plannedAccountIds = plannedAccountIds;
            this.plannedLedgerIds = plannedLedgerIds;
            this.accounts = accounts;
            this.accountBalanceVersions = new LinkedHashMap<>();
            for (var e : accounts.entrySet()) {
                this.accountBalanceVersions.put(e.getKey(), e.getValue().accountBalanceVersion());
            }
            this.userSeqs = userSeqs;
            this.ledgerSeqs = ledgerSeqs;
        }

        public AccountRecord account(UUID accountId) {
            return accounts.get(accountId);
        }

        public boolean wasAccountPlanned(UUID accountId) {
            return plannedAccountIds.contains(accountId);
        }

        public boolean wasLedgerPlanned(UUID ledgerId) {
            return plannedLedgerIds.contains(ledgerId);
        }

        public boolean hasLockedAccount(UUID accountId) {
            return accounts.containsKey(accountId);
        }

        public boolean hasLockedUser(UUID userId) {
            return userSeqs.containsKey(userId);
        }

        public boolean hasLockedLedger(UUID ledgerId) {
            return ledgerSeqs.containsKey(ledgerId);
        }

        public long incrementUserSeq(UUID userId, Instant now) {
            Long current = userSeqs.get(userId);
            if (current == null) {
                throw new LockSetChangedException("user_seq_counter not locked for user " + userId);
            }
            long next = current + 1L;
            jdbcClient.sql("""
                    UPDATE user_seq_counters
                    SET current_seq = :next, updated_at = :now
                    WHERE user_id = :userId
                    """).param("next", next).param("now", Timestamp.from(now)).param("userId", userId).update();
            userSeqs.put(userId, next);
            return next;
        }

        public long incrementLedgerSeq(UUID ledgerId, Instant now) {
            Long current = ledgerSeqs.get(ledgerId);
            if (current == null) {
                throw new LockSetChangedException("ledger_seq_counter not locked for ledger " + ledgerId);
            }
            long next = current + 1L;
            jdbcClient.sql("""
                    UPDATE ledger_seq_counters
                    SET current_seq = :next, updated_at = :now
                    WHERE ledger_id = :ledgerId
                    """).param("next", next).param("now", Timestamp.from(now)).param("ledgerId", ledgerId).update();
            ledgerSeqs.put(ledgerId, next);
            return next;
        }

        public long incrementAccountBalanceVersion(UUID accountId, Instant now) {
            Long currentVersion = accountBalanceVersions.get(accountId);
            if (currentVersion == null) {
                throw new LockSetChangedException("account not locked for id " + accountId);
            }
            long nextVersion = currentVersion + 1L;
            jdbcClient.sql("""
                    UPDATE accounts
                    SET account_balance_version = :nextVersion, updated_at = :now
                    WHERE id = :id
                    """).param("nextVersion", nextVersion).param("now", Timestamp.from(now)).param("id", accountId).update();
            accountBalanceVersions.put(accountId, nextVersion);
            return nextVersion;
        }

        public long reserveUserSeqBlock(UUID userId, int count, Instant now) {
            if (count <= 0) return userSeqs.getOrDefault(userId, 0L);
            Long current = userSeqs.get(userId);
            if (current == null) {
                throw new LockSetChangedException("user_seq_counter not locked for user " + userId);
            }
            long start = current + 1L;
            long end = current + count;
            jdbcClient.sql("""
                    UPDATE user_seq_counters
                    SET current_seq = :next, updated_at = :now
                    WHERE user_id = :userId
                    """).param("next", end).param("now", Timestamp.from(now)).param("userId", userId).update();
            userSeqs.put(userId, end);
            return start;
        }

        public long reserveLedgerSeqBlock(UUID ledgerId, int count, Instant now) {
            if (count <= 0) return ledgerSeqs.getOrDefault(ledgerId, 0L);
            Long current = ledgerSeqs.get(ledgerId);
            if (current == null) {
                throw new LockSetChangedException("ledger_seq_counter not locked for ledger " + ledgerId);
            }
            long start = current + 1L;
            long end = current + count;
            jdbcClient.sql("""
                    UPDATE ledger_seq_counters
                    SET current_seq = :next, updated_at = :now
                    WHERE ledger_id = :ledgerId
                    """).param("next", end).param("now", Timestamp.from(now)).param("ledgerId", ledgerId).update();
            ledgerSeqs.put(ledgerId, end);
            return start;
        }
    }
}
