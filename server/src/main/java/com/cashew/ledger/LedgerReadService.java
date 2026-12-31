package com.cashew.ledger;

import com.cashew.auth.AuthenticatedUser;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.TimeFormatters;
import com.cashew.common.Uint64Strings;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

@Service
public class LedgerReadService {

    private final JdbcClient jdbcClient;

    public LedgerReadService(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public LedgerDtos.LedgerListResponse listUserLedgers(AuthenticatedUser actor) {
        return new LedgerDtos.LedgerListResponse(summaries(actor.user().id(), null));
    }

    List<LedgerDtos.LedgerSummaryDto> summaries(UUID userId, UUID ledgerId) {
        return jdbcClient.sql("""
                        SELECT
                            l.id AS l_id,
                            l.name AS l_name,
                            l.ledger_type AS l_type,
                            l.cover_key AS l_cover_key,
                            l.is_initial AS l_is_initial,
                            l.ledger_version AS l_version,
                            l.content_epoch AS l_content_epoch,
                            l.created_at AS l_created_at,
                            l.updated_at AS l_updated_at,
                            l.deleted_at AS l_deleted_at,
                            lm.ledger_id AS m_ledger_id,
                            lm.user_id AS m_user_id,
                            u.nickname AS m_nickname,
                            lm.role AS m_role,
                            lm.status AS m_status,
                            lm.membership_epoch AS m_membership_epoch,
                            lm.hidden_at AS m_hidden_at,
                            lm.joined_at AS m_joined_at
                        FROM ledger_members lm
                        JOIN ledgers l ON l.id = lm.ledger_id
                        JOIN users u ON u.id = lm.user_id
                        WHERE lm.user_id = :userId
                          AND lm.status = 'active'
                          AND l.deleted_at IS NULL
                          AND (CAST(:ledgerId AS uuid) IS NULL OR l.id = :ledgerId)
                        ORDER BY l.is_initial DESC, l.created_at ASC, l.id ASC
                        """)
                .param("userId", userId)
                .param("ledgerId", ledgerId)
                .query(this::mapLedgerSummary)
                .list();
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public LedgerDtos.CategoryListResponse listLedgerCategories(AuthenticatedUser actor, UUID ledgerId) {
        boolean isMember = jdbcClient.sql("""
                        SELECT EXISTS (
                            SELECT 1
                            FROM ledger_members lm
                            JOIN ledgers l ON l.id = lm.ledger_id
                            WHERE lm.ledger_id = :ledgerId
                              AND lm.user_id = :userId
                              AND lm.status = 'active'
                              AND l.deleted_at IS NULL
                        )
                        """)
                .param("ledgerId", ledgerId)
                .param("userId", actor.user().id())
                .query(Boolean.class)
                .single();

        if (!isMember) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                    "Insufficient permissions");
        }

        List<LedgerDtos.CategoryDto> categories = jdbcClient.sql("""
                        SELECT
                            id, ledger_id, kind, parent_id, name, icon, sort,
                            archived_at, created_at, updated_at, deleted_at, last_seq
                        FROM categories
                        WHERE ledger_id = :ledgerId
                          AND deleted_at IS NULL
                        ORDER BY (parent_id IS NOT NULL) ASC, kind ASC, sort ASC, id ASC
                        """)
                .param("ledgerId", ledgerId)
                .query(this::mapCategory)
                .list();

        return new LedgerDtos.CategoryListResponse(categories);
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public LedgerDtos.LedgerMemberListResponse listLedgerMembers(AuthenticatedUser actor, UUID ledgerId) {
        Long ledgerVersion = jdbcClient.sql("""
                        SELECT l.ledger_version
                        FROM ledger_members lm
                        JOIN ledgers l ON l.id = lm.ledger_id
                        WHERE lm.ledger_id = :ledgerId
                          AND lm.user_id = :userId
                          AND lm.status = 'active'
                          AND l.deleted_at IS NULL
                        """)
                .param("ledgerId", ledgerId)
                .param("userId", actor.user().id())
                .query(Long.class)
                .optional()
                .orElseThrow(() -> new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN,
                        "Insufficient permissions"));

        List<LedgerDtos.LedgerMemberDto> members = jdbcClient.sql("""
                        SELECT
                            lm.ledger_id AS m_ledger_id,
                            lm.user_id AS m_user_id,
                            u.nickname AS m_nickname,
                            lm.role AS m_role,
                            lm.status AS m_status,
                            lm.membership_epoch AS m_membership_epoch,
                            CASE WHEN lm.user_id = :actor THEN lm.hidden_at END AS m_hidden_at,
                            lm.joined_at AS m_joined_at
                        FROM ledger_members lm
                        JOIN users u ON u.id = lm.user_id
                        WHERE lm.ledger_id = :ledgerId
                          AND lm.status = 'active'
                        ORDER BY (lm.role = 'owner') DESC, lm.joined_at ASC, lm.user_id ASC
                        """)
                .param("ledgerId", ledgerId)
                .param("actor", actor.user().id())
                .query((rs, rowNum) -> new LedgerDtos.LedgerMemberDto(
                        rs.getObject("m_ledger_id", UUID.class),
                        rs.getObject("m_user_id", UUID.class),
                        rs.getString("m_nickname"),
                        rs.getString("m_role"),
                        rs.getString("m_status"),
                        Uint64Strings.format(rs.getLong("m_membership_epoch")),
                        toBizOffset(rs.getObject("m_hidden_at", OffsetDateTime.class)),
                        toBizOffset(rs.getObject("m_joined_at", OffsetDateTime.class))
                ))
                .list();

        return new LedgerDtos.LedgerMemberListResponse(
                ledgerId,
                Uint64Strings.format(ledgerVersion),
                members
        );
    }

