package com.cashew.sync;

import com.cashew.account.AccountAdjustmentAndSplitService;
import com.cashew.account.AccountGroupSubTypeCatalog;
import com.cashew.account.AccountRecord;
import com.cashew.account.AccountReferenceInspector;
import com.cashew.account.AccountRepository;
import com.cashew.account.AccountService;
import com.cashew.auth.AuthenticatedUser;
import com.cashew.command.SyncMutationIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.CategoryMutationService;
import com.cashew.ledger.LedgerAccountService;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.cashew.recurring.RecurringTaskService;
import com.cashew.savingplan.SavingPlanService;
import com.cashew.transaction.TransactionRecord;
import com.cashew.transaction.TransactionRepository;
import com.cashew.transaction.TransactionService;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.dao.QueryTimeoutException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;

@Service
public class SyncPushService {

    private static final Pattern BIZ_TIME_PATTERN = Pattern.compile("^([01][0-9]|2[0-3]):[0-5][0-9]$");

    private final AppMetaRepository appMetaRepository;
    private final AccountRepository accountRepository;
    private final AccountReferenceInspector referenceInspector;
    private final TransactionRepository transactionRepository;
    private final TransactionService transactionService;
    private final LedgerAccountService ledgerAccountService;
    private final WriteTransactionLockOrderer lockOrderer;
    private final JdbcClient jdbcClient;
    private final ObjectMapper objectMapper;
    private final Clock clock;
    private final CategoryMutationService categories;
    private final SavingPlanService savingPlanService;
    private final RecurringTaskService recurringTaskService;
    private final AccountAdjustmentAndSplitService balanceService;

