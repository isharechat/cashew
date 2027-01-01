package com.cashew.savingplan;

import com.cashew.account.AccountRecord;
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
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

import java.sql.Date;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

/**
 * Personal-domain Saving Plans service (docs/design.md §5.7 & §10).
 */
@Service
public class SavingPlanService {

    public static final long MAX_AMOUNT_CENT = 99_999_999_999L;

    private final JdbcClient db;
    private final AppMetaRepository appMetaRepository;
    private final WriteTransactionLockOrderer locks;
    private final SyncMutationIdempotencyService mutationIdempotency;
    private final Clock clock;

    public SavingPlanService(
            JdbcClient db,
            AppMetaRepository appMetaRepository,
            WriteTransactionLockOrderer locks,
            SyncMutationIdempotencyService mutationIdempotency,
            Clock clock
    ) {
        this.db = db;
        this.appMetaRepository = appMetaRepository;
        this.locks = locks;
        this.mutationIdempotency = mutationIdempotency;
        this.clock = clock;
    }

    public record SavingPlanDto(
            @JsonProperty("id") UUID id,
            @JsonProperty("user_id") UUID userId,
            @JsonProperty("name") String name,
            @JsonProperty("icon") String icon,
            @JsonProperty("target_amount_cent") long targetAmountCent,
            @JsonProperty("account_id") UUID accountId,
            @JsonProperty("start_date") String startDate,
            @JsonProperty("end_date") String endDate,
            @JsonProperty("status") String status,
            @JsonProperty("created_at") OffsetDateTime createdAt,
            @JsonProperty("updated_at") OffsetDateTime updatedAt,
            @JsonProperty("deleted_at") OffsetDateTime deletedAt,
            @JsonProperty("last_seq") String lastSeq
    ) {}

    public record SavingPlanListResponse(
            @JsonProperty("saving_plans") List<SavingPlanDto> savingPlans
    ) {}

    public record CreateSavingPlanRequest(
            @JsonProperty("id") @NotNull UUID id,
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("name") @NotBlank String name,
            @JsonProperty("icon") @NotBlank String icon,
            @JsonProperty("target_amount_cent") @NotNull Long targetAmountCent,
            @JsonProperty("account_id") @NotNull UUID accountId,
            @JsonProperty("start_date") @NotBlank String startDate,
            @JsonProperty("end_date") String endDate
    ) {}

    public record UpdateSavingPlanRequest(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq,
            @JsonProperty("name") @NotBlank String name,
            @JsonProperty("icon") @NotBlank String icon,
            @JsonProperty("target_amount_cent") @NotNull Long targetAmountCent,
            @JsonProperty("account_id") @NotNull UUID accountId,
            @JsonProperty("start_date") @NotBlank String startDate,
            @JsonProperty("end_date") String endDate
    ) {}

    public record ArchiveOrDeleteRequest(
            @JsonProperty("mutation_id") @NotNull UUID mutationId,
            @JsonProperty("instance_id") @NotNull UUID instanceId,
            @JsonProperty("sync_epoch") @NotBlank String syncEpoch,
            @JsonProperty("base_seq") @NotBlank String baseSeq
    ) {}

    public SavingPlanListResponse list(AuthenticatedUser actor) {
        List<SavingPlanDto> rows = db.sql("""
                SELECT id, user_id, name, icon, target_amount_cent, account_id,
                       start_date, end_date, status, created_at, updated_at, deleted_at, last_seq
                FROM saving_plans
                WHERE user_id = :uid AND deleted_at IS NULL
                ORDER BY (status = 'archived') ASC, created_at DESC, id ASC
                """).param("uid", actor.user().id()).query((rs, row) -> mapDto(rs)).list();
        return new SavingPlanListResponse(rows);
    }