    private LedgerDtos.LedgerSummaryDto mapLedgerSummary(ResultSet rs, int rowNum) throws SQLException {
        LedgerDtos.LedgerDto ledger = new LedgerDtos.LedgerDto(
                rs.getObject("l_id", UUID.class),
                rs.getString("l_name"),
                rs.getString("l_type"),
                rs.getString("l_cover_key"),
                rs.getBoolean("l_is_initial"),
                Uint64Strings.format(rs.getLong("l_version")),
                Uint64Strings.format(rs.getLong("l_content_epoch")),
                toBizOffset(rs.getObject("l_created_at", OffsetDateTime.class)),
                toBizOffset(rs.getObject("l_updated_at", OffsetDateTime.class)),
                toBizOffset(rs.getObject("l_deleted_at", OffsetDateTime.class))
        );
        LedgerDtos.LedgerMemberDto membership = new LedgerDtos.LedgerMemberDto(
                rs.getObject("m_ledger_id", UUID.class),
                rs.getObject("m_user_id", UUID.class),
                rs.getString("m_nickname"),
                rs.getString("m_role"),
                rs.getString("m_status"),
                Uint64Strings.format(rs.getLong("m_membership_epoch")),
                toBizOffset(rs.getObject("m_hidden_at", OffsetDateTime.class)),
                toBizOffset(rs.getObject("m_joined_at", OffsetDateTime.class))
        );
        return new LedgerDtos.LedgerSummaryDto(ledger, membership);
    }

    LedgerDtos.CategoryDto mapCategory(ResultSet rs, int rowNum) throws SQLException {
        return new LedgerDtos.CategoryDto(
                rs.getObject("id", UUID.class),
                rs.getObject("ledger_id", UUID.class),
                rs.getString("kind"),
                rs.getObject("parent_id", UUID.class),
                rs.getString("name"),
                rs.getString("icon"),
                rs.getInt("sort"),
                toBizOffset(rs.getObject("archived_at", OffsetDateTime.class)),
                toBizOffset(rs.getObject("created_at", OffsetDateTime.class)),
                toBizOffset(rs.getObject("updated_at", OffsetDateTime.class)),
                toBizOffset(rs.getObject("deleted_at", OffsetDateTime.class)),
                Uint64Strings.format(rs.getLong("last_seq"))
        );
    }

    private static OffsetDateTime toBizOffset(OffsetDateTime raw) {
        return raw == null ? null : TimeFormatters.toBizOffsetDateTime(raw.toInstant());
    }
}
