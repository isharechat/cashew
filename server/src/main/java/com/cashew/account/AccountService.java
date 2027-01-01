package com.cashew.account;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.command.SyncMutationIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.cashew.sync.SyncDtos;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

@Service
public class AccountService {

    public static final long MAX_SINGLE_AMOUNT_CENT = 99_999_999_999L;

    private final AccountRepository accountRepository;
    private final AccountReferenceInspector referenceInspector;
    private final AppMetaRepository appMetaRepository;
    private final WriteTransactionLockOrderer lockOrderer;
    private final SyncMutationIdempotencyService mutationIdempotency;
    private final JdbcClient jdbcClient;
    private final Clock clock;

    public AccountService(
            AccountRepository accountRepository,
            AccountReferenceInspector referenceInspector,
            AppMetaRepository appMetaRepository,
            WriteTransactionLockOrderer lockOrderer,
            SyncMutationIdempotencyService mutationIdempotency,
            JdbcClient jdbcClient,
            Clock clock
    ) {
        this.accountRepository = accountRepository;
        this.referenceInspector = referenceInspector;
        this.appMetaRepository = appMetaRepository;
        this.lockOrderer = lockOrderer;
        this.mutationIdempotency = mutationIdempotency;
        this.jdbcClient = jdbcClient;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public AccountDtos.AccountListResponse listAccounts(AuthenticatedUser actor) {
        List<AccountDtos.AccountDto> dtos = accountRepository.findActiveByUserId(actor.user().id())
                .stream()
                .map(AccountService::toDto)
                .toList();
        return new AccountDtos.AccountListResponse(dtos);
    }

    public AccountDtos.AccountDto createAccount(AuthenticatedUser actor, AccountDtos.CreateAccountRequest req) {
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-account-create", req));
        UUID userId = actor.user().id();

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(userId), List.of()),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, AccountDtos.AccountDto.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }

