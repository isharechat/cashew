package com.cashew.transaction;

import com.cashew.account.AccountRecord;
import com.cashew.account.AccountRepository;
import com.cashew.auth.AuthenticatedUser;
import com.cashew.command.SyncMutationIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.LedgerAccountService;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.cashew.savingplan.SavingPlanService;
import com.cashew.sync.SyncDtos;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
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
public class TransactionService {

    public static final long MIN_POSITIVE_AMOUNT_CENT = 1L;
    public static final long MAX_POSITIVE_AMOUNT_CENT = 99_999_999_999L;
    private static final Pattern BIZ_TIME_PATTERN = Pattern.compile("^([01][0-9]|2[0-3]):[0-5][0-9]$");

    public static final int MAX_LIST_LIMIT = 5000;

    private final TransactionRepository transactionRepository;
    private final AccountRepository accountRepository;
    private final LedgerAccountService ledgerAccountService;
    private final SavingPlanService savingPlanService;
    private final SyncMutationIdempotencyService mutationIdempotency;
    private final AppMetaRepository appMetaRepository;
    private final WriteTransactionLockOrderer lockOrderer;
    private final Clock clock;

    public TransactionService(
            TransactionRepository transactionRepository,
            AccountRepository accountRepository,
            LedgerAccountService ledgerAccountService,
            SavingPlanService savingPlanService,
            SyncMutationIdempotencyService mutationIdempotency,
            AppMetaRepository appMetaRepository,
            WriteTransactionLockOrderer lockOrderer,
            Clock clock
    ) {
        this.transactionRepository = transactionRepository;
        this.accountRepository = accountRepository;
        this.ledgerAccountService = ledgerAccountService;
        this.savingPlanService = savingPlanService;
        this.mutationIdempotency = mutationIdempotency;
        this.appMetaRepository = appMetaRepository;
        this.lockOrderer = lockOrderer;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public TransactionDtos.TransactionListResponse listLedgerTransactions(AuthenticatedUser actor, UUID ledgerId) {
        return listLedgerTransactions(actor, ledgerId, null, null);
    }

    @Transactional(readOnly = true)
    public TransactionDtos.TransactionListResponse listLedgerTransactions(
            AuthenticatedUser actor,
            UUID ledgerId,
            Integer limit,
            Integer offset
    ) {
        if (limit != null && (limit < 1 || limit > MAX_LIST_LIMIT)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "limit must be in 1.." + MAX_LIST_LIMIT);
        }
        if (offset != null && offset < 0) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "offset must be >= 0");
        }
        if (offset != null && limit == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "limit is required when offset is specified");
        }

        transactionRepository.findActiveLedgerMembership(ledgerId, actor.user().id())
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                        "Insufficient permissions"));

        Set<UUID> boundAccountIds = ledgerAccountService.findBoundAccountIds(ledgerId);
        Set<UUID> viewerOwnedAccountIds = loadUserOwnedAccountIds(actor.user().id());
        List<TransactionDtos.TransactionDto> dtos = transactionRepository.findActiveByLedgerId(ledgerId, limit, offset)
                .stream()
                .map(r -> toDtoForViewer(r, actor.user().id(), boundAccountIds, viewerOwnedAccountIds))
                .toList();
        return new TransactionDtos.TransactionListResponse(dtos);
    }

    public TransactionDtos.TransactionMutationResponse createTransaction(
            AuthenticatedUser actor,
            TransactionDtos.CreateTransactionRequest req
    ) {
        validateAmount(req.amountCent());
        String normalizedNote = normalizeNote(req.note());
        String normalizedBizTime = normalizeBizTime(req.bizTime());

        if ("ledger".equals(req.scope())) {
            if ("refund".equals(req.type())) {
                return createLedgerRefund(actor, req, normalizedNote, normalizedBizTime);
            }
            if ("transfer".equals(req.type())) {
                return createLedgerTransfer(actor, req, normalizedNote, normalizedBizTime);
            }
            return createLedgerExpenseOrIncome(actor, req, normalizedNote, normalizedBizTime);
        }
        if ("user".equals(req.scope())) {
            return createPersonalTransfer(actor, req, normalizedNote, normalizedBizTime);
        }
        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                "Invalid scope: must be 'ledger' or 'user'");
    }

    public TransactionDtos.TransactionMutationResponse updateTransaction(
            AuthenticatedUser actor,
            UUID transactionId,
            TransactionDtos.UpdateTransactionRequest req
    ) {
        validateAmount(req.amountCent());
        String normalizedNote = normalizeNote(req.note());
        String normalizedBizTime = normalizeBizTime(req.bizTime());
        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");

        return lockOrderer.execute(
                () -> {
                    Set<UUID> accountIds = new LinkedHashSet<>();
                    Set<UUID> userIds = new LinkedHashSet<>();
                    Set<UUID> ledgerIds = new LinkedHashSet<>();
                    if (req.accountId() != null) accountIds.add(req.accountId());
                    if (req.toAccountId() != null) accountIds.add(req.toAccountId());
                    if (req.ledgerId() != null) ledgerIds.add(req.ledgerId());

                    transactionRepository.findById(transactionId).ifPresent(existing -> {
                        if (existing.accountId() != null) accountIds.add(existing.accountId());
                        if (existing.toAccountId() != null) accountIds.add(existing.toAccountId());
                        if ("user".equals(existing.scope())) {
                            userIds.add(actor.user().id());
                        }
                        if (existing.ledgerId() != null) {
                            ledgerIds.add(existing.ledgerId());
                        }
                    });
                    return WriteTransactionLockOrderer.LockPlan.of(accountIds, userIds, ledgerIds);
                },
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), expectedSyncEpoch);

                    TransactionRecord existing = transactionRepository.findById(transactionId)
                            .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                    "Transaction not found"));

                    if ("ledger".equals(existing.scope())) {
                        return updateLedgerTransactionLocked(
                                actor, existing, req, expectedSyncEpoch, expectedBaseSeq, normalizedNote, normalizedBizTime, locked
                        );
                    }
                    return updateUserTransactionLocked(
                            actor, existing, req, expectedSyncEpoch, expectedBaseSeq, normalizedNote, normalizedBizTime, locked
                    );
                }
        );
    }

    public static final long MAX_REFUNDS_PER_ORIGINAL = 25L;

    public TransactionDtos.TransactionMutationResponse deleteTransaction(
            AuthenticatedUser actor,
            UUID transactionId,
            TransactionDtos.DeleteTransactionRequest req
    ) {
        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedBaseSeq = parseUint64(req.baseSeq(), "base_seq");

        return lockOrderer.execute(
                () -> {
                    Set<UUID> accountIds = new LinkedHashSet<>();
                    Set<UUID> userIds = new LinkedHashSet<>();
                    Set<UUID> ledgerIds = new LinkedHashSet<>();
                    transactionRepository.findById(transactionId).ifPresent(existing -> {
                        if (existing.accountId() != null) accountIds.add(existing.accountId());
                        if (existing.toAccountId() != null) accountIds.add(existing.toAccountId());
                        if ("user".equals(existing.scope())) {
                            userIds.add(actor.user().id());
                        }
                        if (existing.ledgerId() != null) {
                            ledgerIds.add(existing.ledgerId());
                        }
                        if ("ledger".equals(existing.scope()) && "expense".equals(existing.type())) {
                            for (TransactionRecord refund : transactionRepository.findActiveRefundsForOriginal(existing.id())) {
                                if (refund.accountId() != null) accountIds.add(refund.accountId());
                                if (refund.toAccountId() != null) accountIds.add(refund.toAccountId());
                            }
                        }
                    });
                    return WriteTransactionLockOrderer.LockPlan.of(accountIds, userIds, ledgerIds);
                },
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), expectedSyncEpoch);

                    TransactionRecord existing = transactionRepository.findById(transactionId)
                            .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                    "Transaction not found"));

                    if ("ledger".equals(existing.scope())) {
                        return deleteLedgerTransactionLocked(actor, existing, req, expectedSyncEpoch, expectedBaseSeq, locked);
                    }
                    return deleteUserTransactionLocked(actor, existing, req, expectedSyncEpoch, expectedBaseSeq, locked);
                }
        );
    }

    private TransactionDtos.TransactionMutationResponse createLedgerRefund(
            AuthenticatedUser actor,
            TransactionDtos.CreateTransactionRequest req,
            String normalizedNote,
            String normalizedBizTime
    ) {
        if (req.ledgerId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "ledger_id is required for refund transactions");
        }
        if (req.categoryId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "category_id must be null for refund transactions");
        }
        if (req.toAccountId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "to_account_id must be null for refund transactions");
        }
        if (req.savingPlanId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "saving_plan_id must be null for refund transactions");
        }
        if (req.originalTransactionId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "original_transaction_id is required for refund transactions");
        }
        if (req.id().equals(req.originalTransactionId())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_INVALID,
                    "Refund cannot reference itself");
        }

        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedMembershipEpoch = requireEpoch(req.membershipEpoch(), "membership_epoch");
        long expectedContentEpoch = requireEpoch(req.contentEpoch(), "content_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-create-refund", req));

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        List.of(req.accountId()),
                        List.of(),
                        List.of(req.ledgerId())
                ),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), expectedSyncEpoch);

                    TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                            .findActiveLedgerMembership(req.ledgerId(), actor.user().id())
                            .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                    "Insufficient permissions"));
                    if (membership.membershipEpoch() != expectedMembershipEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                                "membership_epoch mismatch");
                    }
                    var replay = mutationIdempotency.findLedgerReplay(
                            actor.user().id(), req.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                            req.mutationId(), payloadHash, TransactionDtos.TransactionMutationResponse.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }
                    if (membership.contentEpoch() != expectedContentEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                                "content_epoch mismatch");
                    }

                    AccountRecord account = validateLedgerAccountAccess(
                            locked.account(req.accountId()), req.ledgerId(), actor.user().id(), req.bizDate(), true, false);

                    validateRefundOriginalAndHeadroom(
                            req.ledgerId(),
                            req.originalTransactionId(),
                            req.amountCent(),
                            req.bizDate(),
                            null
                    );

                    Instant now = clock.instant();
                    long newLedgerSeq = locked.incrementLedgerSeq(req.ledgerId(), now);
                    transactionRepository.incrementLedgerVersion(req.ledgerId(), now);
                    long newAccountVersion = locked.incrementAccountBalanceVersion(account.id(), now);

                    TransactionRecord record = new TransactionRecord(
                            req.id(),
                            "ledger",
                            actor.user().id(),
                            req.ledgerId(),
                            false,
                            "refund",
                            req.amountCent(),
                            account.id(),
                            null,
                            null,
                            req.originalTransactionId(),
                            null,
                            null,
                            null,
                            null,
                            null,
                            null,
                            null,
                            null,
                            normalizedNote,
                            "manual",
                            null,
                            req.bizDate(),
                            normalizedBizTime,
                            actor.user().id(),
                            now,
                            now,
                            null,
                            newLedgerSeq
                    );
                    insertTransactionOrConflict(record);

                    Map<UUID, String> versions = new LinkedHashMap<>();
                    if (account.userId().equals(actor.user().id())) {
                        versions.put(account.id(), Uint64Strings.format(newAccountVersion));
                    }
                    Set<UUID> boundIds = ledgerAccountService.findBoundAccountIds(req.ledgerId());
                    Set<UUID> ownedIds = loadUserOwnedAccountIds(actor.user().id());
                    var response = new TransactionDtos.TransactionMutationResponse(
                            toDtoForViewer(record, actor.user().id(), boundIds, ownedIds),
                            versions
                    );
                    mutationIdempotency.saveLedgerReplay(
                            actor.user().id(), req.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                            req.mutationId(), payloadHash,
                            acceptedTransactionReceipt(req.mutationId(), record.id(), newLedgerSeq, versions),
                            response
                    );
                    return response;
                }
        );
    }

    private TransactionDtos.TransactionMutationResponse updateLedgerTransactionLocked(
            AuthenticatedUser actor,
            TransactionRecord existing,
            TransactionDtos.UpdateTransactionRequest req,
            long expectedSyncEpoch,
            long expectedBaseSeq,
            String normalizedNote,
            String normalizedBizTime,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (existing.accountId() != null && !locked.wasAccountPlanned(existing.accountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing account");
        }
        if (existing.toAccountId() != null && !locked.wasAccountPlanned(existing.toAccountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing to_account");
        }
        if (!locked.wasAccountPlanned(req.accountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for target account");
        }
        if (req.toAccountId() != null && !locked.wasAccountPlanned(req.toAccountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for target to_account");
        }
        if (!locked.hasLockedLedger(existing.ledgerId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for ledger");
        }

        long expectedMembershipEpoch = requireEpoch(req.membershipEpoch(), "membership_epoch");
        long expectedContentEpoch = requireEpoch(req.contentEpoch(), "content_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-update-ledger", existing.id(), req));

        TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                .findActiveLedgerMembership(existing.ledgerId(), actor.user().id())
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                        "Insufficient permissions"));
        if (membership.membershipEpoch() != expectedMembershipEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                    "membership_epoch mismatch");
        }
        var replay = mutationIdempotency.findLedgerReplay(
                actor.user().id(), existing.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                req.mutationId(), payloadHash, TransactionDtos.TransactionMutationResponse.class);
        if (replay.isPresent()) {
            return replay.get();
        }
        if (membership.contentEpoch() != expectedContentEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                    "content_epoch mismatch");
        }

        if (existing.authorDetached()) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                    "Frozen transaction is read-only");
        }
        if (!existing.createdBy().equals(actor.user().id())) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_CREATOR_ONLY,
                    "Only creator can edit transaction");
        }
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Transaction has already been deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "base_seq mismatch");
        }
        if (req.type() != null && !req.type().equals(existing.type())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TRANSACTION_TYPE_IMMUTABLE,
                    "Transaction type is immutable; delete and recreate instead");
        }
        if (req.ledgerId() != null && !req.ledgerId().equals(existing.ledgerId())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN,
                    "ledger_id is immutable for ledger transactions");
        }

        boolean isTransfer = "transfer".equals(existing.type());
        boolean allowMemberInflowAccount = "income".equals(existing.type()) || "refund".equals(existing.type());
        if (!isTransfer && req.toAccountId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "to_account_id must be null for non-transfer ledger transactions");
        }

        AccountRecord oldAccount = existing.accountId() == null ? null : locked.account(existing.accountId());
        AccountRecord newAccount = locked.account(req.accountId());
        validateLedgerAccountEditBoundary(
                oldAccount, newAccount, existing.ledgerId(), actor.user().id(),
                existing.amountCent(), req.amountCent(), existing.bizDate(), req.bizDate(),
                allowMemberInflowAccount
        );

        AccountRecord oldToAccount = existing.toAccountId() == null ? null : locked.account(existing.toAccountId());
        AccountRecord newToAccount = null;
        UUID finalCategoryId;
        UUID finalSavingPlanId = null;

        if (isTransfer) {
            if (req.toAccountId() == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "to_account_id is required for ledger transfer transactions");
            }
            if (req.accountId().equals(req.toAccountId())) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                        "Transfer source and destination accounts must be different");
            }
            if (req.categoryId() != null || req.originalTransactionId() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "category_id and original_transaction_id must be null for transfer transactions");
            }
            if (req.savingPlanId() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                        "saving_plan_id is not allowed for cross-user ledger transfer");
            }
            newToAccount = locked.account(req.toAccountId());
            validateLedgerAccountEditBoundary(
                    oldToAccount, newToAccount, existing.ledgerId(), actor.user().id(),
                    existing.amountCent(), req.amountCent(), existing.bizDate(), req.bizDate(),
                    true
            );
            if (newToAccount.userId().equals(actor.user().id())) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "Ledger-scope transfer destination must belong to another member");
            }
            finalCategoryId = null;
        } else if ("refund".equals(existing.type())) {
            if (req.categoryId() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "category_id must be null for refund transactions");
            }
            if (req.savingPlanId() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "saving_plan_id must be null for refund transactions");
            }
            if (req.originalTransactionId() != null && !req.originalTransactionId().equals(existing.originalTransactionId())) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_IMMUTABLE,
                        "Refund original_transaction_id is immutable");
            }
            validateRefundOriginalAndHeadroom(
                    existing.ledgerId(),
                    existing.originalTransactionId(),
                    req.amountCent(),
                    req.bizDate(),
                    existing.id()
            );
            finalCategoryId = null;
        } else {
            if (req.originalTransactionId() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "original_transaction_id must be null for expense/income transactions");
            }
            if ("expense".equals(existing.type()) && req.savingPlanId() != null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                        "Only income or transfer transactions may reference a saving_plan_id");
            }
            if (req.categoryId() == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "category_id is required for expense/income transactions");
            }
            if (!req.categoryId().equals(existing.categoryId())) {
                TransactionRepository.CategorySnapshot category = transactionRepository.findCategoryById(req.categoryId())
                        .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                "Category not found"));
                if (category.deletedAt() != null) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                            "Category has been deleted");
                }
                if (!category.ledgerId().equals(existing.ledgerId())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN,
                            "Category does not belong to target ledger");
                }
                if (!category.kind().equals(existing.type())) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "Category kind does not match transaction type");
                }
                if (category.archivedAt() != null) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CATEGORY_ARCHIVED,
                            "Cannot switch transaction to an archived category");
                }
            }
            if ("expense".equals(existing.type())) {
                validateExpenseRefundProtectionOnUpdate(existing.id(), req.amountCent(), req.bizDate());
            } else if ("income".equals(existing.type())) {
                finalSavingPlanId = req.savingPlanId();
                if (finalSavingPlanId != null) {
                    if (!newAccount.userId().equals(actor.user().id())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                "Cannot link personal saving plan to another member's account");
                    }
                    boolean finChangedForPlan = existing.amountCent() != req.amountCent()
                            || !Objects.equals(existing.accountId(), newAccount.id())
                            || !existing.bizDate().equals(req.bizDate());
                    savingPlanService.validateTransactionSavingPlanLink(
                            actor.user().id(), finalSavingPlanId, existing.savingPlanId(),
                            existing.type(), newAccount.id(), null, req.bizDate(), finChangedForPlan);
                }
            }
            finalCategoryId = req.categoryId();
        }

        Instant now = clock.instant();
        long newLedgerSeq = locked.incrementLedgerSeq(existing.ledgerId(), now);
        transactionRepository.incrementLedgerVersion(existing.ledgerId(), now);

        Map<UUID, String> versions = new LinkedHashMap<>();
        boolean financialChanged = existing.amountCent() != req.amountCent()
                || !Objects.equals(existing.accountId(), newAccount.id())
                || !Objects.equals(existing.toAccountId(), newToAccount == null ? null : newToAccount.id())
                || !existing.bizDate().equals(req.bizDate());
        if (financialChanged) {
            Set<UUID> touched = new LinkedHashSet<>();
            if (existing.accountId() != null) touched.add(existing.accountId());
            if (existing.toAccountId() != null) touched.add(existing.toAccountId());
            touched.add(newAccount.id());
            if (newToAccount != null) touched.add(newToAccount.id());
            for (UUID accId : touched) {
                long newVer = locked.incrementAccountBalanceVersion(accId, now);
                AccountRecord accRec = locked.account(accId);
                if (accRec != null && accRec.userId().equals(actor.user().id())) {
                    versions.put(accId, Uint64Strings.format(newVer));
                }
            }
        } else {
            if (newAccount.userId().equals(actor.user().id())) {
                versions.put(newAccount.id(), Uint64Strings.format(newAccount.accountBalanceVersion()));
            }
            if (newToAccount != null && newToAccount.userId().equals(actor.user().id())) {
                versions.put(newToAccount.id(), Uint64Strings.format(newToAccount.accountBalanceVersion()));
            }
        }

        TransactionRecord updated = new TransactionRecord(
                existing.id(),
                existing.scope(),
                existing.ownerUserId(),
                existing.ledgerId(),
                existing.authorDetached(),
                existing.type(),
                req.amountCent(),
                newAccount.id(),
                newToAccount == null ? null : newToAccount.id(),
                finalCategoryId,
                existing.originalTransactionId(),
                existing.recurringTaskId(),
                existing.plannedOccurrence(),
                finalSavingPlanId,
                existing.originLedgerId(),
                existing.originTransactionId(),
                existing.detachedLedgerName(),
                existing.detachedCategoryName(),
                existing.detachedAt(),
                normalizedNote,
                existing.source(),
                existing.importSourceId(),
                req.bizDate(),
                normalizedBizTime,
                existing.createdBy(),
                existing.createdAt(),
                now,
                null,
                newLedgerSeq
        );
        transactionRepository.update(updated);

        Set<UUID> boundIds = ledgerAccountService.findBoundAccountIds(existing.ledgerId());
        Set<UUID> ownedIds = loadUserOwnedAccountIds(actor.user().id());
        var response = new TransactionDtos.TransactionMutationResponse(
                toDtoForViewer(updated, actor.user().id(), boundIds, ownedIds),
                versions
        );
        mutationIdempotency.saveLedgerReplay(
                actor.user().id(), existing.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                req.mutationId(), payloadHash,
                acceptedTransactionReceipt(req.mutationId(), updated.id(), newLedgerSeq, versions),
                response
        );
        return response;
    }

    private TransactionDtos.TransactionMutationResponse updateUserTransactionLocked(
            AuthenticatedUser actor,
            TransactionRecord existing,
            TransactionDtos.UpdateTransactionRequest req,
            long expectedSyncEpoch,
            long expectedBaseSeq,
            String normalizedNote,
            String normalizedBizTime,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (!existing.ownerUserId().equals(actor.user().id())) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Transaction not found");
        }
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-update-user", existing.id(), req));
        var replay = mutationIdempotency.findUserReplay(
                actor.user().id(), expectedSyncEpoch, req.mutationId(), payloadHash,
                TransactionDtos.TransactionMutationResponse.class);
        if (replay.isPresent()) {
            return replay.get();
        }

        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Transaction has already been deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }
        if (req.type() != null && !req.type().equals(existing.type())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TRANSACTION_TYPE_IMMUTABLE,
                    "Transaction type is immutable; delete and recreate instead");
        }

        // Form 4 personal archive: frozen financial facts, note-only edit allowed
        if (existing.originTransactionId() != null) {
            boolean factChanged = existing.amountCent() != req.amountCent()
                    || !Objects.equals(existing.accountId(), req.accountId())
                    || !existing.bizDate().equals(req.bizDate())
                    || !Objects.equals(existing.bizTime(), normalizedBizTime)
                    || !Objects.equals(existing.savingPlanId(), req.savingPlanId())
                    || req.ledgerId() != null;
            if (factChanged) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                        "Personal archive transaction financial facts are read-only; only note may be edited");
            }
            Instant now = clock.instant();
            long newUserSeq = locked.incrementUserSeq(actor.user().id(), now);
            TransactionRecord updated = new TransactionRecord(
                    existing.id(), existing.scope(), existing.ownerUserId(), existing.ledgerId(),
                    existing.authorDetached(), existing.type(), existing.amountCent(),
                    existing.accountId(), existing.toAccountId(), existing.categoryId(),
                    existing.originalTransactionId(), existing.recurringTaskId(), existing.plannedOccurrence(),
                    existing.savingPlanId(), existing.originLedgerId(), existing.originTransactionId(),
                    existing.detachedLedgerName(), existing.detachedCategoryName(), existing.detachedAt(),
                    normalizedNote, existing.source(), existing.importSourceId(),
                    existing.bizDate(), existing.bizTime(), existing.createdBy(),
                    existing.createdAt(), now, null, newUserSeq
            );
            transactionRepository.update(updated);
            Map<UUID, String> versions = new LinkedHashMap<>();
            if (existing.accountId() != null && locked.hasLockedAccount(existing.accountId())) {
                versions.put(existing.accountId(), Uint64Strings.format(
                        locked.account(existing.accountId()).accountBalanceVersion()));
            }
            var response = new TransactionDtos.TransactionMutationResponse(
                    toDtoForViewer(updated, actor.user().id()),
                    versions
            );
            mutationIdempotency.saveUserReplay(
                    actor.user().id(), expectedSyncEpoch, req.mutationId(), payloadHash,
                    acceptedTransactionReceipt(req.mutationId(), updated.id(), newUserSeq, versions),
                    response
            );
            return response;
        }

        // Form 3 personal transfer
        if (req.toAccountId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "to_account_id is required for personal transfer");
        }
        if (req.accountId().equals(req.toAccountId())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                    "Transfer source and destination accounts must be different");
        }
        if (req.categoryId() != null || req.originalTransactionId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "category_id and original_transaction_id must be null for personal transfer");
        }
        if ((existing.accountId() != null && !locked.wasAccountPlanned(existing.accountId()))
                || (existing.toAccountId() != null && !locked.wasAccountPlanned(existing.toAccountId()))
                || !locked.wasAccountPlanned(req.accountId())
                || !locked.wasAccountPlanned(req.toAccountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for transfer account");
        }

        AccountRecord oldFrom = locked.account(existing.accountId());
        AccountRecord oldTo = locked.account(existing.toAccountId());
        AccountRecord newFrom = locked.account(req.accountId());
        AccountRecord newTo = locked.account(req.toAccountId());

        validateAccountEditBoundary(oldFrom, newFrom, actor.user().id(), existing.amountCent(), req.amountCent(), existing.bizDate(), req.bizDate());
        validateAccountEditBoundary(oldTo, newTo, actor.user().id(), existing.amountCent(), req.amountCent(), existing.bizDate(), req.bizDate());

        if (req.ledgerId() != null) {
            long expectedMembershipEpoch = requireEpoch(req.membershipEpoch(), "membership_epoch");
            long expectedContentEpoch = requireEpoch(req.contentEpoch(), "content_epoch");
            TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                    .findActiveLedgerMembership(req.ledgerId(), actor.user().id())
                    .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                            "Insufficient permissions"));
            if (membership.membershipEpoch() != expectedMembershipEpoch) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                        "membership_epoch mismatch");
            }
            if (membership.contentEpoch() != expectedContentEpoch) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                        "content_epoch mismatch");
            }
            if (ledgerAccountService.hasAnyBoundAccounts(req.ledgerId())) {
                if (!ledgerAccountService.isAccountBoundToLedger(req.ledgerId(), newFrom.id())
                        || !ledgerAccountService.isAccountBoundToLedger(req.ledgerId(), newTo.id())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NOT_BOUND_TO_LEDGER,
                            "Transfer accounts are not bound to target ledger");
                }
            }
        }

        boolean financialChanged = existing.amountCent() != req.amountCent()
                || !Objects.equals(existing.accountId(), newFrom.id())
                || !Objects.equals(existing.toAccountId(), newTo.id())
                || !existing.bizDate().equals(req.bizDate());

        if (req.savingPlanId() != null) {
            savingPlanService.validateTransactionSavingPlanLink(
                    actor.user().id(), req.savingPlanId(), existing.savingPlanId(),
                    existing.type(), newFrom.id(), newTo.id(), req.bizDate(), financialChanged);
        }

        Instant now = clock.instant();
        long newUserSeq = locked.incrementUserSeq(actor.user().id(), now);

        Map<UUID, String> versions = new LinkedHashMap<>();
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

        TransactionRecord updated = new TransactionRecord(
                existing.id(),
                existing.scope(),
                existing.ownerUserId(),
                req.ledgerId(),
                false,
                existing.type(),
                req.amountCent(),
                newFrom.id(),
                newTo.id(),
                null,
                null,
                existing.recurringTaskId(),
                existing.plannedOccurrence(),
                req.savingPlanId(),
                null,
                null,
                req.ledgerId() == null ? existing.detachedLedgerName() : null,
                null,
                req.ledgerId() == null ? existing.detachedAt() : null,
                normalizedNote,
                existing.source(),
                existing.importSourceId(),
                req.bizDate(),
                normalizedBizTime,
                existing.createdBy(),
                existing.createdAt(),
                now,
                null,
                newUserSeq
        );
        transactionRepository.update(updated);

        var response = new TransactionDtos.TransactionMutationResponse(
                toDtoForViewer(updated, actor.user().id()),
                versions
        );
        mutationIdempotency.saveUserReplay(
                actor.user().id(), expectedSyncEpoch, req.mutationId(), payloadHash,
                acceptedTransactionReceipt(req.mutationId(), updated.id(), newUserSeq, versions),
                response
        );
        return response;
    }

    private TransactionDtos.TransactionMutationResponse deleteLedgerTransactionLocked(
            AuthenticatedUser actor,
            TransactionRecord existing,
            TransactionDtos.DeleteTransactionRequest req,
            long expectedSyncEpoch,
            long expectedBaseSeq,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (existing.accountId() != null && !locked.hasLockedAccount(existing.accountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing account");
        }
        if (existing.toAccountId() != null && !locked.hasLockedAccount(existing.toAccountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing to_account");
        }
        if (!locked.hasLockedLedger(existing.ledgerId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for ledger");
        }

        long expectedMembershipEpoch = requireEpoch(req.membershipEpoch(), "membership_epoch");
        long expectedContentEpoch = requireEpoch(req.contentEpoch(), "content_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-delete-ledger", existing.id(), req));

        TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                .findActiveLedgerMembership(existing.ledgerId(), actor.user().id())
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                        "Insufficient permissions"));
        if (membership.membershipEpoch() != expectedMembershipEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                    "membership_epoch mismatch");
        }
        var replay = mutationIdempotency.findLedgerReplay(
                actor.user().id(), existing.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                req.mutationId(), payloadHash, TransactionDtos.TransactionMutationResponse.class);
        if (replay.isPresent()) {
            return replay.get();
        }
        if (membership.contentEpoch() != expectedContentEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                    "content_epoch mismatch");
        }

        if (existing.authorDetached()) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                    "Frozen transaction is read-only");
        }
        boolean isCreator = existing.createdBy().equals(actor.user().id());
        boolean isTargetAccountOwner = false;
        if (!isCreator) {
            if (("income".equals(existing.type()) || "refund".equals(existing.type())) && existing.accountId() != null) {
                AccountRecord targetAcc = locked.account(existing.accountId());
                isTargetAccountOwner = targetAcc != null && targetAcc.userId().equals(actor.user().id());
            } else if ("transfer".equals(existing.type()) && existing.toAccountId() != null) {
                AccountRecord targetAcc = locked.account(existing.toAccountId());
                isTargetAccountOwner = targetAcc != null && targetAcc.userId().equals(actor.user().id());
            }
        }
        if (!isCreator && !isTargetAccountOwner) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_CREATOR_ONLY,
                    "Only creator or target account owner can delete transaction");
        }
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Transaction has already been deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }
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

        Instant now = clock.instant();
        long nextSeq = locked.reserveLedgerSeqBlock(existing.ledgerId(), 1 + activeRefunds.size(), now);
        transactionRepository.incrementLedgerVersion(existing.ledgerId(), now);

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

        Set<UUID> boundIds = ledgerAccountService.findBoundAccountIds(existing.ledgerId());
        Set<UUID> ownedIds = loadUserOwnedAccountIds(actor.user().id());
        var response = new TransactionDtos.TransactionMutationResponse(
                toDtoForViewer(deleted, actor.user().id(), boundIds, ownedIds),
                versions
        );
        mutationIdempotency.saveLedgerReplay(
                actor.user().id(), existing.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                req.mutationId(), payloadHash,
                acceptedTransactionReceipt(req.mutationId(), deleted.id(), deletedSeq, versions),
                response
        );
        return response;
    }

    private TransactionDtos.TransactionMutationResponse deleteUserTransactionLocked(
            AuthenticatedUser actor,
            TransactionRecord existing,
            TransactionDtos.DeleteTransactionRequest req,
            long expectedSyncEpoch,
            long expectedBaseSeq,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (!existing.ownerUserId().equals(actor.user().id())) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Transaction not found");
        }
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-delete-user", existing.id(), req));
        var replay = mutationIdempotency.findUserReplay(
                actor.user().id(), expectedSyncEpoch, req.mutationId(), payloadHash,
                TransactionDtos.TransactionMutationResponse.class);
        if (replay.isPresent()) {
            return replay.get();
        }
        if (existing.originTransactionId() != null) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.TRANSACTION_FROZEN_READ_ONLY,
                    "Personal archive transaction cannot be deleted");
        }
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                    "Transaction has already been deleted");
        }
        if (existing.lastSeq() != expectedBaseSeq) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }
        if ((existing.accountId() != null && !locked.hasLockedAccount(existing.accountId()))
                || (existing.toAccountId() != null && !locked.hasLockedAccount(existing.toAccountId()))) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for transfer account");
        }
        assertNotArchivedAccount(existing.accountId(), locked);
        assertNotArchivedAccount(existing.toAccountId(), locked);

        if (existing.ledgerId() != null
                && ((req.membershipEpoch() != null && !req.membershipEpoch().isBlank())
                    || (req.contentEpoch() != null && !req.contentEpoch().isBlank()))) {
            var membership = transactionRepository.findActiveLedgerMembership(existing.ledgerId(), actor.user().id())
                    .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                            "Insufficient permissions"));
            if (req.membershipEpoch() != null && !req.membershipEpoch().isBlank()
                    && membership.membershipEpoch() != parseUint64(req.membershipEpoch(), "membership_epoch")) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                        "membership_epoch mismatch");
            }
            if (req.contentEpoch() != null && !req.contentEpoch().isBlank()
                    && membership.contentEpoch() != parseUint64(req.contentEpoch(), "content_epoch")) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                        "content_epoch mismatch");
            }
        }

        Instant now = clock.instant();
        long newUserSeq = locked.incrementUserSeq(actor.user().id(), now);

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
                existing.createdAt(), now, now, newUserSeq
        );
        transactionRepository.update(deleted);

        var response = new TransactionDtos.TransactionMutationResponse(
                toDtoForViewer(deleted, actor.user().id()),
                versions
        );
        mutationIdempotency.saveUserReplay(
                actor.user().id(), expectedSyncEpoch, req.mutationId(), payloadHash,
                acceptedTransactionReceipt(req.mutationId(), deleted.id(), newUserSeq, versions),
                response
        );
        return response;
    }

    public void validateRefundOriginalAndHeadroom(
            UUID targetLedgerId,
            UUID originalTransactionId,
            long refundAmountCent,
            LocalDate refundBizDate,
            UUID excludeRefundId
    ) {
        TransactionRecord original = transactionRepository.findById(originalTransactionId)
                .orElseThrow(() -> new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_INVALID,
                        "Original expense transaction not found"));
        if (original.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_INVALID,
                    "Cannot refund a deleted transaction");
        }
        if (!"ledger".equals(original.scope()) || !"expense".equals(original.type())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_ORIGINAL_INVALID,
                    "Refund is only allowed against an expense transaction");
        }
        if (!targetLedgerId.equals(original.ledgerId())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN,
                    "Refund must belong to the same ledger as original expense");
        }
        if (refundBizDate.isBefore(original.bizDate())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_DATE_BEFORE_ORIGINAL,
                    "Refund biz_date cannot be earlier than original expense biz_date");
        }
        if (excludeRefundId == null
                && transactionRepository.countActiveRefundsForOriginal(original.id()) >= MAX_REFUNDS_PER_ORIGINAL) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_COUNT_LIMIT_REACHED,
                    "A single expense can have at most " + MAX_REFUNDS_PER_ORIGINAL + " active refunds");
        }
    }

    public void validateExpenseRefundProtectionOnUpdate(
            UUID expenseId,
            long newAmountCent,
            LocalDate newBizDate
    ) {
        Optional<LocalDate> earliestRefund = transactionRepository.findEarliestActiveRefundDate(expenseId);
        if (earliestRefund.isPresent() && newBizDate.isAfter(earliestRefund.get())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.REFUND_DATE_BEFORE_ORIGINAL,
                    "Cannot move original expense biz_date later than an active refund biz_date");
        }
    }

    public static void validateAccountEditBoundary(
            AccountRecord oldAccount,
            AccountRecord newAccount,
            UUID actorUserId,
            long oldAmountCent,
            long newAmountCent,
            LocalDate oldBizDate,
            LocalDate newBizDate
    ) {
        if (newAccount == null || newAccount.deletedAt() != null) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
        }
        if (!newAccount.userId().equals(actorUserId)) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN,
                    "Account does not belong to current user");
        }
        boolean switchedAccount = oldAccount == null || !oldAccount.id().equals(newAccount.id());
        if (switchedAccount) {
            if (newAccount.archivedAt() != null) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                        "Cannot switch transaction into an archived account");
            }
            if (oldAccount != null && oldAccount.archivedAt() != null) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                        "Cannot modify financial account on a historical transaction belonging to an archived account");
            }
        } else if (newAccount.archivedAt() != null) {
            if (oldAmountCent != newAmountCent || !oldBizDate.equals(newBizDate)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                        "Archived account only allows non-financial note edits on historical transactions");
            }
        }
        if (newAccount.openingEffectiveDate() != null && newBizDate.isBefore(newAccount.openingEffectiveDate())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                    "Transaction biz_date cannot be earlier than account opening_effective_date");
        }
    }

    private TransactionDtos.TransactionMutationResponse createLedgerExpenseOrIncome(
            AuthenticatedUser actor,
            TransactionDtos.CreateTransactionRequest req,
            String normalizedNote,
            String normalizedBizTime
    ) {
        if (!"expense".equals(req.type()) && !"income".equals(req.type())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Ledger transaction creation supports 'expense' or 'income'");
        }
        if (req.ledgerId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "ledger_id is required for ledger-scope transactions");
        }
        if (req.categoryId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "category_id is required for expense/income transactions");
        }
        if (req.toAccountId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "to_account_id must be null for ledger expense/income transactions");
        }
        if (req.originalTransactionId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "original_transaction_id must be null for expense/income transactions");
        }
        if ("expense".equals(req.type()) && req.savingPlanId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                    "Only income or transfer transactions may reference a saving_plan_id");
        }

        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedMembershipEpoch = requireEpoch(req.membershipEpoch(), "membership_epoch");
        long expectedContentEpoch = requireEpoch(req.contentEpoch(), "content_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-create-ledger", req));

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        List.of(req.accountId()),
                        List.of(),
                        List.of(req.ledgerId())
                ),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), expectedSyncEpoch);

                    // Lock-time revalidation of ledger membership & epochs
                    TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                            .findActiveLedgerMembership(req.ledgerId(), actor.user().id())
                            .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                    "Insufficient permissions"));
                    if (membership.membershipEpoch() != expectedMembershipEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                                "membership_epoch mismatch");
                    }
                    var replay = mutationIdempotency.findLedgerReplay(
                            actor.user().id(), req.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                            req.mutationId(), payloadHash, TransactionDtos.TransactionMutationResponse.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }
                    if (membership.contentEpoch() != expectedContentEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                                "content_epoch mismatch");
                    }

                    // Lock-time revalidation of account binding, ownership, archive state, and opening_effective_date
                    boolean allowMemberInflow = "income".equals(req.type());
                    AccountRecord account = validateLedgerAccountAccess(
                            locked.account(req.accountId()), req.ledgerId(), actor.user().id(), req.bizDate(), allowMemberInflow, false);
                    if (req.savingPlanId() != null) {
                        if (!account.userId().equals(actor.user().id())) {
                            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                    "Cannot link personal saving plan to another member's account");
                        }
                        savingPlanService.validateTransactionSavingPlanLink(
                                actor.user().id(), req.savingPlanId(), null, req.type(),
                                account.id(), null, req.bizDate(), true);
                    }

                    // Lock-time revalidation of category
                    TransactionRepository.CategorySnapshot category = transactionRepository.findCategoryById(req.categoryId())
                            .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND,
                                    "Category not found"));
                    if (category.deletedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT,
                                "Category has been deleted");
                    }
                    if (!category.ledgerId().equals(req.ledgerId())) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CROSS_LEDGER_REFERENCE_FORBIDDEN,
                                "Category does not belong to target ledger");
                    }
                    if (!category.kind().equals(req.type())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "Category kind does not match transaction type");
                    }
                    if (category.archivedAt() != null) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CATEGORY_ARCHIVED,
                                "Cannot create transaction with an archived category");
                    }

                    Instant now = clock.instant();
                    long newLedgerSeq = locked.incrementLedgerSeq(req.ledgerId(), now);
                    transactionRepository.incrementLedgerVersion(req.ledgerId(), now);
                    long newAccountVersion = locked.incrementAccountBalanceVersion(account.id(), now);

                    TransactionRecord record = new TransactionRecord(
                            req.id(),
                            "ledger",
                            actor.user().id(),
                            req.ledgerId(),
                            false,
                            req.type(),
                            req.amountCent(),
                            account.id(),
                            null,
                            category.id(),
                            null,
                            null,
                            null,
                            req.savingPlanId(),
                            null,
                            null,
                            null,
                            null,
                            null,
                            normalizedNote,
                            "manual",
                            null,
                            req.bizDate(),
                            normalizedBizTime,
                            actor.user().id(),
                            now,
                            now,
                            null,
                            newLedgerSeq
                    );
                    insertTransactionOrConflict(record);

                    Map<UUID, String> versions = new LinkedHashMap<>();
                    if (account.userId().equals(actor.user().id())) {
                        versions.put(account.id(), Uint64Strings.format(newAccountVersion));
                    }
                    Set<UUID> boundIds = ledgerAccountService.findBoundAccountIds(req.ledgerId());
                    Set<UUID> ownedIds = loadUserOwnedAccountIds(actor.user().id());
                    var response = new TransactionDtos.TransactionMutationResponse(
                            toDtoForViewer(record, actor.user().id(), boundIds, ownedIds),
                            versions
                    );
                    mutationIdempotency.saveLedgerReplay(
                            actor.user().id(), req.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                            req.mutationId(), payloadHash,
                            acceptedTransactionReceipt(req.mutationId(), record.id(), newLedgerSeq, versions),
                            response
                    );
                    return response;
                }
        );
    }

    private TransactionDtos.TransactionMutationResponse createPersonalTransfer(
            AuthenticatedUser actor,
            TransactionDtos.CreateTransactionRequest req,
            String normalizedNote,
            String normalizedBizTime
    ) {
        if (!"transfer".equals(req.type())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "User-scope direct creation only supports type 'transfer'");
        }
        if (req.toAccountId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "to_account_id is required for personal transfer");
        }
        if (req.accountId().equals(req.toAccountId())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                    "Transfer source and destination accounts must be different");
        }
        if (req.categoryId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "category_id must be null for personal transfer");
        }
        if (req.originalTransactionId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "original_transaction_id must be null for personal transfer");
        }

        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        Long expectedMembershipEpoch = req.ledgerId() == null ? null : requireEpoch(req.membershipEpoch(), "membership_epoch");
        Long expectedContentEpoch = req.ledgerId() == null ? null : requireEpoch(req.contentEpoch(), "content_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-create-user-transfer", req));

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        List.of(req.accountId(), req.toAccountId()),
                        List.of(actor.user().id()),
                        req.ledgerId() == null ? List.of() : List.of(req.ledgerId())
                ),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), expectedSyncEpoch);

                    TransactionRepository.LedgerMembershipSnapshot membership = null;
                    if (req.ledgerId() != null) {
                        membership = transactionRepository
                                .findActiveLedgerMembership(req.ledgerId(), actor.user().id())
                                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                        "Insufficient permissions"));
                    }
                    var replay = mutationIdempotency.findUserReplay(
                            actor.user().id(), expectedSyncEpoch, req.mutationId(), payloadHash,
                            TransactionDtos.TransactionMutationResponse.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }

                    if (membership != null) {
                        if (membership.membershipEpoch() != expectedMembershipEpoch) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                                    "membership_epoch mismatch");
                        }
                        if (membership.contentEpoch() != expectedContentEpoch) {
                            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                                    "content_epoch mismatch");
                        }
                    }

                    AccountRecord fromAccount = req.ledgerId() == null
                            ? validateOwnedActiveAccount(locked.account(req.accountId()), actor.user().id(), req.bizDate())
                            : validateLedgerAccountAccess(locked.account(req.accountId()), req.ledgerId(), actor.user().id(), req.bizDate(), false, true);
                    AccountRecord toAccount = req.ledgerId() == null
                            ? validateOwnedActiveAccount(locked.account(req.toAccountId()), actor.user().id(), req.bizDate())
                            : validateLedgerAccountAccess(locked.account(req.toAccountId()), req.ledgerId(), actor.user().id(), req.bizDate(), false, true);

                    if (req.savingPlanId() != null) {
                        savingPlanService.validateTransactionSavingPlanLink(
                                actor.user().id(), req.savingPlanId(), null, "transfer",
                                fromAccount.id(), toAccount.id(), req.bizDate(), true);
                    }

                    Instant now = clock.instant();
                    long newUserSeq = locked.incrementUserSeq(actor.user().id(), now);
                    long fromVersion = locked.incrementAccountBalanceVersion(fromAccount.id(), now);
                    long toVersion = locked.incrementAccountBalanceVersion(toAccount.id(), now);

                    TransactionRecord record = new TransactionRecord(
                            req.id(),
                            "user",
                            actor.user().id(),
                            req.ledgerId(),
                            false,
                            "transfer",
                            req.amountCent(),
                            fromAccount.id(),
                            toAccount.id(),
                            null,
                            null,
                            null,
                            null,
                            req.savingPlanId(),
                            null,
                            null,
                            null,
                            null,
                            null,
                            normalizedNote,
                            "manual",
                            null,
                            req.bizDate(),
                            normalizedBizTime,
                            actor.user().id(),
                            now,
                            now,
                            null,
                            newUserSeq
                    );
                    insertTransactionOrConflict(record);

                    Map<UUID, String> versions = new LinkedHashMap<>();
                    versions.put(fromAccount.id(), Uint64Strings.format(fromVersion));
                    versions.put(toAccount.id(), Uint64Strings.format(toVersion));
                    var response = new TransactionDtos.TransactionMutationResponse(
                            toDtoForViewer(record, actor.user().id()),
                            versions
                    );
                    mutationIdempotency.saveUserReplay(
                            actor.user().id(), expectedSyncEpoch, req.mutationId(), payloadHash,
                            acceptedTransactionReceipt(req.mutationId(), record.id(), newUserSeq, versions),
                            response
                    );
                    return response;
                }
        );
    }

    private TransactionDtos.TransactionMutationResponse createLedgerTransfer(
            AuthenticatedUser actor,
            TransactionDtos.CreateTransactionRequest req,
            String normalizedNote,
            String normalizedBizTime
    ) {
        if (req.ledgerId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "ledger_id is required for ledger-scope cross-user transfer");
        }
        if (req.toAccountId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "to_account_id is required for transfer");
        }
        if (req.accountId().equals(req.toAccountId())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                    "Transfer source and destination accounts must be different");
        }
        if (req.categoryId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "category_id must be null for transfer");
        }
        if (req.originalTransactionId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "original_transaction_id must be null for transfer");
        }
        if (req.savingPlanId() != null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                    "saving_plan_id is not allowed for cross-user ledger transfer");
        }

        long expectedSyncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        long expectedMembershipEpoch = requireEpoch(req.membershipEpoch(), "membership_epoch");
        long expectedContentEpoch = requireEpoch(req.contentEpoch(), "content_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-txn-create-ledger-transfer", req));

        return lockOrderer.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        List.of(req.accountId(), req.toAccountId()),
                        List.of(),
                        List.of(req.ledgerId())
                ),
                locked -> {
                    validateInstanceAndSyncEpoch(req.instanceId(), expectedSyncEpoch);
                    TransactionRepository.LedgerMembershipSnapshot membership = transactionRepository
                            .findActiveLedgerMembership(req.ledgerId(), actor.user().id())
                            .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                                    "Insufficient permissions"));
                    if (membership.membershipEpoch() != expectedMembershipEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                                "membership_epoch mismatch");
                    }
                    var replay = mutationIdempotency.findLedgerReplay(
                            actor.user().id(), req.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                            req.mutationId(), payloadHash, TransactionDtos.TransactionMutationResponse.class);
                    if (replay.isPresent()) {
                        return replay.get();
                    }
                    if (membership.contentEpoch() != expectedContentEpoch) {
                        throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                                "content_epoch mismatch");
                    }

                    AccountRecord fromAccount = validateLedgerAccountAccess(
                            locked.account(req.accountId()), req.ledgerId(), actor.user().id(), req.bizDate(), false, true);
                    AccountRecord toAccount = validateLedgerAccountAccess(
                            locked.account(req.toAccountId()), req.ledgerId(), actor.user().id(), req.bizDate(), true, true);
                    if (toAccount.userId().equals(actor.user().id())) {
                        throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                                "Ledger-scope transfer requires a destination account belonging to another member");
                    }

                    Instant now = clock.instant();
                    long newLedgerSeq = locked.incrementLedgerSeq(req.ledgerId(), now);
                    transactionRepository.incrementLedgerVersion(req.ledgerId(), now);
                    long fromVer = locked.incrementAccountBalanceVersion(fromAccount.id(), now);
                    locked.incrementAccountBalanceVersion(toAccount.id(), now);

                    TransactionRecord record = new TransactionRecord(
                            req.id(), "ledger", actor.user().id(), req.ledgerId(), false,
                            "transfer", req.amountCent(), fromAccount.id(), toAccount.id(),
                            null, null, null, null, null, null, null, null, null, null,
                            normalizedNote, "manual", null, req.bizDate(), normalizedBizTime,
                            actor.user().id(), now, now, null, newLedgerSeq
                    );
                    insertTransactionOrConflict(record);

                    Map<UUID, String> versions = new LinkedHashMap<>();
                    versions.put(fromAccount.id(), Uint64Strings.format(fromVer));
                    Set<UUID> boundIds = ledgerAccountService.findBoundAccountIds(req.ledgerId());
                    Set<UUID> ownedIds = loadUserOwnedAccountIds(actor.user().id());
                    var response = new TransactionDtos.TransactionMutationResponse(
                            toDtoForViewer(record, actor.user().id(), boundIds, ownedIds),
                            versions
                    );
                    mutationIdempotency.saveLedgerReplay(
                            actor.user().id(), req.ledgerId(), expectedMembershipEpoch, expectedSyncEpoch,
                            req.mutationId(), payloadHash,
                            acceptedTransactionReceipt(req.mutationId(), record.id(), newLedgerSeq, versions),
                            response
                    );
                    return response;
                }
        );
    }

    public void validateLedgerAccountEditBoundary(
            AccountRecord oldAccount,
            AccountRecord newAccount,
            UUID ledgerId,
            UUID actorUserId,
            long oldAmountCent,
            long newAmountCent,
            LocalDate oldBizDate,
            LocalDate newBizDate,
            boolean allowMemberInflow
    ) {
        if (newAccount == null || newAccount.deletedAt() != null) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
        }
        boolean isOwn = newAccount.userId().equals(actorUserId);
        boolean switchedAccount = oldAccount == null || !oldAccount.id().equals(newAccount.id());
        boolean ledgerHasBindings = ledgerAccountService.hasAnyBoundAccounts(ledgerId);
        boolean isBound = ledgerHasBindings && ledgerAccountService.isAccountBoundToLedger(ledgerId, newAccount.id());

        if (!isOwn) {
            if (!allowMemberInflow) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN,
                        "Account does not belong to current user");
            }
            if (!isBound && (switchedAccount || oldAmountCent != newAmountCent || !oldBizDate.equals(newBizDate))) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN,
                        "Target account is not bound to this ledger");
            }
        } else if (ledgerHasBindings && !isBound && switchedAccount) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NOT_BOUND_TO_LEDGER,
                    "Account is not bound to target ledger");
        }

        if (switchedAccount) {
            if (newAccount.archivedAt() != null) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                        "Cannot switch transaction into an archived account");
            }
            if (oldAccount != null && oldAccount.archivedAt() != null) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                        "Cannot modify financial account on a historical transaction belonging to an archived account");
            }
        } else if (newAccount.archivedAt() != null) {
            if (oldAmountCent != newAmountCent || !oldBizDate.equals(newBizDate)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED,
                        "Archived account only allows non-financial note edits on historical transactions");
            }
        }
        if (newAccount.openingEffectiveDate() != null && newBizDate.isBefore(newAccount.openingEffectiveDate())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                    "Transaction biz_date cannot be earlier than account opening_effective_date");
        }
    }

    private void insertTransactionOrConflict(TransactionRecord record) {
        try {
            transactionRepository.insert(record);
        } catch (DuplicateKeyException ex) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "Transaction id already exists: " + record.id());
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

    private Set<UUID> loadUserOwnedAccountIds(UUID userId) {
        Set<UUID> ids = new LinkedHashSet<>();
        for (AccountRecord acc : accountRepository.findAllByUserId(userId)) {
            ids.add(acc.id());
        }
        return ids;
    }

    private static SyncDtos.SyncPushReceiptItem acceptedTransactionReceipt(
            UUID mutationId, UUID txId, long assignedSeq, Map<UUID, String> versions
    ) {
        return new SyncDtos.SyncPushReceiptItem(
                mutationId, "transaction", txId, "accepted",
                Uint64Strings.format(assignedSeq), versions,
                null, null, null, null, null
        );
    }

    public AccountRecord validateLedgerAccountAccess(
            AccountRecord account,
            UUID ledgerId,
            UUID actorUserId,
            LocalDate bizDate,
            boolean allowMemberInflow,
            boolean allowInvestment
    ) {
        if (account == null || account.deletedAt() != null) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
        }
        if (!allowInvestment
                && com.cashew.account.AccountGroupSubTypeCatalog.GROUP_INVESTMENT.equals(account.accountGroup())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Investment accounts do not accept ledger expense/income/refund transactions");
        }
        boolean isOwn = account.userId().equals(actorUserId);
        boolean ledgerHasBindings = ledgerAccountService.hasAnyBoundAccounts(ledgerId);
        boolean isBound = ledgerHasBindings && ledgerAccountService.isAccountBoundToLedger(ledgerId, account.id());

        if (!isOwn) {
            if (!isBound) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN,
                        "Account does not belong to current user");
            }
            if (!allowMemberInflow) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.ACCOUNT_INFLOW_ONLY,
                        "Other members' bound accounts only accept inflows (transfer-in, income, refund)");
            }
        } else if (ledgerHasBindings && !isBound) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_NOT_BOUND_TO_LEDGER,
                    "Account is not bound to target ledger");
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

    private AccountRecord validateOwnedActiveAccount(AccountRecord account, UUID actorUserId, LocalDate bizDate) {
        if (account == null || account.deletedAt() != null) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Account not found");
        }
        if (!account.userId().equals(actorUserId)) {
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

    private void validateInstanceAndSyncEpoch(UUID instanceId, long expectedSyncEpoch) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(instanceId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH,
                    "instance_id does not match current server instance");
        }
        if (meta.syncEpoch() != expectedSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH,
                    "sync_epoch does not match current server sync_epoch");
        }
    }

    private static void validateAmount(Long amountCent) {
        if (amountCent == null || amountCent < MIN_POSITIVE_AMOUNT_CENT || amountCent > MAX_POSITIVE_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                    "amount_cent must be in [1, 99999999999]");
        }
    }

    private static String normalizeNote(String note) {
        if (note == null) {
            return null;
        }
        String trimmed = note.trim();
        if (trimmed.isEmpty()) {
            return null;
        }
        if (trimmed.length() > 500) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "note must be at most 500 characters");
        }
        return trimmed;
    }

    private static String normalizeBizTime(String bizTime) {
        if (bizTime == null || bizTime.isBlank()) {
            return null;
        }
        String trimmed = bizTime.trim();
        if (!BIZ_TIME_PATTERN.matcher(trimmed).matches()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "biz_time must match HH:mm (00:00..23:59)");
        }
        return trimmed;
    }

    private static long requireEpoch(String raw, String fieldName) {
        if (raw == null || raw.isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    fieldName + " is required when ledger_id is specified");
        }
        return parseUint64(raw, fieldName);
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

    public static TransactionDtos.TransactionDto toDtoForViewer(TransactionRecord r, UUID viewerUserId) {
        return toDtoForViewer(r, viewerUserId, Set.of(), Set.of());
    }

    public static TransactionDtos.TransactionDto toDtoForViewer(
            TransactionRecord r,
            UUID viewerUserId,
            Set<UUID> boundAccountIds
    ) {
        return toDtoForViewer(r, viewerUserId, boundAccountIds, Set.of());
    }

    public static TransactionDtos.TransactionDto toDtoForViewer(
            TransactionRecord r,
            UUID viewerUserId,
            Set<UUID> boundAccountIds,
            Set<UUID> viewerOwnedAccountIds
    ) {
        boolean isCreator = r.createdBy().equals(viewerUserId);
        boolean ownsAccount = r.accountId() != null && viewerOwnedAccountIds != null
                && viewerOwnedAccountIds.contains(r.accountId());
        boolean ownsToAccount = r.toAccountId() != null && viewerOwnedAccountIds != null
                && viewerOwnedAccountIds.contains(r.toAccountId());
        boolean accountVisible = r.accountId() != null
                && (isCreator || ownsAccount || (boundAccountIds != null && boundAccountIds.contains(r.accountId())));
        boolean toAccountVisible = r.toAccountId() != null
                && (isCreator || ownsToAccount || (boundAccountIds != null && boundAccountIds.contains(r.toAccountId())));
        boolean isActiveLedgerScope = "ledger".equals(r.scope()) && !r.authorDetached();

        UUID visibleAccountId = (!isActiveLedgerScope || accountVisible) ? r.accountId() : null;
        UUID visibleToAccountId = (!isActiveLedgerScope || toAccountVisible) ? r.toAccountId() : null;
        boolean isMasked = isActiveLedgerScope
                && ((r.accountId() != null && visibleAccountId == null)
                    || (r.toAccountId() != null && visibleToAccountId == null));
        UUID visibleSavingPlanId = isCreator ? r.savingPlanId() : null;
        return new TransactionDtos.TransactionDto(
                r.id(),
                r.scope(),
                r.ownerUserId(),
                r.ledgerId(),
                r.authorDetached(),
                isMasked,
                r.type(),
                r.amountCent(),
                visibleAccountId,
                visibleToAccountId,
                r.categoryId(),
                r.originalTransactionId(),
                r.recurringTaskId(),
                r.plannedOccurrence(),
                visibleSavingPlanId,
                r.originLedgerId(),
                r.originTransactionId(),
                r.detachedLedgerName(),
                r.detachedCategoryName(),
                r.detachedAt() == null ? null : TimeFormatters.toBizOffsetDateTime(r.detachedAt()),
                r.note(),
                r.source(),
                r.importSourceId(),
                r.bizDate(),
                r.bizTime(),
                r.createdBy(),
                TimeFormatters.toBizOffsetDateTime(r.createdAt()),
                TimeFormatters.toBizOffsetDateTime(r.updatedAt()),
                r.deletedAt() == null ? null : TimeFormatters.toBizOffsetDateTime(r.deletedAt()),
                Uint64Strings.format(r.lastSeq())
        );
    }
}
