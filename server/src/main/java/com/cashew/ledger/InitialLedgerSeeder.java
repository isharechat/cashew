package com.cashew.ledger;

import com.cashew.auth.UserRecord;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;

/**
 * Atomically seeds a user's initial daily ledger ("日常账本"), owner membership,
 * ledger_seq_counter, and preset 2-level categories inside the caller's transaction.
 */
@Component
public class InitialLedgerSeeder {

    private final JdbcClient jdbcClient;

    public InitialLedgerSeeder(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    public LedgerDtos.LedgerSummaryDto seedInitialDailyLedger(UserRecord owner, Instant now) {
        return seed(owner, now, LedgerPresetCategories.INITIAL_LEDGER_NAME, LedgerPresetCategories.INITIAL_LEDGER_TYPE,
                LedgerPresetCategories.INITIAL_LEDGER_COVER_KEY, true);
    }

    LedgerDtos.LedgerSummaryDto seed(UserRecord owner, Instant now, String name, String type, String cover, boolean initial) {
        UUID ledgerId = UUID.randomUUID();
        OffsetDateTime ts = OffsetDateTime.ofInstant(now, ZoneOffset.UTC);

        jdbcClient.sql("""
                        INSERT INTO ledgers (
                            id, name, ledger_type, cover_key, is_initial,
                            ledger_version, content_epoch, created_at, updated_at, deleted_at
                        )
                        VALUES (
                            :id, :name, :ledgerType, :coverKey, :initial,
                            1, 1, :createdAt, :updatedAt, NULL
                        )
                        """)
                .param("id", ledgerId)
                .param("name", name).param("ledgerType", type)
                .param("coverKey", cover).param("initial", initial)
                .param("createdAt", ts)
                .param("updatedAt", ts)
                .update();

        jdbcClient.sql("""
                        INSERT INTO ledger_seq_counters (ledger_id, current_seq, updated_at)
                        VALUES (:ledgerId, 0, :updatedAt)
                        """)
                .param("ledgerId", ledgerId)
                .param("updatedAt", ts)
                .update();

        jdbcClient.sql("""
                        INSERT INTO ledger_members (
                            id, ledger_id, user_id, role, status, membership_epoch,
                            hidden_at, joined_at, updated_at
                        )
                        VALUES (
                            :id, :ledgerId, :userId, 'owner', 'active', 1,
                            NULL, :joinedAt, :updatedAt
                        )
                        """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .param("userId", owner.id())
                .param("joinedAt", ts)
                .param("updatedAt", ts)
                .update();

        long seq = 0L;
        int expenseRootSort = 0;
        int incomeRootSort = 0;
        List<LedgerPresetCategories.CategorySeed> seeds =
                LedgerPresetCategories.presetsFor(type);

        for (LedgerPresetCategories.CategorySeed root : seeds) {
            int rootSort = "expense".equals(root.kind()) ? ++expenseRootSort : ++incomeRootSort;
            UUID rootId = UUID.randomUUID();
            seq++;
            insertCategory(rootId, ledgerId, root.kind(), null, root.name(), root.icon(), rootSort, ts, seq);

            int childSort = 0;
            for (LedgerPresetCategories.ChildSeed child : root.children()) {
                childSort++;
                seq++;
                insertCategory(UUID.randomUUID(), ledgerId, root.kind(), rootId,
                        child.name(), child.icon(), childSort, ts, seq);
            }
        }

        jdbcClient.sql("""
                        UPDATE ledger_seq_counters
                        SET current_seq = :currentSeq, updated_at = :updatedAt
                        WHERE ledger_id = :ledgerId
                        """)
                .param("currentSeq", seq)
                .param("updatedAt", ts)
                .param("ledgerId", ledgerId)
                .update();

        OffsetDateTime bizTs = TimeFormatters.toBizOffsetDateTime(now);
        LedgerDtos.LedgerDto ledgerDto = new LedgerDtos.LedgerDto(
                ledgerId,
                name, type, cover, initial,
                Uint64Strings.format(1L),
                Uint64Strings.format(1L),
                bizTs,
                bizTs,
                null
        );
        LedgerDtos.LedgerMemberDto memberDto = new LedgerDtos.LedgerMemberDto(
                ledgerId,
                owner.id(),
                owner.nickname(),
                "owner",
                "active",
                Uint64Strings.format(1L),
                null,
                bizTs
        );
        return new LedgerDtos.LedgerSummaryDto(ledgerDto, memberDto);
    }

    private void insertCategory(
            UUID id,
            UUID ledgerId,
            String kind,
            UUID parentId,
            String name,
            String icon,
            int sort,
            OffsetDateTime ts,
            long seq
    ) {
        jdbcClient.sql("""
                        INSERT INTO categories (
                            id, ledger_id, kind, parent_id, name, icon, sort,
                            archived_at, created_at, updated_at, deleted_at, last_seq
                        )
                        VALUES (
                            :id, :ledgerId, :kind, :parentId, :name, :icon, :sort,
                            NULL, :createdAt, :updatedAt, NULL, :lastSeq
                        )
                        """)
                .param("id", id)
                .param("ledgerId", ledgerId)
                .param("kind", kind)
                .param("parentId", parentId)
                .param("name", name)
                .param("icon", icon)
                .param("sort", sort)
                .param("createdAt", ts)
                .param("updatedAt", ts)
                .param("lastSeq", seq)
                .update();
    }
}
