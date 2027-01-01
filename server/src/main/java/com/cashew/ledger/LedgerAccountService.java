package com.cashew.ledger;

import com.cashew.account.AccountAdjustmentAndSplitService;
import com.cashew.account.AccountRecord;
import com.cashew.account.AccountRepository;
import com.cashew.command.OnlineCommandIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.LedgerDtos.BindLedgerAccountCommandRequest;
import com.cashew.ledger.LedgerDtos.LedgerBoundAccountCommandResponse;
import com.cashew.ledger.LedgerDtos.LedgerBoundAccountDto;
import com.cashew.ledger.LedgerDtos.LedgerBoundAccountListResponse;
import com.cashew.ledger.LedgerDtos.UnbindLedgerAccountCommandRequest;
import com.cashew.meta.AppMetaRepository;
import com.cashew.transaction.TransactionRepository;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.sql.Date;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

@Service
public class LedgerAccountService {

    private final JdbcClient db;
    private final AppMetaRepository meta;
    private final TransactionRepository transactions;
    private final AccountRepository accountRepository;
    private final AccountAdjustmentAndSplitService balanceService;
    private final WriteTransactionLockOrderer locks;
    private final OnlineCommandIdempotencyService commands;
    private final LedgerReadService reads;
    private final Clock clock;

