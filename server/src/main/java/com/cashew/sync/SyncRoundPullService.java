package com.cashew.sync;

import com.cashew.account.AccountRecord;
import com.cashew.account.AccountService;
import com.cashew.auth.AuthenticatedUser;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import com.cashew.ledger.LedgerAccountService;
import com.cashew.ledger.LedgerDtos;
import com.cashew.meta.AppMeta;
import com.cashew.meta.AppMetaRepository;
import com.cashew.transaction.TransactionRecord;
import com.cashew.transaction.TransactionRepository;
import com.cashew.transaction.TransactionService;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.sql.Date;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

@Service
public class SyncRoundPullService {

    public static final Duration DEFAULT_ROUND_TTL = Duration.ofMinutes(5);
    public static final int DEFAULT_PAGE_SIZE = 500;

    private final AppMetaRepository appMetaRepository;
    private final TransactionRepository transactionRepository;
    private final LedgerAccountService ledgerAccountService;
    private final JdbcClient jdbcClient;
    private final JdbcTemplate jdbcTemplate;
    private final TransactionTemplate repeatableReadTx;
    private final TransactionTemplate requiresNewTx;
    private final ObjectMapper objectMapper;
    private final Clock clock;

    public SyncRoundPullService(
            AppMetaRepository appMetaRepository,
            TransactionRepository transactionRepository,
            LedgerAccountService ledgerAccountService,
            JdbcClient jdbcClient,
            JdbcTemplate jdbcTemplate,
            PlatformTransactionManager transactionManager,
            ObjectMapper objectMapper,
            Clock clock
    ) {
        this.appMetaRepository = appMetaRepository;
        this.transactionRepository = transactionRepository;
        this.ledgerAccountService = ledgerAccountService;
        this.jdbcClient = jdbcClient;
        this.jdbcTemplate = jdbcTemplate;
        this.objectMapper = objectMapper;
        this.clock = clock;

        this.repeatableReadTx = new TransactionTemplate(transactionManager);
        this.repeatableReadTx.setIsolationLevel(TransactionDefinition.ISOLATION_REPEATABLE_READ);

        this.requiresNewTx = new TransactionTemplate(transactionManager);
        this.requiresNewTx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    public SyncDtos.SyncRoundResponse openRound(AuthenticatedUser actor, SyncDtos.OpenSyncRoundRequest req) {
        long expectedSyncEpoch = SyncHandshakeService.parseUint64(req.syncEpoch(), "sync_epoch");

        return repeatableReadTx.execute(status -> {
            AppMeta meta = appMetaRepository.getMeta();
            if (!meta.instanceId().equals(req.instanceId())) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH,
                        "instance_id does not match current server instance");
            }
            if (meta.syncEpoch() != expectedSyncEpoch) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH,
                        "sync_epoch does not match current server sync_epoch");
            }

            UUID userId = actor.user().id();
            Instant now = clock.instant();
            Instant expiresAt = now.plus(DEFAULT_ROUND_TTL);
            UUID roundId = UUID.randomUUID();

            long userHighWatermark = jdbcClient.sql("SELECT current_seq FROM user_seq_counters WHERE user_id = :uid")
                    .param("uid", userId).query(Long.class).optional().orElse(0L);

            // Capture all user accounts in this REPEATABLE READ view
            List<AccountRecord> accounts = jdbcClient.sql("""
                            SELECT id, user_id, account_group, sub_type, icon_key, name, note,
                                   include_in_net_worth, opening_balance_cent, opening_effective_date,
                                   account_balance_version, sort, credit_limit_cent, statement_day,
                                   due_day_rule_type, due_day_rule_value, statement_day_inclusion,
                                   debt_baseline_state, baseline_statement_date, opening_billed_debt_cent,
                                   archived_at, created_at, updated_at, deleted_at, last_seq
                            FROM accounts
                            WHERE user_id = :uid
                            ORDER BY last_seq ASC, id ASC
                            """)
                    .param("uid", userId)
                    .query(SyncRoundPullService::mapAccountRow)
                    .list();

            Map<UUID, String> accountBalanceVersions = new LinkedHashMap<>();
            for (AccountRecord acc : accounts) {
                if (acc.deletedAt() == null) {
                    accountBalanceVersions.put(acc.id(), Uint64Strings.format(acc.accountBalanceVersion()));
                }
            }