    public SavingPlanDto create(AuthenticatedUser actor, CreateSavingPlanRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-saving-plan-create", req));
        return locks.execute(
                () -> WriteTransactionLockOrderer.LockPlan.of(
                        req.accountId() == null ? List.of() : List.of(req.accountId()),
                        List.of(userId), List.of()),
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, SavingPlanDto.class);
                    if (replay.isPresent()) return replay.get();
                    SavingPlanDto dto = createInLockedTx(
                            userId, req.id(), req.name(), req.icon(), req.targetAmountCent(),
                            req.accountId(), req.startDate(), req.endDate(), locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedPlanReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    public SavingPlanDto update(AuthenticatedUser actor, UUID planId, UpdateSavingPlanRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-saving-plan-update", planId, req));
        return locks.execute(
                () -> {
                    Set<UUID> accs = new LinkedHashSet<>();
                    if (req.accountId() != null) accs.add(req.accountId());
                    findById(planId).filter(p -> p.userId().equals(userId))
                            .ifPresent(existing -> { if (existing.accountId() != null) accs.add(existing.accountId()); });
                    return WriteTransactionLockOrderer.LockPlan.of(accs, List.of(userId), List.of());
                },
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, SavingPlanDto.class);
                    if (replay.isPresent()) return replay.get();
                    SavingPlanDto dto = updateInLockedTx(
                            userId, planId, req.baseSeq(), req.name(), req.icon(), req.targetAmountCent(),
                            req.accountId(), req.startDate(), req.endDate(), null, locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedPlanReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    public SavingPlanDto archive(AuthenticatedUser actor, UUID planId, ArchiveOrDeleteRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-saving-plan-archive", planId, req));
        return locks.execute(
                () -> {
                    Set<UUID> accs = new LinkedHashSet<>();
                    findById(planId).filter(p -> p.userId().equals(userId))
                            .ifPresent(existing -> { if (existing.accountId() != null) accs.add(existing.accountId()); });
                    return WriteTransactionLockOrderer.LockPlan.of(accs, List.of(userId), List.of());
                },
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, SavingPlanDto.class);
                    if (replay.isPresent()) return replay.get();
                    SavingPlanDto dto = archiveInLockedTx(userId, planId, req.baseSeq(), locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedPlanReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    public SavingPlanDto delete(AuthenticatedUser actor, UUID planId, ArchiveOrDeleteRequest req) {
        UUID userId = actor.user().id();
        long syncEpoch = parseUint64(req.syncEpoch(), "sync_epoch");
        String payloadHash = mutationIdempotency.computePayloadHash(List.of("rest-saving-plan-delete", planId, req));
        return locks.execute(
                () -> {
                    Set<UUID> accs = new LinkedHashSet<>();
                    findById(planId).filter(p -> p.userId().equals(userId))
                            .ifPresent(existing -> { if (existing.accountId() != null) accs.add(existing.accountId()); });
                    return WriteTransactionLockOrderer.LockPlan.of(accs, List.of(userId), List.of());
                },
                locked -> {
                    validateMeta(req.instanceId(), req.syncEpoch());
                    var replay = mutationIdempotency.findUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash, SavingPlanDto.class);
                    if (replay.isPresent()) return replay.get();
                    SavingPlanDto dto = deleteInLockedTx(userId, planId, req.baseSeq(), locked);
                    mutationIdempotency.saveUserReplay(
                            userId, syncEpoch, req.mutationId(), payloadHash,
                            acceptedPlanReceipt(req.mutationId(), dto.id(), dto.lastSeq()), dto);
                    return dto;
                }
        );
    }

    private static SyncDtos.SyncPushReceiptItem acceptedPlanReceipt(UUID mutationId, UUID planId, String lastSeq) {
        return new SyncDtos.SyncPushReceiptItem(
                mutationId, "saving_plan", planId, "accepted", lastSeq, Map.of(), null, null, null, null, null);
    }

    public SavingPlanDto createInLockedTx(
            UUID userId,
            UUID id,
            String rawName,
            String rawIcon,
            long targetAmountCent,
            UUID accountId,
            String startDateRaw,
            String endDateRaw,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        String name = normalizeNonBlank(rawName, "name", 64);
        String icon = normalizeNonBlank(rawIcon == null ? "compass" : rawIcon, "icon", 64);
        validateTargetAmount(targetAmountCent);
        LocalDate startDate = parseDate(startDateRaw, "start_date");
        LocalDate endDate = endDateRaw == null || endDateRaw.isBlank() ? null : parseDate(endDateRaw, "end_date");
        if (endDate != null && endDate.isBefore(startDate)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "end_date cannot precede start_date");
        }
        ensureUniqueName(userId, name, null);
        validateBindableAccount(userId, accountId, locked);

        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        try {
            db.sql("""
                    INSERT INTO saving_plans (
                        id, user_id, name, icon, target_amount_cent, account_id,
                        start_date, end_date, status, created_at, updated_at, deleted_at, last_seq
                    ) VALUES (
                        :id, :uid, :name, :icon, :target, :aid,
                        :sdate, :edate, 'active', :now, :now, NULL, :seq
                    )
                    """)
                    .param("id", id)
                    .param("uid", userId)
                    .param("name", name)
                    .param("icon", icon)
                    .param("target", targetAmountCent)
                    .param("aid", accountId)
                    .param("sdate", Date.valueOf(startDate))
                    .param("edate", endDate == null ? null : Date.valueOf(endDate))
                    .param("now", Timestamp.from(now))
                    .param("seq", seq)
                    .update();
        } catch (DuplicateKeyException ex) {
            String msg = ex.getMostSpecificCause() == null ? "" : ex.getMostSpecificCause().getMessage();
            if (msg.contains("uq_saving_plans_active_name")) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SAVING_PLAN_NAME_CONFLICT,
                        "A saving plan with this name already exists");
            }
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT,
                    "Saving plan id already exists: " + id);
        }

        return findById(id).orElseThrow();
    }

    public SavingPlanDto updateInLockedTx(
            UUID userId,
            UUID planId,
            String baseSeq,
            String rawName,
            String rawIcon,
            long targetAmountCent,
            UUID accountId,
            String startDateRaw,
            String endDateRaw,
            String requestedStatus,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        SavingPlanDto existing = findById(planId)
                .filter(p -> p.userId().equals(userId))
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Saving plan not found"));
        if (existing.accountId() != null && !locked.wasAccountPlanned(existing.accountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing saving plan account");
        }
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Saving plan is deleted");
        }
        if (baseSeq != null && !existing.lastSeq().equals(baseSeq)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }
        if (requestedStatus != null && !"active".equals(requestedStatus) && !"archived".equals(requestedStatus)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Invalid saving plan status: " + requestedStatus);
        }
        String nextStatus = requestedStatus != null ? requestedStatus : existing.status();

        String name = normalizeNonBlank(rawName, "name", 64);
        String icon = normalizeNonBlank(rawIcon == null ? existing.icon() : rawIcon, "icon", 64);
        validateTargetAmount(targetAmountCent);
        LocalDate startDate = parseDate(startDateRaw, "start_date");
        LocalDate endDate = endDateRaw == null || endDateRaw.isBlank() ? null : parseDate(endDateRaw, "end_date");
        if (endDate != null && endDate.isBefore(startDate)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "end_date cannot precede start_date");
        }
        ensureUniqueName(userId, name, planId);
        if (accountId == null || !accountId.equals(existing.accountId())
                || !"archived".equals(nextStatus)) {
            validateBindableAccount(userId, accountId, locked);
        }

        // §10.2: reject if modifying date range or bound account makes existing deposits mismatched
        Boolean hasMismatchedDeposit = db.sql("""
                SELECT EXISTS (
                    SELECT 1 FROM transactions
                    WHERE deleted_at IS NULL
                      AND owner_user_id = :uid
                      AND saving_plan_id = :pid
                      AND (
                          biz_date < :sdate
                          OR (CAST(:edate AS DATE) IS NOT NULL AND biz_date > CAST(:edate AS DATE))
                          OR (CAST(:aid AS UUID) IS NOT NULL AND NOT (
                              (type = 'income' AND account_id = CAST(:aid AS UUID))
                              OR (type = 'transfer' AND to_account_id = CAST(:aid AS UUID))
                          ))
                      )
                )
                """)
                .param("uid", userId)
                .param("pid", planId)
                .param("sdate", Date.valueOf(startDate))
                .param("edate", endDate == null ? null : Date.valueOf(endDate))
                .param("aid", accountId)
                .query(Boolean.class).single();
        if (Boolean.TRUE.equals(hasMismatchedDeposit)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SAVING_PLAN_EXISTING_DEPOSIT_MISMATCH,
                    "Existing linked deposits fall outside the updated date range or target account");
        }

        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        try {
            db.sql("""
                    UPDATE saving_plans
                    SET name = :name, icon = :icon, target_amount_cent = :target, account_id = :aid,
                        start_date = :sdate, end_date = :edate, status = :status,
                        updated_at = :now, last_seq = :seq
                    WHERE id = :id
                    """)
                    .param("name", name)
                    .param("icon", icon)
                    .param("target", targetAmountCent)
                    .param("aid", accountId)
                    .param("sdate", Date.valueOf(startDate))
                    .param("edate", endDate == null ? null : Date.valueOf(endDate))
                    .param("status", nextStatus)
                    .param("now", Timestamp.from(now))
                    .param("seq", seq)
                    .param("id", planId)
                    .update();
        } catch (DuplicateKeyException ex) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SAVING_PLAN_NAME_CONFLICT,
                    "A saving plan with this name already exists");
        }

        return findById(planId).orElseThrow();
    }

    public SavingPlanDto archiveInLockedTx(
            UUID userId,
            UUID planId,
            String baseSeq,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        SavingPlanDto existing = findById(planId)
                .filter(p -> p.userId().equals(userId))
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Saving plan not found"));
        if (existing.accountId() != null && !locked.wasAccountPlanned(existing.accountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing saving plan account");
        }
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Saving plan is deleted");
        }
        if (baseSeq != null && !existing.lastSeq().equals(baseSeq)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }

        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        db.sql("UPDATE saving_plans SET status = 'archived', updated_at = :now, last_seq = :seq WHERE id = :id")
                .param("now", Timestamp.from(now)).param("seq", seq).param("id", planId).update();
        return findById(planId).orElseThrow();
    }

    public SavingPlanDto deleteInLockedTx(
            UUID userId,
            UUID planId,
            String baseSeq,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        SavingPlanDto existing = findById(planId)
                .filter(p -> p.userId().equals(userId))
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.RESOURCE_NOT_FOUND, "Saving plan not found"));
        if (existing.accountId() != null && !locked.wasAccountPlanned(existing.accountId())) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing lock for existing saving plan account");
        }
        if (existing.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Saving plan already deleted");
        }
        if (baseSeq != null && !existing.lastSeq().equals(baseSeq)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BASE_SEQ_CONFLICT, "base_seq mismatch");
        }
        Boolean referenced = db.sql("""
                SELECT EXISTS (
                    SELECT 1 FROM transactions
                    WHERE owner_user_id = :uid AND saving_plan_id = :pid AND deleted_at IS NULL
                )
                """).param("uid", userId).param("pid", planId).query(Boolean.class).single();
        if (Boolean.TRUE.equals(referenced)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ENTITY_REFERENCED_ARCHIVE_ONLY,
                    "Saving plan has active deposits and can only be archived");
        }

        Instant now = clock.instant();
        long seq = locked.incrementUserSeq(userId, now);
        db.sql("UPDATE saving_plans SET deleted_at = :now, updated_at = :now, last_seq = :seq WHERE id = :id")
                .param("now", Timestamp.from(now)).param("seq", seq).param("id", planId).update();
        return findById(planId).orElseThrow();
    }

    /**
     * Validates transaction -> saving_plan_id link per docs/design.md §5.4 & §10.1.
     */
    public void validateTransactionSavingPlanLink(
            UUID actorUserId,
            UUID savingPlanId,
            UUID previousSavingPlanId,
            String txType,
            UUID accountId,
            UUID toAccountId,
            LocalDate bizDate,
            boolean financialChanged
    ) {
        if (savingPlanId == null) return;
        if (!"income".equals(txType) && !"transfer".equals(txType)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                    "Only income or transfer transactions may reference a saving_plan_id");
        }
        SavingPlanDto plan = findById(savingPlanId)
                .orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                        "Saving plan not found"));
        if (!plan.userId().equals(actorUserId)) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Saving plan belongs to another user");
        }
        if (plan.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SAVING_PLAN_INACTIVE, "Saving plan is deleted");
        }
        boolean isNewOrChangedLink = !savingPlanId.equals(previousSavingPlanId);
        if ("archived".equals(plan.status()) && (isNewOrChangedLink || financialChanged)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SAVING_PLAN_INACTIVE,
                    "Archived saving plan cannot accept new deposits or amount changes");
        }
        LocalDate start = LocalDate.parse(plan.startDate());
        LocalDate end = plan.endDate() == null ? null : LocalDate.parse(plan.endDate());
        if (bizDate.isBefore(start) || (end != null && bizDate.isAfter(end))) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                    "Transaction biz_date is outside saving plan date range");
        }
        if (plan.accountId() == null && (isNewOrChangedLink || financialChanged)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                    "Bind an account before depositing into this plan");
        }
        if (plan.accountId() != null) {
            UUID destAccount = "transfer".equals(txType) ? toAccountId : accountId;
            if (!plan.accountId().equals(destAccount)) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                        "Transaction destination account does not match saving plan bound account");
            }
        }
    }

    public Optional<SavingPlanDto> findById(UUID id) {
        return db.sql("""
                SELECT id, user_id, name, icon, target_amount_cent, account_id,
                       start_date, end_date, status, created_at, updated_at, deleted_at, last_seq
                FROM saving_plans WHERE id = :id
                """).param("id", id).query((rs, row) -> mapDto(rs)).optional();
    }

    public static SavingPlanDto mapDto(java.sql.ResultSet rs) throws java.sql.SQLException {
        return new SavingPlanDto(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getString("name"),
                rs.getString("icon"),
                rs.getLong("target_amount_cent"),
                rs.getObject("account_id", UUID.class),
                rs.getObject("start_date", LocalDate.class).toString(),
                rs.getObject("end_date", LocalDate.class) == null ? null : rs.getObject("end_date", LocalDate.class).toString(),
                rs.getString("status"),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("created_at").toInstant()),
                TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("updated_at").toInstant()),
                rs.getTimestamp("deleted_at") == null ? null : TimeFormatters.toBizOffsetDateTime(rs.getTimestamp("deleted_at").toInstant()),
                Uint64Strings.format(rs.getLong("last_seq"))
        );
    }

    private void ensureUniqueName(UUID userId, String name, UUID excludeId) {
        Boolean exists = db.sql("""
                SELECT EXISTS (
                    SELECT 1 FROM saving_plans
                    WHERE user_id = :uid AND deleted_at IS NULL AND name = :name
                      AND (CAST(:excl AS UUID) IS NULL OR id <> CAST(:excl AS UUID))
                )
                """).param("uid", userId).param("name", name).param("excl", excludeId).query(Boolean.class).single();
        if (Boolean.TRUE.equals(exists)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SAVING_PLAN_NAME_CONFLICT,
                    "A saving plan with this name already exists");
        }
    }

    /**
     * §5.3: a saving plan may only bind an active, owned account.
     *
     * The account row MUST already be locked by the caller (§6.1 lock order), so a
     * concurrent archive cannot commit between this check and the plan write.
     * Reading the locked snapshot (instead of an unlocked query) closes that TOCTOU.
     */
    private void validateBindableAccount(
            UUID userId,
            UUID accountId,
            WriteTransactionLockOrderer.LockedResources locked
    ) {
        if (accountId == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "account_id is required");
        }
        if (!locked.wasAccountPlanned(accountId)) {
            throw new WriteTransactionLockOrderer.LockSetChangedException("Account was not in lock plan: " + accountId);
        }
        AccountRecord acc = locked.account(accountId);
        if (acc == null) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN, "Account not found");
        }
        if (!acc.userId().equals(userId)) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN, "Account belongs to another user");
        }
        if (acc.deletedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.TOMBSTONE_CONFLICT, "Account is deleted");
        }
        if (acc.archivedAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED, "Cannot bind saving plan to archived account");
        }
        if (com.cashew.account.AccountGroupSubTypeCatalog.GROUP_INVESTMENT.equals(acc.accountGroup())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                    "Investment accounts cannot be bound to a saving plan");
        }
    }

    private void validateMeta(UUID instanceId, String syncEpoch) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(instanceId)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH, "instance_id mismatch");
        }
        if (!Long.toString(meta.syncEpoch()).equals(syncEpoch)) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH, "sync_epoch mismatch");
        }
    }

    private static void validateTargetAmount(long targetAmountCent) {
        if (targetAmountCent < 1L || targetAmountCent > MAX_AMOUNT_CENT) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                    "target_amount_cent must be between 1 and " + MAX_AMOUNT_CENT);
        }
    }

    private static String normalizeNonBlank(String raw, String field, int maxLen) {
        if (raw == null || raw.trim().isEmpty()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " is required");
        }
        String trimmed = raw.trim();
        if (trimmed.length() > maxLen) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, field + " exceeds max length");
        }
        return trimmed;
    }

    private static long parseUint64(String raw, String field) {
        try {
            long value = Long.parseLong(raw.trim());
            if (value < 0) throw new NumberFormatException();
            return value;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid uint64 for " + field);
        }
    }

    private static LocalDate parseDate(String raw, String field) {
        try {
            return LocalDate.parse(raw.trim());
        } catch (DateTimeParseException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid date for " + field);
        }
    }
}