    public LedgerAccountService(
            JdbcClient db,
            AppMetaRepository meta,
            TransactionRepository transactions,
            AccountRepository accountRepository,
            AccountAdjustmentAndSplitService balanceService,
            WriteTransactionLockOrderer locks,
            OnlineCommandIdempotencyService commands,
            LedgerReadService reads,
            Clock clock
    ) {
        this.db = db;
        this.meta = meta;
        this.transactions = transactions;
        this.accountRepository = accountRepository;
        this.balanceService = balanceService;
        this.locks = locks;
        this.commands = commands;
        this.reads = reads;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public LedgerBoundAccountListResponse listBoundAccounts(UUID actorId, UUID ledgerId) {
        var member = transactions.findActiveLedgerMembership(ledgerId, actorId)
                .orElseThrow(this::forbidden);
        return new LedgerBoundAccountListResponse(
                ledgerId,
                Uint64Strings.format(member.ledgerVersion()),
                listBoundAccountsInternal(ledgerId, actorId)
        );
    }

    @Transactional(readOnly = true)
    public List<LedgerBoundAccountDto> listBoundAccountsInternal(UUID ledgerId) {
        return listBoundAccountsInternal(ledgerId, null);
    }

    @Transactional(readOnly = true)
    public List<LedgerBoundAccountDto> listBoundAccountsInternal(UUID ledgerId, UUID viewerUserId) {
        return listBoundAccountsInternal(db, ledgerId, viewerUserId);
    }

    /**
     * Transaction-participating variant used by sync round materialization with a
     * caller-owned connection/JdbcClient (no nested transaction proxy).
     */
    public List<LedgerBoundAccountDto> listBoundAccountsInternal(JdbcClient client, UUID ledgerId, UUID viewerUserId) {
        LocalDate today = LocalDate.ofInstant(clock.instant(), TimeFormatters.BIZ_ZONE);
        record BoundRow(
                UUID ledgerId,
                UUID accountId,
                UUID ownerUserId,
                String ownerNickname,
                UUID boundByUserId,
                Instant boundAt,
                String accountGroup,
                String subType,
                String iconKey,
                String name,
                String note,
                long openingBalanceCent,
                LocalDate openingEffectiveDate,
                Long creditLimitCent,
                Instant archivedAt
        ) {}
        List<BoundRow> rows = client.sql("""
                        SELECT la.ledger_id, la.account_id, a.user_id AS owner_user_id,
                               u.nickname AS owner_nickname, la.bound_by_user_id, la.created_at,
                               a.account_group, a.sub_type, a.icon_key, a.name, a.note,
                               a.opening_balance_cent, a.opening_effective_date,
                               a.credit_limit_cent, a.archived_at
                        FROM ledger_accounts la
                        JOIN accounts a ON a.id = la.account_id
                        JOIN users u ON u.id = a.user_id
                        JOIN ledger_members lm
                          ON lm.ledger_id = la.ledger_id
                         AND lm.user_id = a.user_id
                         AND lm.status = 'active'
                        WHERE la.ledger_id = :ledgerId
                          AND a.deleted_at IS NULL
                        ORDER BY la.created_at ASC, la.account_id ASC
                        """)
                .param("ledgerId", ledgerId)
                .query((rs, rowNum) -> {
                    Date effDate = rs.getDate("opening_effective_date");
                    long creditLimitRaw = rs.getLong("credit_limit_cent");
                    Long creditLimit = rs.wasNull() ? null : creditLimitRaw;
                    Timestamp arch = rs.getTimestamp("archived_at");
                    return new BoundRow(
                            rs.getObject("ledger_id", UUID.class),
                            rs.getObject("account_id", UUID.class),
                            rs.getObject("owner_user_id", UUID.class),
                            rs.getString("owner_nickname"),
                            rs.getObject("bound_by_user_id", UUID.class),
                            rs.getTimestamp("created_at").toInstant(),
                            rs.getString("account_group"),
                            rs.getString("sub_type"),
                            rs.getString("icon_key"),
                            rs.getString("name"),
                            rs.getString("note"),
                            rs.getLong("opening_balance_cent"),
                            effDate == null ? null : effDate.toLocalDate(),
                            creditLimit,
                            arch == null ? null : arch.toInstant()
                    );
                })
                .list();

        if (rows.isEmpty()) {
            return List.of();
        }

        List<UUID> accountIds = rows.stream().map(BoundRow::accountId).toList();
        Date sqlToday = Date.valueOf(today);

        Map<UUID, BigDecimal> txDeltas = new HashMap<>();
        client.sql("""
                        SELECT a.id AS account_id,
                               COALESCE(SUM(CASE
                                   WHEN t.type = 'expense' AND t.account_id = a.id THEN -t.amount_cent
                                   WHEN t.type IN ('income', 'refund') AND t.account_id = a.id THEN t.amount_cent
                                   WHEN t.type = 'transfer' AND t.account_id = a.id THEN -t.amount_cent
                                   WHEN t.type = 'transfer' AND t.to_account_id = a.id THEN t.amount_cent
                                   ELSE 0
                               END), 0) AS delta
                        FROM accounts a
                        LEFT JOIN transactions t
                          ON t.deleted_at IS NULL
                         AND t.author_detached = FALSE
                         AND (t.account_id = a.id OR t.to_account_id = a.id)
                         AND t.biz_date <= :asOf
                         AND (a.opening_effective_date IS NULL OR t.biz_date >= a.opening_effective_date)
                        WHERE a.id IN (:ids)
                        GROUP BY a.id
                        """)
                .param("asOf", sqlToday)
                .param("ids", accountIds)
                .query((rs, rn) -> Map.entry(rs.getObject("account_id", UUID.class), rs.getBigDecimal("delta")))
                .list()
                .forEach(e -> txDeltas.put(e.getKey(), e.getValue()));

        Map<UUID, BigDecimal> adjDeltas = new HashMap<>();
        client.sql("""
                        SELECT a.id AS account_id,
                               COALESCE(SUM(adj.delta_cent), 0) AS delta
                        FROM accounts a
                        LEFT JOIN account_adjustments adj
                          ON adj.deleted_at IS NULL
                         AND adj.account_id = a.id
                         AND adj.effective_date <= :asOf
                         AND (a.opening_effective_date IS NULL OR adj.effective_date >= a.opening_effective_date)
                        WHERE a.id IN (:ids)
                        GROUP BY a.id
                        """)
                .param("asOf", sqlToday)
                .param("ids", accountIds)
                .query((rs, rn) -> Map.entry(rs.getObject("account_id", UUID.class), rs.getBigDecimal("delta")))
                .list()
                .forEach(e -> adjDeltas.put(e.getKey(), e.getValue()));

        return rows.stream().map(r -> {
            long balanceCent;
            if (r.openingEffectiveDate() != null && today.isBefore(r.openingEffectiveDate())) {
                balanceCent = 0L;
            } else {
                BigDecimal total = BigDecimal.valueOf(r.openingBalanceCent())
                        .add(txDeltas.getOrDefault(r.accountId(), BigDecimal.ZERO))
                        .add(adjDeltas.getOrDefault(r.accountId(), BigDecimal.ZERO));
                try {
                    balanceCent = total.longValueExact();
                } catch (ArithmeticException ex) {
                    throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, ErrorCode.SUMMARY_OVERFLOW,
                            "Account balance exceeds signed 64-bit range");
                }
            }
            String visibleNote = (viewerUserId != null && viewerUserId.equals(r.ownerUserId())) ? r.note() : null;
            return new LedgerBoundAccountDto(
                    r.ledgerId(),
                    r.accountId(),
                    r.ownerUserId(),
                    r.ownerNickname(),
                    r.boundByUserId(),
                    r.accountGroup(),
                    r.subType(),
                    r.iconKey(),
                    r.name(),
                    visibleNote,
                    balanceCent,
                    r.creditLimitCent(),
                    r.archivedAt() == null ? null : TimeFormatters.toBizOffsetDateTime(r.archivedAt()),
                    TimeFormatters.toBizOffsetDateTime(r.boundAt())
            );
        }).toList();
    }

