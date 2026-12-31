package com.cashew;

import com.cashew.auth.BootstrapAdminRunner;
import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.TestPropertySource;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

@TestPropertySource(properties = {
        "cashew.bootstrap.admin-email=  Admin@Cashew.Local  ",
        "cashew.bootstrap.admin-password=AdminStrong!2026",
        "cashew.bootstrap.admin-nickname=钱小满管理员"
})
class BootstrapAdminTest extends AbstractIntegrationTest {

    @Autowired
    private BootstrapAdminRunner bootstrapAdminRunner;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Test
    void bootstrapCreatesUniqueAdminWithInitialDailyLedgerAndPresetTwoLevelCategoriesIdempotently() {
        // 1. Verify initial startup bootstrapped exactly one admin user + initial ledger + 2-level categories
        List<Map<String, Object>> users = jdbcClient.sql(
                "SELECT id, email, password_hash, nickname, is_admin FROM users")
                .query()
                .listOfRows();
        assertThat(users).hasSize(1);

        Map<String, Object> admin = users.get(0);
        UUID adminId = (UUID) admin.get("id");
        assertThat(admin.get("email")).isEqualTo("admin@cashew.local");
        assertThat(admin.get("nickname")).isEqualTo("钱小满管理员");
        assertThat(admin.get("is_admin")).isEqualTo(true);
        String passwordHash = (String) admin.get("password_hash");
        assertThat(passwordHash).isNotEqualTo("AdminStrong!2026");
        assertThat(passwordEncoder.matches("AdminStrong!2026", passwordHash)).isTrue();

        Long userSeq = jdbcClient.sql("SELECT current_seq FROM user_seq_counters WHERE user_id = :userId")
                .param("userId", adminId)
                .query(Long.class)
                .single();
        assertThat(userSeq).isEqualTo(0L);

        List<Map<String, Object>> ledgers = jdbcClient.sql(
                "SELECT id, name, ledger_type, cover_key, is_initial, ledger_version, content_epoch, deleted_at FROM ledgers")
                .query()
                .listOfRows();
        assertThat(ledgers).hasSize(1);

        Map<String, Object> ledger = ledgers.get(0);
        UUID ledgerId = (UUID) ledger.get("id");
        assertThat(ledger.get("name")).isEqualTo("日常账本");
        assertThat(ledger.get("ledger_type")).isEqualTo("daily");
        assertThat(ledger.get("cover_key")).isEqualTo("cover_electric_blue");
        assertThat(ledger.get("is_initial")).isEqualTo(true);
        assertThat(((Number) ledger.get("ledger_version")).longValue()).isEqualTo(1L);
        assertThat(((Number) ledger.get("content_epoch")).longValue()).isEqualTo(1L);
        assertThat(ledger.get("deleted_at")).isNull();

        Map<String, Object> membership = jdbcClient.sql("""
                        SELECT role, status, membership_epoch, hidden_at
                        FROM ledger_members
                        WHERE ledger_id = :ledgerId AND user_id = :userId
                        """)
                .param("ledgerId", ledgerId)
                .param("userId", adminId)
                .query()
                .singleRow();
        assertThat(membership.get("role")).isEqualTo("owner");
        assertThat(membership.get("status")).isEqualTo("active");
        assertThat(((Number) membership.get("membership_epoch")).longValue()).isEqualTo(1L);
        assertThat(membership.get("hidden_at")).isNull();

        // Verify preset 2-level categories exist for both expense and income with intact hierarchy & ledger_seq
        Long expenseRoots = jdbcClient.sql(
                "SELECT COUNT(*) FROM categories WHERE ledger_id = :ledgerId AND kind = 'expense' AND parent_id IS NULL")
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();
        Long expenseChildren = jdbcClient.sql(
                "SELECT COUNT(*) FROM categories WHERE ledger_id = :ledgerId AND kind = 'expense' AND parent_id IS NOT NULL")
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();
        Long incomeRoots = jdbcClient.sql(
                "SELECT COUNT(*) FROM categories WHERE ledger_id = :ledgerId AND kind = 'income' AND parent_id IS NULL")
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();
        Long incomeChildren = jdbcClient.sql(
                "SELECT COUNT(*) FROM categories WHERE ledger_id = :ledgerId AND kind = 'income' AND parent_id IS NOT NULL")
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();

        assertThat(expenseRoots).isGreaterThanOrEqualTo(5L);
        assertThat(expenseChildren).isGreaterThanOrEqualTo(5L);
        assertThat(incomeRoots).isGreaterThanOrEqualTo(3L);
        assertThat(incomeChildren).isGreaterThanOrEqualTo(2L);

        // Verify zero level-3 nesting or cross-kind / cross-ledger parent references
        Long invalidHierarchy = jdbcClient.sql("""
                        SELECT COUNT(*)
                        FROM categories c
                        JOIN categories p ON c.parent_id = p.id
                        WHERE c.ledger_id = :ledgerId
                          AND (p.parent_id IS NOT NULL OR p.ledger_id <> c.ledger_id OR p.kind <> c.kind)
                        """)
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();
        assertThat(invalidHierarchy).isEqualTo(0L);

        Long totalCategories = expenseRoots + expenseChildren + incomeRoots + incomeChildren;
        Long ledgerSeq = jdbcClient.sql("SELECT current_seq FROM ledger_seq_counters WHERE ledger_id = :ledgerId")
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();
        Long maxCatSeq = jdbcClient.sql("SELECT MAX(last_seq) FROM categories WHERE ledger_id = :ledgerId")
                .param("ledgerId", ledgerId)
                .query(Long.class)
                .single();
        assertThat(ledgerSeq).isEqualTo(totalCategories);
        assertThat(maxCatSeq).isEqualTo(totalCategories);

        // 2. Simulate repeated restarts: runner MUST be completely idempotent
        bootstrapAdminRunner.run(null);
        bootstrapAdminRunner.run(null);

        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM users").query(Long.class).single()).isEqualTo(1L);
        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM ledgers").query(Long.class).single()).isEqualTo(1L);
        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM categories WHERE ledger_id = :ledgerId")
                .param("ledgerId", ledgerId).query(Long.class).single()).isEqualTo(totalCategories);
        assertThat(jdbcClient.sql("SELECT id FROM users").query(UUID.class).single()).isEqualTo(adminId);
        assertThat(jdbcClient.sql("SELECT id FROM ledgers").query(UUID.class).single()).isEqualTo(ledgerId);
    }
}