                    if (!AccountGroupSubTypeCatalog.isValidGroup(req.accountGroup())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid account_group");
                    }
                    if (!AccountGroupSubTypeCatalog.isValidSubTypeForGroup(req.accountGroup(), req.subType())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "sub_type does not match account_group");
                    }

                    String trimmedName = normalizeRequiredText(req.name(), "name", 64);
                    String trimmedIconKey = normalizeRequiredText(req.iconKey(), "icon_key", 64);
                    String normalizedNote = normalizeOptionalNote(req.note());
                    long openingBalanceCent = validateSignedAmount(req.openingBalanceCent());

                    validateCreditCardFields(
                            req.accountGroup(),
                            req.creditLimitCent(),
                            req.statementDay(),
                            req.dueDayRule(),
                            req.statementDayInclusion()
                    );

                    Instant now = clock.instant();
                    LocalDate serverToday = LocalDate.ofInstant(now, TimeFormatters.BIZ_ZONE);
                    LocalDate effectiveDate;
                    if (openingBalanceCent == 0L) {
                        if (req.openingEffectiveDate() != null) {
                            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                                    "Zero-balance account must have null opening_effective_date");
                        }
                        effectiveDate = null;
                    } else {
                        effectiveDate = req.openingEffectiveDate() != null ? req.openingEffectiveDate() : serverToday;
                    }

                    // §5.3: the first-statement billed portion is part of the account initialization facts, so it can be
                    // supplied at creation instead of forcing a separate online split command.
                    OpeningSplit requestedSplit = requestedOpeningSplit(req.accountGroup(), openingBalanceCent,
                            req.statementDay(), req.openingBilledDebtCent(),
                            req.baselineStatementDate(), serverToday);
                    OpeningSplit split = requestedSplit != null ? requestedSplit
                            : new OpeningSplit(
                                    AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(req.accountGroup())
                                            ? (openingBalanceCent < 0L ? "pending_split" : "confirmed")
                                            : null,
                                    null, null);

                    if (accountRepository.existsActiveName(userId, trimmedName, null)) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                                "Account name already exists: " + trimmedName);
                    }

                    long newSeq = locked.incrementUserSeq(userId, now);
                    AccountRecord record = new AccountRecord(
                            req.id(),
                            userId,
                            req.accountGroup(),
                            req.subType(),
                            trimmedIconKey,
                            trimmedName,
                            normalizedNote,
                            Boolean.TRUE.equals(req.includeInNetWorth()),
                            openingBalanceCent,
                            effectiveDate,
                            1L,
                            req.sort() == null ? 0 : req.sort(),
                            req.creditLimitCent(),
                            req.statementDay(),
                            req.dueDayRule() == null ? null : req.dueDayRule().ruleType(),
                            req.dueDayRule() == null ? null : req.dueDayRule().value(),
                            req.statementDayInclusion(),
                            split.state(), split.date(), split.billedCent(),
                            null,
                            now,
                            now,
                            null,
                            newSeq
                    );
                    try {
                        accountRepository.insert(record);
                    } catch (DuplicateKeyException ex) {
                        String msg = ex.getMostSpecificCause() == null ? "" : ex.getMostSpecificCause().getMessage();
                        if (msg.contains("uq_accounts_active_name")) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                                    "Account name already exists: " + trimmedName);
                        }
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                                "Account id already exists: " + req.id());
                    }

                    AccountDtos.AccountDto dto = toDto(record);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedAccountReceipt(req.mutationId(), record.id(), newSeq, 1L),
                            dto
                    );
                    return dto;
                }
        );
    }

    public AccountDtos.AccountDto updateAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.UpdateAccountRequest req
    ) {
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-account-update", accountId, req));
        UUID userId = actor.user().id();

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(accountId), List.of(userId), List.of()),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, AccountDtos.AccountDto.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }

                    String trimmedName = normalizeRequiredText(req.name(), "name", 64);
                    String trimmedIconKey = normalizeRequiredText(req.iconKey(), "icon_key", 64);
                    String normalizedNote = normalizeOptionalNote(req.note());
                    long newOpeningBalanceCent = validateSignedAmount(req.openingBalanceCent());

                    AccountRecord existing = locked.account(accountId);
                    if (existing == null || !existing.userId().equals(userId)) {
                        throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
                    }

                    if (existing.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                                "Account has already been soft-deleted");
                    }
                    if (existing.lastSeq() != expectedBaseSeq) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                                "Account was modified concurrently (base_seq mismatch)");
                    }

                    validateCreditCardFields(
                            existing.accountGroup(),
                            req.creditLimitCent(),
                            req.statementDay(),
                            req.dueDayRule(),
                            req.statementDayInclusion()
                    );

                    boolean openingBalanceChanged = existing.openingBalanceCent() != newOpeningBalanceCent;
                    LocalDate newEffectiveDate;
                    if (newOpeningBalanceCent == 0L) {
                        if (req.openingEffectiveDate() != null) {
                            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                                    "Zero-balance account must have null opening_effective_date");
                        }
                        newEffectiveDate = null;
                    } else {
                        newEffectiveDate = req.openingEffectiveDate() != null
                                ? req.openingEffectiveDate()
                                : (existing.openingEffectiveDate() != null
                                    ? existing.openingEffectiveDate()
                                    : LocalDate.ofInstant(clock.instant(), TimeFormatters.BIZ_ZONE));
                    }

                    boolean effectiveDateChanged = !Objects.equals(existing.openingEffectiveDate(), newEffectiveDate);
                    if (existing.archivedAt() != null && (openingBalanceChanged || effectiveDateChanged)) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                                "Archived account cannot modify opening balance or effective date");
                    }

                    // Before any bookkeeping record exists, changing the opening amount is still an account
                    // initialization edit. Guard it with the balance version because bookkeeping bumps
                    // account_balance_version but not accounts.last_seq.
                    Long expectedBalanceVersion = req.expectedAccountBalanceVersion() == null ? null
                            : parseUint64(req.expectedAccountBalanceVersion(), "expected_account_balance_version");
                    if (Boolean.TRUE.equals(req.initializationOnly())
                            && (openingBalanceChanged || effectiveDateChanged)) {
                        boolean blocked = referenceInspector.hasActiveBookkeepingRecords(accountId)
                                || (expectedBalanceVersion != null
                                    && expectedBalanceVersion != existing.accountBalanceVersion());
                        if (blocked) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_BALANCE_VERSION_MISMATCH,
                                    "Account already has bookkeeping records or its balance baseline changed");
                        }
                    }

                    if (newEffectiveDate != null) {
                        Optional<LocalDate> earliest = referenceInspector.findEarliestActiveEffectiveDate(accountId);
                        if (earliest.isPresent() && newEffectiveDate.isAfter(earliest.get())) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                                    "opening_effective_date cannot be later than earliest transaction/adjustment date " + earliest.get());
                        }
                    }

                    if (!existing.name().equals(trimmedName)
                            && accountRepository.existsActiveName(userId, trimmedName, accountId)) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                                "Account name already exists: " + trimmedName);
                    }

                    Instant now = clock.instant();
                    long newSeq = locked.incrementUserSeq(userId, now);

                    // Crucial invariant (§5.3): account_balance_version ONLY increments when opening balance or effective date changes.
                    long newBalanceVersion = openingBalanceChanged || effectiveDateChanged
                            ? existing.accountBalanceVersion() + 1L
                            : existing.accountBalanceVersion();

                    OpeningSplit requestedSplit = requestedOpeningSplit(existing.accountGroup(), newOpeningBalanceCent,
                            req.statementDay(), req.openingBilledDebtCent(),
                            req.baselineStatementDate(),
                            LocalDate.ofInstant(clock.instant(), TimeFormatters.BIZ_ZONE));
                    var split = requestedSplit != null ? requestedSplit
                            : openingSplit(existing, newOpeningBalanceCent, newEffectiveDate,
                                    req.statementDay(), req.statementDayInclusion());

                    AccountRecord updated = new AccountRecord(
                            existing.id(),
                            existing.userId(),
                            existing.accountGroup(),
                            existing.subType(),
                            trimmedIconKey,
                            trimmedName,
                            normalizedNote,
                            Boolean.TRUE.equals(req.includeInNetWorth()),
                            newOpeningBalanceCent,
                            newEffectiveDate,
                            newBalanceVersion,
                            req.sort(),
                            req.creditLimitCent(),
                            req.statementDay(),
                            req.dueDayRule() == null ? null : req.dueDayRule().ruleType(),
                            req.dueDayRule() == null ? null : req.dueDayRule().value(),
                            req.statementDayInclusion(),
                            split.state(), split.date(), split.billedCent(),
                            existing.archivedAt(),
                            existing.createdAt(),
                            now,
                            null,
                            newSeq
                    );
                    try {
                        accountRepository.update(updated);
                    } catch (DuplicateKeyException ex) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                                "Account name already exists: " + trimmedName);
                    }

                    AccountDtos.AccountDto dto = toDto(updated);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedAccountReceipt(req.mutationId(), updated.id(), newSeq, newBalanceVersion),
                            dto
                    );
                    return dto;
                }
        );
    }

    public AccountDtos.AccountDto archiveAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.ArchiveEntityRequest req
    ) {
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-account-archive", accountId, req));
        UUID userId = actor.user().id();
        String aidStr = accountId.toString();

        return lockOrderer.execute(
                () -> {
                    Set<UUID> users = new LinkedHashSet<>();
                    users.add(userId);
                    users.addAll(jdbcClient.sql("""
                                    SELECT DISTINCT user_id FROM recurring_tasks
                                    WHERE deleted_at IS NULL AND enabled = TRUE
                                      AND (txn_template->>'account_id' = :aidStr OR txn_template->>'to_account_id' = :aidStr)
                                    """)
                            .param("aidStr", aidStr)
                            .query(UUID.class)
                            .list());
                    return WriteTransactionLockOrderer.LockPlan.of(List.of(accountId), users, List.of());
                },
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, AccountDtos.AccountDto.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }

                    AccountRecord existing = locked.account(accountId);
                    if (existing == null || !existing.userId().equals(userId)) {
                        throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
                    }

                    if (existing.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                                "Account has already been soft-deleted");
                    }
                    if (existing.lastSeq() != expectedBaseSeq) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                                "Account was modified concurrently (base_seq mismatch)");
                    }

                    List<UUID> boundPlanIds = jdbcClient.sql("""
                            SELECT id FROM saving_plans
                            WHERE user_id = :uid AND account_id = :aid AND status = 'active' AND deleted_at IS NULL
                            ORDER BY id ASC
                            """).param("uid", userId).param("aid", accountId).query(UUID.class).list();
                    if (!boundPlanIds.isEmpty() && !Boolean.TRUE.equals(req.archiveBoundSavingPlans())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ENTITY_REFERENCED_ARCHIVE_ONLY,
                                "Account has active bound saving plans; set archive_bound_saving_plans=true to archive them together");
                    }

                    record TaskRef(UUID id, UUID ownerId) {}
                    List<TaskRef> affectedTasks = jdbcClient.sql("""
                            SELECT id, user_id FROM recurring_tasks
                            WHERE deleted_at IS NULL AND enabled = TRUE
                              AND (txn_template->>'account_id' = :aidStr OR txn_template->>'to_account_id' = :aidStr)
                            ORDER BY user_id ASC, id ASC
                            """).param("aidStr", aidStr)
                            .query((rs, rn) -> new TaskRef(rs.getObject("id", UUID.class), rs.getObject("user_id", UUID.class)))
                            .list();
                    for (TaskRef task : affectedTasks) {
                        if (!locked.hasLockedUser(task.ownerId())) {
                            throw new WriteTransactionLockOrderer.LockSetChangedException(
                                    "Missing user lock for recurring task owner " + task.ownerId());
                        }
                    }

                    Instant now = clock.instant();
                    long newSeq = locked.incrementUserSeq(userId, now);
                    Instant archivedAt = existing.archivedAt() != null ? existing.archivedAt() : now;

                    AccountRecord updated = new AccountRecord(
                            existing.id(),
                            existing.userId(),
                            existing.accountGroup(),
                            existing.subType(),
                            existing.iconKey(),
                            existing.name(),
                            existing.note(),
                            existing.includeInNetWorth(),
                            existing.openingBalanceCent(),
                            existing.openingEffectiveDate(),
                            existing.accountBalanceVersion(),
                            existing.sort(),
                            existing.creditLimitCent(),
                            existing.statementDay(),
                            existing.dueDayRuleType(),
                            existing.dueDayRuleValue(),
                            existing.statementDayInclusion(),
                            existing.debtBaselineState(),
                            existing.baselineStatementDate(),
                            existing.openingBilledDebtCent(),
                            archivedAt,
                            existing.createdAt(),
                            now,
                            null,
                            newSeq
                    );
                    accountRepository.update(updated);

                    // §10.3: Atomically archive active saving plans bound to this account in the same transaction
                    for (UUID planId : boundPlanIds) {
                        long planSeq = locked.incrementUserSeq(userId, now);
                        jdbcClient.sql("""
                                UPDATE saving_plans
                                SET status = 'archived', updated_at = :now, last_seq = :seq
                                WHERE id = :id
                                """)
                                .param("now", Timestamp.from(now))
                                .param("seq", planSeq)
                                .param("id", planId)
                                .update();
                    }

                    // §9: Atomically auto-pause ALL active recurring tasks (across all users) referencing this archived account
                    for (TaskRef task : affectedTasks) {
                        long taskSeq = locked.incrementUserSeq(task.ownerId(), now);
                        jdbcClient.sql("""
                                UPDATE recurring_tasks
                                SET enabled = FALSE, paused_reason = 'account_archived', next_run_at = NULL,
                                    updated_at = :now, last_seq = :seq
                                WHERE id = :id
                                """)
                                .param("now", Timestamp.from(now))
                                .param("seq", taskSeq)
                                .param("id", task.id())
                                .update();
                    }

                    AccountDtos.AccountDto dto = toDto(updated);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedAccountReceipt(req.mutationId(), updated.id(), newSeq, updated.accountBalanceVersion()),
                            dto
                    );
                    return dto;
                }
        );
    }

    public AccountDtos.AccountDto unarchiveAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.ArchiveEntityRequest req
    ) {
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-account-unarchive", accountId, req));
        UUID userId = actor.user().id();

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(accountId), List.of(userId), List.of()),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
                    Optional<AccountDtos.AccountDto> replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, AccountDtos.AccountDto.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }

                    AccountRecord existing = locked.account(accountId);
                    if (existing == null || !existing.userId().equals(userId)) {
                        throw new ApiException(
                                HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
                    }
                    if (existing.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                                "Account has already been soft-deleted");
                    }
                    if (existing.lastSeq() != expectedBaseSeq) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                                "Account was modified concurrently (base_seq mismatch)");
                    }

                    Instant now = clock.instant();
                    long newSeq = locked.incrementUserSeq(userId, now);

                    AccountRecord restored = new AccountRecord(
                            existing.id(),
                            existing.userId(),
                            existing.accountGroup(),
                            existing.subType(),
                            existing.iconKey(),
                            existing.name(),
                            existing.note(),
                            existing.includeInNetWorth(),
                            existing.openingBalanceCent(),
                            existing.openingEffectiveDate(),
                            existing.accountBalanceVersion(),
                            existing.sort(),
                            existing.creditLimitCent(),
                            existing.statementDay(),
                            existing.dueDayRuleType(),
                            existing.dueDayRuleValue(),
                            existing.statementDayInclusion(),
                            existing.debtBaselineState(),
                            existing.baselineStatementDate(),
                            existing.openingBilledDebtCent(),
                            null,
                            existing.createdAt(),
                            now,
                            null,
                            newSeq
                    );
                    accountRepository.update(restored);
                    AccountDtos.AccountDto dto = toDto(restored);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedAccountReceipt(req.mutationId(), restored.id(), newSeq, restored.accountBalanceVersion()),
                            dto
                    );
                    return dto;
                }
        );
    }

    public AccountDtos.AccountDto deleteAccount(
            AuthenticatedUser actor,
            UUID accountId,
            AccountDtos.OptimisticDeleteRequest req
    ) {
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-account-delete", accountId, req));
        UUID userId = actor.user().id();

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(List.of(accountId), List.of(userId), List.of()),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, AccountDtos.AccountDto.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }

                    AccountRecord existing = locked.account(accountId);
                    if (existing == null || !existing.userId().equals(userId)) {
                        throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
                    }

                    if (existing.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                                "Account has already been soft-deleted");
                    }
                    if (existing.lastSeq() != expectedBaseSeq) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                                "Account was modified concurrently (base_seq mismatch)");
                    }

                    if (referenceInspector.isAccountReferenced(accountId)) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ENTITY_REFERENCED_ARCHIVE_ONLY,
                                "Account is referenced by transactions, adjustments, saving plans, or recurring tasks and can only be archived");
                    }

                    Instant now = clock.instant();
                    long newSeq = locked.incrementUserSeq(userId, now);

                    AccountRecord deleted = new AccountRecord(
                            existing.id(),
                            existing.userId(),
                            existing.accountGroup(),
                            existing.subType(),
                            existing.iconKey(),
                            existing.name(),
                            existing.note(),
                            existing.includeInNetWorth(),
                            existing.openingBalanceCent(),
                            existing.openingEffectiveDate(),
                            existing.accountBalanceVersion(),
                            existing.sort(),
                            existing.creditLimitCent(),
                            existing.statementDay(),
                            existing.dueDayRuleType(),
                            existing.dueDayRuleValue(),
                            existing.statementDayInclusion(),
                            existing.debtBaselineState(),
                            existing.baselineStatementDate(),
                            existing.openingBilledDebtCent(),
                            existing.archivedAt(),
                            existing.createdAt(),
                            now,
                            now,
                            newSeq
                    );
                    accountRepository.update(deleted);

                    AccountDtos.AccountDto dto = toDto(deleted);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedAccountReceipt(req.mutationId(), deleted.id(), newSeq, deleted.accountBalanceVersion()),
                            dto
                    );
                    return dto;
                }
        );
    }

    private static SyncDtos.SyncPushReceiptItem acceptedAccountReceipt(
            UUID mutationId, UUID accountId, long assignedSeq, long balanceVersion
    ) {
        return new SyncDtos.SyncPushReceiptItem(
                mutationId, "account", accountId, "accepted",
                Uint64Strings.format(assignedSeq),
                Map.of(accountId, Uint64Strings.format(balanceVersion)),
                null, null, null, null, null
        );
    }

    private void validateInstanceAndSyncEpoch(UUID instanceId, String syncEpochStr) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(instanceId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH,
                    "instance_id does not match current server instance");
        }
        long reqSyncEpoch = parseUint64(syncEpochStr, "sync_epoch");
        if (meta.syncEpoch() != reqSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH,
                    "sync_epoch does not match current server sync_epoch");
        }
    }

    private static long parseUint64(String raw, String fieldName) {
        try {
            long value = Long.parseLong(raw);
            if (value < 0L) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        fieldName + " must be a non-negative uint64 string");
            }
            return value;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    fieldName + " must be a valid uint64 string");
        }
    }

    private static String normalizeRequiredText(String raw, String fieldName, int maxLen) {
        if (raw == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, fieldName + " is required");
        }
        String trimmed = raw.trim();
        if (trimmed.isEmpty() || trimmed.length() > maxLen) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    fieldName + " must be 1.." + maxLen + " characters");
        }
        return trimmed;
    }

    private static String normalizeOptionalNote(String note) {
        if (note == null) {
            return null;
        }
        String trimmed = note.trim();
        if (trimmed.isEmpty()) {
            return null;
        }
        if (trimmed.length() > 200) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "note must be at most 200 characters");
        }
        return trimmed;
    }

    private static long validateSignedAmount(Long value) {
        if (value == null || value < -MAX_SINGLE_AMOUNT_CENT || value > MAX_SINGLE_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                    "opening_balance_cent must be within [-99999999999, 99999999999]");
        }
        return value;
    }

    public record OpeningSplit(String state, LocalDate date, Long billedCent) {}

    /**
     * Resolves an explicitly requested credit-card opening baseline (`opening_billed_debt_cent` / `baseline_statement_date`).
     * Returns null when the caller did not supply a billed debt, so callers fall back to the derived split.
     */
    public static OpeningSplit requestedOpeningSplit(
            String accountGroup,
            long opening,
            Integer statementDay,
            Long requestedBilled,
            LocalDate requestedBaseline,
            LocalDate today
    ) {
        if (!AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(accountGroup)) {
            if (requestedBilled != null || requestedBaseline != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "opening_billed_debt_cent / baseline_statement_date are only allowed for credit accounts");
            }
            return null;
        }
        if (requestedBilled == null) {
            if (requestedBaseline != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "baseline_statement_date requires opening_billed_debt_cent");
            }
            return null;
        }
        long maxDebt = Math.max(0L, -opening);
        if (requestedBilled < 0 || requestedBilled > maxDebt) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.INVALID_OPENING_BILLED_DEBT,
                    "opening_billed_debt_cent must be between 0 and " + maxDebt);
        }
        if (opening >= 0L) {
            return new OpeningSplit("confirmed", null, null);
        }
        LocalDate baseline = requestedBaseline != null ? requestedBaseline
                : (statementDay == null ? null : latestStatementDateOnOrBefore(today, statementDay));
        if (statementDay != null && baseline != null) {
            int expectedDay = Math.min(statementDay, baseline.lengthOfMonth());
            if (baseline.getDayOfMonth() != expectedDay) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "baseline_statement_date day must match account statement_day (" + expectedDay + ")");
            }
        }
        return new OpeningSplit("confirmed", baseline, requestedBilled);
    }

    /** Latest statement date on or before {@code asOf}; short months clamp to the month end. */
    public static LocalDate latestStatementDateOnOrBefore(LocalDate asOf, int statementDay) {
        LocalDate thisMonth = asOf.withDayOfMonth(Math.min(statementDay, asOf.lengthOfMonth()));
        if (!thisMonth.isAfter(asOf)) {
            return thisMonth;
        }
        LocalDate prevMonth = asOf.minusMonths(1);
        return prevMonth.withDayOfMonth(Math.min(statementDay, prevMonth.lengthOfMonth()));
    }

    /** A split is valid only for the opening facts and statement boundary reviewed by the user. */
    public static OpeningSplit openingSplit(AccountRecord old, long opening, LocalDate effective,
                                             Integer statementDay, String inclusion) {
        if (!AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(old.accountGroup())) {
            return new OpeningSplit(null, null, null);
        }
        boolean boundaryChanged = !Objects.equals(effective, old.openingEffectiveDate())
                || !Objects.equals(statementDay, old.statementDay())
                || !Objects.equals(inclusion, old.statementDayInclusion());
        if (boundaryChanged) {
            return new OpeningSplit(opening < 0 ? "pending_split" : "confirmed", null, null);
        }
        if (opening == old.openingBalanceCent()) {
            return new OpeningSplit(old.debtBaselineState(), old.baselineStatementDate(), old.openingBilledDebtCent());
        }
        // Only the opening amount moved: keep the confirmed first-statement baseline while the new debt still covers it.
        if ("confirmed".equals(old.debtBaselineState())
                && old.openingBilledDebtCent() != null
                && old.openingBilledDebtCent() <= Math.max(0L, -opening)) {
            return new OpeningSplit("confirmed", old.baselineStatementDate(), old.openingBilledDebtCent());
        }
        return new OpeningSplit(opening < 0 ? "pending_split" : "confirmed", null, null);
    }

    public static void validateCreditCardFields(AccountRecord account) {
        var rule = account.dueDayRuleType() == null && account.dueDayRuleValue() == null
                ? null : new AccountDtos.CreditCardDueDayRuleDto(account.dueDayRuleType(), account.dueDayRuleValue());
        validateCreditCardFields(account.accountGroup(), account.creditLimitCent(), account.statementDay(),
                rule, account.statementDayInclusion());
    }

    private static void validateCreditCardFields(
            String accountGroup,
            Long creditLimitCent,
            Integer statementDay,
            AccountDtos.CreditCardDueDayRuleDto dueDayRule,
            String statementDayInclusion
    ) {
        boolean isCredit = AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(accountGroup);
        if (!isCredit) {
            if (creditLimitCent != null || statementDay != null || dueDayRule != null || statementDayInclusion != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "Credit card fields are only allowed for credit accounts");
            }
            return;
        }

        if (creditLimitCent != null && (creditLimitCent < 0L || creditLimitCent > MAX_SINGLE_AMOUNT_CENT)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                    "credit_limit_cent must be within [0, 99999999999]");
        }
        if ((statementDay == null) != (dueDayRule == null)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CREDIT_CARD_RULE_INCOMPLETE,
                    "statement_day and due_day_rule must be configured together");
        }
        if (statementDay != null && (statementDay < 1 || statementDay > 31)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "statement_day must be in 1..31");
        }
        if (dueDayRule != null) {
            if (dueDayRule.value() == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CREDIT_CARD_RULE_INCOMPLETE,
                        "Missing due_day_rule.value");
            }
            if ("fixed_day".equals(dueDayRule.ruleType())) {
                if (dueDayRule.value() < 1 || dueDayRule.value() > 31) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "fixed_day value must be in 1..31");
                }
            } else if ("days_after_statement".equals(dueDayRule.ruleType())) {
                if (dueDayRule.value() < 1 || dueDayRule.value() > 28) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "days_after_statement value must be in 1..28");
                }
            } else {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "Invalid due_day_rule.rule_type");
            }
        }
        if (statementDayInclusion != null
                && !"previous_cycle".equals(statementDayInclusion)
                && !"next_cycle".equals(statementDayInclusion)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Invalid statement_day_inclusion");
        }
    }

    public static AccountDtos.AccountDto toDto(AccountRecord r) {
        AccountDtos.CreditCardDueDayRuleDto dueRule = r.dueDayRuleType() == null
                ? null
                : new AccountDtos.CreditCardDueDayRuleDto(r.dueDayRuleType(), r.dueDayRuleValue());
        return new AccountDtos.AccountDto(
                r.id(),
                r.userId(),
                r.accountGroup(),
                r.subType(),
                r.iconKey(),
                r.name(),
                r.note(),
                r.includeInNetWorth(),
                r.openingBalanceCent(),
                r.openingEffectiveDate(),
                Uint64Strings.format(r.accountBalanceVersion()),
                r.sort(),
                r.creditLimitCent(),
                r.statementDay(),
                dueRule,
                r.statementDayInclusion(),
                r.debtBaselineState(),
                r.baselineStatementDate(),
                r.openingBilledDebtCent(),
                r.archivedAt() == null ? null : TimeFormatters.toBizOffsetDateTime(r.archivedAt()),
                TimeFormatters.toBizOffsetDateTime(r.createdAt()),
                TimeFormatters.toBizOffsetDateTime(r.updatedAt()),
                r.deletedAt() == null ? null : TimeFormatters.toBizOffsetDateTime(r.deletedAt()),
                Uint64Strings.format(r.lastSeq())
        );
    }
}