    public SyncPushService(
            AppMetaRepository appMetaRepository,
            AccountRepository accountRepository,
            AccountReferenceInspector referenceInspector,
            TransactionRepository transactionRepository,
            TransactionService transactionService,
            LedgerAccountService ledgerAccountService,
            WriteTransactionLockOrderer lockOrderer,
            JdbcClient jdbcClient,
            ObjectMapper objectMapper,
            Clock clock,
            CategoryMutationService categories,
            SavingPlanService savingPlanService,
            RecurringTaskService recurringTaskService,
            AccountAdjustmentAndSplitService balanceService
    ) {
        this.balanceService = balanceService;
        this.categories = categories;
        this.savingPlanService = savingPlanService;
        this.recurringTaskService = recurringTaskService;
        this.appMetaRepository = appMetaRepository;
        this.accountRepository = accountRepository;
        this.referenceInspector = referenceInspector;
        this.transactionRepository = transactionRepository;
        this.transactionService = transactionService;
        this.ledgerAccountService = ledgerAccountService;
        this.lockOrderer = lockOrderer;
        this.jdbcClient = jdbcClient;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    public SyncDtos.SyncPushResponse push(AuthenticatedUser actor, SyncDtos.SyncPushRequest req) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(req.instanceId())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH,
                    "instance_id does not match current server instance");
        }
        long expectedSyncEpoch = SyncHandshakeService.parseUint64(req.syncEpoch(), "sync_epoch");
        if (meta.syncEpoch() != expectedSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH,
                    "sync_epoch does not match current server sync_epoch");
        }

        List<SyncDtos.SyncPushReceiptItem> results = new ArrayList<>(req.mutations().size());
        for (SyncDtos.SyncMutationItem item : req.mutations()) {
            results.add(processSingleItem(actor, req.instanceId(), expectedSyncEpoch, item));
        }

        return new SyncDtos.SyncPushResponse(
                meta.instanceId(),
                Uint64Strings.format(meta.syncEpoch()),
                results
        );
    }

    private SyncDtos.SyncPushReceiptItem processSingleItem(
            AuthenticatedUser actor,
            UUID instanceId,
            long expectedSyncEpoch,
            SyncDtos.SyncMutationItem item
    ) {
        try {
            if ("ledger".equals(item.scope()) && "category".equals(item.entityType())) {
                var write = categoryMutation(actor, instanceId, expectedSyncEpoch, item);
                return new SyncDtos.SyncPushReceiptItem(item.mutationId(), "category", item.entityId(),
                        write.replay() ? "idempotent_replay" : "accepted", write.result().category().lastSeq(),
                        Map.of(), null, null, null, null, null);
            }
            String payloadHash = computeCanonicalPayloadHash(item);
            return lockOrderer.execute(
                    () -> buildLockPlan(actor, item),
                    locked -> executeLockedItem(actor, instanceId, expectedSyncEpoch, item, payloadHash, locked)
            );
        } catch (ConflictReceiptException ex) {
            return ex.receipt();
        } catch (DuplicateKeyException ex) {
            return rejectedReceipt(item, ErrorCode.BASE_SEQ_CONFLICT, "Duplicate entity or unique constraint violation", false);
        } catch (PessimisticLockingFailureException | QueryTimeoutException ex) {
            return rejectedReceipt(item, ErrorCode.LOCK_TIMEOUT, "Concurrent write lock timeout, please retry", true);
        } catch (ApiException ex) {
            if (ex.getDetails() != null && ex.getDetails().containsKey("server_record")) {
                return new SyncDtos.SyncPushReceiptItem(item.mutationId(), item.entityType(), item.entityId(), "conflict",
                        null, null, ex.getErrorCode(), ex.getMessage(), false, ex.getErrorCode() == ErrorCode.TOMBSTONE_CONFLICT,
                        objectMapper.valueToTree(ex.getDetails().get("server_record")));
            }
            return rejectedReceipt(item, ex.getErrorCode(), ex.getMessage(), ex.isRetryable());
        } catch (IllegalArgumentException ex) {
            return rejectedReceipt(item, ErrorCode.VALIDATION_FAILED, ex.getMessage(), false);
        }
    }

    public record CategoryWrite(CategoryMutationService.Result result, boolean replay) {}

    public CategoryWrite categoryMutation(AuthenticatedUser actor, UUID instanceId, long syncEpoch, SyncDtos.SyncMutationItem item) {
        UUID user = actor.user().id();
        UUID ledger = item.ledgerId();
        if (ledger == null || !"category".equals(item.entityType()) || !"ledger".equals(item.scope())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Expected ledger category");
        }
        String hash = computeCanonicalPayloadHash(item);
        return lockOrderer.execute(() -> categories.lockPlan(item), locked -> {
            checkMeta(instanceId, syncEpoch);
            var member = requireMembership(user, item);
            if (!"owner".equals(member.role())) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Owner required");
            }
            var stored = findLedgerIdempotency(user, ledger, member.membershipEpoch(), syncEpoch, item.mutationId());
            if (stored.isPresent()) {
                if (!hash.equals(stored.get().payloadHash())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.IDEMPOTENCY_PAYLOAD_MISMATCH, "Mutation ID reused");
                }
                return new CategoryWrite(objectMapper.readValue(stored.get().receiptJson(), CategoryMutationService.Result.class), true);
            }
            if (member.contentEpoch() != requireEpoch(item.contentEpoch(), "content_epoch")) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH, "content_epoch mismatch");
            }
            var result = categories.apply(user, item, locked, clock.instant());
            saveLedgerIdempotency(user, ledger, member.membershipEpoch(), syncEpoch, item.mutationId(), hash, result);
            return new CategoryWrite(result, false);
        });
    }

    private WriteTransactionLockOrderer.LockPlan buildLockPlan(
            AuthenticatedUser actor,
            SyncDtos.SyncMutationItem item
    ) {
        Set<UUID> accountIds = new LinkedHashSet<>();
        Set<UUID> userIds = new LinkedHashSet<>();
        Set<UUID> ledgerIds = new LinkedHashSet<>();

        if ("user".equals(item.scope())) {
            userIds.add(actor.user().id());
            if ("account".equals(item.entityType())) {
                accountIds.add(item.entityId());
                if ("archive".equals(item.operation())) {
                    userIds.addAll(jdbcClient.sql("""
                                    SELECT DISTINCT user_id FROM recurring_tasks
                                    WHERE deleted_at IS NULL AND enabled = TRUE
                                      AND (txn_template->>'account_id' = :aidStr OR txn_template->>'to_account_id' = :aidStr)
                                    """)
                            .param("aidStr", item.entityId().toString())
                            .query(UUID.class)
                            .list());
                }
            } else if ("transaction".equals(item.entityType())) {
                addUuidIfPresent(accountIds, optUuid(item.payload(), "account_id"));
                addUuidIfPresent(accountIds, optUuid(item.payload(), "to_account_id"));
                transactionRepository.findById(item.entityId()).ifPresent(existing -> {
                    addUuidIfPresent(accountIds, existing.accountId());
                    addUuidIfPresent(accountIds, existing.toAccountId());
                    addUuidIfPresent(ledgerIds, existing.ledgerId());
                });
                addUuidIfPresent(ledgerIds, resolveEffectiveReferencedLedgerId(item));
            } else if ("saving_plan".equals(item.entityType())) {
                // §5.3: a saving plan binds an account, and §5.3 forbids binding an
                // ARCHIVED account. The archive path locks the account row, so the
                // bound account MUST be in the lock set too (§6.1 lock order) or a
                // concurrent archive could slip in between the check and the write.
                addUuidIfPresent(accountIds, optUuid(item.payload(), "account_id"));
                savingPlanService.findById(item.entityId()).ifPresent(existing ->
                        addUuidIfPresent(accountIds, existing.accountId()));
            } else if ("account_valuation".equals(item.entityType())) {
                // §5.8: valuation binds an account; include it in the lock set for archive races.
                addUuidIfPresent(accountIds, optUuid(item.payload(), "account_id"));
                jdbcClient.sql("SELECT account_id FROM account_valuations WHERE id = :id")
                        .param("id", item.entityId()).query(UUID.class).optional()
                        .ifPresent(accountIds::add);
            } else if ("recurring_task".equals(item.entityType())) {
                // §5.6: a recurring task binds an account; same archive-race guard.
                addUuidIfPresent(ledgerIds, item.referencedLedgerId());
                addUuidIfPresent(ledgerIds, item.ledgerId());
                addUuidIfPresent(ledgerIds, optUuid(item.payload(), "ledger_id"));
                JsonNode template = item.payload().path("txn_template");
                addUuidIfPresent(accountIds, optUuid(template, "account_id"));
                addUuidIfPresent(accountIds, optUuid(template, "to_account_id"));
                recurringTaskService.findById(item.entityId()).ifPresent(existing -> {
                    addUuidIfPresent(ledgerIds, existing.ledgerId());
                    JsonNode existingTemplate = existing.txnTemplate();
                    addUuidIfPresent(accountIds, optUuid(existingTemplate, "account_id"));
                    addUuidIfPresent(accountIds, optUuid(existingTemplate, "to_account_id"));
                });
            }
        } else if ("ledger".equals(item.scope())) {
            if (item.ledgerId() != null) {
                ledgerIds.add(item.ledgerId());
            }
            if ("transaction".equals(item.entityType())) {
                addUuidIfPresent(accountIds, optUuid(item.payload(), "account_id"));
                addUuidIfPresent(accountIds, optUuid(item.payload(), "to_account_id"));
                transactionRepository.findById(item.entityId()).ifPresent(existing -> {
                    addUuidIfPresent(accountIds, existing.accountId());
                    addUuidIfPresent(accountIds, existing.toAccountId());
                    if ("delete".equals(item.operation()) && "expense".equals(existing.type())) {
                        for (TransactionRecord refund : transactionRepository.findActiveRefundsForOriginal(existing.id())) {
                            addUuidIfPresent(accountIds, refund.accountId());
                            addUuidIfPresent(accountIds, refund.toAccountId());
                        }
                    }
                });
            }
        }

        return WriteTransactionLockOrderer.LockPlan.of(accountIds, userIds, ledgerIds);
    }

    private SyncDtos.SyncPushReceiptItem executeLockedItem(
            AuthenticatedUser actor,
            UUID instanceId,
            long expectedSyncEpoch,
            SyncDtos.SyncMutationItem item,
            String payloadHash,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        checkMeta(instanceId, expectedSyncEpoch);
        if ("user".equals(item.scope())) {
            return executeUserScopeItem(actor, expectedSyncEpoch, item, payloadHash, locked);
        }
        if ("ledger".equals(item.scope())) {
            return executeLedgerScopeItem(actor, expectedSyncEpoch, item, payloadHash, locked);
        }
        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Unsupported scope: " + item.scope());
    }

    private void checkMeta(UUID instanceId, long expectedSyncEpoch) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(instanceId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH, "instance_id mismatch");
        }
        if (meta.syncEpoch() != expectedSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH, "sync_epoch mismatch");
        }

    }

    private UUID resolveEffectiveReferencedLedgerId(SyncDtos.SyncMutationItem item) {
        UUID topRef = item.referencedLedgerId();
        UUID fallbackLedgerId = "recurring_task".equals(item.entityType()) ? item.ledgerId() : null;
        if (topRef != null && fallbackLedgerId != null && !topRef.equals(fallbackLedgerId)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "referenced_ledger_id and ledger_id must match when both are provided");
        }
        UUID headerRef = topRef != null ? topRef : fallbackLedgerId;
        UUID payloadRef = ("transaction".equals(item.entityType()) || "recurring_task".equals(item.entityType()))
                ? optUuid(item.payload(), "ledger_id") : null;
        if (headerRef != null && payloadRef != null && !headerRef.equals(payloadRef)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "referenced_ledger_id and payload.ledger_id must match when both are provided");
        }
        return headerRef != null ? headerRef : payloadRef;
    }

    private SyncDtos.SyncPushReceiptItem executeUserScopeItem(
            AuthenticatedUser actor,
            long syncEpoch,
            SyncDtos.SyncMutationItem item,
            String payloadHash,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        UUID effectiveRefLedgerId = resolveEffectiveReferencedLedgerId(item);

        // Re-auth referenced ledger BEFORE idempotency replay if referenced_ledger_id or payload.ledger_id is present
        TransactionRepository.LedgerMembershipSnapshot refMembership = null;
        if (effectiveRefLedgerId != null) {
            refMembership = transactionRepository
                    .findActiveLedgerMembership(effectiveRefLedgerId, actor.user().id())
                    .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                            "Insufficient permissions for referenced ledger"));
        }

        // Check user-scope idempotency table
        Optional<IdempotencyEntry> existingIdem = findUserIdempotency(actor.user().id(), syncEpoch, item.mutationId());
        if (existingIdem.isPresent()) {
            return handleIdempotencyHit(item, payloadHash, existingIdem.get());
        }

        // Validate referenced ledger epochs on fresh execution
        if (effectiveRefLedgerId != null) {
            String rawMemEpoch = item.referencedLedgerMembershipEpoch() != null
                    ? item.referencedLedgerMembershipEpoch()
                    : ("recurring_task".equals(item.entityType()) ? item.membershipEpoch() : null);
            String rawContentEpoch = item.referencedLedgerContentEpoch() != null
                    ? item.referencedLedgerContentEpoch()
                    : ("recurring_task".equals(item.entityType()) ? item.contentEpoch() : null);
            long reqRefMemEpoch = requireEpoch(rawMemEpoch, "referenced_ledger_membership_epoch");
            long reqRefContentEpoch = requireEpoch(rawContentEpoch, "referenced_ledger_content_epoch");
            if (refMembership.membershipEpoch() != reqRefMemEpoch) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                        "referenced_ledger_membership_epoch mismatch");
            }
            if (refMembership.contentEpoch() != reqRefContentEpoch) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                        "referenced_ledger_content_epoch mismatch");
            }
        }

        SyncDtos.SyncPushReceiptItem receipt = switch (item.entityType()) {
            case "account" -> applyAccountMutation(actor, item, locked);
            case "account_valuation" -> applyValuationMutation(actor, item, locked);
            case "transaction" -> applyUserTransactionMutation(actor, item, locked);
            case "saving_plan" -> applySavingPlanMutation(actor, item, locked);
            case "recurring_task" -> applyRecurringTaskMutation(actor, item, locked);
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported user-scope entity_type: " + item.entityType());
        };

        saveUserIdempotency(actor.user().id(), syncEpoch, item.mutationId(), payloadHash, receipt);
        return receipt;
    }

    private TransactionRepository.LedgerMembershipSnapshot requireMembership(UUID user, SyncDtos.SyncMutationItem item) {
        var membership = transactionRepository.findActiveLedgerMembership(item.ledgerId(), user)
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Insufficient permissions"));
        if (membership.membershipEpoch() != requireEpoch(item.membershipEpoch(), "membership_epoch")) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH, "membership_epoch mismatch");
        }
        return membership;
    }

    private SyncDtos.SyncPushReceiptItem executeLedgerScopeItem(
            AuthenticatedUser actor,
            long syncEpoch,
            SyncDtos.SyncMutationItem item,
            String payloadHash,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (item.ledgerId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "ledger_id is required for ledger-scope mutations");
        }
        long reqMembershipEpoch = requireEpoch(item.membershipEpoch(), "membership_epoch");
        long reqContentEpoch = requireEpoch(item.contentEpoch(), "content_epoch");

        var membership = requireMembership(actor.user().id(), item);

        // Check ledger-scope idempotency table
        Optional<IdempotencyEntry> existingIdem = findLedgerIdempotency(
                actor.user().id(), item.ledgerId(), reqMembershipEpoch, syncEpoch, item.mutationId());
        if (existingIdem.isPresent()) {
            return handleIdempotencyHit(item, payloadHash, existingIdem.get());
        }

        if (membership.contentEpoch() != reqContentEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                    "content_epoch mismatch");
        }

        SyncDtos.SyncPushReceiptItem receipt = switch (item.entityType()) {
            case "transaction" -> applyLedgerTransactionMutation(actor, item, locked);
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported ledger-scope entity_type: " + item.entityType());
        };

        saveLedgerIdempotency(actor.user().id(), item.ledgerId(), reqMembershipEpoch, syncEpoch, item.mutationId(), payloadHash, receipt);
        return receipt;
    }

    private SyncDtos.SyncPushReceiptItem applyAccountMutation(
            AuthenticatedUser actor,
            SyncDtos.SyncMutationItem item,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        JsonNode p = item.payload();
        Instant now = clock.instant();

        return switch (item.operation()) {
            case "create" -> {
                String accountGroup = requireText(p, "account_group", 16);
                String subType = requireText(p, "sub_type", 32);
                if (!AccountGroupSubTypeCatalog.isValidGroup(accountGroup)
                        || !AccountGroupSubTypeCatalog.isValidSubTypeForGroup(accountGroup, subType)) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "Invalid account_group or sub_type");
                }
                String name = requireText(p, "name", 64);
                String iconKey = requireText(p, "icon_key", 64);
                String note = optText(p, "note", 200);
                boolean includeInNetWorth = !p.has("include_in_net_worth") || p.get("include_in_net_worth").asBoolean(true);
                long openingBalanceCent = p.has("opening_balance_cent") && !p.get("opening_balance_cent").isNull()
                        ? optLong(p, "opening_balance_cent") : 0L;
                validateSignedAmount(openingBalanceCent);

                LocalDate reqEffectiveDate = optLocalDate(p, "opening_effective_date");
                LocalDate effectiveDate;
                if (openingBalanceCent == 0L) {
                    if (reqEffectiveDate != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                                "Zero-balance account must have null opening_effective_date");
                    }
                    effectiveDate = null;
                } else {
                    effectiveDate = reqEffectiveDate != null ? reqEffectiveDate
                            : LocalDate.ofInstant(now, TimeFormatters.BIZ_ZONE);
                }

                if (accountRepository.existsActiveName(actor.user().id(), name, null)) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                            "Account name already exists: " + name);
                }

                AccountService.OpeningSplit requestedSplit = AccountService.requestedOpeningSplit(accountGroup,
                        openingBalanceCent, optInt(p, "statement_day"),
                        p.has("opening_billed_debt_cent") && !p.get("opening_billed_debt_cent").isNull()
                                ? optLong(p, "opening_billed_debt_cent") : null,
                        optLocalDate(p, "baseline_statement_date"),
                        LocalDate.ofInstant(now, TimeFormatters.BIZ_ZONE));
                AccountService.OpeningSplit split = requestedSplit != null ? requestedSplit
                        : new AccountService.OpeningSplit(
                                AccountGroupSubTypeCatalog.GROUP_CREDIT.equals(accountGroup)
                                        ? (openingBalanceCent < 0L ? "pending_split" : "confirmed") : null,
                                null, null);
                Integer reqSort = optInt(p, "sort");
                int sort = reqSort != null ? reqSort : 0;

                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                AccountRecord record = new AccountRecord(
                        item.entityId(),
                        actor.user().id(),
                        accountGroup,
                        subType,
                        iconKey,
                        name,
                        note,
                        includeInNetWorth,
                        openingBalanceCent,
                        effectiveDate,
                        1L,
                        sort,
                        optLong(p, "credit_limit_cent"),
                        optInt(p, "statement_day"),
                        optDueRuleType(p),
                        optDueRuleValue(p),
                        exactToken(p, "statement_day_inclusion"),
                        split.state(), split.date(), split.billedCent(),
                        null,
                        now,
                        now,
                        null,
                        newSeq
                );
                AccountService.validateCreditCardFields(record);
                accountRepository.insert(record);
                yield acceptedReceipt(item, newSeq, Map.of(record.id(), "1"));
            }
            case "update" -> {
                AccountRecord existing = requireOwnedAccount(locked.account(item.entityId()), actor.user().id());
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(AccountService.toDto(existing)));

                String name = requireText(p, "name", 64);
                String iconKey = requireText(p, "icon_key", 64);
                String note = optText(p, "note", 200);
                boolean includeInNetWorth = p.has("include_in_net_worth")
                        ? p.get("include_in_net_worth").asBoolean(existing.includeInNetWorth())
                        : existing.includeInNetWorth();
                long newOpening = p.has("opening_balance_cent") && !p.get("opening_balance_cent").isNull()
                        ? optLong(p, "opening_balance_cent") : existing.openingBalanceCent();
                validateSignedAmount(newOpening);
                boolean openingChanged = existing.openingBalanceCent() != newOpening;

                LocalDate reqEffDate = optLocalDate(p, "opening_effective_date");
                LocalDate newEffDate;
                if (newOpening == 0L) {
                    if (reqEffDate != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                                "Zero-balance account must have null opening_effective_date");
                    }
                    newEffDate = null;
                } else {
                    newEffDate = reqEffDate != null ? reqEffDate
                            : (existing.openingEffectiveDate() != null
                                ? existing.openingEffectiveDate()
                                : LocalDate.ofInstant(now, TimeFormatters.BIZ_ZONE));
                }

                if (existing.archivedAt() != null
                        && (openingChanged || !Objects.equals(existing.openingEffectiveDate(), newEffDate))) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                            "Archived account cannot modify opening balance or effective date");
                }
                // Before any bookkeeping record exists the opening amount is still initialization input; the
                // balance version guard catches a concurrent first transaction (which never bumps last_seq).
                if (p.has("initialization_only") && p.get("initialization_only").asBoolean(false)
                        && (openingChanged || !Objects.equals(existing.openingEffectiveDate(), newEffDate))) {
                    String expectedRaw = exactToken(p, "expected_account_balance_version");
                    boolean blocked = referenceInspector.hasActiveBookkeepingRecords(existing.id())
                            || (expectedRaw != null
                                && SyncHandshakeService.parseUint64(expectedRaw, "expected_account_balance_version")
                                    != existing.accountBalanceVersion());
                    if (blocked) {
                        throw new ConflictReceiptException(new SyncDtos.SyncPushReceiptItem(
                                item.mutationId(), item.entityType(), item.entityId(), "conflict",
                                null, null, ErrorCode.ACCOUNT_BALANCE_VERSION_MISMATCH,
                                "Account already has bookkeeping records or its balance baseline changed",
                                false, false, objectMapper.valueToTree(AccountService.toDto(existing))));
                    }
                }
                if (newEffDate != null) {
                    Optional<LocalDate> earliest = referenceInspector.findEarliestActiveEffectiveDate(existing.id());
                    if (earliest.isPresent() && newEffDate.isAfter(earliest.get())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                                "opening_effective_date later than earliest active transaction");
                    }
                }
                if (!existing.name().equals(name)
                        && accountRepository.existsActiveName(actor.user().id(), name, existing.id())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NAME_CONFLICT,
                            "Account name already exists: " + name);
                }

                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                long nextBalVer = openingChanged || !Objects.equals(existing.openingEffectiveDate(), newEffDate)
                        ? existing.accountBalanceVersion() + 1L : existing.accountBalanceVersion();
                Integer statementDay = p.has("statement_day") ? optInt(p, "statement_day") : existing.statementDay();
                String inclusion = p.has("statement_day_inclusion") ? exactToken(p, "statement_day_inclusion")
                        : existing.statementDayInclusion();
                AccountService.OpeningSplit requestedSplit = AccountService.requestedOpeningSplit(
                        existing.accountGroup(), newOpening, statementDay,
                        p.has("opening_billed_debt_cent") && !p.get("opening_billed_debt_cent").isNull()
                                ? optLong(p, "opening_billed_debt_cent") : null,
                        optLocalDate(p, "baseline_statement_date"),
                        LocalDate.ofInstant(now, TimeFormatters.BIZ_ZONE));
                var split = requestedSplit != null ? requestedSplit
                        : AccountService.openingSplit(existing, newOpening, newEffDate, statementDay, inclusion);
                Integer reqSort = optInt(p, "sort");
                int sort = reqSort != null ? reqSort : existing.sort();

                AccountRecord updated = new AccountRecord(
                        existing.id(),
                        existing.userId(),
                        existing.accountGroup(),
                        existing.subType(),
                        iconKey,
                        name,
                        note,
                        includeInNetWorth,
                        newOpening,
                        newEffDate,
                        nextBalVer,
                        sort,
                        p.has("credit_limit_cent") ? optLong(p, "credit_limit_cent") : existing.creditLimitCent(),
                        statementDay,
                        p.has("due_day_rule") ? optDueRuleType(p) : existing.dueDayRuleType(),
                        p.has("due_day_rule") ? optDueRuleValue(p) : existing.dueDayRuleValue(),
                        inclusion,
                        split.state(), split.date(), split.billedCent(),
                        existing.archivedAt(),
                        existing.createdAt(),
                        now,
                        null,
                        newSeq
                );
                AccountService.validateCreditCardFields(updated);
                accountRepository.update(updated);
                yield acceptedReceipt(item, newSeq, Map.of(updated.id(), Uint64Strings.format(nextBalVer)));
            }
            case "archive" -> {
                AccountRecord existing = requireOwnedAccount(locked.account(item.entityId()), actor.user().id());
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(AccountService.toDto(existing)));
                boolean archiveBoundPlans = p != null && p.path("archive_bound_saving_plans").asBoolean(false);
                List<UUID> boundPlanIds = jdbcClient.sql("""
                        SELECT id FROM saving_plans
                        WHERE user_id = :uid AND account_id = :aid AND status = 'active' AND deleted_at IS NULL
                        ORDER BY id ASC
                        """).param("uid", actor.user().id()).param("aid", existing.id()).query(UUID.class).list();
                if (!boundPlanIds.isEmpty() && !archiveBoundPlans) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ENTITY_REFERENCED_ARCHIVE_ONLY,
                            "Account has active bound saving plans; set archive_bound_saving_plans=true to archive them together");
                }

                record TaskRef(UUID id, UUID ownerId) {}
                List<TaskRef> affectedTasks = jdbcClient.sql("""
                        SELECT id, user_id FROM recurring_tasks
                        WHERE deleted_at IS NULL AND enabled = TRUE
                          AND (txn_template->>'account_id' = :aidStr OR txn_template->>'to_account_id' = :aidStr)
                        ORDER BY user_id ASC, id ASC
                        """).param("aidStr", existing.id().toString())
                        .query((rs, rn) -> new TaskRef(rs.getObject("id", UUID.class), rs.getObject("user_id", UUID.class)))
                        .list();
                for (TaskRef task : affectedTasks) {
                    if (!locked.hasLockedUser(task.ownerId())) {
                        throw new WriteTransactionLockOrderer.LockSetChangedException(
                                "Missing user lock for recurring task owner " + task.ownerId());
                    }
                }

                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                Instant archivedAt = existing.archivedAt() != null ? existing.archivedAt() : now;
                AccountRecord archived = new AccountRecord(
                        existing.id(), existing.userId(), existing.accountGroup(), existing.subType(),
                        existing.iconKey(), existing.name(), existing.note(), existing.includeInNetWorth(),
                        existing.openingBalanceCent(), existing.openingEffectiveDate(),
                        existing.accountBalanceVersion(), existing.sort(), existing.creditLimitCent(),
                        existing.statementDay(), existing.dueDayRuleType(), existing.dueDayRuleValue(),
                        existing.statementDayInclusion(), existing.debtBaselineState(),
                        existing.baselineStatementDate(), existing.openingBilledDebtCent(),
                        archivedAt, existing.createdAt(), now, null, newSeq
                );
                accountRepository.update(archived);

                // §10.3: Atomically archive active saving plans bound to this account in the SAME locked transaction
                for (UUID planId : boundPlanIds) {
                    long planSeq = locked.incrementUserSeq(actor.user().id(), now);
                    jdbcClient.sql("""
                            UPDATE saving_plans
                            SET status = 'archived', updated_at = :now, last_seq = :seq
                            WHERE id = :id
                            """)
                            .param("now", java.sql.Timestamp.from(now))
                            .param("seq", planSeq)
                            .param("id", planId)
                            .update();
                }

                // §9: Auto-pause ALL active recurring tasks (across all users) referencing this archived account atomically
                for (TaskRef task : affectedTasks) {
                    long taskSeq = locked.incrementUserSeq(task.ownerId(), now);
                    jdbcClient.sql("""
                            UPDATE recurring_tasks
                            SET enabled = FALSE, paused_reason = 'account_archived', next_run_at = NULL,
                                updated_at = :now, last_seq = :seq
                            WHERE id = :id
                            """)
                            .param("now", java.sql.Timestamp.from(now))
                            .param("seq", taskSeq)
                            .param("id", task.id())
                            .update();
                }

                yield acceptedReceipt(item, newSeq, Map.of(archived.id(), Uint64Strings.format(archived.accountBalanceVersion())));
            }
            case "unarchive" -> {
                AccountRecord existing = requireOwnedAccount(locked.account(item.entityId()), actor.user().id());
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(AccountService.toDto(existing)));
                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                AccountRecord restored = new AccountRecord(
                        existing.id(), existing.userId(), existing.accountGroup(), existing.subType(),
                        existing.iconKey(), existing.name(), existing.note(), existing.includeInNetWorth(),
                        existing.openingBalanceCent(), existing.openingEffectiveDate(),
                        existing.accountBalanceVersion(), existing.sort(), existing.creditLimitCent(),
                        existing.statementDay(), existing.dueDayRuleType(), existing.dueDayRuleValue(),
                        existing.statementDayInclusion(), existing.debtBaselineState(),
                        existing.baselineStatementDate(), existing.openingBilledDebtCent(),
                        null, existing.createdAt(), now, null, newSeq
                );
                accountRepository.update(restored);
                yield acceptedReceipt(item, newSeq, Map.of(restored.id(), Uint64Strings.format(restored.accountBalanceVersion())));
            }
            case "delete" -> {
                AccountRecord existing = requireOwnedAccount(locked.account(item.entityId()), actor.user().id());
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(AccountService.toDto(existing)));
                if (referenceInspector.isAccountReferenced(existing.id())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ENTITY_REFERENCED_ARCHIVE_ONLY,
                            "Account is referenced and can only be archived");
                }
                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                AccountRecord deleted = new AccountRecord(
                        existing.id(), existing.userId(), existing.accountGroup(), existing.subType(),
                        existing.iconKey(), existing.name(), existing.note(), existing.includeInNetWorth(),
                        existing.openingBalanceCent(), existing.openingEffectiveDate(),
                        existing.accountBalanceVersion(), existing.sort(), existing.creditLimitCent(),
                        existing.statementDay(), existing.dueDayRuleType(), existing.dueDayRuleValue(),
                        existing.statementDayInclusion(), existing.debtBaselineState(),
                        existing.baselineStatementDate(), existing.openingBilledDebtCent(),
                        existing.archivedAt(), existing.createdAt(), now, now, newSeq
                );
                accountRepository.update(deleted);
                yield acceptedReceipt(item, newSeq, Map.of(deleted.id(), Uint64Strings.format(deleted.accountBalanceVersion())));
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported account operation: " + item.operation());
        };
    }

    private SyncDtos.SyncPushReceiptItem applyValuationMutation(
            AuthenticatedUser actor,
            SyncDtos.SyncMutationItem item,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        JsonNode p = item.payload();
        Instant now = clock.instant();
        UUID userId = actor.user().id();

        return switch (item.operation()) {
            case "create" -> {
                UUID accountId = requireUuid(p, "account_id");
                long targetBalanceCent = optLong(p, "target_balance_cent") == null
                        ? 0L : optLong(p, "target_balance_cent");
                validateSignedAmount(targetBalanceCent);
                LocalDate effectiveDate = requireLocalDate(p, "effective_date");
                String reason = optText(p, "reason", 200);

                if (!locked.wasAccountPlanned(accountId)) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for valuation account");
                }
                AccountRecord acc = validateOwnedActiveAccount(locked.account(accountId), userId, effectiveDate);
                if (!AccountGroupSubTypeCatalog.GROUP_INVESTMENT.equals(acc.accountGroup())) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "Only investment accounts support valuation");
                }

                long currentBalance = balanceService.computeAccountBalanceAsOf(acc, effectiveDate);
                long deltaCent;
                try {
                    deltaCent = java.math.BigDecimal.valueOf(targetBalanceCent)
                            .subtract(java.math.BigDecimal.valueOf(currentBalance))
                            .longValueExact();
                } catch (ArithmeticException ex) {
                    throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, ErrorCode.SUMMARY_OVERFLOW,
                            "Valuation delta exceeds signed 64-bit range");
                }
                if (deltaCent == 0L) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.ADJUSTMENT_ZERO_DELTA,
                            "Target market value already equals current balance as of " + effectiveDate);
                }

                long newSeq = locked.incrementUserSeq(userId, now);
                long accVer = locked.incrementAccountBalanceVersion(accountId, now);
                try {
                    jdbcClient.sql("""
                            INSERT INTO account_valuations (
                                id, user_id, account_id, delta_cent, target_balance_cent, effective_date,
                                reason, created_at, updated_at, deleted_at, last_seq
                            ) VALUES (
                                :id, :uid, :aid, :delta, :target, :edate,
                                :reason, :now, :now, NULL, :seq
                            )
                            """)
                            .param("id", item.entityId())
                            .param("uid", userId)
                            .param("aid", accountId)
                            .param("delta", deltaCent)
                            .param("target", targetBalanceCent)
                            .param("edate", java.sql.Date.valueOf(effectiveDate))
                            .param("reason", reason)
                            .param("now", java.sql.Timestamp.from(now))
                            .param("seq", newSeq)
                            .update();
                } catch (DuplicateKeyException ex) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                            "Valuation id already exists: " + item.entityId());
                }
                yield acceptedReceipt(item, newSeq, Map.of(accountId, Uint64Strings.format(accVer)));
            }
            case "delete" -> {
                var existing = jdbcClient.sql("""
                        SELECT id, user_id, account_id, deleted_at, last_seq
                        FROM account_valuations WHERE id = :id
                        """).param("id", item.entityId())
                        .query((rs, rn) -> new Object[]{
                                rs.getObject("user_id", UUID.class),
                                rs.getObject("account_id", UUID.class),
                                rs.getTimestamp("deleted_at") != null,
                                rs.getLong("last_seq")
                        }).optional().orElse(null);
                if (existing == null || !existing[0].equals(userId)) {
                    throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Valuation not found");
                }
                boolean alreadyDeleted = (Boolean) existing[2];
                long existingSeq = (Long) existing[3];
                if (alreadyDeleted) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Valuation already deleted");
                }
                Long reqBase = optLong(p, "base_seq");
                if (item.baseSeq() != null) {
                    long expectedBase = SyncHandshakeService.parseUint64(item.baseSeq(), "base_seq");
                    if (existingSeq != expectedBase) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
                    }
                }
                UUID accountId = (UUID) existing[1];
                AccountRecord acc = locked.account(accountId);
                if (acc == null || !acc.userId().equals(userId)) {
                    throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
                }
                if (acc.archivedAt() != null) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                            "Cannot delete valuation of an archived account");
                }
                long newSeq = locked.incrementUserSeq(userId, now);
                long accVer = locked.incrementAccountBalanceVersion(accountId, now);
                jdbcClient.sql("""
                        UPDATE account_valuations
                        SET deleted_at = :now, updated_at = :now, last_seq = :seq
                        WHERE id = :id
                        """)
                        .param("now", java.sql.Timestamp.from(now))
                        .param("seq", newSeq)
                        .param("id", item.entityId())
                        .update();
                yield acceptedReceipt(item, newSeq, Map.of(accountId, Uint64Strings.format(accVer)));
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported account_valuation operation: " + item.operation());
        };
    }

    private SyncDtos.SyncPushReceiptItem applyUserTransactionMutation(
            AuthenticatedUser actor,
            SyncDtos.SyncMutationItem item,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        JsonNode p = item.payload();
        Instant now = clock.instant();

        return switch (item.operation()) {
            case "create" -> {
                String type = requireText(p, "type", 16);
                if (!"transfer".equals(type)) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "User-scope transaction create only supports type 'transfer'");
                }
                long amountCent = requirePositiveAmount(p);
                UUID fromId = requireUuid(p, "account_id");
                UUID toId = requireUuid(p, "to_account_id");
                if (fromId.equals(toId)) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                            "Transfer accounts must be different");
                }
                LocalDate bizDate = requireLocalDate(p, "biz_date");
                String bizTime = normalizeBizTime(optText(p, "biz_time", 5));
                String note = optText(p, "note", 500);
                UUID linkedLedgerId = resolveEffectiveReferencedLedgerId(item);

                AccountRecord fromAcc = linkedLedgerId == null
                        ? validateOwnedActiveAccount(locked.account(fromId), actor.user().id(), bizDate)
                        : transactionService.validateLedgerAccountAccess(locked.account(fromId), linkedLedgerId, actor.user().id(), bizDate, false, true);
                AccountRecord toAcc = linkedLedgerId == null
                        ? validateOwnedActiveAccount(locked.account(toId), actor.user().id(), bizDate)
                        : transactionService.validateLedgerAccountAccess(locked.account(toId), linkedLedgerId, actor.user().id(), bizDate, false, true);
                UUID savingPlanId = optUuid(p, "saving_plan_id");
                if (savingPlanId != null) {
                    savingPlanService.validateTransactionSavingPlanLink(
                            actor.user().id(), savingPlanId, null, "transfer", fromAcc.id(), toAcc.id(), bizDate, true);
                }

                String source = normalizeSource(optText(p, "source", 16));
                String importSourceId = optText(p, "import_source_id", 128);
                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                long fromVer = locked.incrementAccountBalanceVersion(fromAcc.id(), now);
                long toVer = locked.incrementAccountBalanceVersion(toAcc.id(), now);

                TransactionRecord record = new TransactionRecord(
                        item.entityId(), "user", actor.user().id(), linkedLedgerId, false,
                        "transfer", amountCent, fromAcc.id(), toAcc.id(), null, null, null, null,
                        savingPlanId, null, null, null, null, null,
                        note, source, importSourceId, bizDate, bizTime, actor.user().id(), now, now, null, newSeq
                );
                transactionRepository.insert(record);

                Map<UUID, String> versions = new LinkedHashMap<>();
                versions.put(fromAcc.id(), Uint64Strings.format(fromVer));
                versions.put(toAcc.id(), Uint64Strings.format(toVer));
                yield acceptedReceipt(item, newSeq, versions);
            }
            case "update" -> {
                TransactionRecord existing = transactionRepository.findById(item.entityId())
                        .filter(t -> "user".equals(t.scope()) && t.ownerUserId().equals(actor.user().id()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                "Transaction not found"));
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(TransactionService.toDtoForViewer(existing, actor.user().id())));

                String reqType = optText(p, "type", 16);
                if (reqType != null && !reqType.equals(existing.type())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TRANSACTION_TYPE_IMMUTABLE,
                            "Transaction type is immutable; delete and recreate instead");
                }

                long amountCent = p.has("amount_cent") ? requirePositiveAmount(p) : existing.amountCent();
                UUID newFromId = p.has("account_id") ? requireUuid(p, "account_id") : existing.accountId();
                UUID newToId = p.has("to_account_id") ? optUuid(p, "to_account_id") : existing.toAccountId();
                LocalDate newBizDate = p.has("biz_date") ? requireLocalDate(p, "biz_date") : existing.bizDate();
                String newBizTime = p.has("biz_time") ? normalizeBizTime(optText(p, "biz_time", 5)) : existing.bizTime();
                String newNote = p.has("note") ? optText(p, "note", 500) : existing.note();
                UUID newLedgerId = item.referencedLedgerId() != null
                        ? item.referencedLedgerId()
                        : (p.has("ledger_id") ? optUuid(p, "ledger_id") : existing.ledgerId());
                UUID newSavingPlanId = p.has("saving_plan_id") ? optUuid(p, "saving_plan_id") : existing.savingPlanId();

                // Form 4 personal archive: frozen facts, note-only edit allowed
                if (existing.originTransactionId() != null) {
                    boolean factChanged = existing.amountCent() != amountCent
                            || !Objects.equals(existing.accountId(), newFromId)
                            || !existing.bizDate().equals(newBizDate)
                            || !Objects.equals(existing.bizTime(), newBizTime)
                            || !Objects.equals(existing.savingPlanId(), newSavingPlanId)
                            || newLedgerId != null;
                    if (factChanged) {
                        throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                                "Personal archive transaction financial facts are read-only");
                    }
                    long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                    TransactionRecord updated = new TransactionRecord(
                            existing.id(), existing.scope(), existing.ownerUserId(), existing.ledgerId(),
                            existing.authorDetached(), existing.type(), existing.amountCent(),
                            existing.accountId(), existing.toAccountId(), existing.categoryId(),
                            existing.originalTransactionId(), existing.recurringTaskId(), existing.plannedOccurrence(),
                            existing.savingPlanId(), existing.originLedgerId(), existing.originTransactionId(),
                            existing.detachedLedgerName(), existing.detachedCategoryName(), existing.detachedAt(),
                            newNote, existing.source(), existing.importSourceId(),
                            existing.bizDate(), existing.bizTime(), existing.createdBy(),
                            existing.createdAt(), now, null, newSeq
                    );
                    transactionRepository.update(updated);
                    Map<UUID, String> versions = new LinkedHashMap<>();
                    if (existing.accountId() != null && locked.hasLockedAccount(existing.accountId())) {
                        versions.put(existing.accountId(), Uint64Strings.format(
                                locked.account(existing.accountId()).accountBalanceVersion()));
                    }
                    yield acceptedReceipt(item, newSeq, versions);
                }

                // Form 3 personal transfer
                if (newToId == null) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "to_account_id is required for personal transfer");
                }
                if (newFromId.equals(newToId)) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                            "Transfer accounts must be different");
                }
                if ((existing.accountId() != null && !locked.wasAccountPlanned(existing.accountId()))
                        || (existing.toAccountId() != null && !locked.wasAccountPlanned(existing.toAccountId()))
                        || !locked.wasAccountPlanned(newFromId)
                        || !locked.wasAccountPlanned(newToId)) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for transfer account");
                }

                AccountRecord oldFrom = locked.account(existing.accountId());
                AccountRecord oldTo = locked.account(existing.toAccountId());
                AccountRecord newFrom = locked.account(newFromId);
                AccountRecord newTo = locked.account(newToId);
                TransactionService.validateAccountEditBoundary(
                        oldFrom, newFrom, actor.user().id(), existing.amountCent(), amountCent, existing.bizDate(), newBizDate);
                TransactionService.validateAccountEditBoundary(
                        oldTo, newTo, actor.user().id(), existing.amountCent(), amountCent, existing.bizDate(), newBizDate);
                if (newLedgerId != null && ledgerAccountService.hasAnyBoundAccounts(newLedgerId)) {
                    if (!ledgerAccountService.isAccountBoundToLedger(newLedgerId, newFrom.id())
                            || !ledgerAccountService.isAccountBoundToLedger(newLedgerId, newTo.id())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NOT_BOUND_TO_LEDGER,
                                "Transfer accounts are not bound to target ledger");
                    }
                }

                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                Map<UUID, String> versions = new LinkedHashMap<>();
                boolean financialChanged = existing.amountCent() != amountCent
                        || !Objects.equals(existing.accountId(), newFrom.id())
                        || !Objects.equals(existing.toAccountId(), newTo.id())
                        || !existing.bizDate().equals(newBizDate);
                if (financialChanged) {
                    Set<UUID> affected = new LinkedHashSet<>();
                    affected.add(existing.accountId());
                    affected.add(existing.toAccountId());
                    affected.add(newFrom.id());
                    affected.add(newTo.id());
                    for (UUID accId : affected) {
                        if (accId != null) {
                            versions.put(accId, Uint64Strings.format(
                                    locked.incrementAccountBalanceVersion(accId, now)));
                        }
                    }
                } else {
                    versions.put(newFrom.id(), Uint64Strings.format(newFrom.accountBalanceVersion()));
                    versions.put(newTo.id(), Uint64Strings.format(newTo.accountBalanceVersion()));
                }

                if (newSavingPlanId != null) {
                    savingPlanService.validateTransactionSavingPlanLink(
                            actor.user().id(), newSavingPlanId, existing.savingPlanId(),
                            existing.type(), newFrom.id(), newTo.id(), newBizDate, financialChanged);
                }

                TransactionRecord updated = new TransactionRecord(
                        existing.id(), existing.scope(), existing.ownerUserId(), newLedgerId,
                        false, existing.type(), amountCent,
                        newFrom.id(), newTo.id(), null, null,
                        existing.recurringTaskId(), existing.plannedOccurrence(),
                        newSavingPlanId, null, null,
                        newLedgerId == null ? existing.detachedLedgerName() : null,
                        null,
                        newLedgerId == null ? existing.detachedAt() : null,
                        newNote, existing.source(), existing.importSourceId(),
                        newBizDate, newBizTime, existing.createdBy(),
                        existing.createdAt(), now, null, newSeq
                );
                transactionRepository.update(updated);
                yield acceptedReceipt(item, newSeq, versions);
            }
            case "delete" -> {
                TransactionRecord existing = transactionRepository.findById(item.entityId())
                        .filter(t -> "user".equals(t.scope()) && t.ownerUserId().equals(actor.user().id()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                "Transaction not found"));
                if (existing.originTransactionId() != null) {
                    throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                            "Personal archive transaction cannot be deleted");
                }
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(TransactionService.toDtoForViewer(existing, actor.user().id())));
                if ((existing.accountId() != null && !locked.hasLockedAccount(existing.accountId()))
                        || (existing.toAccountId() != null && !locked.hasLockedAccount(existing.toAccountId()))) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for transfer account");
                }
                assertNotArchivedAccount(existing.accountId(), locked);
                assertNotArchivedAccount(existing.toAccountId(), locked);

                long newSeq = locked.incrementUserSeq(actor.user().id(), now);
                Map<UUID, String> versions = new LinkedHashMap<>();
                if (existing.accountId() != null) {
                    versions.put(existing.accountId(), Uint64Strings.format(
                            locked.incrementAccountBalanceVersion(existing.accountId(), now)));
                }
                if (existing.toAccountId() != null) {
                    versions.put(existing.toAccountId(), Uint64Strings.format(
                            locked.incrementAccountBalanceVersion(existing.toAccountId(), now)));
                }
                TransactionRecord deleted = new TransactionRecord(
                        existing.id(), existing.scope(), existing.ownerUserId(), existing.ledgerId(),
                        existing.authorDetached(), existing.type(), existing.amountCent(),
                        existing.accountId(), existing.toAccountId(), existing.categoryId(),
                        existing.originalTransactionId(), existing.recurringTaskId(), existing.plannedOccurrence(),
                        existing.savingPlanId(), existing.originLedgerId(), existing.originTransactionId(),
                        existing.detachedLedgerName(), existing.detachedCategoryName(), existing.detachedAt(),
                        existing.note(), existing.source(), existing.importSourceId(),
                        existing.bizDate(), existing.bizTime(), existing.createdBy(),
                        existing.createdAt(), now, now, newSeq
                );
                transactionRepository.update(deleted);
                yield acceptedReceipt(item, newSeq, versions);
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported user transaction operation: " + item.operation());
        };
    }

    private SyncDtos.SyncPushReceiptItem applyLedgerTransactionMutation(
            AuthenticatedUser actor,
            SyncDtos.SyncMutationItem item,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        JsonNode p = item.payload();
        Instant now = clock.instant();

        return switch (item.operation()) {
            case "create" -> {
                String type = requireText(p, "type", 16);
                if (!"expense".equals(type) && !"income".equals(type) && !"refund".equals(type) && !"transfer".equals(type)) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "Ledger transaction create supports 'expense', 'income', 'refund', or 'transfer'");
                }
                long amountCent = requirePositiveAmount(p);
                UUID accountId = requireUuid(p, "account_id");
                LocalDate bizDate = requireLocalDate(p, "biz_date");
                String bizTime = normalizeBizTime(optText(p, "biz_time", 5));
                String note = optText(p, "note", 500);

                boolean allowMemberInflow = "income".equals(type) || "refund".equals(type);
                AccountRecord account = transactionService.validateLedgerAccountAccess(
                        locked.account(accountId), item.ledgerId(), actor.user().id(), bizDate, allowMemberInflow,
                        "transfer".equals(type));

                UUID toAccountId = null;
                AccountRecord toAccount = null;
                UUID categoryId = null;
                UUID originalTxId = null;
                UUID savingPlanId = null;

                if ("transfer".equals(type)) {
                    if (optUuid(p, "category_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "category_id must be null for transfer transactions");
                    }
                    if (optUuid(p, "original_transaction_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "original_transaction_id must be null for transfer transactions");
                    }
                    if (optUuid(p, "saving_plan_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                "saving_plan_id is not allowed for cross-user ledger transfer");
                    }
                    toAccountId = requireUuid(p, "to_account_id");
                    if (account.id().equals(toAccountId)) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                                "Transfer source and destination accounts must be different");
                    }
                    toAccount = transactionService.validateLedgerAccountAccess(
                            locked.account(toAccountId), item.ledgerId(), actor.user().id(), bizDate, true, true);
                    if (toAccount.userId().equals(actor.user().id())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "Ledger-scope transfer requires a destination account belonging to another member");
                    }
                } else if ("refund".equals(type)) {
                    if (optUuid(p, "category_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "category_id must be null for refund transactions");
                    }
                    if (optUuid(p, "saving_plan_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "saving_plan_id must be null for refund transactions");
                    }
                    originalTxId = requireUuid(p, "original_transaction_id");
                    if (item.entityId().equals(originalTxId)) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_INVALID,
                                "Refund cannot reference itself");
                    }
                    transactionService.validateRefundOriginalAndHeadroom(
                            item.ledgerId(), originalTxId, amountCent, bizDate, null);
                } else {
                    if (optUuid(p, "original_transaction_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "original_transaction_id must be null for expense/income transactions");
                    }
                    if ("expense".equals(type) && optUuid(p, "saving_plan_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                "Only income or transfer transactions may reference a saving_plan_id");
                    }
                    categoryId = requireUuid(p, "category_id");
                    TransactionRepository.CategorySnapshot category = transactionRepository.findCategoryById(categoryId)
                            .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                    "Category not found"));
                    if (category.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Category deleted");
                    }
                    if (!category.ledgerId().equals(item.ledgerId())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN,
                                "Category does not belong to target ledger");
                    }
                    if (!category.kind().equals(type)) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "Category kind mismatch");
                    }
                    if (category.archivedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CATEGORY_ARCHIVED, "Category archived");
                    }
                    savingPlanId = "income".equals(type) ? optUuid(p, "saving_plan_id") : null;
                    if (savingPlanId != null) {
                        if (!account.userId().equals(actor.user().id())) {
                            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                    "Cannot link personal saving plan to another member's account");
                        }
                        savingPlanService.validateTransactionSavingPlanLink(
                                actor.user().id(), savingPlanId, null, type, account.id(), null, bizDate, true);
                    }
                }

                String source = normalizeSource(optText(p, "source", 16));
                String importSourceId = optText(p, "import_source_id", 128);
                long newLedgerSeq = locked.incrementLedgerSeq(item.ledgerId(), now);
                transactionRepository.incrementLedgerVersion(item.ledgerId(), now);
                Map<UUID, String> versions = new LinkedHashMap<>();
                long accVer = locked.incrementAccountBalanceVersion(account.id(), now);
                if (account.userId().equals(actor.user().id())) {
                    versions.put(account.id(), Uint64Strings.format(accVer));
                }
                if (toAccount != null) {
                    long toVer = locked.incrementAccountBalanceVersion(toAccount.id(), now);
                    if (toAccount.userId().equals(actor.user().id())) {
                        versions.put(toAccount.id(), Uint64Strings.format(toVer));
                    }
                }

                TransactionRecord record = new TransactionRecord(
                        item.entityId(), "ledger", actor.user().id(), item.ledgerId(), false,
                        type, amountCent, account.id(), toAccountId, categoryId, originalTxId, null, null,
                        savingPlanId, null, null, null, null, null,
                        note, source, importSourceId, bizDate, bizTime, actor.user().id(), now, now, null, newLedgerSeq
                );
                transactionRepository.insert(record);

                yield acceptedReceipt(item, newLedgerSeq, versions);
            }
            case "update" -> {
                TransactionRecord existing = transactionRepository.findById(item.entityId())
                        .filter(t -> "ledger".equals(t.scope()) && item.ledgerId().equals(t.ledgerId()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                "Transaction not found"));
                if (existing.authorDetached()) {
                    throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                            "Frozen transaction is read-only");
                }
                if (!existing.createdBy().equals(actor.user().id())) {
                    throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_CREATOR_ONLY,
                            "Only creator can edit transaction");
                }
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(TransactionService.toDtoForViewer(existing, actor.user().id())));

                String reqType = optText(p, "type", 16);
                if (reqType != null && !reqType.equals(existing.type())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TRANSACTION_TYPE_IMMUTABLE,
                            "Transaction type is immutable; delete and recreate instead");
                }

                long amountCent = p.has("amount_cent") ? requirePositiveAmount(p) : existing.amountCent();
                UUID newAccountId = p.has("account_id") ? requireUuid(p, "account_id") : existing.accountId();
                UUID newToAccountId = p.has("to_account_id") ? optUuid(p, "to_account_id") : existing.toAccountId();
                LocalDate newBizDate = p.has("biz_date") ? requireLocalDate(p, "biz_date") : existing.bizDate();
                String newBizTime = p.has("biz_time") ? normalizeBizTime(optText(p, "biz_time", 5)) : existing.bizTime();
                String newNote = p.has("note") ? optText(p, "note", 500) : existing.note();

                if ((existing.accountId() != null && !locked.wasAccountPlanned(existing.accountId()))
                        || (existing.toAccountId() != null && !locked.wasAccountPlanned(existing.toAccountId()))
                        || !locked.wasAccountPlanned(newAccountId)
                        || (newToAccountId != null && !locked.wasAccountPlanned(newToAccountId))) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for account");
                }

                boolean isTransfer = "transfer".equals(existing.type());
                boolean allowMemberInflow = "income".equals(existing.type()) || "refund".equals(existing.type());
                if (!isTransfer && newToAccountId != null) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "to_account_id must be null for non-transfer ledger transactions");
                }

                AccountRecord oldAccount = existing.accountId() == null ? null : locked.account(existing.accountId());
                AccountRecord targetAccount = locked.account(newAccountId);
                transactionService.validateLedgerAccountEditBoundary(
                        oldAccount, targetAccount, existing.ledgerId(), actor.user().id(),
                        existing.amountCent(), amountCent, existing.bizDate(), newBizDate,
                        allowMemberInflow);

                AccountRecord oldToAccount = existing.toAccountId() == null ? null : locked.account(existing.toAccountId());
                AccountRecord targetToAccount = null;
                UUID newCategoryId;
                UUID updatedSavingPlanId = null;

                if (isTransfer) {
                    if (newToAccountId == null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "to_account_id is required for ledger transfer transactions");
                    }
                    if (newAccountId.equals(newToAccountId)) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                                "Transfer source and destination accounts must be different");
                    }
                    if (p.has("category_id") && optUuid(p, "category_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "category_id must be null for transfer transactions");
                    }
                    if (p.has("saving_plan_id") && optUuid(p, "saving_plan_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                "saving_plan_id is not allowed for cross-user ledger transfer");
                    }
                    targetToAccount = locked.account(newToAccountId);
                    transactionService.validateLedgerAccountEditBoundary(
                            oldToAccount, targetToAccount, existing.ledgerId(), actor.user().id(),
                            existing.amountCent(), amountCent, existing.bizDate(), newBizDate,
                            true);
                    if (targetToAccount.userId().equals(actor.user().id())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "Ledger-scope transfer destination must belong to another member");
                    }
                    newCategoryId = null;
                } else if ("refund".equals(existing.type())) {
                    if (p.has("category_id") && optUuid(p, "category_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "category_id must be null for refund transactions");
                    }
                    if (p.has("saving_plan_id") && optUuid(p, "saving_plan_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "saving_plan_id must be null for refund transactions");
                    }
                    UUID reqOrigId = optUuid(p, "original_transaction_id");
                    if (reqOrigId != null && !reqOrigId.equals(existing.originalTransactionId())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_IMMUTABLE,
                                "Refund original_transaction_id is immutable");
                    }
                    transactionService.validateRefundOriginalAndHeadroom(
                            existing.ledgerId(), existing.originalTransactionId(), amountCent, newBizDate, existing.id());
                    newCategoryId = null;
                } else {
                    if ("expense".equals(existing.type()) && p.has("saving_plan_id") && optUuid(p, "saving_plan_id") != null) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                "Only income or transfer transactions may reference a saving_plan_id");
                    }
                    newCategoryId = p.has("category_id") ? requireUuid(p, "category_id") : existing.categoryId();
                    if (!Objects.equals(newCategoryId, existing.categoryId())) {
                        TransactionRepository.CategorySnapshot category = transactionRepository.findCategoryById(newCategoryId)
                                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                        "Category not found"));
                        if (category.deletedAt() != null) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Category deleted");
                        }
                        if (!category.ledgerId().equals(item.ledgerId())) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN,
                                    "Category does not belong to target ledger");
                        }
                        if (!category.kind().equals(existing.type())) {
                            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                    "Category kind mismatch");
                        }
                        if (category.archivedAt() != null) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CATEGORY_ARCHIVED, "Category archived");
                        }
                    }
                    if ("expense".equals(existing.type())) {
                        transactionService.validateExpenseRefundProtectionOnUpdate(existing.id(), amountCent, newBizDate);
                    } else if ("income".equals(existing.type())) {
                        updatedSavingPlanId = p.has("saving_plan_id")
                                ? optUuid(p, "saving_plan_id")
                                : existing.savingPlanId();
                    }
                }

                boolean financialChanged = existing.amountCent() != amountCent
                        || !Objects.equals(existing.accountId(), targetAccount.id())
                        || !Objects.equals(existing.toAccountId(), targetToAccount == null ? null : targetToAccount.id())
                        || !existing.bizDate().equals(newBizDate);

                if (updatedSavingPlanId != null) {
                    if (!targetAccount.userId().equals(actor.user().id())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                "Cannot link personal saving plan to another member's account");
                    }
                    savingPlanService.validateTransactionSavingPlanLink(
                            actor.user().id(), updatedSavingPlanId, existing.savingPlanId(),
                            existing.type(), targetAccount.id(), null, newBizDate, financialChanged);
                }

                long newLedgerSeq = locked.incrementLedgerSeq(item.ledgerId(), now);
                transactionRepository.incrementLedgerVersion(item.ledgerId(), now);
                Map<UUID, String> versions = new LinkedHashMap<>();
                if (financialChanged) {
                    Set<UUID> touched = new LinkedHashSet<>();
                    if (existing.accountId() != null) touched.add(existing.accountId());
                    if (existing.toAccountId() != null) touched.add(existing.toAccountId());
                    touched.add(targetAccount.id());
                    if (targetToAccount != null) touched.add(targetToAccount.id());
                    for (UUID accId : touched) {
                        long newVer = locked.incrementAccountBalanceVersion(accId, now);
                        AccountRecord accRec = locked.account(accId);
                        if (accRec != null && accRec.userId().equals(actor.user().id())) {
                            versions.put(accId, Uint64Strings.format(newVer));
                        }
                    }
                } else {
                    if (targetAccount.userId().equals(actor.user().id())) {
                        versions.put(targetAccount.id(), Uint64Strings.format(targetAccount.accountBalanceVersion()));
                    }
                    if (targetToAccount != null && targetToAccount.userId().equals(actor.user().id())) {
                        versions.put(targetToAccount.id(), Uint64Strings.format(targetToAccount.accountBalanceVersion()));
                    }
                }

                TransactionRecord updated = new TransactionRecord(
                        existing.id(), existing.scope(), existing.ownerUserId(), existing.ledgerId(),
                        existing.authorDetached(), existing.type(), amountCent,
                        targetAccount.id(), targetToAccount == null ? null : targetToAccount.id(), newCategoryId,
                        existing.originalTransactionId(), existing.recurringTaskId(), existing.plannedOccurrence(),
                        updatedSavingPlanId, existing.originLedgerId(), existing.originTransactionId(),
                        existing.detachedLedgerName(), existing.detachedCategoryName(), existing.detachedAt(),
                        newNote, existing.source(), existing.importSourceId(),
                        newBizDate, newBizTime, existing.createdBy(),
                        existing.createdAt(), now, null, newLedgerSeq
                );
                transactionRepository.update(updated);
                yield acceptedReceipt(item, newLedgerSeq, versions);
            }
            case "delete" -> {
                TransactionRecord existing = transactionRepository.findById(item.entityId())
                        .filter(t -> "ledger".equals(t.scope()) && item.ledgerId().equals(t.ledgerId()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                "Transaction not found"));
                if (existing.accountId() != null && !locked.hasLockedAccount(existing.accountId())) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing account");
                }
                if (existing.toAccountId() != null && !locked.hasLockedAccount(existing.toAccountId())) {
                    throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing to_account");
                }
                if (existing.authorDetached()) {
                    throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                            "Frozen transaction is read-only");
                }
                boolean isCreator = existing.createdBy().equals(actor.user().id());
                boolean isTargetOwner = false;
                if (!isCreator) {
                    if (("income".equals(existing.type()) || "refund".equals(existing.type())) && existing.accountId() != null) {
                        AccountRecord targetAcc = locked.account(existing.accountId());
                        isTargetOwner = targetAcc != null && targetAcc.userId().equals(actor.user().id());
                    } else if ("transfer".equals(existing.type()) && existing.toAccountId() != null) {
                        AccountRecord targetAcc = locked.account(existing.toAccountId());
                        isTargetOwner = targetAcc != null && targetAcc.userId().equals(actor.user().id());
                    }
                }
                if (!isCreator && !isTargetOwner) {
                    throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_CREATOR_ONLY,
                            "Only creator or target account owner can delete transaction");
                }
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, existing.lastSeq(),
                        objectMapper.valueToTree(TransactionService.toDtoForViewer(existing, actor.user().id())));
                assertNotArchivedAccount(existing.accountId(), locked);
                assertNotArchivedAccount(existing.toAccountId(), locked);

                List<TransactionRecord> activeRefunds = "expense".equals(existing.type())
                        ? transactionRepository.findActiveRefundsForOriginal(existing.id())
                        : List.of();
                for (TransactionRecord refund : activeRefunds) {
                    if (!refund.createdBy().equals(actor.user().id())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_HAS_ACTIVE_REFUNDS,
                                "Cannot delete an expense that has active refunds created by other members");
                    }
                    if (refund.accountId() != null && !locked.hasLockedAccount(refund.accountId())) {
                        throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for cascaded refund account");
                    }
                    if (refund.toAccountId() != null && !locked.hasLockedAccount(refund.toAccountId())) {
                        throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for cascaded refund to_account");
                    }
                    assertNotArchivedAccount(refund.accountId(), locked);
                    assertNotArchivedAccount(refund.toAccountId(), locked);
                }

                long nextSeq = locked.reserveLedgerSeqBlock(item.ledgerId(), 1 + activeRefunds.size(), now);
                transactionRepository.incrementLedgerVersion(item.ledgerId(), now);
                Set<UUID> affectedAccounts = new LinkedHashSet<>();
                if (existing.accountId() != null) affectedAccounts.add(existing.accountId());
                if (existing.toAccountId() != null) affectedAccounts.add(existing.toAccountId());
                for (TransactionRecord refund : activeRefunds) {
                    if (refund.accountId() != null) affectedAccounts.add(refund.accountId());
                    if (refund.toAccountId() != null) affectedAccounts.add(refund.toAccountId());
                    TransactionRecord deletedRefund = new TransactionRecord(
                            refund.id(), refund.scope(), refund.ownerUserId(), refund.ledgerId(),
                            refund.authorDetached(), refund.type(), refund.amountCent(),
                            refund.accountId(), refund.toAccountId(), refund.categoryId(),
                            refund.originalTransactionId(), refund.recurringTaskId(), refund.plannedOccurrence(),
                            refund.savingPlanId(), refund.originLedgerId(), refund.originTransactionId(),
                            refund.detachedLedgerName(), refund.detachedCategoryName(), refund.detachedAt(),
                            refund.note(), refund.source(), refund.importSourceId(),
                            refund.bizDate(), refund.bizTime(), refund.createdBy(),
                            refund.createdAt(), now, now, nextSeq++
                    );
                    transactionRepository.update(deletedRefund);
                }
                Map<UUID, String> versions = new LinkedHashMap<>();
                for (UUID accId : affectedAccounts) {
                    long newVer = locked.incrementAccountBalanceVersion(accId, now);
                    AccountRecord accRec = locked.account(accId);
                    if (accRec != null && accRec.userId().equals(actor.user().id())) {
                        versions.put(accId, Uint64Strings.format(newVer));
                    }
                }
                long deletedSeq = nextSeq;
                TransactionRecord deleted = new TransactionRecord(
                        existing.id(), existing.scope(), existing.ownerUserId(), existing.ledgerId(),
                        existing.authorDetached(), existing.type(), existing.amountCent(),
                        existing.accountId(), existing.toAccountId(), existing.categoryId(),
                        existing.originalTransactionId(), existing.recurringTaskId(), existing.plannedOccurrence(),
                        existing.savingPlanId(), existing.originLedgerId(), existing.originTransactionId(),
                        existing.detachedLedgerName(), existing.detachedCategoryName(), existing.detachedAt(),
                        existing.note(), existing.source(), existing.importSourceId(),
                        existing.bizDate(), existing.bizTime(), existing.createdBy(),
                        existing.createdAt(), now, now, deletedSeq
                );
                transactionRepository.update(deleted);
                yield acceptedReceipt(item, deletedSeq, versions);
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported ledger transaction operation: " + item.operation());
        };
    }

    private SyncDtos.SyncPushReceiptItem handleIdempotencyHit(
            SyncDtos.SyncMutationItem item,
            String payloadHash,
            IdempotencyEntry entry
    ) {
        if (!entry.payloadHash().equals(payloadHash)) {
            return rejectedReceipt(
                    item,
                    ErrorCode.IDEMPOTENCY_PAYLOAD_MISMATCH,
                    "Mutation ID already used with a different payload",
                    false
            );
        }
        JsonNode root = objectMapper.readTree(entry.receiptJson());
        JsonNode receiptNode = root.has(SyncMutationIdempotencyService.FIELD_RECEIPT)
                ? root.get(SyncMutationIdempotencyService.FIELD_RECEIPT)
                : root;
        SyncDtos.SyncPushReceiptItem stored = objectMapper.treeToValue(
                receiptNode, SyncDtos.SyncPushReceiptItem.class);
        String replayStatus = ("accepted".equals(stored.status()) || "idempotent_replay".equals(stored.status()))
                ? "idempotent_replay"
                : stored.status();
        return new SyncDtos.SyncPushReceiptItem(
                stored.mutationId(),
                stored.entityType(),
                stored.entityId(),
                replayStatus,
                stored.assignedSeq(),
                stored.accountBalanceVersions(),
                stored.errorCode(),
                stored.message(),
                stored.retryable(),
                stored.serverDeleted(),
                stored.serverRecord()
        );
    }

    private String computeCanonicalPayloadHash(SyncDtos.SyncMutationItem item) {
        Map<String, Object> canonical = new LinkedHashMap<>();
        canonical.put("scope", item.scope());
        canonical.put("entity_type", item.entityType());
        canonical.put("operation", item.operation());
        canonical.put("entity_id", item.entityId().toString());
        canonical.put("ledger_id", item.ledgerId() == null ? null : item.ledgerId().toString());
        canonical.put("base_seq", item.baseSeq());
        canonical.put("referenced_ledger_id", item.referencedLedgerId() == null ? null : item.referencedLedgerId().toString());
        canonical.put("payload", item.payload());
        return CanonicalJsonHasher.sha256Hex(objectMapper, canonical);
    }

    private Optional<IdempotencyEntry> findUserIdempotency(UUID userId, long syncEpoch, UUID mutationId) {
        return jdbcClient.sql("""
                        SELECT payload_hash, receipt_json::text AS receipt_json
                        FROM sync_user_idempotency
                        WHERE user_id = :userId AND sync_epoch = :syncEpoch AND mutation_id = :mutationId
                        """)
                .param("userId", userId)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .query((rs, rowNum) -> new IdempotencyEntry(rs.getString("payload_hash"), rs.getString("receipt_json")))
                .optional();
    }

    private void saveUserIdempotency(
            UUID userId, long syncEpoch, UUID mutationId, String payloadHash, SyncDtos.SyncPushReceiptItem receipt
    ) {
        jdbcClient.sql("""
                        INSERT INTO sync_user_idempotency (user_id, sync_epoch, mutation_id, payload_hash, receipt_json)
                        VALUES (:userId, :syncEpoch, :mutationId, :payloadHash, CAST(:receiptJson AS jsonb))
                        """)
                .param("userId", userId)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .param("payloadHash", payloadHash)
                .param("receiptJson", objectMapper.writeValueAsString(receipt))
                .update();
    }

    private Optional<IdempotencyEntry> findLedgerIdempotency(
            UUID userId, UUID ledgerId, long membershipEpoch, long syncEpoch, UUID mutationId
    ) {
        return jdbcClient.sql("""
                        SELECT payload_hash, receipt_json::text AS receipt_json
                        FROM sync_ledger_idempotency
                        WHERE user_id = :userId AND ledger_id = :ledgerId
                          AND membership_epoch = :membershipEpoch AND sync_epoch = :syncEpoch
                          AND mutation_id = :mutationId
                        """)
                .param("userId", userId)
                .param("ledgerId", ledgerId)
                .param("membershipEpoch", membershipEpoch)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .query((rs, rowNum) -> new IdempotencyEntry(rs.getString("payload_hash"), rs.getString("receipt_json")))
                .optional();
    }

    private void saveLedgerIdempotency(
            UUID userId, UUID ledgerId, long membershipEpoch, long syncEpoch,
            UUID mutationId, String payloadHash, Object receipt
    ) {
        jdbcClient.sql("""
                        INSERT INTO sync_ledger_idempotency
                            (user_id, ledger_id, membership_epoch, sync_epoch, mutation_id, payload_hash, receipt_json)
                        VALUES (:userId, :ledgerId, :membershipEpoch, :syncEpoch, :mutationId, :payloadHash, CAST(:receiptJson AS jsonb))
                        """)
                .param("userId", userId)
                .param("ledgerId", ledgerId)
                .param("membershipEpoch", membershipEpoch)
                .param("syncEpoch", syncEpoch)
                .param("mutationId", mutationId)
                .param("payloadHash", payloadHash)
                .param("receiptJson", objectMapper.writeValueAsString(receipt))
                .update();
    }

    private void checkTombstoneAndBaseSeq(
            SyncDtos.SyncMutationItem item,
            boolean isDeleted,
            long currentSeq,
            JsonNode serverRecord
    ) {
        if (isDeleted) {
            throw new ConflictReceiptException(new SyncDtos.SyncPushReceiptItem(
                    item.mutationId(),
                    item.entityType(),
                    item.entityId(),
                    "conflict",
                    null,
                    null,
                    ErrorCode.TOMBSTONE_CONFLICT,
                    "Record has already been soft-deleted on server",
                    false,
                    true,
                    serverRecord
            ));
        }
        long expectedBaseSeq = requireEpoch(item.baseSeq(), "base_seq");
        if (currentSeq != expectedBaseSeq) {
            throw new ConflictReceiptException(new SyncDtos.SyncPushReceiptItem(
                    item.mutationId(),
                    item.entityType(),
                    item.entityId(),
                    "conflict",
                    null,
                    null,
                    ErrorCode.BASE_SEQ_CONFLICT,
                    "Record updated concurrently (base_seq mismatch)",
                    false,
                    false,
                    serverRecord
            ));
        }
    }

    private static SyncDtos.SyncPushReceiptItem acceptedReceipt(
            SyncDtos.SyncMutationItem item,
            long assignedSeq,
            Map<UUID, String> accountBalanceVersions
    ) {
        return new SyncDtos.SyncPushReceiptItem(
                item.mutationId(),
                item.entityType(),
                item.entityId(),
                "accepted",
                Uint64Strings.format(assignedSeq),
                accountBalanceVersions,
                null,
                null,
                null,
                null,
                null
        );
    }

    private static SyncDtos.SyncPushReceiptItem rejectedReceipt(
            SyncDtos.SyncMutationItem item,
            ErrorCode errorCode,
            String message,
            boolean retryable
    ) {
        return new SyncDtos.SyncPushReceiptItem(
                item.mutationId(),
                item.entityType(),
                item.entityId(),
                "rejected",
                null,
                null,
                errorCode,
                message,
                retryable,
                null,
                null
        );
    }

    private static AccountRecord requireOwnedAccount(AccountRecord acc, UUID userId) {
        if (acc == null || !acc.userId().equals(userId)) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
        }
        return acc;
    }

    private static AccountRecord validateOwnedActiveAccount(AccountRecord account, UUID userId, LocalDate bizDate) {
        if (account == null || account.deletedAt() != null) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
        }
        if (!account.userId().equals(userId)) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN,
                    "Account does not belong to current user");
        }
        if (account.archivedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                    "Cannot create transaction on an archived account");
        }
        if (account.openingEffectiveDate() != null && bizDate.isBefore(account.openingEffectiveDate())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                    "Transaction biz_date cannot be earlier than account opening_effective_date");
        }
        return account;
    }

    private static void addUuidIfPresent(Set<UUID> set, UUID id) {
        if (id != null) set.add(id);
    }

    private static long requireEpoch(String raw, String field) {
        if (raw == null || raw.isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " is required");
        }
        return SyncHandshakeService.parseUint64(raw, field);
    }

    private static String requireText(JsonNode node, String field, int maxLen) {
        if (!node.has(field) || node.get(field).isNull()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " is required");
        }
        String trimmed = node.get(field).asText().trim();
        if (trimmed.isEmpty() || trimmed.length() > maxLen) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    field + " must be 1.." + maxLen + " characters");
        }
        return trimmed;
    }

    private static String optText(JsonNode node, String field, int maxLen) {
        if (!node.has(field) || node.get(field).isNull()) return null;
        String trimmed = node.get(field).asText().trim();
        if (trimmed.isEmpty()) return null;
        if (trimmed.length() > maxLen) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    field + " exceeds max length " + maxLen);
        }
        return trimmed;
    }

    private static UUID requireUuid(JsonNode node, String field) {
        UUID u = optUuid(node, field);
        if (u == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " is required");
        }
        return u;
    }

    private static UUID optUuid(JsonNode node, String field) {
        if (node == null || !node.has(field) || node.get(field).isNull()) return null;
        String text = node.get(field).asText().trim();
        if (text.isEmpty()) return null;
        try {
            return UUID.fromString(text);
        } catch (IllegalArgumentException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Invalid UUID for " + field + ": " + text);
        }
    }

    private static LocalDate requireLocalDate(JsonNode node, String field) {
        LocalDate d = optLocalDate(node, field);
        if (d == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " is required");
        }
        return d;
    }

    private static LocalDate optLocalDate(JsonNode node, String field) {
        if (node == null || !node.has(field) || node.get(field).isNull()) return null;
        String text = node.get(field).asText().trim();
        if (text.isEmpty()) return null;
        try {
            return LocalDate.parse(text);
        } catch (DateTimeParseException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Invalid date for " + field + ": " + text);
        }
    }

    private static void assertNotArchivedAccount(UUID accountId, WriteTransactionLockOrderer.LockedResources locked) {
        if (accountId == null) return;
        AccountRecord acc = locked.account(accountId);
        if (acc != null && acc.archivedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                    "Cannot delete transaction belonging to an archived account");
        }
    }

    private static String normalizeSource(String raw) {
        if (raw == null || raw.isBlank()) return "manual";
        return switch (raw) {
            case "manual", "csv" -> raw;
            case "csv_import" -> "csv";
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported client transaction source: " + raw);
        };
    }

    private SyncDtos.SyncPushReceiptItem applySavingPlanMutation(
            AuthenticatedUser actor,
            SyncDtos.SyncMutationItem item,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        JsonNode p = item.payload();
        return switch (item.operation()) {
            case "create" -> {
                var dto = savingPlanService.createInLockedTx(
                        actor.user().id(),
                        item.entityId(),
                        requireText(p, "name", 64),
                        optText(p, "icon", 64),
                        optLong(p, "target_amount_cent") != null ? optLong(p, "target_amount_cent") : 0L,
                        optUuid(p, "account_id"),
                        requireText(p, "start_date", 10),
                        optText(p, "end_date", 10),
                        locked
                );
                yield acceptedReceipt(item, Long.parseLong(dto.lastSeq()), Map.of());
            }
            case "update" -> {
                var existing = savingPlanService.findById(item.entityId())
                        .filter(sp -> sp.userId().equals(actor.user().id()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Saving plan not found"));
                JsonNode existingJson = objectMapper.valueToTree(existing);
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, Long.parseLong(existing.lastSeq()),
                        existingJson);
                try {
                    var dto = savingPlanService.updateInLockedTx(
                            actor.user().id(),
                            item.entityId(),
                            existing.lastSeq(),
                            p.has("name") ? requireText(p, "name", 64) : existing.name(),
                            p.has("icon") ? optText(p, "icon", 64) : existing.icon(),
                            p.has("target_amount_cent") && !p.get("target_amount_cent").isNull()
                                    ? optLong(p, "target_amount_cent") : existing.targetAmountCent(),
                            p.has("account_id") ? optUuid(p, "account_id") : existing.accountId(),
                            p.has("start_date") ? requireText(p, "start_date", 10) : existing.startDate(),
                            p.has("end_date") ? optText(p, "end_date", 10) : existing.endDate(),
                            p.has("status") ? optText(p, "status", 16) : existing.status(),
                            locked
                    );
                    yield acceptedReceipt(item, Long.parseLong(dto.lastSeq()), Map.of());
                } catch (ApiException ex) {
                    // §6.4 #6: return authoritative server_record on business rejection WITHOUT caching in idempotency table
                    throw new ConflictReceiptException(new SyncDtos.SyncPushReceiptItem(
                            item.mutationId(), item.entityType(), item.entityId(),
                            "rejected", null, null, ex.getErrorCode(), ex.getMessage(),
                            false, false, existingJson));
                }
            }
            case "delete" -> {
                var existing = savingPlanService.findById(item.entityId())
                        .filter(sp -> sp.userId().equals(actor.user().id()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Saving plan not found"));
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, Long.parseLong(existing.lastSeq()),
                        objectMapper.valueToTree(existing));
                var dto = savingPlanService.deleteInLockedTx(actor.user().id(), item.entityId(), existing.lastSeq(), locked);
                yield acceptedReceipt(item, Long.parseLong(dto.lastSeq()), Map.of());
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported saving_plan operation: " + item.operation());
        };
    }

    private SyncDtos.SyncPushReceiptItem applyRecurringTaskMutation(
            AuthenticatedUser actor,
            SyncDtos.SyncMutationItem item,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        JsonNode p = item.payload();
        UUID headerLedgerId = item.referencedLedgerId() != null ? item.referencedLedgerId() : item.ledgerId();
        UUID payloadLedgerId = optUuid(p, "ledger_id");
        if (headerLedgerId != null && payloadLedgerId != null && !headerLedgerId.equals(payloadLedgerId)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Conflicting ledger_id between mutation header and payload");
        }
        UUID ledgerId = headerLedgerId != null ? headerLedgerId : payloadLedgerId;
        String refMemEpoch = item.referencedLedgerMembershipEpoch() != null
                ? item.referencedLedgerMembershipEpoch() : item.membershipEpoch();
        String refContentEpoch = item.referencedLedgerContentEpoch() != null
                ? item.referencedLedgerContentEpoch() : item.contentEpoch();
        return switch (item.operation()) {
            case "create" -> {
                boolean enabled = !p.has("enabled") || p.get("enabled").asBoolean(true);
                var dto = recurringTaskService.createInLockedTx(
                        actor.user().id(),
                        item.entityId(),
                        requireText(p, "name", 64),
                        ledgerId,
                        refMemEpoch,
                        refContentEpoch,
                        p.get("txn_template"),
                        p.get("rule"),
                        requireText(p, "start_date", 10),
                        optText(p, "end_date", 10),
                        enabled,
                        locked
                );
                yield acceptedReceipt(item, Long.parseLong(dto.lastSeq()), Map.of());
            }
            case "update" -> {
                var existing = recurringTaskService.findById(item.entityId())
                        .filter(rt -> rt.userId().equals(actor.user().id()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Recurring task not found"));
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, Long.parseLong(existing.lastSeq()),
                        objectMapper.valueToTree(existing));
                Boolean reqEnabled = p.has("enabled") && !p.get("enabled").isNull() ? p.get("enabled").asBoolean() : null;
                boolean onlyEnabledChanged = !p.has("txn_template") && !p.has("rule")
                        && !p.has("name") && !p.has("ledger_id") && !p.has("start_date") && !p.has("end_date")
                        && headerLedgerId == null;
                RecurringTaskService.RecurringTaskDto dto;
                if (Boolean.FALSE.equals(reqEnabled) && existing.enabled() && onlyEnabledChanged) {
                    dto = recurringTaskService.pauseInLockedTx(actor.user().id(), item.entityId(), existing.lastSeq(), locked);
                } else if (Boolean.TRUE.equals(reqEnabled) && !existing.enabled() && onlyEnabledChanged) {
                    dto = recurringTaskService.resumeInLockedTx(
                            actor.user().id(), item.entityId(), existing.lastSeq(),
                            refMemEpoch, refContentEpoch, locked);
                } else {
                    dto = recurringTaskService.updateInLockedTx(
                            actor.user().id(),
                            item.entityId(),
                            existing.lastSeq(),
                            p.has("name") ? requireText(p, "name", 64) : existing.name(),
                            p.has("ledger_id") || headerLedgerId != null ? ledgerId : existing.ledgerId(),
                            refMemEpoch,
                            refContentEpoch,
                            p.has("txn_template") ? p.get("txn_template") : existing.txnTemplate(),
                            p.has("rule") ? p.get("rule") : existing.rule(),
                            p.has("start_date") ? requireText(p, "start_date", 10) : existing.startDate(),
                            p.has("end_date") ? optText(p, "end_date", 10) : existing.endDate(),
                            reqEnabled,
                            locked
                    );
                }
                yield acceptedReceipt(item, Long.parseLong(dto.lastSeq()), Map.of());
            }
            case "delete" -> {
                var existing = recurringTaskService.findById(item.entityId())
                        .filter(rt -> rt.userId().equals(actor.user().id()))
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Recurring task not found"));
                checkTombstoneAndBaseSeq(item, existing.deletedAt() != null, Long.parseLong(existing.lastSeq()),
                        objectMapper.valueToTree(existing));
                var dto = recurringTaskService.deleteInLockedTx(actor.user().id(), item.entityId(), existing.lastSeq(), locked);
                yield acceptedReceipt(item, Long.parseLong(dto.lastSeq()), Map.of());
            }
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Unsupported recurring_task operation: " + item.operation());
        };
    }

    private static Long optLong(JsonNode node, String field) {
        if (node == null || !node.has(field) || node.get(field).isNull()) return null;
        if (!node.get(field).isIntegralNumber() || !node.get(field).canConvertToLong()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " must be an integer");
        }
        return node.get(field).asLong();
    }

    private static String exactToken(JsonNode p, String key) {
        if (!p.has(key) || p.get(key).isNull()) return null;
        if (!p.get(key).isTextual()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, key + " must be text");
        }
        return p.get(key).asText();
    }

    private static Integer optInt(JsonNode node, String field) {
        if (node == null || !node.has(field) || node.get(field).isNull()) return null;
        if (!node.get(field).isIntegralNumber() || !node.get(field).canConvertToInt()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " must be an integer");
        }
        return node.get(field).asInt();
    }

    private static String optDueRuleType(JsonNode p) {
        if (!p.has("due_day_rule") || p.get("due_day_rule").isNull()) return null;
        JsonNode r = p.get("due_day_rule");
        String type = exactToken(r, "rule_type");
        if (type == null) throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Missing rule_type");
        return type;
    }

    private static Integer optDueRuleValue(JsonNode p) {
        if (!p.has("due_day_rule") || p.get("due_day_rule").isNull()) return null;
        JsonNode r = p.get("due_day_rule");
        return optInt(r, "value");
    }

    private static void validateSignedAmount(long value) {
        if (value < -AccountService.MAX_SINGLE_AMOUNT_CENT || value > AccountService.MAX_SINGLE_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE, "Amount out of range");
        }
    }

    private static long requirePositiveAmount(JsonNode p) {
        Long parsed = optLong(p, "amount_cent");
        if (parsed == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "amount_cent is required");
        }
        long amt = parsed;
        if (amt < TransactionService.MIN_POSITIVE_AMOUNT_CENT || amt > TransactionService.MAX_POSITIVE_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE, "amount_cent out of range");
        }
        return amt;
    }

    private static String normalizeBizTime(String raw) {
        if (raw == null || raw.isBlank()) return null;
        if (!BIZ_TIME_PATTERN.matcher(raw).matches()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "biz_time must match HH:mm");
        }
        return raw;
    }

    private record IdempotencyEntry(String payloadHash, String receiptJson) {
    }

    private static final class ConflictReceiptException extends RuntimeException {
        private final SyncDtos.SyncPushReceiptItem receipt;

        ConflictReceiptException(SyncDtos.SyncPushReceiptItem receipt) {
            this.receipt = receipt;
        }

        SyncDtos.SyncPushReceiptItem receipt() {
            return receipt;
        }
    }
}