    public Set<UUID> findBoundAccountIds(UUID ledgerId) {
        if (ledgerId == null) return Set.of();
        List<UUID> ids = db.sql("""
                        SELECT la.account_id
                        FROM ledger_accounts la
                        JOIN accounts a ON a.id = la.account_id
                        JOIN ledger_members lm
                          ON lm.ledger_id = la.ledger_id
                         AND lm.user_id = a.user_id
                         AND lm.status = 'active'
                        WHERE la.ledger_id = :ledgerId
                          AND a.deleted_at IS NULL
                        """)
                .param("ledgerId", ledgerId)
                .query(UUID.class)
                .list();
        return new LinkedHashSet<>(ids);
    }

    public boolean isAccountBoundToLedger(UUID ledgerId, UUID accountId) {
        if (ledgerId == null || accountId == null) return false;
        Integer cnt = db.sql("""
                        SELECT COUNT(*)
                        FROM ledger_accounts la
                        JOIN accounts a ON a.id = la.account_id
                        JOIN ledger_members lm
                          ON lm.ledger_id = la.ledger_id
                         AND lm.user_id = a.user_id
                         AND lm.status = 'active'
                        WHERE la.ledger_id = :ledgerId
                          AND la.account_id = :accountId
                          AND a.deleted_at IS NULL
                        """)
                .param("ledgerId", ledgerId)
                .param("accountId", accountId)
                .query(Integer.class)
                .single();
        return cnt != null && cnt > 0;
    }

    public boolean hasAnyBoundAccounts(UUID ledgerId) {
        return !findBoundAccountIds(ledgerId).isEmpty();
    }

