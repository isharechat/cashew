package com.cashew.csv;

import com.cashew.account.AccountRecord;
import com.cashew.account.AccountAdjustmentAndSplitService;
import com.cashew.account.AccountReferenceInspector;
import com.cashew.account.AccountRepository;
import com.cashew.account.AccountService;
import com.cashew.auth.AuthenticatedUser;
import com.cashew.command.OnlineCommandIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.LedgerAccountService;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.cashew.savingplan.SavingPlanService;
import com.cashew.transaction.TransactionRepository;
import com.cashew.transaction.TransactionService;
import com.fasterxml.jackson.annotation.JsonProperty;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.sql.Date;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.*;

/**
 * Authoritative CSV Precheck, Atomic Batch Import & Masked Export (docs/design.md §13).
 *
 * Strictly aligns with docs/contracts/fixtures/csv/01..04 and openapi.yaml CSV schemas.
 */
@Service
public class CsvService {

    public static final int MAX_DATA_ROWS = 5000;
    public static final long MAX_AMOUNT_CENT = 99_999_999_999L;
    public static final List<String> EXPECTED_HEADER = List.of(
            "amount", "biz_date", "biz_time", "type", "account_name", "to_account_name",
            "linked_ledger_name", "linked_ledger_id", "category_path", "refund_original_key",
            "saving_plan_name", "note", "source", "import_source_id"
    );

    private final JdbcClient db;
    private final AccountRepository accountRepository;
    private final AccountReferenceInspector accountReferenceInspector;
    private final AccountAdjustmentAndSplitService accountBalanceService;
    private final TransactionRepository transactionRepository;
    private final LedgerAccountService ledgerAccountService;
    private final SavingPlanService savingPlanService;
    private final AppMetaRepository appMetaRepository;
    private final WriteTransactionLockOrderer locks;
    private final OnlineCommandIdempotencyService commands;
    private final ObjectMapper objectMapper;
    private final Clock clock;

    public CsvService(
            JdbcClient db,
            AccountRepository accountRepository,
            AccountReferenceInspector accountReferenceInspector,
            AccountAdjustmentAndSplitService accountBalanceService,
            TransactionRepository transactionRepository,
            LedgerAccountService ledgerAccountService,
            SavingPlanService savingPlanService,
            AppMetaRepository appMetaRepository,
            WriteTransactionLockOrderer locks,
            OnlineCommandIdempotencyService commands,
            ObjectMapper objectMapper,
            Clock clock
    ) {
        this.db = db;
        this.accountRepository = accountRepository;
        this.accountReferenceInspector = accountReferenceInspector;
        this.accountBalanceService = accountBalanceService;
        this.transactionRepository = transactionRepository;
        this.ledgerAccountService = ledgerAccountService;
        this.savingPlanService = savingPlanService;
        this.appMetaRepository = appMetaRepository;
        this.locks = locks;
        this.commands = commands;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    public record CsvLineError(
            @JsonProperty("line_number") int lineNumber,
            @JsonProperty("field") String field,
            @JsonProperty("error_code") ErrorCode errorCode,
            @JsonProperty("message") String message
    ) {}

    public record CsvOpeningDateWarning(
            @JsonProperty("account_id") UUID accountId,
            @JsonProperty("account_name") String accountName,
            @JsonProperty("current_opening_effective_date") String currentOpeningEffectiveDate,
            @JsonProperty("earliest_import_biz_date") String earliestImportBizDate,
            @JsonProperty("current_opening_balance_cent") long currentOpeningBalanceCent,
            @JsonProperty("affected_line_numbers") List<Integer> affectedLineNumbers,
            // §5.3: the client must show the balance BEFORE the shift and the
            // balance AFTER shifting the effective date while keeping the
            // opening balance, so the user can confirm whether the opening
            // balance must be adjusted as well.
            @JsonProperty("balance_before_shift_cent") String balanceBeforeShiftCent,
            @JsonProperty("balance_if_keep_opening_cent") String balanceIfKeepOpeningCent,
            @JsonProperty("suggested_opening_balance_cent") String suggestedOpeningBalanceCent,
            @JsonProperty("csv_rows_delta_cent") String csvRowsDeltaCent
    ) {}

    public record CsvPrecheckResponse(
            @JsonProperty("preview_id") String previewId,
            @JsonProperty("can_import") boolean canImport,
            @JsonProperty("total_data_rows") int totalDataRows,
            @JsonProperty("insert_count") int insertCount,
            @JsonProperty("skip_duplicate_count") int skipDuplicateCount,
            @JsonProperty("error_count") int errorCount,
            @JsonProperty("requires_unkeyed_confirmation") boolean requiresUnkeyedConfirmation,
            @JsonProperty("unkeyed_row_count") int unkeyedRowCount,
            @JsonProperty("opening_date_warnings") List<CsvOpeningDateWarning> openingDateWarnings,
            @JsonProperty("errors") List<CsvLineError> errors
    ) {}

    public record CsvImportResponse(
            @JsonProperty("command_id") UUID commandId,
            @JsonProperty("idempotent_replay") boolean idempotentReplay,
            @JsonProperty("inserted_count") int insertedCount,
            @JsonProperty("skipped_duplicate_count") int skippedDuplicateCount,
            @JsonProperty("assigned_seq_start") String assignedSeqStart,
            @JsonProperty("assigned_seq_end") String assignedSeqEnd,
            @JsonProperty("new_ledger_version") String newLedgerVersion,
            @JsonProperty("account_balance_versions") Map<String, String> accountBalanceVersions
    ) {}

    public record CsvOpeningDateAdjustment(
            @JsonProperty("account_id") UUID accountId,
            @JsonProperty("new_opening_effective_date") String newOpeningEffectiveDate,
            @JsonProperty("new_opening_balance_cent") long newOpeningBalanceCent
    ) {}

    // -------------------------------------------------------------------------
    // Export
    // -------------------------------------------------------------------------

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public String exportLedgerCsv(AuthenticatedUser actor, UUID ledgerId) {
        UUID userId = actor.user().id();
        transactionRepository.findActiveLedgerMembership(ledgerId, userId)
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Not a member of this ledger"));

        Map<UUID, String> accountNames = loadAllUserAccountNames(userId);
        Map<UUID, String> planNames = loadAllUserSavingPlanNames(userId);
        Map<UUID, String> categoryPaths = loadLedgerCategoryPaths(ledgerId);

        List<ExportTxRow> txns = db.sql("""
                SELECT id, type, amount_cent, account_id, to_account_id, ledger_id,
                       category_id, original_transaction_id, saving_plan_id,
                       note, source, import_source_id, biz_date, biz_time, created_by, author_detached
                FROM transactions
                WHERE scope = 'ledger' AND ledger_id = :lid AND deleted_at IS NULL
                ORDER BY biz_date ASC, biz_time ASC NULLS FIRST, created_at ASC, id ASC
                """).param("lid", ledgerId).query(CsvService::mapExportRow).list();

        Map<UUID, String> effectiveKeyById = new HashMap<>();
        for (ExportTxRow tx : txns) {
            effectiveKeyById.put(tx.id(), tx.effectiveKey());
        }
        // Batch-resolve original keys for refunds whose originals might be soft-deleted
        Set<UUID> missingOrigIds = new LinkedHashSet<>();
        for (ExportTxRow tx : txns) {
            if (tx.originalTransactionId() != null && !effectiveKeyById.containsKey(tx.originalTransactionId())) {
                missingOrigIds.add(tx.originalTransactionId());
            }
        }
        if (!missingOrigIds.isEmpty()) {
            db.sql("SELECT id, COALESCE(import_source_id, id::text) AS ek FROM transactions WHERE id IN (:ids)")
                    .param("ids", missingOrigIds)
                    .query((rs, rn) -> Map.entry(rs.getObject("id", UUID.class), rs.getString("ek")))
                    .list()
                    .forEach(e -> effectiveKeyById.put(e.getKey(), e.getValue()));
        }

        StringBuilder sb = new StringBuilder();
        sb.append(String.join(",", EXPECTED_HEADER)).append("\n");
        for (ExportTxRow tx : txns) {
            boolean isCreator = userId.equals(tx.createdBy()) && !tx.authorDetached();
            boolean ownsAccount = tx.accountId() != null && !tx.authorDetached() && accountNames.containsKey(tx.accountId());
            boolean ownsToAccount = tx.toAccountId() != null && !tx.authorDetached() && accountNames.containsKey(tx.toAccountId());
            String accountName = (isCreator || ownsAccount) && tx.accountId() != null
                    ? accountNames.getOrDefault(tx.accountId(), "") : "";
            String toAccountName = (isCreator || ownsToAccount) && tx.toAccountId() != null
                    ? accountNames.getOrDefault(tx.toAccountId(), "") : "";
            String planName = isCreator && tx.savingPlanId() != null ? planNames.getOrDefault(tx.savingPlanId(), "") : "";
            String catPath = tx.categoryId() == null ? "" : categoryPaths.getOrDefault(tx.categoryId(), "");
            String refundOrigKey = tx.originalTransactionId() == null ? "" : effectiveKeyById.getOrDefault(tx.originalTransactionId(), "");

            appendCsvRow(sb, List.of(
                    formatCents(tx.amountCent()),
                    tx.bizDate().toString(),
                    tx.bizTime() == null ? "" : tx.bizTime(),
                    typeToCn(tx.type()),
                    escapeFormula(accountName),
                    escapeFormula(toAccountName),
                    "",
                    "",
                    escapeFormula(catPath),
                    escapeFormula(refundOrigKey),
                    escapeFormula(planName),
                    escapeFormula(tx.note() == null ? "" : tx.note()),
                    tx.source(),
                    escapeFormula(tx.effectiveKey())
            ));
        }
        return sb.toString();
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public String exportPersonalTransfersCsv(AuthenticatedUser actor) {
        UUID userId = actor.user().id();
        Map<UUID, String> accountNames = loadAllUserAccountNames(userId);
        Map<UUID, String> planNames = loadAllUserSavingPlanNames(userId);
        Map<UUID, String> ledgerNames = loadUserLedgerNames(userId);

        List<ExportTxRow> txns = db.sql("""
                SELECT id, type, amount_cent, account_id, to_account_id, ledger_id,
                       category_id, original_transaction_id, saving_plan_id,
                       note, source, import_source_id, biz_date, biz_time, created_by, author_detached
                FROM transactions
                WHERE scope = 'user' AND owner_user_id = :uid AND type = 'transfer' AND deleted_at IS NULL
                ORDER BY biz_date ASC, biz_time ASC NULLS FIRST, created_at ASC, id ASC
                """).param("uid", userId).query(CsvService::mapExportRow).list();

        StringBuilder sb = new StringBuilder();
        sb.append(String.join(",", EXPECTED_HEADER)).append("\n");
        for (ExportTxRow tx : txns) {
            String fromAcc = tx.accountId() == null ? "" : accountNames.getOrDefault(tx.accountId(), "");
            String toAcc = tx.toAccountId() == null ? "" : accountNames.getOrDefault(tx.toAccountId(), "");
            String lidStr = tx.ledgerId() == null ? "" : tx.ledgerId().toString();
            String lName = tx.ledgerId() == null ? "" : ledgerNames.getOrDefault(tx.ledgerId(), "");
            String planName = tx.savingPlanId() == null ? "" : planNames.getOrDefault(tx.savingPlanId(), "");

            appendCsvRow(sb, List.of(
                    formatCents(tx.amountCent()),
                    tx.bizDate().toString(),
                    tx.bizTime() == null ? "" : tx.bizTime(),
                    typeToCn(tx.type()),
                    escapeFormula(fromAcc),
                    escapeFormula(toAcc),
                    escapeFormula(lName),
                    lidStr,
                    "",
                    "",
                    escapeFormula(planName),
                    escapeFormula(tx.note() == null ? "" : tx.note()),
                    tx.source(),
                    escapeFormula(tx.effectiveKey())
            ));
        }
        return sb.toString();
    }

    // -------------------------------------------------------------------------
    // Precheck & Atomic Import
    // -------------------------------------------------------------------------

    public CsvPrecheckResponse precheckLedger(AuthenticatedUser actor, UUID ledgerId, String csvContent) {
        UUID userId = actor.user().id();
        requireLedgerOwner(userId, ledgerId);
        return analyzeCsv(userId, ledgerId, csvContent, List.of(), false, null).response();
    }

    public CsvPrecheckResponse precheckPersonalTransfers(AuthenticatedUser actor, String csvContent) {
        return analyzeCsv(actor.user().id(), null, csvContent, List.of(), false, null).response();
    }

    public CsvImportResponse importLedger(
            AuthenticatedUser actor,
            UUID ledgerId,
            String csvContent,
            UUID commandId,
            UUID instanceId,
            String syncEpoch,
            String membershipEpoch,
            String expectedLedgerVersion,
            String contentEpoch,
            boolean confirmUnkeyed,
            String openingAdjustmentsJson, String previewId
    ) {
        UUID userId = actor.user().id();
        List<CsvOpeningDateAdjustment> openingAdjustments = parseOpeningAdjustments(openingAdjustmentsJson);
        String contentHash = sha256Hex(csvContent == null ? "" : csvContent);
        String cmdHash = commands.computePayloadHash(List.of(
                "csv-ledger-import", ledgerId, instanceId, syncEpoch, membershipEpoch,
                expectedLedgerVersion, contentEpoch, confirmUnkeyed, openingAdjustmentsJson == null ? "" : openingAdjustmentsJson, contentHash, previewId));

        return locks.execute(() -> {
            // Pre-read all user accounts to lock in canonical order
            List<UUID> accIds = db.sql("SELECT id FROM accounts WHERE user_id = :uid ORDER BY id ASC")
                    .param("uid", userId).query(UUID.class).list();
            return WriteTransactionLockOrderer.LockPlan.of(accIds, List.of(userId), List.of(ledgerId));
        }, locked -> {
            validateMeta(instanceId, syncEpoch);
            var replay = commands.findReplayOrThrowMismatch(userId, commandId, cmdHash, CsvImportResponse.class);
            if (replay.isPresent()) {
                var r = replay.get();
                return new CsvImportResponse(
                        r.commandId(), true, r.insertedCount(), r.skippedDuplicateCount(),
                        r.assignedSeqStart(), r.assignedSeqEnd(), r.newLedgerVersion(), r.accountBalanceVersions());
            }

            var member = requireLedgerOwner(userId, ledgerId);
            if (!Long.toString(member.membershipEpoch()).equals(membershipEpoch)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH, "membership_epoch mismatch");
            }
            if (!Long.toString(member.ledgerVersion()).equals(expectedLedgerVersion)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.LEDGER_VERSION_MISMATCH, "expected_ledger_version mismatch");
            }
            if (!Long.toString(member.contentEpoch()).equals(contentEpoch)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH, "content_epoch mismatch");
            }

            Instant now = clock.instant();
            AnalysisResult preCheck = analyzeCsv(userId, ledgerId, csvContent, List.of(), false, null);
            verifyLockSet(preCheck, locked);
            if (!previewId.equals(preCheck.response().previewId())) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.VALIDATION_FAILED,
                        "CSV preview changed; precheck again before confirming");
            }
            applyOpeningDateAdjustments(userId, openingAdjustments, preCheck.response(), locked, now);