            // Capture all user-scope transactions in this REPEATABLE READ view
            List<TransactionRecord> userTxns = jdbcClient.sql("""
                            SELECT id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                                   account_id, to_account_id, category_id, original_transaction_id,
                                   recurring_task_id, planned_occurrence, saving_plan_id,
                                   origin_ledger_id, origin_transaction_id,
                                   detached_ledger_name, detached_category_name, detached_at,
                                   note, source, import_source_id, biz_date, biz_time,
                                   created_by, created_at, updated_at, deleted_at, last_seq
                            FROM transactions
                            WHERE scope = 'user' AND owner_user_id = :uid
                            ORDER BY last_seq ASC, id ASC
                            """)
                    .param("uid", userId)
                    .query(SyncRoundPullService::mapTransactionRow)
                    .list();

            // Capture active ledgers in this REPEATABLE READ view
            Set<UUID> requestedLedgerFilter = (req.ledgerIds() == null || req.ledgerIds().isEmpty())
                    ? null : new HashSet<>(req.ledgerIds());

            List<SyncDtos.SyncRoundLedgerVector> ledgerVectors = jdbcClient.sql("""
                            SELECT
                                l.id AS ledger_id,
                                lm.membership_epoch AS membership_epoch,
                                l.content_epoch AS content_epoch,
                                l.ledger_version AS ledger_version,
                                COALESCE(lsc.current_seq, 0) AS high_watermark
                            FROM ledger_members lm
                            JOIN ledgers l ON l.id = lm.ledger_id
                            LEFT JOIN ledger_seq_counters lsc ON lsc.ledger_id = l.id
                            WHERE lm.user_id = :uid
                              AND lm.status = 'active'
                              AND l.deleted_at IS NULL
                            ORDER BY l.is_initial DESC, l.created_at ASC, l.id ASC
                            """)
                    .param("uid", userId)
                    .query((rs, rowNum) -> new SyncDtos.SyncRoundLedgerVector(
                            rs.getObject("ledger_id", UUID.class),
                            Uint64Strings.format(rs.getLong("membership_epoch")),
                            Uint64Strings.format(rs.getLong("content_epoch")),
                            Uint64Strings.format(rs.getLong("ledger_version")),
                            Uint64Strings.format(rs.getLong("high_watermark"))
                    ))
                    .list();

            if (requestedLedgerFilter != null) {
                ledgerVectors = ledgerVectors.stream()
                        .filter(v -> requestedLedgerFilter.contains(v.ledgerId()))
                        .toList();
            }

            // Persist sync_rounds row
            jdbcClient.sql("""
                            INSERT INTO sync_rounds (
                                id, user_id, instance_id, sync_epoch, user_high_watermark,
                                ledgers_json, account_balance_versions_json, expires_at, created_at
                            ) VALUES (
                                :id, :userId, :instanceId, :syncEpoch, :userHighWatermark,
                                CAST(:ledgersJson AS jsonb), CAST(:abvJson AS jsonb), :expiresAt, :createdAt
                            )
                            """)
                    .param("id", roundId)
                    .param("userId", userId)
                    .param("instanceId", meta.instanceId())
                    .param("syncEpoch", meta.syncEpoch())
                    .param("userHighWatermark", userHighWatermark)
                    .param("ledgersJson", objectMapper.writeValueAsString(ledgerVectors))
                    .param("abvJson", objectMapper.writeValueAsString(accountBalanceVersions))
                    .param("expiresAt", Timestamp.from(expiresAt))
                    .param("createdAt", Timestamp.from(now))
                    .update();