    public LedgerBoundAccountCommandResponse bind(
            UUID actorId,
            UUID ledgerId,
            BindLedgerAccountCommandRequest req
    ) {
        var hash = commands.computePayloadHash(List.of("bind-ledger-account", ledgerId, req));
        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        List.of(req.accountId()),
                        List.of(actorId),
                        List.of(ledgerId)
                ),
                locked -> {
                    if (!req.syncEpoch().equals(Long.toString(meta.getMeta().syncEpoch()))) {
                        throw mismatch(ErrorCode.SYNC_EPOCH_MISMATCH);
                    }
                    var member = transactions.findActiveLedgerMembership(ledgerId, actorId)
                            .orElseThrow(this::forbidden);
                    if (!req.membershipEpoch().equals(Long.toString(member.membershipEpoch()))) {
                        throw mismatch(ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
                    }
                    var replay = commands.findReplayOrThrowMismatch(
                            actorId, req.commandId(), hash, LedgerBoundAccountCommandResponse.class);
                    if (replay.isPresent()) {
                        return new LedgerBoundAccountCommandResponse(
                                replay.get().commandId(), true, replay.get().ledger(), listBoundAccountsInternal(ledgerId, actorId));
                    }
                    if (!req.expectedLedgerVersion().equals(Long.toString(member.ledgerVersion()))) {
                        throw mismatch(ErrorCode.LEDGER_VERSION_MISMATCH);
                    }

                    AccountRecord acc = locked.account(req.accountId());
                    if (acc == null || acc.deletedAt() != null) {
                        throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
                    }
                    if (!acc.userId().equals(actorId)) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN,
                                "Members may only bind their own personal accounts");
                    }
                    if (acc.archivedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                                "Cannot bind an archived account to a ledger");
                    }
                    if (com.cashew.account.AccountGroupSubTypeCatalog.GROUP_INVESTMENT.equals(acc.accountGroup())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "Investment accounts cannot be bound to a shared ledger");
                    }

                    Instant now = clock.instant();
                    db.sql("""
                            INSERT INTO ledger_accounts (ledger_id, account_id, bound_by_user_id, created_at)
                            VALUES (:ledgerId, :accountId, :actorId, :now)
                            ON CONFLICT (ledger_id, account_id) DO NOTHING
                            """)
                            .param("ledgerId", ledgerId)
                            .param("accountId", acc.id())
                            .param("actorId", actorId)
                            .param("now", Timestamp.from(now))
                            .update();

                    transactions.incrementLedgerVersion(ledgerId, now);
                    locked.incrementLedgerSeq(ledgerId, now);

                    var summary = reads.summaries(actorId, ledgerId).getFirst();
                    var boundList = listBoundAccountsInternal(ledgerId, actorId);
                    var result = new LedgerBoundAccountCommandResponse(req.commandId(), false, summary.ledger(), boundList);
                    commands.save(actorId, req.commandId(), hash, result, now);
                    return result;
                }
        );
    }

    public LedgerBoundAccountCommandResponse unbind(
            UUID actorId,
            UUID ledgerId,
            UUID accountId,
            UnbindLedgerAccountCommandRequest req
    ) {
        var hash = commands.computePayloadHash(List.of("unbind-ledger-account", ledgerId, accountId, req));
        String accountIdStr = accountId.toString();
        return locks.execute(
                () -> {
                    Set<UUID> users = new HashSet<>();
                    users.add(actorId);
                    Set<UUID> accounts = new HashSet<>();
                    // Only lock account & owner if the account is actually bound to this ledger (prevents cross-tenant lock probing)
                    if (isAccountBoundToLedger(ledgerId, accountId)) {
                        accounts.add(accountId);
                        accountRepository.findById(accountId).ifPresent(a -> users.add(a.userId()));
                    }
                    // Include users with active recurring tasks pointing to (ledgerId, accountId)
                    users.addAll(db.sql("""
                                    SELECT DISTINCT user_id
                                    FROM recurring_tasks
                                    WHERE ledger_id = :ledgerId
                                      AND deleted_at IS NULL
                                      AND enabled = TRUE
                                      AND (txn_template->>'account_id' = :accountIdStr
                                           OR txn_template->>'to_account_id' = :accountIdStr)
                                    """)
                            .param("ledgerId", ledgerId)
                            .param("accountIdStr", accountIdStr)
                            .query(UUID.class)
                            .list());
                    return WriteTransactionLockOrderer.LockPlan.of(
                            accounts,
                            users,
                            List.of(ledgerId)
                    );
                },
                locked -> {
                    if (!req.syncEpoch().equals(Long.toString(meta.getMeta().syncEpoch()))) {
                        throw mismatch(ErrorCode.SYNC_EPOCH_MISMATCH);
                    }
                    var member = transactions.findActiveLedgerMembership(ledgerId, actorId)
                            .orElseThrow(this::forbidden);
                    if (!req.membershipEpoch().equals(Long.toString(member.membershipEpoch()))) {
                        throw mismatch(ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
                    }
                    var replay = commands.findReplayOrThrowMismatch(
                            actorId, req.commandId(), hash, LedgerBoundAccountCommandResponse.class);
                    if (replay.isPresent()) {
                        return new LedgerBoundAccountCommandResponse(
                                replay.get().commandId(), true, replay.get().ledger(), listBoundAccountsInternal(ledgerId, actorId));
                    }
                    if (!req.expectedLedgerVersion().equals(Long.toString(member.ledgerVersion()))) {
                        throw mismatch(ErrorCode.LEDGER_VERSION_MISMATCH);
                    }

                    // Verify binding BEFORE reading account details so non-bound foreign account IDs never leak existence/ownership
                    if (!isAccountBoundToLedger(ledgerId, accountId)) {
                        throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                "Account is not bound to this ledger");
                    }
                    if (!locked.hasLockedAccount(accountId)) {
                        throw new WriteTransactionLockOrderer.LockSetChangedException("Bound account missing from lock plan");
                    }

                    AccountRecord acc = locked.account(accountId);
                    if (acc == null || acc.deletedAt() != null) {
                        throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
                    }
                    boolean isOwner = "owner".equals(member.role());
                    if (!acc.userId().equals(actorId) && !isOwner) {
                        throw forbidden();
                    }

                    Instant now = clock.instant();
                    db.sql("DELETE FROM ledger_accounts WHERE ledger_id = :ledgerId AND account_id = :accountId")
                            .param("ledgerId", ledgerId)
                            .param("accountId", accountId)
                            .update();

                    // Auto-pause active recurring tasks referencing this unbound (ledgerId, accountId)
                    record TaskRef(UUID id, UUID userId) {}
                    List<TaskRef> tasks = db.sql("""
                                    SELECT id, user_id
                                    FROM recurring_tasks
                                    WHERE ledger_id = :ledgerId
                                      AND deleted_at IS NULL
                                      AND enabled = TRUE
                                      AND (txn_template->>'account_id' = :accountIdStr
                                           OR txn_template->>'to_account_id' = :accountIdStr)
                                    """)
                            .param("ledgerId", ledgerId)
                            .param("accountIdStr", accountIdStr)
                            .query((rs, rn) -> new TaskRef(rs.getObject("id", UUID.class), rs.getObject("user_id", UUID.class)))
                            .list();
                    for (TaskRef t : tasks) {
                        if (!locked.hasLockedUser(t.userId())) {
                            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing user lock for recurring task");
                        }
                        long seq = locked.incrementUserSeq(t.userId(), now);
                        db.sql("""
                                UPDATE recurring_tasks
                                SET enabled = FALSE, next_run_at = NULL, paused_reason = 'account_unbound',
                                    last_seq = :seq, updated_at = :now
                                WHERE id = :id
                                """)
                                .param("seq", seq)
                                .param("now", Timestamp.from(now))
                                .param("id", t.id())
                                .update();
                    }

                    transactions.incrementLedgerVersion(ledgerId, now);
                    locked.incrementLedgerSeq(ledgerId, now);

                    var summary = reads.summaries(actorId, ledgerId).getFirst();
                    var boundList = listBoundAccountsInternal(ledgerId, actorId);
                    var result = new LedgerBoundAccountCommandResponse(req.commandId(), false, summary.ledger(), boundList);
                    commands.save(actorId, req.commandId(), hash, result, now);
                    return result;
                }
        );
    }

    private ApiException mismatch(ErrorCode code) {
        return new ApiException(HttpStatus.CONFLICT, code, "Ledger precondition mismatch");
    }

    private ApiException forbidden() {
        return new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Insufficient permissions");
    }
}