            // Existing transactions cannot change between precheck and commit under the write locks;
            // only account opening metadata was adjusted, which is not part of ExistingTxFingerprint.
            AnalysisResult analysis = analyzeCsv(
                    userId, ledgerId, csvContent, openingAdjustments, true, preCheck.existingByEffectiveKey());
            enforcePrecheckCommitGates(analysis.response(), confirmUnkeyed);

            return commitAnalyzedRows(
                    userId, ledgerId, commandId, cmdHash, member.ledgerVersion(), analysis, locked, now);
        });
    }

    public CsvImportResponse importPersonalTransfers(
            AuthenticatedUser actor,
            String csvContent,
            UUID commandId,
            UUID instanceId,
            String syncEpoch,
            boolean confirmUnkeyed,
            String openingAdjustmentsJson, String previewId
    ) {
        UUID userId = actor.user().id();
        List<CsvOpeningDateAdjustment> openingAdjustments = parseOpeningAdjustments(openingAdjustmentsJson);
        String contentHash = sha256Hex(csvContent == null ? "" : csvContent);
        String cmdHash = commands.computePayloadHash(List.of(
                "csv-personal-import", instanceId, syncEpoch, confirmUnkeyed,
                openingAdjustmentsJson == null ? "" : openingAdjustmentsJson, contentHash, previewId));

        return locks.execute(() -> {
            List<UUID> accIds = db.sql("SELECT id FROM accounts WHERE user_id = :uid ORDER BY id ASC")
                    .param("uid", userId).query(UUID.class).list();
            return WriteTransactionLockOrderer.LockPlan.of(accIds, List.of(userId), loadUserLedgerNames(userId).keySet());
        }, locked -> {
            validateMeta(instanceId, syncEpoch);
            var replay = commands.findReplayOrThrowMismatch(userId, commandId, cmdHash, CsvImportResponse.class);
            if (replay.isPresent()) {
                var r = replay.get();
                return new CsvImportResponse(
                        r.commandId(), true, r.insertedCount(), r.skippedDuplicateCount(),
                        r.assignedSeqStart(), r.assignedSeqEnd(), r.newLedgerVersion(), r.accountBalanceVersions());
            }

            Instant now = clock.instant();
            AnalysisResult preCheck = analyzeCsv(userId, null, csvContent, List.of(), false, null);
            verifyLockSet(preCheck, locked);
            if (!previewId.equals(preCheck.response().previewId())) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.VALIDATION_FAILED,
                        "CSV preview changed; precheck again before confirming");
            }
            applyOpeningDateAdjustments(userId, openingAdjustments, preCheck.response(), locked, now);

            // Existing transactions cannot change between precheck and commit under the write locks;
            // only account opening metadata was adjusted, which is not part of ExistingTxFingerprint.
            AnalysisResult analysis = analyzeCsv(
                    userId, null, csvContent, openingAdjustments, true, preCheck.existingByEffectiveKey());
            enforcePrecheckCommitGates(analysis.response(), confirmUnkeyed);

            return commitAnalyzedRows(
                    userId, null, commandId, cmdHash, null, analysis, locked, now);
        });
    }

    private void verifyLockSet(AnalysisResult analysis, WriteTransactionLockOrderer.LockedResources locked) {
        for (var row : analysis.rowsToInsert()) {
            if (!locked.hasLockedAccount(row.accountId())
                    || (row.toAccountId() != null && !locked.hasLockedAccount(row.toAccountId()))
                    || (row.linkedLedgerId() != null && !locked.hasLockedLedger(row.linkedLedgerId()))) {
                throw new WriteTransactionLockOrderer.LockSetChangedException("CSV references changed during lock acquisition");
            }
        }
    }

    private CsvImportResponse commitAnalyzedRows(
            UUID userId,
            UUID ledgerId,
            UUID commandId,
            String cmdHash,
            Long currentLedgerVersion,
            AnalysisResult analysis,
            WriteTransactionLockOrderer.LockedResources locked,
            Instant now
    ) {
        List<PreparedRow> toInsert = analysis.rowsToInsert();
        int insertedCount = toInsert.size();
        int skippedCount = analysis.response().skipDuplicateCount();

        // Reserve contiguous seq block (§6.1 & §13)
        Long seqStart = null;
        Long seqEnd = null;
        long nextSeq = 0;
        if (insertedCount > 0) {
            if (ledgerId != null) {
                seqStart = locked.reserveLedgerSeqBlock(ledgerId, insertedCount, now);
            } else {
                seqStart = locked.reserveUserSeqBlock(userId, insertedCount, now);
            }
            seqEnd = seqStart + insertedCount - 1;
            nextSeq = seqStart;
        }

        // Topological order: non-refunds first, then refunds so original_transaction_id resolves cleanly
        List<PreparedRow> ordered = new ArrayList<>(toInsert);
        ordered.sort(Comparator.comparing((PreparedRow r) -> "refund".equals(r.type())).thenComparingInt(PreparedRow::lineNumber));

        Map<String, UUID> insertedIdByEffectiveKey = new HashMap<>();
        Set<UUID> touchedAccountIds = new LinkedHashSet<>();

        for (PreparedRow row : ordered) {
            UUID newId = UUID.randomUUID();
            UUID resolvedOrigId = row.resolvedOriginalTxId();
            if ("refund".equals(row.type()) && resolvedOrigId == null && row.refundOriginalKey() != null) {
                resolvedOrigId = insertedIdByEffectiveKey.get(row.refundOriginalKey());
                if (resolvedOrigId == null) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.REFUND_ORIGINAL_INVALID,
                            "Line " + row.lineNumber() + ": refund original transaction not found");
                }
            }

            long assignedSeq = nextSeq++;
            db.sql("""
                    INSERT INTO transactions (
                        id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                        account_id, to_account_id, category_id, original_transaction_id,
                        saving_plan_id, note, source, import_source_id, biz_date, biz_time,
                        created_by, created_at, updated_at, deleted_at, last_seq
                    ) VALUES (
                        :id, :scope, :uid, :lid, FALSE, :type, :amt,
                        :acc, :toAcc, :cat, :orig,
                        :splan, :note, 'csv', :imp, :bdate, :btime,
                        :uid, :now, :now, NULL, :seq
                    )
                    """)
                    .param("id", newId)
                    .param("scope", ledgerId != null ? "ledger" : "user")
                    .param("uid", userId)
                    .param("lid", ledgerId != null ? ledgerId : row.linkedLedgerId())
                    .param("type", row.type())
                    .param("amt", row.amountCent())
                    .param("acc", row.accountId())
                    .param("toAcc", row.toAccountId())
                    .param("cat", row.categoryId())
                    .param("orig", resolvedOrigId)
                    .param("splan", row.savingPlanId())
                    .param("note", row.note())
                    .param("imp", row.effectiveKey())
                    .param("bdate", Date.valueOf(row.bizDate()))
                    .param("btime", row.bizTime())
                    .param("now", Timestamp.from(now))
                    .param("seq", assignedSeq)
                    .update();

            insertedIdByEffectiveKey.put(row.effectiveKey(), newId);
            if (row.accountId() != null) touchedAccountIds.add(row.accountId());
            if (row.toAccountId() != null) touchedAccountIds.add(row.toAccountId());
        }

        // Increment account_balance_version once per affected account
        Map<String, String> abvMap = new LinkedHashMap<>();
        for (UUID accId : touchedAccountIds) {
            long newVer = locked.incrementAccountBalanceVersion(accId, now);
            abvMap.put(accId.toString(), Uint64Strings.format(newVer));
        }

        String newLedgerVerStr = null;
        if (ledgerId != null && currentLedgerVersion != null) {
            long newLedgerVer = currentLedgerVersion + (insertedCount > 0 ? 1L : 0L);
            if (insertedCount > 0) {
                db.sql("UPDATE ledgers SET ledger_version = :ver, updated_at = :now WHERE id = :lid")
                        .param("ver", newLedgerVer).param("now", Timestamp.from(now)).param("lid", ledgerId).update();
            }
            newLedgerVerStr = Uint64Strings.format(newLedgerVer);
        }

        var resp = new CsvImportResponse(
                commandId,
                false,
                insertedCount,
                skippedCount,
                seqStart == null ? null : Uint64Strings.format(seqStart),
                seqEnd == null ? null : Uint64Strings.format(seqEnd),
                newLedgerVerStr,
                abvMap
        );
        commands.save(userId, commandId, cmdHash, resp, now);
        return resp;
    }

    // -------------------------------------------------------------------------
    // Core CSV Parser & Precheck Analyzer
    // -------------------------------------------------------------------------

    /**
     * Signed effect of the CSV rows that would fall inside the account's
     * validity window once the opening effective date is moved to
     * [proposedDate], counted up to [asOfDate].
     *
     * Use only resolved, deduplicated rows. Transfers affect both sides.
     */
    private long sumCsvRowsDeltaForAccount(
            AccountRecord acc,
            List<PreparedRow> rows,
            LocalDate proposedDate,
            LocalDate asOfDate
    ) {
        long delta = 0L;
        for (PreparedRow r : rows) {
            if (r.bizDate().isBefore(proposedDate) || r.bizDate().isAfter(asOfDate)) {
                continue;
            }
            boolean isSource = acc.id().equals(r.accountId());
            boolean isDestination = acc.id().equals(r.toAccountId());
            if (!isSource && !isDestination) {
                continue;
            }
            long signed;
            switch (r.type()) {
                case "expense" -> signed = isSource ? -r.amountCent() : 0L;
                case "income", "refund" -> signed = isSource ? r.amountCent() : 0L;
                case "transfer" -> signed = isSource ? -r.amountCent() : r.amountCent();
                default -> signed = 0L;
            }
            delta += signed;
        }
        return delta;
    }

    private record PreparedRow(
            int lineNumber,
            String type,
            long amountCent,
            LocalDate bizDate,
            String bizTime,
            UUID accountId,
            UUID toAccountId,
            UUID linkedLedgerId,
            UUID categoryId,
            String refundOriginalKey,
            UUID resolvedOriginalTxId,
            UUID savingPlanId,
            String note,
            String effectiveKey,
            String canonicalFieldSignature
    ) {}

    private record AnalysisResult(
            CsvPrecheckResponse response,
            List<PreparedRow> rowsToInsert,
            Map<String, ExistingTxFingerprint> existingByEffectiveKey
    ) {}

    private record ExistingTxFingerprint(
            UUID id, String type, long amountCent, LocalDate bizDate, String bizTime,
            String accountName, String toAccountName, String linkedLedgerName, UUID linkedLedgerId,
            String categoryPath, String refundOriginalKey, String savingPlanName, String note,
            boolean deleted, long refundedSoFarCent, long activeRefundCount
    ) {}

    private record ParsedCsvLine(int lineNumber, List<String> fields) {}

    private static final class RowLimitExceededException extends RuntimeException {
        private final int lineNumber;
        RowLimitExceededException(int lineNumber) {
            super("CSV exceeds maximum " + MAX_DATA_ROWS + " data rows");
            this.lineNumber = lineNumber;
        }
    }

    private AnalysisResult analyzeCsv(
            UUID userId,
            UUID targetLedgerId,
            String rawCsv,
            List<CsvOpeningDateAdjustment> adjustments,
            boolean strictCommitMode,
            Map<String, ExistingTxFingerprint> preloadedExisting
    ) {
        boolean isLedgerMode = targetLedgerId != null;
        List<CsvLineError> errors = new ArrayList<>();
        List<ParsedCsvLine> parsedRows;
        try {
            parsedRows = parseRfc4180WithLines(rawCsv == null ? "" : rawCsv, MAX_DATA_ROWS);
        } catch (RowLimitExceededException ex) {
            errors.add(new CsvLineError(ex.lineNumber, null, ErrorCode.CSV_ROW_LIMIT_EXCEEDED, ex.getMessage()));
            return new AnalysisResult(new CsvPrecheckResponse(null, false, MAX_DATA_ROWS, 0, 0, 1, false, 0, List.of(), errors), List.of(), Map.of());
        } catch (IllegalArgumentException ex) {
            errors.add(new CsvLineError(1, null, ErrorCode.CSV_SYNTAX_ERROR, ex.getMessage()));
            return new AnalysisResult(new CsvPrecheckResponse(null, false, 0, 0, 0, 1, false, 0, List.of(), errors), List.of(), Map.of());
        }

        if (parsedRows.isEmpty()) {
            errors.add(new CsvLineError(1, null, ErrorCode.CSV_HEADER_INVALID, "CSV is empty"));
            return new AnalysisResult(new CsvPrecheckResponse(null, false, 0, 0, 0, 1, false, 0, List.of(), errors), List.of(), Map.of());
        }

        List<String> header = parsedRows.getFirst().fields().stream().map(String::trim).toList();
        if (!EXPECTED_HEADER.equals(header)) {
            errors.add(new CsvLineError(parsedRows.getFirst().lineNumber(), null, ErrorCode.CSV_HEADER_INVALID,
                    "CSV header does not match Cashew v1 format"));
            return new AnalysisResult(new CsvPrecheckResponse(null, false, 0, 0, 0, 1, false, 0, List.of(), errors), List.of(), Map.of());
        }

        int totalDataRows = parsedRows.size() - 1;
        if (totalDataRows > MAX_DATA_ROWS) {
            errors.add(new CsvLineError(MAX_DATA_ROWS + 2, null, ErrorCode.CSV_ROW_LIMIT_EXCEEDED,
                    "CSV exceeds maximum 5000 data rows"));
            return new AnalysisResult(new CsvPrecheckResponse(null, false, MAX_DATA_ROWS, 0, 0, 1, false, 0, List.of(), errors), List.of(), Map.of());
        }

        Set<UUID> targetLedgerBoundAccounts = isLedgerMode
                ? ledgerAccountService.findBoundAccountIds(targetLedgerId)
                : Set.of();
        Map<UUID, Set<UUID>> boundAccountsByLinkedLedger = new HashMap<>();

        // Load user accounts, saving plans, ledgers, categories, and existing scoped transactions (active + tombstones!)
        Map<String, AccountRecord> activeAccountByName = new HashMap<>();
        Map<UUID, AccountRecord> accountById = new HashMap<>();
        for (AccountRecord a : accountRepository.findAllByUserId(userId)) {
            accountById.put(a.id(), a);
            if (a.deletedAt() == null) activeAccountByName.put(a.name(), a);
        }
        Map<UUID, LocalDate> adjustedOpeningDates = new HashMap<>();
        for (CsvOpeningDateAdjustment adj : adjustments) {
            if (adj.newOpeningBalanceCent() != 0L && adj.newOpeningEffectiveDate() != null) {
                try {
                    adjustedOpeningDates.put(adj.accountId(), LocalDate.parse(adj.newOpeningEffectiveDate()));
                } catch (DateTimeParseException ex) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "Invalid new_opening_effective_date: " + adj.newOpeningEffectiveDate());
                }
            }
        }

        Map<String, SavingPlanService.SavingPlanDto> planByName = new HashMap<>();
        Map<UUID, String> planNameById = new HashMap<>();
        for (SavingPlanService.SavingPlanDto p : db.sql("""
                SELECT id, user_id, name, icon, target_amount_cent, account_id,
                       start_date, end_date, status, created_at, updated_at, deleted_at, last_seq
                FROM saving_plans WHERE user_id = :uid
                """).param("uid", userId).query((rs, r) -> SavingPlanService.mapDto(rs)).list()) {
            planNameById.put(p.id(), p.name());
            if (p.deletedAt() == null) planByName.put(p.name(), p);
        }

        Map<UUID, String> userLedgerNameById = loadUserLedgerNames(userId);
        Map<String, List<UUID>> userLedgerIdsByName = new HashMap<>();
        for (var e : userLedgerNameById.entrySet()) {
            userLedgerIdsByName.computeIfAbsent(e.getValue(), k -> new ArrayList<>()).add(e.getKey());
        }

        Map<CategoryKey, CategoryInfo> categoryByPath = isLedgerMode ? loadLedgerCategoriesByPath(targetLedgerId) : Map.of();
        Map<UUID, String> categoryPathById = isLedgerMode ? loadLedgerCategoryPaths(targetLedgerId) : Map.of();

        // Pass 1: parse all data rows and build file-level key map
        List<RawParsedRow> rawRows = new ArrayList<>(totalDataRows);
        Map<String, RawParsedRow> fileRowByKey = new HashMap<>();
        int unkeyedCount = 0;

        for (int i = 1; i < parsedRows.size(); i++) {
            ParsedCsvLine parsedLine = parsedRows.get(i);
            int lineNo = parsedLine.lineNumber();
            List<String> cols = parsedLine.fields();
            if (cols.size() != EXPECTED_HEADER.size()) {
                errors.add(new CsvLineError(lineNo, null, ErrorCode.CSV_SYNTAX_ERROR,
                        "Expected " + EXPECTED_HEADER.size() + " columns, got " + cols.size()));
                continue;
            }
            String amountStr = cols.get(0).trim();
            String bizDateStr = cols.get(1).trim();
            String bizTimeStr = cols.get(2).trim();
            String typeCn = cols.get(3).trim();
            String accName = unescapeFormula(cols.get(4)).trim();
            String toAccName = unescapeFormula(cols.get(5)).trim();
            String linkedLedgerName = unescapeFormula(cols.get(6)).trim();
            String linkedLedgerIdStr = cols.get(7).trim();
            String categoryPath = unescapeFormula(cols.get(8)).trim();
            String refundOrigKey = unescapeFormula(cols.get(9)).trim();
            String savingPlanName = unescapeFormula(cols.get(10)).trim();
            String note = unescapeFormula(cols.get(11));
            String importSourceId = unescapeFormula(cols.get(13)).trim();
            if (note.codePointCount(0, note.length()) > 500 || importSourceId.codePointCount(0, importSourceId.length()) > 128) {
                String field = note.codePointCount(0, note.length()) > 500 ? "note" : "import_source_id";
                errors.add(new CsvLineError(lineNo, field, ErrorCode.VALIDATION_FAILED, field + " exceeds storage limit"));
                continue;
            }

            String txType = cnToType(typeCn);
            if (txType == null) {
                errors.add(new CsvLineError(lineNo, "type", ErrorCode.VALIDATION_FAILED, "Unsupported type: " + typeCn));
                continue;
            }
            if (isLedgerMode && "transfer".equals(txType)) {
                errors.add(new CsvLineError(lineNo, "type", ErrorCode.VALIDATION_FAILED, "Transfers must be imported via personal transfer CSV"));
                continue;
            }
            if (!isLedgerMode && !"transfer".equals(txType)) {
                errors.add(new CsvLineError(lineNo, "type", ErrorCode.VALIDATION_FAILED, "Personal transfer CSV only accepts 转账 rows"));
                continue;
            }

            // Reject non-applicable populated columns so malformed CSV rows are caught cleanly
            if (isLedgerMode) {
                if (!toAccName.isEmpty()) {
                    errors.add(new CsvLineError(lineNo, "to_account_name", ErrorCode.VALIDATION_FAILED,
                            "to_account_name must be empty for ledger CSV rows"));
                    continue;
                }
                if (!linkedLedgerName.isEmpty() || !linkedLedgerIdStr.isEmpty()) {
                    errors.add(new CsvLineError(lineNo, "linked_ledger_name", ErrorCode.VALIDATION_FAILED,
                            "linked_ledger columns must be empty for ledger CSV rows"));
                    continue;
                }
                if ("expense".equals(txType)) {
                    if (!refundOrigKey.isEmpty()) {
                        errors.add(new CsvLineError(lineNo, "refund_original_key", ErrorCode.VALIDATION_FAILED,
                                "refund_original_key must be empty for expense rows"));
                        continue;
                    }
                    if (!savingPlanName.isEmpty()) {
                        errors.add(new CsvLineError(lineNo, "saving_plan_name", ErrorCode.SAVING_PLAN_BINDING_MISMATCH,
                                "saving_plan_name is not allowed for expense rows"));
                        continue;
                    }
                } else if ("income".equals(txType) && !refundOrigKey.isEmpty()) {
                    errors.add(new CsvLineError(lineNo, "refund_original_key", ErrorCode.VALIDATION_FAILED,
                            "refund_original_key must be empty for income rows"));
                    continue;
                } else if ("refund".equals(txType)) {
                    if (!categoryPath.isEmpty()) {
                        errors.add(new CsvLineError(lineNo, "category_path", ErrorCode.VALIDATION_FAILED,
                                "category_path must be empty for refund rows"));
                        continue;
                    }
                    if (!savingPlanName.isEmpty()) {
                        errors.add(new CsvLineError(lineNo, "saving_plan_name", ErrorCode.VALIDATION_FAILED,
                                "saving_plan_name must be empty for refund rows"));
                        continue;
                    }
                }
            } else {
                if (!categoryPath.isEmpty()) {
                    errors.add(new CsvLineError(lineNo, "category_path", ErrorCode.VALIDATION_FAILED,
                            "category_path must be empty for personal transfer rows"));
                    continue;
                }
                if (!refundOrigKey.isEmpty()) {
                    errors.add(new CsvLineError(lineNo, "refund_original_key", ErrorCode.VALIDATION_FAILED,
                            "refund_original_key must be empty for personal transfer rows"));
                    continue;
                }
            }

            Long amountCent = parseYuanToCents(amountStr);
            if (amountCent == null || amountCent < 1L || amountCent > MAX_AMOUNT_CENT) {
                errors.add(new CsvLineError(lineNo, "amount", ErrorCode.AMOUNT_OUT_OF_RANGE, "Invalid amount: " + amountStr));
                continue;
            }
            LocalDate bizDate;
            try {
                bizDate = LocalDate.parse(bizDateStr);
            } catch (DateTimeParseException ex) {
                errors.add(new CsvLineError(lineNo, "biz_date", ErrorCode.VALIDATION_FAILED, "Invalid biz_date: " + bizDateStr));
                continue;
            }
            String normalizedTime = bizTimeStr.isEmpty() ? null : bizTimeStr;
            if (normalizedTime != null && !normalizedTime.matches("^([01][0-9]|2[0-3]):[0-5][0-9]$")) {
                errors.add(new CsvLineError(lineNo, "biz_time", ErrorCode.VALIDATION_FAILED, "Invalid biz_time: " + bizTimeStr));
                continue;
            }

            // Detect shared masked export (missing account_name on expense/income/refund)
            if (accName.isEmpty()) {
                errors.add(new CsvLineError(lineNo, "account_name", ErrorCode.CSV_SHARED_MASKED_EXPORT_NOT_IMPORTABLE,
                        "account_name is empty (masked shared ledger export cannot be blindly re-imported)"));
                continue;
            }

            // Canonicalise the optional ledger before fingerprinting or comparing duplicate keys.
            if (!isLedgerMode && (!linkedLedgerIdStr.isEmpty() || !linkedLedgerName.isEmpty())) {
                UUID linkedId;
                if (linkedLedgerIdStr.isEmpty()) {
                    var matches = userLedgerIdsByName.getOrDefault(linkedLedgerName, List.of());
                    if (matches.size() != 1) {
                        errors.add(new CsvLineError(lineNo, "linked_ledger_name", matches.isEmpty()
                                ? ErrorCode.CSV_MISSING_REFERENCE : ErrorCode.CSV_AMBIGUOUS_LEDGER_NAME,
                                "Expected one accessible ledger; provide linked_ledger_id"));
                        continue;
                    }
                    linkedId = matches.getFirst();
                } else {
                    try {
                        linkedId = UUID.fromString(linkedLedgerIdStr);
                    } catch (IllegalArgumentException invalid) {
                        errors.add(new CsvLineError(lineNo, "linked_ledger_id", ErrorCode.VALIDATION_FAILED, "Invalid ledger id"));
                        continue;
                    }
                }
                if (!userLedgerNameById.containsKey(linkedId)) {
                    errors.add(new CsvLineError(lineNo, "linked_ledger_id", ErrorCode.CSV_MISSING_REFERENCE, "Ledger unavailable"));
                    continue;
                }
                linkedLedgerIdStr = linkedId.toString();
                linkedLedgerName = userLedgerNameById.get(linkedId);
            }
            String canonicalSig = canonicalSignature(
                    txType, amountCent, bizDate, normalizedTime, accName, toAccName,
                    linkedLedgerName, linkedLedgerIdStr, categoryPath, refundOrigKey, savingPlanName,
                    note.isEmpty() ? null : note);

            String effectiveKey;
            boolean unkeyed = importSourceId.isEmpty();
            if (unkeyed) {
                unkeyedCount++;
                effectiveKey = "fp-" + sha256Hex(canonicalSig).substring(0, 32);
            } else {
                effectiveKey = importSourceId;
            }

            RawParsedRow parsed = new RawParsedRow(
                    lineNo, txType, amountCent, bizDate, normalizedTime, accName, toAccName,
                    linkedLedgerName, linkedLedgerIdStr, categoryPath, refundOrigKey, savingPlanName,
                    note.isEmpty() ? null : note, effectiveKey, canonicalSig);
            rawRows.add(parsed);
        }

        // Load only existing transactions relevant to this CSV (candidate keys + refund original keys).
        // This still includes soft-deleted rows for effective_key dedup, and active refunds for
        // candidate originals for refund totals/counts. Unrelated scope history is never loaded.
        Map<String, ExistingTxFingerprint> existingByEffectiveKey = preloadedExisting != null
                ? preloadedExisting
                : loadExistingScopeFingerprints(
                        userId, targetLedgerId, collectCandidateKeys(rawRows),
                        accountById, planNameById, userLedgerNameById, categoryPathById);

        // Pass 2: Dedup & validate references (building file key index for out-of-order refunds)
        int skipDuplicateCount = 0;
        List<PreparedRow> toInsert = new ArrayList<>();
        Map<String, RawParsedRow> pendingOriginalsByKey = new HashMap<>();
        for (RawParsedRow r : rawRows) {
            // Only rows that will actually be inserted (not already existing/soft-deleted in DB) can act as file originals!
            if ("expense".equals(r.type()) && !existingByEffectiveKey.containsKey(r.effectiveKey())) {
                pendingOriginalsByKey.putIfAbsent(r.effectiveKey(), r);
            }
        }

        // Track opening date warnings per account & refund counts per original
        Map<UUID, LocalDate> earliestByAccount = new HashMap<>();
        Map<UUID, List<Integer>> linesByAccount = new HashMap<>();
        Map<String, Long> refundTotalsByOrigKey = new HashMap<>();
        Map<String, Long> refundCountsByOrigKey = new HashMap<>();

        for (RawParsedRow r : rawRows) {
            // Check intra-file duplicate key
            RawParsedRow prevInFile = fileRowByKey.putIfAbsent(r.effectiveKey(), r);
            if (prevInFile != null) {
                if (prevInFile.canonicalSignature().equals(r.canonicalSignature())) {
                    skipDuplicateCount++;
                    continue;
                } else {
                    errors.add(new CsvLineError(r.lineNumber(), "import_source_id", ErrorCode.CSV_DUPLICATE_KEY_FIELD_MISMATCH,
                            "Duplicate import_source_id in file with conflicting fields"));
                    continue;
                }
            }

            // Check DB duplicate key (covering BOTH active AND soft-deleted rows!)
            ExistingTxFingerprint existing = existingByEffectiveKey.get(r.effectiveKey());
            if (existing != null) {
                String existingSig = canonicalSignature(
                        existing.type(), existing.amountCent(), existing.bizDate(), existing.bizTime(),
                        existing.accountName(), existing.toAccountName(), existing.linkedLedgerName(),
                        existing.linkedLedgerId() == null ? "" : existing.linkedLedgerId().toString(),
                        existing.categoryPath(), existing.refundOriginalKey(), existing.savingPlanName(), existing.note());
                if (existingSig.equals(r.canonicalSignature())) {
                    skipDuplicateCount++;
                    continue;
                } else {
                    errors.add(new CsvLineError(r.lineNumber(), "import_source_id", ErrorCode.CSV_DUPLICATE_KEY_FIELD_MISMATCH,
                            "Existing transaction with same effective_key has different fields"));
                    continue;
                }
            }

            // Resolve account
            AccountRecord acc = activeAccountByName.get(r.accName());
            if (acc == null) {
                errors.add(new CsvLineError(r.lineNumber(), "account_name", ErrorCode.CSV_MISSING_REFERENCE,
                        "Account not found: " + r.accName()));
                continue;
            }
            if (acc.archivedAt() != null) {
                errors.add(new CsvLineError(r.lineNumber(), "account_name", ErrorCode.ACCOUNT_ARCHIVED,
                        "Account is archived: " + r.accName()));
                continue;
            }
            if (isLedgerMode && !targetLedgerBoundAccounts.isEmpty() && !targetLedgerBoundAccounts.contains(acc.id())) {
                errors.add(new CsvLineError(r.lineNumber(), "account_name", ErrorCode.ACCOUNT_NOT_BOUND_TO_LEDGER,
                        "Account is not bound to target ledger: " + r.accName()));
                continue;
            }

            // Check opening_effective_date
            LocalDate effDate = adjustedOpeningDates.getOrDefault(acc.id(), acc.openingEffectiveDate());
            if (effDate != null && r.bizDate().isBefore(effDate)) {
                earliestByAccount.merge(acc.id(), r.bizDate(), (a, b) -> a.isBefore(b) ? a : b);
                linesByAccount.computeIfAbsent(acc.id(), k -> new ArrayList<>()).add(r.lineNumber());
                if (strictCommitMode) {
                    errors.add(new CsvLineError(r.lineNumber(), "biz_date", ErrorCode.CSV_OPENING_EFFECTIVE_DATE_CONFLICT,
                            "biz_date precedes account opening_effective_date"));
                    continue;
                }
            }

            // Resolve optional linked ledger for personal transfers (disambiguating duplicate names via linked_ledger_id!)
            UUID linkedLedgerId = isLedgerMode || r.linkedLedgerIdStr().isEmpty()
                    ? null : UUID.fromString(r.linkedLedgerIdStr());

            // Resolve to_account for transfer
            UUID toAccId = null;
            if ("transfer".equals(r.type())) {
                AccountRecord toAcc = activeAccountByName.get(r.toAccName());
                if (toAcc == null) {
                    errors.add(new CsvLineError(r.lineNumber(), "to_account_name", ErrorCode.CSV_MISSING_REFERENCE,
                            "Destination account not found: " + r.toAccName()));
                    continue;
                }
                if (toAcc.archivedAt() != null) {
                    errors.add(new CsvLineError(r.lineNumber(), "to_account_name", ErrorCode.ACCOUNT_ARCHIVED,
                            "Destination account is archived: " + r.toAccName()));
                    continue;
                }
                if (acc.id().equals(toAcc.id())) {
                    errors.add(new CsvLineError(r.lineNumber(), "to_account_name", ErrorCode.SAME_ACCOUNT_TRANSFER_FORBIDDEN,
                            "Source and destination accounts cannot be identical"));
                    continue;
                }
                if (linkedLedgerId != null) {
                    Set<UUID> linkedBound = boundAccountsByLinkedLedger.computeIfAbsent(
                            linkedLedgerId, ledgerAccountService::findBoundAccountIds);
                    if (!linkedBound.isEmpty() && (!linkedBound.contains(acc.id()) || !linkedBound.contains(toAcc.id()))) {
                        errors.add(new CsvLineError(r.lineNumber(), "linked_ledger_id", ErrorCode.ACCOUNT_NOT_BOUND_TO_LEDGER,
                                "Transfer accounts are not bound to linked ledger"));
                        continue;
                    }
                }
                LocalDate toEff = adjustedOpeningDates.getOrDefault(toAcc.id(), toAcc.openingEffectiveDate());
                if (toEff != null && r.bizDate().isBefore(toEff)) {
                    earliestByAccount.merge(toAcc.id(), r.bizDate(), (a, b) -> a.isBefore(b) ? a : b);
                    linesByAccount.computeIfAbsent(toAcc.id(), k -> new ArrayList<>()).add(r.lineNumber());
                    if (strictCommitMode) {
                        errors.add(new CsvLineError(r.lineNumber(), "biz_date", ErrorCode.CSV_OPENING_EFFECTIVE_DATE_CONFLICT,
                                "biz_date precedes destination account opening_effective_date"));
                        continue;
                    }
                }
                toAccId = toAcc.id();
            }

            UUID catId = null;
            if ("expense".equals(r.type()) || "income".equals(r.type())) {
                if (r.categoryPath().isEmpty()) {
                    errors.add(new CsvLineError(r.lineNumber(), "category_path", ErrorCode.CSV_CATEGORY_PATH_INVALID,
                            "category_path is required"));
                    continue;
                }
                List<String> decodedParts = decodeCategoryPath(r.categoryPath());
                if (decodedParts == null || decodedParts.isEmpty() || decodedParts.size() > 2) {
                    errors.add(new CsvLineError(r.lineNumber(), "category_path", ErrorCode.CSV_CATEGORY_PATH_INVALID,
                            "Invalid category_path: " + r.categoryPath()));
                    continue;
                }
                var lookupKey = new CategoryKey(r.type(), decodedParts.size() == 1 ? null : decodedParts.getFirst(), decodedParts.getLast());
                CategoryInfo catInfo = categoryByPath.get(lookupKey);
                if (catInfo == null) {
                    errors.add(new CsvLineError(r.lineNumber(), "category_path", ErrorCode.CSV_MISSING_REFERENCE,
                            "Category not found: " + r.categoryPath()));
                    continue;
                }
                if (catInfo.archived()) {
                    errors.add(new CsvLineError(r.lineNumber(), "category_path", ErrorCode.CATEGORY_ARCHIVED,
                            "Category is archived: " + r.categoryPath()));
                    continue;
                }
                catId = catInfo.id();
            }

            // Resolve refund original (supporting out-of-order refunds referencing later rows in the same CSV!)
            UUID resolvedOrigId = null;
            if ("refund".equals(r.type())) {
                if (r.refundOriginalKey().isEmpty()) {
                    errors.add(new CsvLineError(r.lineNumber(), "refund_original_key", ErrorCode.REFUND_ORIGINAL_INVALID,
                            "refund_original_key is required for refunds"));
                    continue;
                }
                ExistingTxFingerprint dbOrig = existingByEffectiveKey.get(r.refundOriginalKey());
                RawParsedRow fileOrig = pendingOriginalsByKey.get(r.refundOriginalKey());

                LocalDate origDate;
                long alreadyRefunded;
                long existingRefundCount;
                if (dbOrig != null && !dbOrig.deleted() && "expense".equals(dbOrig.type())) {
                    resolvedOrigId = dbOrig.id();
                    origDate = dbOrig.bizDate();
                    alreadyRefunded = dbOrig.refundedSoFarCent();
                    existingRefundCount = dbOrig.activeRefundCount();
                } else if (fileOrig != null) {
                    origDate = fileOrig.bizDate();
                    alreadyRefunded = 0L;
                    existingRefundCount = 0L;
                } else {
                    errors.add(new CsvLineError(r.lineNumber(), "refund_original_key", ErrorCode.REFUND_ORIGINAL_INVALID,
                            "Original expense not found for key: " + r.refundOriginalKey()));
                    continue;
                }
                if (r.bizDate().isBefore(origDate)) {
                    errors.add(new CsvLineError(r.lineNumber(), "biz_date", ErrorCode.REFUND_DATE_BEFORE_ORIGINAL,
                            "Refund date cannot precede original expense date"));
                    continue;
                }
                long nextRefundCount = refundCountsByOrigKey.getOrDefault(r.refundOriginalKey(), existingRefundCount) + 1L;
                if (nextRefundCount > TransactionService.MAX_REFUNDS_PER_ORIGINAL) {
                    errors.add(new CsvLineError(r.lineNumber(), "refund_original_key", ErrorCode.REFUND_COUNT_LIMIT_REACHED,
                            "A single expense can have at most " + TransactionService.MAX_REFUNDS_PER_ORIGINAL + " active refunds"));
                    continue;
                }
                refundCountsByOrigKey.put(r.refundOriginalKey(), nextRefundCount);
                long runningRefunds = refundTotalsByOrigKey.getOrDefault(r.refundOriginalKey(), alreadyRefunded) + r.amountCent();
                refundTotalsByOrigKey.put(r.refundOriginalKey(), runningRefunds);
            }

            // Resolve optional saving plan
            UUID planId = null;
            if (!r.savingPlanName().isEmpty()) {
                SavingPlanService.SavingPlanDto plan = planByName.get(r.savingPlanName());
                if (plan == null) {
                    errors.add(new CsvLineError(r.lineNumber(), "saving_plan_name", ErrorCode.CSV_MISSING_REFERENCE,
                            "Saving plan not found: " + r.savingPlanName()));
                    continue;
                }
                try {
                    savingPlanService.validateTransactionSavingPlanLink(
                            userId, plan.id(), null, r.type(), acc.id(), toAccId, r.bizDate(), true);
                } catch (ApiException ex) {
                    errors.add(new CsvLineError(r.lineNumber(), "saving_plan_name", ex.getErrorCode(), ex.getMessage()));
                    continue;
                }
                planId = plan.id();
            }

            toInsert.add(new PreparedRow(
                    r.lineNumber(), r.type(), r.amountCent(), r.bizDate(), r.bizTime(),
                    acc.id(), toAccId, linkedLedgerId, catId, r.refundOriginalKey(), resolvedOrigId,
                    planId, r.note(), r.effectiveKey(), r.canonicalSignature()));
        }

        List<CsvOpeningDateWarning> warnings = new ArrayList<>();
        LocalDate today = LocalDate.now(clock.withZone(TimeFormatters.BIZ_ZONE));
        for (var e : earliestByAccount.entrySet()) {
            AccountRecord acc = accountById.get(e.getKey());
            if (acc != null && acc.openingEffectiveDate() != null) {
                // §5.3: show the balance before the shift and the balance after
                // shifting the effective date while keeping the opening balance,
                // plus the opening balance that would preserve today's balance.
                long balanceBeforeShift = accountBalanceService.computeAccountBalanceAsOf(acc, today);
                LocalDate proposedDate = e.getValue();
                long csvRowsDelta = sumCsvRowsDeltaForAccount(acc, toInsert, proposedDate, today);
                long shifted = accountBalanceService.computeAccountBalanceAsOf(acc, today, proposedDate);
                long balanceIfKeepOpening = Math.addExact(shifted, csvRowsDelta);
                // Only pre-opening entries can already be part of the old opening balance.
                // Later activity must affect today's balance even if the user adjusts the opening.
                LocalDate cutoff = acc.openingEffectiveDate().minusDays(1);
                long historicalDelta = sumCsvRowsDeltaForAccount(acc, toInsert, proposedDate,
                        cutoff.isBefore(today) ? cutoff : today);
                long suggestedOpening = Math.subtractExact(acc.openingBalanceCent(),
                        Math.addExact(Math.subtractExact(shifted, balanceBeforeShift), historicalDelta));
                warnings.add(new CsvOpeningDateWarning(
                        acc.id(),
                        acc.name(),
                        acc.openingEffectiveDate().toString(),
                        proposedDate.toString(),
                        acc.openingBalanceCent(),
                        linesByAccount.getOrDefault(acc.id(), List.of()),
                        Long.toString(balanceBeforeShift),
                        Long.toString(balanceIfKeepOpening),
                        Long.toString(suggestedOpening),
                        Long.toString(csvRowsDelta)
                ));
            }
        }

        boolean canImport = errors.isEmpty();
        warnings.sort(Comparator.comparing(CsvOpeningDateWarning::accountId));
        // Rebuild this fingerprint while holding all relevant locks at commit time.
        Map<UUID, Long> versions = new TreeMap<>();
        for (var row : toInsert) {
            versions.put(row.accountId(), accountById.get(row.accountId()).accountBalanceVersion());
            if (row.toAccountId() != null) {
                versions.put(row.toAccountId(), accountById.get(row.toAccountId()).accountBalanceVersion());
            }
        }
        String previewId = canImport && !strictCommitMode ? commands.computePayloadHash(List.of(
                userId, String.valueOf(targetLedgerId), sha256Hex(rawCsv), toInsert, warnings, versions)) : null;
        CsvPrecheckResponse resp = new CsvPrecheckResponse(
                previewId, canImport,
                totalDataRows,
                toInsert.size(),
                skipDuplicateCount,
                errors.size(),
                unkeyedCount > 0,
                unkeyedCount,
                warnings,
                errors
        );
        return new AnalysisResult(resp, toInsert, existingByEffectiveKey);
    }

    private void enforcePrecheckCommitGates(CsvPrecheckResponse pre, boolean confirmUnkeyed) {
        if (pre.requiresUnkeyedConfirmation() && !confirmUnkeyed) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CSV_UNKEYED_CONFIRMATION_REQUIRED,
                    "File contains rows without import_source_id; explicit confirmation is required");
        }
        if (!pre.openingDateWarnings().isEmpty()) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CSV_OPENING_EFFECTIVE_DATE_CONFLICT,
                    "CSV contains transactions earlier than account opening_effective_date");
        }
        if (!pre.errors().isEmpty()) {
            CsvLineError first = pre.errors().getFirst();
            throw new ApiException(HttpStatus.BAD_REQUEST, first.errorCode(),
                    "Line " + first.lineNumber() + ": " + first.message());
        }
    }

    private void applyOpeningDateAdjustments(
            UUID userId,
            List<CsvOpeningDateAdjustment> adjustments,
            CsvPrecheckResponse precheck,
            WriteTransactionLockOrderer.LockedResources locked,
            Instant now
    ) {
        Map<UUID, CsvOpeningDateWarning> warnings = new HashMap<>();
        for (var warning : precheck.openingDateWarnings()) warnings.put(warning.accountId(), warning);
        for (CsvOpeningDateAdjustment adj : adjustments) {
            var warning = warnings.remove(adj.accountId());
            if (warning == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                        "Opening date adjustment only allowed for accounts affected by CSV opening date warnings");
            }
            AccountRecord acc = locked.account(adj.accountId());
            if (acc == null || !acc.userId().equals(userId) || acc.deletedAt() != null) {
                throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.FOREIGN_ACCOUNT_FORBIDDEN, "Invalid adjustment account");
            }
            if (acc.archivedAt() != null) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.ACCOUNT_ARCHIVED, "Cannot adjust archived account");
            }
            if (adj.newOpeningBalanceCent() < -MAX_AMOUNT_CENT || adj.newOpeningBalanceCent() > MAX_AMOUNT_CENT) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.AMOUNT_OUT_OF_RANGE,
                        "new_opening_balance_cent out of allowed range");
            }
            if (!warning.earliestImportBizDate().equals(adj.newOpeningEffectiveDate())) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                        "Opening date must match the current CSV preview");
            }
            LocalDate newDate = LocalDate.parse(warning.earliestImportBizDate());
            if (adj.newOpeningBalanceCent() != 0L) {
                var earliestExisting = accountReferenceInspector.findEarliestActiveEffectiveDate(acc.id());
                if (earliestExisting.isPresent() && newDate.isAfter(earliestExisting.get())) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                            "new_opening_effective_date cannot be later than earliest existing account record");
                }
            }
            LocalDate storedDate = adj.newOpeningBalanceCent() == 0L ? null : newDate;
            // The preview was recomputed inside this write transaction under account locks.
            long suggestedOpening = Long.parseLong(warning.suggestedOpeningBalanceCent());
            boolean keepOpeningUnchanged = adj.newOpeningBalanceCent() == acc.openingBalanceCent();
            if (!keepOpeningUnchanged && adj.newOpeningBalanceCent() != suggestedOpening) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.OPENING_EFFECTIVE_DATE_VIOLATION,
                        "new_opening_balance_cent must equal the server-computed suggestion "
                                + suggestedOpening + " (or keep the current opening balance)");
            }
            var split = AccountService.openingSplit(acc, adj.newOpeningBalanceCent(), storedDate,
                    acc.statementDay(), acc.statementDayInclusion());
            long seq = locked.incrementUserSeq(userId, now);
            locked.incrementAccountBalanceVersion(acc.id(), now);
            db.sql("""
                    UPDATE accounts
                    SET opening_effective_date = :edate, opening_balance_cent = :obal,
                        debt_baseline_state = :state, baseline_statement_date = :baseline, opening_billed_debt_cent = :billed,
                        updated_at = :now, last_seq = :seq
                    WHERE id = :id
                    """)
                    .param("edate", storedDate == null ? null : Date.valueOf(storedDate))
                    .param("obal", adj.newOpeningBalanceCent())
                    .param("state", split.state()).param("baseline", split.date()).param("billed", split.billedCent())
                    .param("now", Timestamp.from(now))
                    .param("seq", seq)
                    .param("id", acc.id())
                    .update();
        }
    }

    private List<CsvOpeningDateAdjustment> parseOpeningAdjustments(String raw) {
        if (raw == null || raw.isBlank()) return List.of();
        try {
            CsvOpeningDateAdjustment[] arr = objectMapper.readValue(raw, CsvOpeningDateAdjustment[].class);
            if (arr == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid opening_date_adjustments_json");
            }
            for (CsvOpeningDateAdjustment adj : arr) {
                if (adj == null || adj.accountId() == null) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED,
                            "opening_date_adjustments_json contains null item or missing account_id");
                }
            }
            return Arrays.asList(arr);
        } catch (ApiException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid opening_date_adjustments_json");
        }
    }

    // -------------------------------------------------------------------------
    // Helpers: RFC 4180, Formula Injection, Category Path Escaping
    // -------------------------------------------------------------------------

    public static List<List<String>> parseRfc4180(String input) {
        return parseRfc4180WithLines(input, Integer.MAX_VALUE - 2)
                .stream()
                .map(ParsedCsvLine::fields)
                .toList();
    }

    private static List<ParsedCsvLine> parseRfc4180WithLines(String input, int maxDataRows) {
        String text = input.startsWith("\uFEFF") ? input.substring(1) : input;
        List<ParsedCsvLine> rows = new ArrayList<>();
        List<String> currentRow = new ArrayList<>();
        StringBuilder field = new StringBuilder();
        boolean inQuotes = false;
        boolean justClosedQuote = false;
        int i = 0;
        int n = text.length();
        int currentLine = 1;
        int rowStartLine = 1;

        while (i < n) {
            char c = text.charAt(i);
            if (inQuotes) {
                if (c == '"') {
                    if (i + 1 < n && text.charAt(i + 1) == '"') {
                        field.append('"');
                        i += 2;
                    } else {
                        inQuotes = false;
                        justClosedQuote = true;
                        i++;
                    }
                } else {
                    if (c == '\r') {
                        if (i + 1 < n && text.charAt(i + 1) == '\n') {
                            field.append("\r\n");
                            i += 2;
                        } else {
                            field.append(c);
                            i++;
                        }
                        currentLine++;
                    } else if (c == '\n') {
                        field.append(c);
                        currentLine++;
                        i++;
                    } else {
                        field.append(c);
                        i++;
                    }
                }
            } else {
                if (justClosedQuote) {
                    if (c == ',') {
                        currentRow.add(field.toString());
                        field.setLength(0);
                        justClosedQuote = false;
                        i++;
                    } else if (c == '\r' || c == '\n') {
                        if (c == '\r' && i + 1 < n && text.charAt(i + 1) == '\n') i++;
                        currentRow.add(field.toString());
                        field.setLength(0);
                        justClosedQuote = false;
                        if (!(currentRow.size() == 1 && currentRow.getFirst().isEmpty())) {
                            if (rows.size() > maxDataRows) {
                                throw new RowLimitExceededException(rowStartLine);
                            }
                            rows.add(new ParsedCsvLine(rowStartLine, currentRow));
                        }
                        currentRow = new ArrayList<>();
                        currentLine++;
                        rowStartLine = currentLine;
                        i++;
                    } else {
                        throw new IllegalArgumentException(
                                "Unexpected character after closing quote at line " + currentLine);
                    }
                } else if (c == '"') {
                    if (!field.isEmpty()) {
                        throw new IllegalArgumentException(
                                "Unexpected quote inside unquoted CSV field at line " + currentLine);
                    }
                    inQuotes = true;
                    i++;
                } else if (c == ',') {
                    currentRow.add(field.toString());
                    field.setLength(0);
                    i++;
                } else if (c == '\r' || c == '\n') {
                    if (c == '\r' && i + 1 < n && text.charAt(i + 1) == '\n') i++;
                    currentRow.add(field.toString());
                    field.setLength(0);
                    if (!(currentRow.size() == 1 && currentRow.getFirst().isEmpty())) {
                        if (rows.size() > maxDataRows) {
                            throw new RowLimitExceededException(rowStartLine);
                        }
                        rows.add(new ParsedCsvLine(rowStartLine, currentRow));
                    }
                    currentRow = new ArrayList<>();
                    currentLine++;
                    rowStartLine = currentLine;
                    i++;
                } else {
                    field.append(c);
                    i++;
                }
            }
        }
        if (inQuotes) {
            throw new IllegalArgumentException("Unterminated quoted CSV field at line " + rowStartLine);
        }
        if (!field.isEmpty() || !currentRow.isEmpty() || justClosedQuote) {
            currentRow.add(field.toString());
            if (!(currentRow.size() == 1 && currentRow.getFirst().isEmpty())) {
                if (rows.size() > maxDataRows) {
                    throw new RowLimitExceededException(rowStartLine);
                }
                rows.add(new ParsedCsvLine(rowStartLine, currentRow));
            }
        }
        return rows;
    }

    private static boolean isFormulaTrigger(char c) {
        return c == '=' || c == '+' || c == '-' || c == '@' || c == '\t' || c == '\r' || c == '\n';
    }

    private static boolean needsFormulaGuard(String value) {
        if (value == null || value.isEmpty()) return false;
        char first = value.charAt(0);
        if (isFormulaTrigger(first)) return true;
        if (first == ' ') {
            for (int i = 1; i < value.length(); i++) {
                char ch = value.charAt(i);
                if (ch != ' ') {
                    return isFormulaTrigger(ch);
                }
            }
        }
        return false;
    }

    public static String escapeFormula(String value) {
        if (value == null || value.isEmpty()) return "";
        if (needsFormulaGuard(value)) {
            return "'" + value;
        }
        if (value.charAt(0) == '\'' && value.length() > 1) {
            String rest = value.substring(1);
            if (rest.charAt(0) == '\'' || needsFormulaGuard(rest)) {
                return "'" + value;
            }
        }
        return value;
    }

    public static String unescapeFormula(String value) {
        if (value == null || value.length() < 2) return value == null ? "" : value;
        if (value.charAt(0) == '\'') {
            String rest = value.substring(1);
            if (rest.charAt(0) == '\'' || needsFormulaGuard(rest)) {
                return rest;
            }
        }
        return value;
    }

    public static String encodeCategorySegment(String name) {
        return name.replace("\\", "\\\\").replace("/", "\\/");
    }

    public static List<String> decodeCategoryPath(String path) {
        if (path == null || path.isEmpty()) return null;
        List<String> parts = new ArrayList<>();
        StringBuilder cur = new StringBuilder();
        for (int i = 0; i < path.length(); i++) {
            char c = path.charAt(i);
            if (c == '\\') {
                if (i + 1 >= path.length()) return null;
                char next = path.charAt(++i);
                if (next != '\\' && next != '/') return null;
                cur.append(next);
            } else if (c == '/') {
                if (cur.isEmpty()) return null;
                parts.add(cur.toString());
                cur.setLength(0);
            } else {
                cur.append(c);
            }
        }
        if (cur.isEmpty()) return null;
        parts.add(cur.toString());
        return parts;
    }

    private static void appendCsvRow(StringBuilder sb, List<String> fields) {
        for (int i = 0; i < fields.size(); i++) {
            if (i > 0) sb.append(',');
            String f = fields.get(i) == null ? "" : fields.get(i);
            if (f.indexOf(',') >= 0 || f.indexOf('"') >= 0 || f.indexOf('\n') >= 0 || f.indexOf('\r') >= 0) {
                sb.append('"').append(f.replace("\"", "\"\"")).append('"');
            } else {
                sb.append(f);
            }
        }
        sb.append('\n');
    }

    private static String canonicalSignature(
            String type, long amountCent, LocalDate bizDate, String bizTime,
            String accName, String toAccName, String linkedLedgerName, String linkedLedgerIdStr,
            String categoryPath, String refundOriginalKey, String savingPlanName, String note
    ) {
        return String.join("\u001F",
                type == null ? "" : type,
                Long.toString(amountCent),
                bizDate.toString(),
                bizTime == null ? "" : bizTime,
                accName == null ? "" : accName,
                toAccName == null ? "" : toAccName,
                linkedLedgerName == null ? "" : linkedLedgerName,
                linkedLedgerIdStr == null ? "" : linkedLedgerIdStr,
                categoryPath == null ? "" : categoryPath,
                refundOriginalKey == null ? "" : refundOriginalKey,
                savingPlanName == null ? "" : savingPlanName,
                note == null ? "" : note);
    }

    private record RawParsedRow(
            int lineNumber, String type, long amountCent, LocalDate bizDate, String bizTime,
            String accName, String toAccName, String linkedLedgerName, String linkedLedgerIdStr,
            String categoryPath, String refundOriginalKey, String savingPlanName, String note,
            String effectiveKey, String canonicalSignature
    ) {}

    private record ExportTxRow(
            UUID id, String type, long amountCent, UUID accountId, UUID toAccountId, UUID ledgerId,
            UUID categoryId, UUID originalTransactionId, UUID savingPlanId, String note,
            String source, String importSourceId, LocalDate bizDate, String bizTime,
            UUID createdBy, boolean authorDetached
    ) {
        String effectiveKey() {
            return (importSourceId != null && !importSourceId.isBlank()) ? importSourceId : id.toString();
        }
    }

    private record CategoryInfo(UUID id, String kind, boolean archived) {}

    private static ExportTxRow mapExportRow(java.sql.ResultSet rs, int row) throws java.sql.SQLException {
        return new ExportTxRow(
                rs.getObject("id", UUID.class),
                rs.getString("type"),
                rs.getLong("amount_cent"),
                rs.getObject("account_id", UUID.class),
                rs.getObject("to_account_id", UUID.class),
                rs.getObject("ledger_id", UUID.class),
                rs.getObject("category_id", UUID.class),
                rs.getObject("original_transaction_id", UUID.class),
                rs.getObject("saving_plan_id", UUID.class),
                rs.getString("note"),
                rs.getString("source"),
                rs.getString("import_source_id"),
                rs.getObject("biz_date", LocalDate.class),
                rs.getString("biz_time"),
                rs.getObject("created_by", UUID.class),
                rs.getBoolean("author_detached")
        );
    }

    private Map<UUID, String> loadAllUserAccountNames(UUID userId) {
        Map<UUID, String> map = new HashMap<>();
        for (AccountRecord a : accountRepository.findAllByUserId(userId)) {
            map.put(a.id(), a.name());
        }
        return map;
    }

    private Map<UUID, String> loadAllUserSavingPlanNames(UUID userId) {
        Map<UUID, String> map = new HashMap<>();
        db.sql("SELECT id, name FROM saving_plans WHERE user_id = :uid").param("uid", userId)
                .query((rs, r) -> Map.entry(rs.getObject("id", UUID.class), rs.getString("name"))).list()
                .forEach(e -> map.put(e.getKey(), e.getValue()));
        return map;
    }

    private Map<UUID, String> loadUserLedgerNames(UUID userId) {
        Map<UUID, String> map = new HashMap<>();
        db.sql("""
                SELECT l.id, l.name FROM ledgers l
                JOIN ledger_members lm ON lm.ledger_id = l.id
                WHERE lm.user_id = :uid AND lm.status = 'active' AND l.deleted_at IS NULL
                """).param("uid", userId)
                .query((rs, r) -> Map.entry(rs.getObject("id", UUID.class), rs.getString("name"))).list()
                .forEach(e -> map.put(e.getKey(), e.getValue()));
        return map;
    }

    private Map<UUID, String> loadLedgerCategoryPaths(UUID ledgerId) {
        record CatR(UUID id, UUID parentId, String name) {}
        List<CatR> rows = db.sql("SELECT id, parent_id, name FROM categories WHERE ledger_id = :lid")
                .param("lid", ledgerId).query((rs, r) -> new CatR(
                        rs.getObject("id", UUID.class), rs.getObject("parent_id", UUID.class), rs.getString("name"))).list();
        Map<UUID, CatR> byId = new HashMap<>();
        for (CatR c : rows) byId.put(c.id(), c);
        Map<UUID, String> result = new HashMap<>();
        for (CatR c : rows) {
            if (c.parentId() == null) {
                result.put(c.id(), encodeCategorySegment(c.name()));
            } else {
                CatR p = byId.get(c.parentId());
                String pName = p == null ? "" : encodeCategorySegment(p.name());
                result.put(c.id(), pName + "/" + encodeCategorySegment(c.name()));
            }
        }
        return result;
    }

    private record CategoryKey(String kind, String parent, String name) {}

    private Map<CategoryKey, CategoryInfo> loadLedgerCategoriesByPath(UUID ledgerId) {
        record CatR(UUID id, String kind, UUID parentId, String name, boolean archived) {}
        List<CatR> rows = db.sql("""
                SELECT id, kind, parent_id, name, archived_at IS NOT NULL AS archived
                FROM categories WHERE ledger_id = :lid AND deleted_at IS NULL
                """).param("lid", ledgerId).query((rs, r) -> new CatR(
                rs.getObject("id", UUID.class), rs.getString("kind"), rs.getObject("parent_id", UUID.class),
                rs.getString("name"), rs.getBoolean("archived"))).list();
        Map<UUID, CatR> byId = new HashMap<>();
        for (CatR c : rows) byId.put(c.id(), c);
        Map<CategoryKey, CategoryInfo> result = new HashMap<>();
        for (CatR c : rows) {
            CatR parent = byId.get(c.parentId());
            var key = new CategoryKey(c.kind(), parent == null ? null : parent.name(), c.name());
            result.put(key, new CategoryInfo(c.id(), c.kind(), c.archived()));
        }
        return result;
    }

    private static Set<String> collectCandidateKeys(List<RawParsedRow> rawRows) {
        Set<String> keys = new HashSet<>();
        for (RawParsedRow r : rawRows) {
            if (r.effectiveKey() != null && !r.effectiveKey().isBlank()) {
                keys.add(r.effectiveKey());
            }
            if (r.refundOriginalKey() != null && !r.refundOriginalKey().isBlank()) {
                keys.add(r.refundOriginalKey());
            }
        }
        return keys;
    }

    private record DbTxRow(
            UUID id, String type, long amountCent, UUID accountId, UUID toAccountId, UUID ledgerId,
            UUID categoryId, UUID originalTxId, UUID savingPlanId, String note, String importSourceId,
            LocalDate bizDate, String bizTime, boolean deleted
    ) {}

    private static DbTxRow mapDbTxRow(java.sql.ResultSet rs, int row) throws java.sql.SQLException {
        return new DbTxRow(
                rs.getObject("id", UUID.class), rs.getString("type"), rs.getLong("amount_cent"),
                rs.getObject("account_id", UUID.class), rs.getObject("to_account_id", UUID.class),
                rs.getObject("ledger_id", UUID.class), rs.getObject("category_id", UUID.class),
                rs.getObject("original_transaction_id", UUID.class), rs.getObject("saving_plan_id", UUID.class),
                rs.getString("note"), rs.getString("import_source_id"),
                rs.getObject("biz_date", LocalDate.class), rs.getString("biz_time"), rs.getBoolean("deleted")
        );
    }

    private static final String TX_COLUMNS = """
            id, type, amount_cent, account_id, to_account_id, ledger_id, category_id,
            original_transaction_id, saving_plan_id, note, import_source_id, biz_date, biz_time,
            deleted_at IS NOT NULL AS deleted
            """;

    private List<DbTxRow> queryScopedTransactions(
            UUID userId,
            UUID targetLedgerId,
            String extraPredicate,
            Map<String, Object> params
    ) {
        String scopePredicate = targetLedgerId != null
                ? "scope = 'ledger' AND ledger_id = :lid"
                : "scope = 'user' AND owner_user_id = :uid AND type = 'transfer'";
        String sql = "SELECT " + TX_COLUMNS + " FROM transactions WHERE " + scopePredicate
                + (extraPredicate == null || extraPredicate.isBlank() ? "" : " AND " + extraPredicate);
        var stmt = db.sql(sql);
        if (targetLedgerId != null) stmt = stmt.param("lid", targetLedgerId);
        else stmt = stmt.param("uid", userId);
        for (var e : params.entrySet()) stmt = stmt.param(e.getKey(), e.getValue());
        return stmt.query(CsvService::mapDbTxRow).list();
    }

    private Map<String, ExistingTxFingerprint> loadExistingScopeFingerprints(
            UUID userId,
            UUID targetLedgerId,
            Set<String> candidateKeys,
            Map<UUID, AccountRecord> accountById,
            Map<UUID, String> planNameById,
            Map<UUID, String> ledgerNameById,
            Map<UUID, String> categoryPathById
    ) {
        if (candidateKeys == null || candidateKeys.isEmpty()) {
            return new HashMap<>();
        }

        Set<UUID> candidateIds = new HashSet<>();
        for (String key : candidateKeys) {
            try {
                candidateIds.add(UUID.fromString(key));
            } catch (IllegalArgumentException ignored) {
                // Not a UUID id string; still matched against import_source_id below.
            }
        }

        // 1. Load only rows whose effective key (import_source_id or id string) is referenced by the CSV.
        //    Soft-deleted tombstones are intentionally included for duplicate detection.
        Map<UUID, DbTxRow> loaded = new LinkedHashMap<>();
        String keyPredicate = "(import_source_id IN (:candidateKeys)"
                + (candidateIds.isEmpty() ? "" : " OR id IN (:candidateIds)") + ")";
        Map<String, Object> keyParams = new HashMap<>();
        keyParams.put("candidateKeys", candidateKeys);
        if (!candidateIds.isEmpty()) keyParams.put("candidateIds", candidateIds);
        for (DbTxRow r : queryScopedTransactions(userId, targetLedgerId, keyPredicate, keyParams)) {
            loaded.put(r.id(), r);
        }
        if (loaded.isEmpty()) {
            return new HashMap<>();
        }

        // 2. Load active refunds attached to candidate rows so refund totals/counts are exact.
        Set<UUID> candidateRowIds = new LinkedHashSet<>(loaded.keySet());
        Map<String, Object> origParams = Map.of("originalIds", candidateRowIds);
        for (DbTxRow r : queryScopedTransactions(userId, targetLedgerId,
                "deleted_at IS NULL AND type = 'refund' AND original_transaction_id IN (:originalIds)", origParams)) {
            loaded.putIfAbsent(r.id(), r);
        }

        // 3. Resolve referenced original transactions so existing refund fingerprints get their origKey.
        Set<UUID> attemptedOriginalIds = new HashSet<>();
        while (true) {
            Set<UUID> missingOriginalIds = new LinkedHashSet<>();
            for (DbTxRow r : loaded.values()) {
                UUID origId = r.originalTxId();
                if (origId != null && !loaded.containsKey(origId) && attemptedOriginalIds.add(origId)) {
                    missingOriginalIds.add(origId);
                }
            }
            if (missingOriginalIds.isEmpty()) break;
            Map<String, Object> missingParams = Map.of("originalIds", missingOriginalIds);
            for (DbTxRow r : queryScopedTransactions(userId, targetLedgerId,
                    "id IN (:originalIds)", missingParams)) {
                loaded.putIfAbsent(r.id(), r);
            }
        }

        Map<UUID, String> keyById = new HashMap<>();
        Map<UUID, Long> refundedByOrig = new HashMap<>();
        Map<UUID, Long> refundCountByOrig = new HashMap<>();
        for (DbTxRow r : loaded.values()) {
            String ek = (r.importSourceId() != null && !r.importSourceId().isBlank()) ? r.importSourceId() : r.id().toString();
            keyById.put(r.id(), ek);
            if (!r.deleted() && "refund".equals(r.type()) && r.originalTxId() != null) {
                refundedByOrig.merge(r.originalTxId(), r.amountCent(), Long::sum);
                refundCountByOrig.merge(r.originalTxId(), 1L, Long::sum);
            }
        }

        Map<String, ExistingTxFingerprint> map = new HashMap<>();
        for (DbTxRow r : loaded.values()) {
            String ek = keyById.get(r.id());
            String accName = r.accountId() == null ? "" : (accountById.get(r.accountId()) == null ? "" : accountById.get(r.accountId()).name());
            String toAccName = r.toAccountId() == null ? "" : (accountById.get(r.toAccountId()) == null ? "" : accountById.get(r.toAccountId()).name());
            String linkedLedgerName = targetLedgerId == null && r.ledgerId() != null ? ledgerNameById.getOrDefault(r.ledgerId(), "") : "";
            UUID linkedLedgerId = targetLedgerId == null ? r.ledgerId() : null;
            String catPath = r.categoryId() == null ? "" : categoryPathById.getOrDefault(r.categoryId(), "");
            String origKey = r.originalTxId() == null ? "" : keyById.getOrDefault(r.originalTxId(), "");
            String planName = r.savingPlanId() == null ? "" : planNameById.getOrDefault(r.savingPlanId(), "");

            ExistingTxFingerprint fp = new ExistingTxFingerprint(
                    r.id(), r.type(), r.amountCent(), r.bizDate(), r.bizTime(),
                    accName, toAccName, linkedLedgerName, linkedLedgerId, catPath, origKey, planName,
                    r.note(), r.deleted(), refundedByOrig.getOrDefault(r.id(), 0L), refundCountByOrig.getOrDefault(r.id(), 0L));
            map.put(ek, fp);
            // Also index by raw id string so manual transactions exported with effective_key=id match cleanly
            map.putIfAbsent(r.id().toString(), fp);
        }
        return map;
    }

    private TransactionRepository.LedgerMembershipSnapshot requireLedgerOwner(UUID userId, UUID ledgerId) {
        var member = transactionRepository.findActiveLedgerMembership(ledgerId, userId)
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Not a member of this ledger"));
        if (!"owner".equals(member.role())) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Only ledger owner may import CSV");
        }
        return member;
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

    private static String typeToCn(String type) {
        return switch (type) {
            case "expense" -> "支出";
            case "income" -> "收入";
            case "transfer" -> "转账";
            case "refund" -> "退款";
            default -> type;
        };
    }

    private static String cnToType(String cn) {
        return switch (cn) {
            case "支出", "expense" -> "expense";
            case "收入", "income" -> "income";
            case "转账", "transfer" -> "transfer";
            case "退款", "refund" -> "refund";
            default -> null;
        };
    }

    private static String formatCents(long cents) {
        return BigDecimal.valueOf(cents, 2).toPlainString();
    }

    private static Long parseYuanToCents(String raw) {
        if (raw == null || raw.isEmpty()) return null;
        try {
            BigDecimal bd = new BigDecimal(raw);
            if (bd.scale() > 2) return null;
            return bd.movePointRight(2).longValueExact();
        } catch (ArithmeticException | NumberFormatException ex) {
            return null;
        }
    }

    private static String sha256Hex(String input) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] bytes = md.digest(input.getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder(bytes.length * 2);
            for (byte b : bytes) sb.append(String.format("%02x", b));
            return sb.toString();
        } catch (Exception ex) {
            throw new IllegalStateException(ex);
        }
    }
}