            // Materialize user-scope items sorted by (seq ASC, entity_type ASC)
            List<FrozenItem> userItems = new ArrayList<>(accounts.size() + userTxns.size());
            for (AccountRecord acc : accounts) {
                userItems.add(new FrozenItem(
                        "user", null, "account", acc.lastSeq(), acc.deletedAt() != null,
                        objectMapper.writeValueAsString(AccountService.toDto(acc))
                ));
            }
            for (TransactionRecord tx : userTxns) {
                userItems.add(new FrozenItem(
                        "user", null, "transaction", tx.lastSeq(), tx.deletedAt() != null,
                        objectMapper.writeValueAsString(TransactionService.toDtoForViewer(tx, userId))
                ));
            }
            userItems.addAll(jdbcClient.sql("""
                    SELECT last_seq, deleted_at IS NOT NULL AS deleted,
                           (to_jsonb(t) || jsonb_build_object('last_seq', last_seq::text))::text AS payload
                    FROM recurring_tasks t WHERE user_id = :uid
                    """).param("uid", userId).query((rs, row) -> new FrozenItem(
                    "user", null, "recurring_task", rs.getLong("last_seq"), rs.getBoolean("deleted"),
                    rs.getString("payload"))).list());
            userItems.addAll(jdbcClient.sql("""
                    SELECT id, user_id, name, icon, target_amount_cent, account_id,
                           start_date, end_date, status, created_at, updated_at, deleted_at, last_seq
                    FROM saving_plans WHERE user_id = :uid
                    """).param("uid", userId).query((rs, row) -> {
                var dto = com.cashew.savingplan.SavingPlanService.mapDto(rs);
                return new FrozenItem("user", null, "saving_plan",
                        Long.parseLong(dto.lastSeq()), dto.deletedAt() != null,
                        objectMapper.writeValueAsString(dto));
            }).list());
            userItems.addAll(jdbcClient.sql("""
                    SELECT id, user_id, account_id, delta_cent, target_balance_cent, effective_date,
                           reason, baseline_account_version, created_at, updated_at, deleted_at, last_seq
                    FROM account_adjustments WHERE user_id = :uid
                    """).param("uid", userId).query((rs, row) -> {
                var dto = com.cashew.account.AccountAdjustmentAndSplitService.mapAdjustmentDto(rs);
                return new FrozenItem("user", null, "account_adjustment",
                        Long.parseLong(dto.lastSeq()), dto.deletedAt() != null,
                        objectMapper.writeValueAsString(dto));
            }).list());
            userItems.sort(Comparator.comparingLong(FrozenItem::seq).thenComparing(FrozenItem::entityType));
            batchInsertFrozenItems(roundId, userItems);

            // Materialize ledger-scope items for each active ledger in the round
            List<FrozenItem> allLedgerItems = new ArrayList<>();
            for (SyncDtos.SyncRoundLedgerVector lv : ledgerVectors) {
                UUID lid = lv.ledgerId();
                List<FrozenItem> ledgerItems = new ArrayList<>();

                List<LedgerDtos.CategoryDto> cats = jdbcClient.sql("""
                                SELECT id, ledger_id, kind, parent_id, name, icon, sort,
                                       archived_at, created_at, updated_at, deleted_at, last_seq
                                FROM categories
                                WHERE ledger_id = :lid
                                ORDER BY (parent_id IS NOT NULL) ASC, last_seq ASC, id ASC
                                """)
                        .param("lid", lid)
                        .query(SyncRoundPullService::mapCategoryDto)
                        .list();
                for (LedgerDtos.CategoryDto cat : cats) {
                    ledgerItems.add(new FrozenItem(
                            "ledger", lid, "category", Long.parseLong(cat.lastSeq()), cat.deletedAt() != null,
                            objectMapper.writeValueAsString(cat)
                    ));
                }

                List<TransactionRecord> ledgerTxns = jdbcClient.sql("""
                                SELECT id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                                       account_id, to_account_id, category_id, original_transaction_id,
                                       recurring_task_id, planned_occurrence, saving_plan_id,
                                       origin_ledger_id, origin_transaction_id,
                                       detached_ledger_name, detached_category_name, detached_at,
                                       note, source, import_source_id, biz_date, biz_time,
                                       created_by, created_at, updated_at, deleted_at, last_seq
                                FROM transactions
                                WHERE scope = 'ledger' AND ledger_id = :lid
                                ORDER BY last_seq ASC, id ASC
                                """)
                        .param("lid", lid)
                        .query(SyncRoundPullService::mapTransactionRow)
                        .list();
                Set<UUID> boundIds = ledgerAccountService.findBoundAccountIds(lid);
                for (TransactionRecord tx : ledgerTxns) {
                    ledgerItems.add(new FrozenItem(
                            "ledger", lid, "transaction", tx.lastSeq(), tx.deletedAt() != null,
                            objectMapper.writeValueAsString(TransactionService.toDtoForViewer(tx, userId, boundIds))
                    ));
                }

                // Ensure categories appear before transactions at equal/earlier seq, ordered by seq ASC
                ledgerItems.sort(Comparator.comparingLong(FrozenItem::seq).thenComparing(FrozenItem::entityType));
                allLedgerItems.addAll(ledgerItems);
            }
            batchInsertFrozenItems(roundId, allLedgerItems);

            return new SyncDtos.SyncRoundResponse(
                    roundId,
                    meta.instanceId(),
                    Uint64Strings.format(meta.syncEpoch()),
                    Uint64Strings.format(userHighWatermark),
                    ledgerVectors,
                    accountBalanceVersions,
                    TimeFormatters.toBizOffsetDateTime(expiresAt)
            );
        });
    }

    public SyncDtos.SyncPullUserResponse pullUser(AuthenticatedUser actor, SyncDtos.SyncPullUserRequest req) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(req.instanceId())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH, "instance_id mismatch");
        }
        long reqSyncEpoch = SyncHandshakeService.parseUint64(req.syncEpoch(), "sync_epoch");
        if (meta.syncEpoch() != reqSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH, "sync_epoch mismatch");
        }
        long sinceSeq = SyncHandshakeService.parseUint64(req.sinceSeq(), "since_seq");
        int pageSize = req.pageSize() == null ? DEFAULT_PAGE_SIZE : req.pageSize();

        Instant now = clock.instant();
        SyncRoundRow round = loadAndValidateRound(req.syncRoundId(), actor.user().id(), reqSyncEpoch, now);

        UUID snapshotId;
        Instant snapshotExpiresAt;
        if (req.snapshotId() == null) {
            snapshotId = UUID.randomUUID();
            snapshotExpiresAt = round.expiresAt();
            jdbcClient.sql("""
                            INSERT INTO sync_snapshots (
                                id, sync_round_id, user_id, scope, sync_epoch,
                                since_seq, high_watermark, expires_at, created_at
                            ) VALUES (
                                :id, :roundId, :userId, 'user', :syncEpoch,
                                :sinceSeq, :highWatermark, :expiresAt, :createdAt
                            )
                            """)
                    .param("id", snapshotId)
                    .param("roundId", round.id())
                    .param("userId", actor.user().id())
                    .param("syncEpoch", reqSyncEpoch)
                    .param("sinceSeq", sinceSeq)
                    .param("highWatermark", round.userHighWatermark())
                    .param("expiresAt", Timestamp.from(snapshotExpiresAt))
                    .param("createdAt", Timestamp.from(now))
                    .update();
        } else {
            SnapshotRow snap = loadAndValidateSnapshot(req.snapshotId(), round.id(), actor.user().id(), "user", null, now);
            snapshotId = snap.id();
            snapshotExpiresAt = snap.expiresAt();
            sinceSeq = snap.sinceSeq();
        }

        int offset = parsePageToken(req.pageToken());
        List<SyncDtos.SyncDeltaItem> fetched = jdbcClient.sql("""
                        SELECT entity_type, seq, deleted, record_json::text AS record_json
                        FROM sync_round_items
                        WHERE sync_round_id = :roundId
                          AND scope = 'user'
                          AND seq > :sinceSeq
                        ORDER BY item_order ASC
                        LIMIT :limit OFFSET :offset
                        """)
                .param("roundId", round.id())
                .param("sinceSeq", sinceSeq)
                .param("limit", pageSize + 1)
                .param("offset", offset)
                .query((rs, rowNum) -> new SyncDtos.SyncDeltaItem(
                        rs.getString("entity_type"),
                        Uint64Strings.format(rs.getLong("seq")),
                        rs.getBoolean("deleted"),
                        objectMapper.readTree(rs.getString("record_json"))
                ))
                .list();

        boolean hasMore = fetched.size() > pageSize;
        List<SyncDtos.SyncDeltaItem> pageItems = hasMore ? fetched.subList(0, pageSize) : fetched;
        String nextPageToken = hasMore ? Integer.toString(offset + pageSize) : null;

        long liveUserSeq = jdbcClient.sql("SELECT current_seq FROM user_seq_counters WHERE user_id = :uid")
                .param("uid", actor.user().id()).query(Long.class).optional().orElse(0L);

        Map<UUID, String> abv = objectMapper.readValue(
                round.accountBalanceVersionsJson(), new TypeReference<Map<UUID, String>>() {});

        return new SyncDtos.SyncPullUserResponse(
                snapshotId,
                round.id(),
                "user",
                Uint64Strings.format(round.syncEpoch()),
                Uint64Strings.format(round.userHighWatermark()),
                Uint64Strings.format(liveUserSeq),
                TimeFormatters.toBizOffsetDateTime(snapshotExpiresAt),
                hasMore,
                nextPageToken,
                abv,
                pageItems
        );
    }

    public SyncDtos.SyncPullLedgerResponse pullLedger(AuthenticatedUser actor, SyncDtos.SyncPullLedgerRequest req) {
        AppMeta meta = appMetaRepository.getMeta();
        if (!meta.instanceId().equals(req.instanceId())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INSTANCE_ID_MISMATCH, "instance_id mismatch");
        }
        long reqSyncEpoch = SyncHandshakeService.parseUint64(req.syncEpoch(), "sync_epoch");
        if (meta.syncEpoch() != reqSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH, "sync_epoch mismatch");
        }
        long reqMemEpoch = SyncHandshakeService.parseUint64(req.membershipEpoch(), "membership_epoch");
        long reqContentEpoch = SyncHandshakeService.parseUint64(req.contentEpoch(), "content_epoch");
        long sinceSeq = SyncHandshakeService.parseUint64(req.sinceSeq(), "since_seq");
        int pageSize = req.pageSize() == null ? DEFAULT_PAGE_SIZE : req.pageSize();

        Instant now = clock.instant();
        SyncRoundRow round = loadAndValidateRound(req.syncRoundId(), actor.user().id(), reqSyncEpoch, now);

        // Per-page re-authorization & epoch verification (§6.2)
        TransactionRepository.LedgerMembershipSnapshot liveMembership = transactionRepository
                .findActiveLedgerMembership(req.ledgerId(), actor.user().id())
                .orElse(null);
        if (liveMembership == null) {
            invalidateRound(round.id(), now);
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                    "Ledger access revoked during pagination; restart sync round");
        }
        if (liveMembership.membershipEpoch() != reqMemEpoch) {
            invalidateRound(round.id(), now);
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.MEMBERSHIP_EPOCH_MISMATCH,
                    "membership_epoch changed during pagination; restart sync round");
        }
        if (liveMembership.contentEpoch() != reqContentEpoch) {
            invalidateRound(round.id(), now);
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CONTENT_EPOCH_MISMATCH,
                    "content_epoch changed during pagination; restart sync round");
        }

        List<SyncDtos.SyncRoundLedgerVector> vectors = objectMapper.readValue(
                round.ledgersJson(), new TypeReference<List<SyncDtos.SyncRoundLedgerVector>>() {});
        SyncDtos.SyncRoundLedgerVector vector = vectors.stream()
                .filter(v -> v.ledgerId().equals(req.ledgerId()))
                .findFirst()
                .orElseThrow(() -> new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_ROUND_INCONSISTENT,
                        "Ledger not part of this sync_round_id"));
        if (!vector.membershipEpoch().equals(req.membershipEpoch())
                || !vector.contentEpoch().equals(req.contentEpoch())) {
            invalidateRound(round.id(), now);
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_ROUND_INCONSISTENT,
                    "Ledger epoch mismatch with sync_round_id");
        }

        long highWatermark = Long.parseLong(vector.highWatermark());
        long ledgerVersion = Long.parseLong(vector.ledgerVersion());

        UUID snapshotId;
        Instant snapshotExpiresAt;
        if (req.snapshotId() == null) {
            snapshotId = UUID.randomUUID();
            snapshotExpiresAt = round.expiresAt();
            jdbcClient.sql("""
                            INSERT INTO sync_snapshots (
                                id, sync_round_id, user_id, scope, ledger_id, sync_epoch,
                                membership_epoch, content_epoch, ledger_version,
                                since_seq, high_watermark, expires_at, created_at
                            ) VALUES (
                                :id, :roundId, :userId, 'ledger', :ledgerId, :syncEpoch,
                                :memEpoch, :contentEpoch, :ledgerVersion,
                                :sinceSeq, :highWatermark, :expiresAt, :createdAt
                            )
                            """)
                    .param("id", snapshotId)
                    .param("roundId", round.id())
                    .param("userId", actor.user().id())
                    .param("ledgerId", req.ledgerId())
                    .param("syncEpoch", reqSyncEpoch)
                    .param("memEpoch", reqMemEpoch)
                    .param("contentEpoch", reqContentEpoch)
                    .param("ledgerVersion", ledgerVersion)
                    .param("sinceSeq", sinceSeq)
                    .param("highWatermark", highWatermark)
                    .param("expiresAt", Timestamp.from(snapshotExpiresAt))
                    .param("createdAt", Timestamp.from(now))
                    .update();
        } else {
            SnapshotRow snap = loadAndValidateSnapshot(
                    req.snapshotId(), round.id(), actor.user().id(), "ledger", req.ledgerId(), now);
            snapshotId = snap.id();
            snapshotExpiresAt = snap.expiresAt();
            sinceSeq = snap.sinceSeq();
        }

        int offset = parsePageToken(req.pageToken());
        List<SyncDtos.SyncDeltaItem> fetched = jdbcClient.sql("""
                        SELECT entity_type, seq, deleted, record_json::text AS record_json
                        FROM sync_round_items
                        WHERE sync_round_id = :roundId
                          AND scope = 'ledger'
                          AND ledger_id = :ledgerId
                          AND seq > :sinceSeq
                        ORDER BY item_order ASC
                        LIMIT :limit OFFSET :offset
                        """)
                .param("roundId", round.id())
                .param("ledgerId", req.ledgerId())
                .param("sinceSeq", sinceSeq)
                .param("limit", pageSize + 1)
                .param("offset", offset)
                .query((rs, rowNum) -> new SyncDtos.SyncDeltaItem(
                        rs.getString("entity_type"),
                        Uint64Strings.format(rs.getLong("seq")),
                        rs.getBoolean("deleted"),
                        objectMapper.readTree(rs.getString("record_json"))
                ))
                .list();

        boolean hasMore = fetched.size() > pageSize;
        List<SyncDtos.SyncDeltaItem> pageItems = hasMore ? fetched.subList(0, pageSize) : fetched;
        String nextPageToken = hasMore ? Integer.toString(offset + pageSize) : null;

        long liveLedgerSeq = jdbcClient.sql("SELECT current_seq FROM ledger_seq_counters WHERE ledger_id = :lid")
                .param("lid", req.ledgerId()).query(Long.class).optional().orElse(0L);

        return new SyncDtos.SyncPullLedgerResponse(
                snapshotId,
                round.id(),
                "ledger",
                req.ledgerId(),
                Uint64Strings.format(round.syncEpoch()),
                vector.membershipEpoch(),
                vector.contentEpoch(),
                vector.ledgerVersion(),
                vector.highWatermark(),
                Uint64Strings.format(liveLedgerSeq),
                TimeFormatters.toBizOffsetDateTime(snapshotExpiresAt),
                hasMore,
                nextPageToken,
                pageItems,
                ledgerAccountService.listBoundAccountsInternal(req.ledgerId())
        );
    }

    private SyncRoundRow loadAndValidateRound(UUID roundId, UUID userId, long reqSyncEpoch, Instant now) {
        SyncRoundRow round = jdbcClient.sql("""
                        SELECT id, user_id, instance_id, sync_epoch, user_high_watermark,
                               ledgers_json::text AS ledgers_json,
                               account_balance_versions_json::text AS abv_json,
                               expires_at, invalidated_at
                        FROM sync_rounds
                        WHERE id = :id AND user_id = :uid
                        """)
                .param("id", roundId)
                .param("uid", userId)
                .query((rs, rowNum) -> {
                    Timestamp inv = rs.getTimestamp("invalidated_at");
                    return new SyncRoundRow(
                            rs.getObject("id", UUID.class),
                            rs.getObject("user_id", UUID.class),
                            rs.getObject("instance_id", UUID.class),
                            rs.getLong("sync_epoch"),
                            rs.getLong("user_high_watermark"),
                            rs.getString("ledgers_json"),
                            rs.getString("abv_json"),
                            rs.getTimestamp("expires_at").toInstant(),
                            inv == null ? null : inv.toInstant()
                    );
                })
                .optional()
                .orElseThrow(() -> new ApiException(HttpStatus.GONE, ErrorCode.SNAPSHOT_EXPIRED,
                        "sync_round_id not found or expired"));

        if (round.invalidatedAt() != null || now.isAfter(round.expiresAt())) {
            throw new ApiException(HttpStatus.GONE, ErrorCode.SNAPSHOT_EXPIRED,
                    "sync_round_id expired or invalidated; open a new sync round");
        }
        if (round.syncEpoch() != reqSyncEpoch) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_EPOCH_MISMATCH,
                    "sync_epoch mismatch with sync_round_id");
        }
        return round;
    }

    private SnapshotRow loadAndValidateSnapshot(
            UUID snapshotId, UUID roundId, UUID userId, String scope, UUID ledgerId, Instant now
    ) {
        SnapshotRow snap = jdbcClient.sql("""
                        SELECT id, sync_round_id, user_id, scope, ledger_id, since_seq, expires_at
                        FROM sync_snapshots
                        WHERE id = :id AND sync_round_id = :roundId AND user_id = :uid AND scope = :scope
                        """)
                .param("id", snapshotId)
                .param("roundId", roundId)
                .param("uid", userId)
                .param("scope", scope)
                .query((rs, rowNum) -> new SnapshotRow(
                        rs.getObject("id", UUID.class),
                        rs.getObject("sync_round_id", UUID.class),
                        rs.getObject("user_id", UUID.class),
                        rs.getString("scope"),
                        rs.getObject("ledger_id", UUID.class),
                        rs.getLong("since_seq"),
                        rs.getTimestamp("expires_at").toInstant()
                ))
                .optional()
                .orElseThrow(() -> new ApiException(HttpStatus.GONE, ErrorCode.SNAPSHOT_EXPIRED,
                        "snapshot_id not found or expired"));

        if (ledgerId != null && !ledgerId.equals(snap.ledgerId())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SYNC_ROUND_INCONSISTENT,
                    "snapshot_id does not match ledger_id");
        }
        if (now.isAfter(snap.expiresAt())) {
            throw new ApiException(HttpStatus.GONE, ErrorCode.SNAPSHOT_EXPIRED,
                    "snapshot_id expired; open a new sync round");
        }
        return snap;
    }

    private void invalidateRound(UUID roundId, Instant now) {
        requiresNewTx.executeWithoutResult(status ->
                jdbcClient.sql("UPDATE sync_rounds SET invalidated_at = :now WHERE id = :id AND invalidated_at IS NULL")
                        .param("now", Timestamp.from(now))
                        .param("id", roundId)
                        .update());
    }

    private void batchInsertFrozenItems(UUID roundId, List<FrozenItem> items) {
        if (items.isEmpty()) return;
        java.util.concurrent.atomic.AtomicInteger counter = new java.util.concurrent.atomic.AtomicInteger(0);
        jdbcTemplate.batchUpdate("""
                INSERT INTO sync_round_items (
                    sync_round_id, scope, ledger_id, item_order, entity_type, seq, deleted, record_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, CAST(? AS jsonb))
                """, items, 500, (ps, item) -> {
            ps.setObject(1, roundId);
            ps.setString(2, item.scope());
            ps.setObject(3, item.ledgerId());
            ps.setInt(4, counter.getAndIncrement());
            ps.setString(5, item.entityType());
            ps.setLong(6, item.seq());
            ps.setBoolean(7, item.deleted());
            ps.setString(8, item.recordJson());
        });
    }

    private static int parsePageToken(String pageToken) {
        if (pageToken == null || pageToken.isBlank()) {
            return 0;
        }
        try {
            int offset = Integer.parseInt(pageToken.trim());
            if (offset < 0) {
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid page_token");
            }
            return offset;
        } catch (NumberFormatException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid page_token");
        }
    }

    private static AccountRecord mapAccountRow(ResultSet rs, int rowNum) throws SQLException {
        Date effDate = rs.getDate("opening_effective_date");
        Date baseStmtDate = rs.getDate("baseline_statement_date");
        Timestamp archivedAt = rs.getTimestamp("archived_at");
        Timestamp createdAt = rs.getTimestamp("created_at");
        Timestamp updatedAt = rs.getTimestamp("updated_at");
        Timestamp deletedAt = rs.getTimestamp("deleted_at");
        return new AccountRecord(
                rs.getObject("id", UUID.class),
                rs.getObject("user_id", UUID.class),
                rs.getString("account_group"),
                rs.getString("sub_type"),
                rs.getString("icon_key"),
                rs.getString("name"),
                rs.getString("note"),
                rs.getBoolean("include_in_net_worth"),
                rs.getLong("opening_balance_cent"),
                effDate == null ? null : effDate.toLocalDate(),
                rs.getLong("account_balance_version"),
                rs.getInt("sort"),
                rs.getObject("credit_limit_cent", Long.class),
                rs.getObject("statement_day", Integer.class),
                rs.getString("due_day_rule_type"),
                rs.getObject("due_day_rule_value", Integer.class),
                rs.getString("statement_day_inclusion"),
                rs.getString("debt_baseline_state"),
                baseStmtDate == null ? null : baseStmtDate.toLocalDate(),
                rs.getObject("opening_billed_debt_cent", Long.class),
                archivedAt == null ? null : archivedAt.toInstant(),
                createdAt.toInstant(),
                updatedAt.toInstant(),
                deletedAt == null ? null : deletedAt.toInstant(),
                rs.getLong("last_seq")
        );
    }

    private static TransactionRecord mapTransactionRow(ResultSet rs, int rowNum) throws SQLException {
        Date planned = rs.getDate("planned_occurrence");
        Timestamp detachedAt = rs.getTimestamp("detached_at");
        Timestamp createdAt = rs.getTimestamp("created_at");
        Timestamp updatedAt = rs.getTimestamp("updated_at");
        Timestamp deletedAt = rs.getTimestamp("deleted_at");
        return new TransactionRecord(
                rs.getObject("id", UUID.class),
                rs.getString("scope"),
                rs.getObject("owner_user_id", UUID.class),
                rs.getObject("ledger_id", UUID.class),
                rs.getBoolean("author_detached"),
                rs.getString("type"),
                rs.getLong("amount_cent"),
                rs.getObject("account_id", UUID.class),
                rs.getObject("to_account_id", UUID.class),
                rs.getObject("category_id", UUID.class),
                rs.getObject("original_transaction_id", UUID.class),
                rs.getObject("recurring_task_id", UUID.class),
                planned == null ? null : planned.toLocalDate(),
                rs.getObject("saving_plan_id", UUID.class),
                rs.getObject("origin_ledger_id", UUID.class),
                rs.getObject("origin_transaction_id", UUID.class),
                rs.getString("detached_ledger_name"),
                rs.getString("detached_category_name"),
                detachedAt == null ? null : detachedAt.toInstant(),
                rs.getString("note"),
                rs.getString("source"),
                rs.getString("import_source_id"),
                rs.getDate("biz_date").toLocalDate(),
                rs.getString("biz_time"),
                rs.getObject("created_by", UUID.class),
                createdAt.toInstant(),
                updatedAt.toInstant(),
                deletedAt == null ? null : deletedAt.toInstant(),
                rs.getLong("last_seq")
        );
    }

    private static LedgerDtos.CategoryDto mapCategoryDto(ResultSet rs, int rowNum) throws SQLException {
        OffsetDateTime archived = rs.getObject("archived_at", OffsetDateTime.class);
        OffsetDateTime created = rs.getObject("created_at", OffsetDateTime.class);
        OffsetDateTime updated = rs.getObject("updated_at", OffsetDateTime.class);
        OffsetDateTime deleted = rs.getObject("deleted_at", OffsetDateTime.class);
        return new LedgerDtos.CategoryDto(
                rs.getObject("id", UUID.class),
                rs.getObject("ledger_id", UUID.class),
                rs.getString("kind"),
                rs.getObject("parent_id", UUID.class),
                rs.getString("name"),
                rs.getString("icon"),
                rs.getInt("sort"),
                archived == null ? null : TimeFormatters.toBizOffsetDateTime(archived.toInstant()),
                TimeFormatters.toBizOffsetDateTime(created.toInstant()),
                TimeFormatters.toBizOffsetDateTime(updated.toInstant()),
                deleted == null ? null : TimeFormatters.toBizOffsetDateTime(deleted.toInstant()),
                Uint64Strings.format(rs.getLong("last_seq"))
        );
    }

    private record FrozenItem(
            String scope,
            UUID ledgerId,
            String entityType,
            long seq,
            boolean deleted,
            String recordJson
    ) {
    }

    private record SyncRoundRow(
            UUID id,
            UUID userId,
            UUID instanceId,
            long syncEpoch,
            long userHighWatermark,
            String ledgersJson,
            String accountBalanceVersionsJson,
            Instant expiresAt,
            Instant invalidatedAt
    ) {
    }

    private record SnapshotRow(
            UUID id,
            UUID syncRoundId,
            UUID userId,
            String scope,
            UUID ledgerId,
            long sinceSeq,
            Instant expiresAt
    ) {
    }
}
