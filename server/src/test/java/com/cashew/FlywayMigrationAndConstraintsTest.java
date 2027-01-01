package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.flywaydb.core.Flyway;
import org.flywaydb.core.api.output.MigrateResult;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;

import javax.sql.DataSource;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class FlywayMigrationAndConstraintsTest extends AbstractIntegrationTest {

    @Autowired
    private DataSource dataSource;

    @Test
    void flywayV1CreatesAllCoreTablesAndSingletonAppMeta() {
        List<String> tables = jdbcClient.sql("""
                        SELECT table_name
                        FROM information_schema.tables
                        WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
                        """)
                .query(String.class)
                .list();

        assertThat(tables).contains(
                "app_meta",
                "users",
                "refresh_tokens",
                "registration_invite_codes",
                "ledgers",
                "ledger_members",
                "categories",
                "accounts",
                "transactions",
                "user_seq_counters",
                "ledger_seq_counters",
                "ledger_invite_codes",
                "online_command_idempotency"
        );

        Map<String, Object> meta = jdbcClient.sql("SELECT singleton_id, instance_id, sync_epoch, auth_epoch FROM app_meta")
                .query()
                .singleRow();
        assertThat(((Number) meta.get("singleton_id")).intValue()).isEqualTo(1);
        assertThat(meta.get("instance_id")).isInstanceOf(UUID.class);
        assertThat(((Number) meta.get("sync_epoch")).longValue()).isEqualTo(1L);
        assertThat(((Number) meta.get("auth_epoch")).longValue()).isEqualTo(1L);

        assertThatThrownBy(() -> jdbcClient.sql(
                "INSERT INTO app_meta (singleton_id, instance_id, sync_epoch, auth_epoch) VALUES (2, gen_random_uuid(), 1, 1)")
                .update())
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void categoriesUniqueNullsNotDistinctRejectsDuplicateRootCategoriesInRealPg16() {
        UUID ledgerId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO ledgers (id, name, ledger_type, cover_key, is_initial, ledger_version, content_epoch)
                VALUES (:id, '测试账本', 'daily', 'cover_electric_blue', true, 1, 1)
                """)
                .param("id", ledgerId)
                .update();

        UUID rootCatId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', NULL, '餐饮', 'food_dining', 1, 1)
                """)
                .param("id", rootCatId)
                .param("ledgerId", ledgerId)
                .update();

        // Duplicate level-1 category (parent_id IS NULL) in same ledger & kind MUST fail via PG 16 NULLS NOT DISTINCT
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', NULL, '餐饮', 'food_dining', 2, 2)
                """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Same name under different kind ('income') MUST succeed
        jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'income', NULL, '餐饮', 'food_dining', 1, 3)
                """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .update();

        // Duplicate level-2 category under same parent MUST fail
        UUID childId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', :parentId, '外卖', 'food_delivery', 1, 4)
                """)
                .param("id", childId)
                .param("ledgerId", ledgerId)
                .param("parentId", rootCatId)
                .update();

        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', :parentId, '外卖', 'food_delivery', 2, 5)
                """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .param("parentId", rootCatId)
                .update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Soft-deleting the first root category releases the active unique slot
        jdbcClient.sql("UPDATE categories SET deleted_at = NOW() WHERE id = :id")
                .param("id", rootCatId)
                .update();

        jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', NULL, '餐饮', 'food_dining', 3, 6)
                """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .update();
    }

    @Test
    void v15AddsSelectivePartialIndexesForRetentionCleanup() {
        String refreshIndex = jdbcClient.sql("""
                        SELECT indexdef
                        FROM pg_indexes
                        WHERE schemaname = 'public'
                          AND indexname = 'idx_refresh_tokens_revoked_at'
                        """)
                .query(String.class)
                .optional()
                .orElse(null);
        assertThat(refreshIndex)
                .isNotNull()
                .contains("(revoked_at)")
                .containsIgnoringCase("WHERE (revoked_at IS NOT NULL)");

        String syncIndex = jdbcClient.sql("""
                        SELECT indexdef
                        FROM pg_indexes
                        WHERE schemaname = 'public'
                          AND indexname = 'idx_sync_rounds_invalidated_at'
                        """)
                .query(String.class)
                .optional()
                .orElse(null);
        assertThat(syncIndex)
                .isNotNull()
                .contains("(invalidated_at)")
                .containsIgnoringCase("WHERE (invalidated_at IS NOT NULL)");
    }

    @Test
    void usersEmailUniquenessIsNormalizedAndCaseInsensitive() {
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, 'alice@example.com', '{bcrypt}dummyhash', 'Alice', false)
                """)
                .param("id", UUID.randomUUID())
                .update();

        // Duplicate lowercase email fails
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, 'alice@example.com', '{bcrypt}dummyhash', 'Alice2', false)
                """)
                .param("id", UUID.randomUUID())
                .update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Non-normalized uppercase email fails CHECK constraint
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, 'Bob@Example.com', '{bcrypt}dummyhash', 'Bob', false)
                """)
                .param("id", UUID.randomUUID())
                .update())
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void categoriesV12AllowsCustomDataUriAndRejectsOverlongBuiltInIcon() {
        UUID ledgerId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO ledgers (id, name, ledger_type, cover_key, is_initial, ledger_version, content_epoch)
                VALUES (:id, '图标测试账本', 'daily', 'cover_electric_blue', true, 1, 1)
                """)
                .param("id", ledgerId)
                .update();

        // V12: custom uploaded data:image/ Data URI (>64 chars, <=65536 chars) is allowed;
        // non-data-URI icon >64 chars is rejected by chk_categories_icon_len.
        String customDataUri = "data:image/png;base64," + "A".repeat(120);
        jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', NULL, '宠物', :icon, 3, 3)
                """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .param("icon", customDataUri)
                .update();

        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', NULL, '超长图标名', :icon, 4, 4)
                """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .param("icon", "x".repeat(65))
                .update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // V14: SVG data-URI is rejected at DB level
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                VALUES (:id, :ledgerId, 'expense', NULL, '恶意SVG', :icon, 5, 5)
                """)
                .param("id", UUID.randomUUID())
                .param("ledgerId", ledgerId)
                .param("icon", "data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=")
                .update())
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void flywayMigratesEmptySchemaAndUpgradesIncrementallyPreservingExistingData() {
        String testSchema = "flyway_upgrade_test";
        jdbcClient.sql("DROP SCHEMA IF EXISTS " + testSchema + " CASCADE").update();
        jdbcClient.sql("CREATE SCHEMA " + testSchema).update();
        try {
            Flyway baseFlyway = Flyway.configure()
                    .dataSource(dataSource)
                    .schemas(testSchema)
                    .locations("classpath:db/migration")
                    .target("9")
                    .load();
            MigrateResult baseResult = baseFlyway.migrate();
            assertThat(baseResult.migrationsExecuted).isEqualTo(9);

            UUID userId = UUID.randomUUID();
            jdbcClient.sql("INSERT INTO " + testSchema + ".users (id, email, password_hash, nickname, is_admin) " +
                            "VALUES (:id, 'upgrade@example.com', '{bcrypt}hash', 'UpgradeUser', false)")
                    .param("id", userId)
                    .update();

            UUID legacyPrepaidId = UUID.randomUUID();
            UUID legacyCreditId = UUID.randomUUID();
            jdbcClient.sql("INSERT INTO " + testSchema + ".accounts " +
                            "(id, user_id, account_group, sub_type, icon_key, name, opening_balance_cent, account_balance_version, sort, last_seq) " +
                            "VALUES (:id, :uid, 'prepaid', 'transit_card', 'transit_card', '旧公交卡', 5000, 1, 0, 1)")
                    .param("id", legacyPrepaidId).param("uid", userId).update();
            jdbcClient.sql("INSERT INTO " + testSchema + ".accounts " +
                            "(id, user_id, account_group, sub_type, icon_key, name, opening_balance_cent, account_balance_version, sort, last_seq) " +
                            "VALUES (:id, :uid, 'credit', 'other_credit', 'other_credit', '旧信用账户', 0, 1, 1, 2)")
                    .param("id", legacyCreditId).param("uid", userId).update();

            Flyway upgradeFlyway = Flyway.configure()
                    .dataSource(dataSource)
                    .schemas(testSchema)
                    .locations("classpath:db/migration", "classpath:db/test_upgrade_migration")
                    .load();
            MigrateResult upgradeResult = upgradeFlyway.migrate();
            assertThat(upgradeResult.migrationsExecuted).isEqualTo(9);
            String nullable = jdbcClient.sql("SELECT is_nullable FROM information_schema.columns " +
                            "WHERE table_schema = :schema AND table_name = 'recurring_occurrence_log' " +
                            "AND column_name = 'current_transaction_id'")
                    .param("schema", testSchema).query(String.class).single();
            assertThat(nullable).isEqualTo("YES");
            assertThat(upgradeResult.targetSchemaVersion).isEqualTo("999");

            var migratedPrepaid = jdbcClient.sql("SELECT account_group, sub_type, icon_key FROM " + testSchema + ".accounts WHERE id = :id")
                    .param("id", legacyPrepaidId).query().singleRow();
            assertThat(migratedPrepaid.get("account_group")).isEqualTo("fund");
            assertThat(migratedPrepaid.get("sub_type")).isEqualTo("cash");
            assertThat(migratedPrepaid.get("icon_key")).isEqualTo("cash");

            var migratedCredit = jdbcClient.sql("SELECT account_group, sub_type, icon_key FROM " + testSchema + ".accounts WHERE id = :id")
                    .param("id", legacyCreditId).query().singleRow();
            assertThat(migratedCredit.get("account_group")).isEqualTo("credit");
            assertThat(migratedCredit.get("sub_type")).isEqualTo("credit_card");
            assertThat(migratedCredit.get("icon_key")).isEqualTo("bank_cmb");

            String survivingEmail = jdbcClient.sql("SELECT email FROM " + testSchema + ".users WHERE id = :id")
                    .param("id", userId)
                    .query(String.class)
                    .single();
            assertThat(survivingEmail).isEqualTo("upgrade@example.com");

            Long probeCount = jdbcClient.sql("SELECT COUNT(*) FROM " + testSchema + ".flyway_upgrade_probe")
                    .query(Long.class)
                    .single();
            assertThat(probeCount).isEqualTo(1L);
        } finally {
            jdbcClient.sql("DROP SCHEMA IF EXISTS " + testSchema + " CASCADE").update();
        }
    }

    @Test
    void accountsTableEnforcesUniqueActiveNamePerUserAndDomainChecks() {
        UUID userA = UUID.randomUUID();
        UUID userB = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, 'acc_a@example.com', '{bcrypt}hash', 'UserA', false)
                """).param("id", userA).update();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, 'acc_b@example.com', '{bcrypt}hash', 'UserB', false)
                """).param("id", userB).update();

        UUID acc1 = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, last_seq
                ) VALUES (
                    :id, :userId, 'fund', 'bank_card', 'bank_cmb', '招行储蓄卡',
                    true, 500000, DATE '2026-03-01',
                    1, 0, 1
                )
                """).param("id", acc1).param("userId", userA).update();

        // Duplicate active name for same user must fail
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, last_seq
                ) VALUES (
                    :id, :userId, 'fund', 'bank_card', 'bank_cmb', '招行储蓄卡',
                    true, 0, NULL,
                    1, 1, 2
                )
                """).param("id", UUID.randomUUID()).param("userId", userA).update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Same name for a different user succeeds
        jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, last_seq
                ) VALUES (
                    :id, :userId, 'fund', 'bank_card', 'bank_cmb', '招行储蓄卡',
                    true, 0, NULL,
                    1, 0, 1
                )
                """).param("id", UUID.randomUUID()).param("userId", userB).update();

        // Non-trimmed name fails CHECK constraint
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, last_seq
                ) VALUES (
                    :id, :userId, 'fund', 'cash', 'cash', ' 现金 ',
                    true, 0, NULL,
                    1, 2, 3
                )
                """).param("id", UUID.randomUUID()).param("userId", userA).update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Credit fields on non-credit account fail CHECK constraint
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, credit_limit_cent, last_seq
                ) VALUES (
                    :id, :userId, 'fund', 'cash', 'cash', '非法额度现金',
                    true, 0, NULL,
                    1, 2, 100000, 3
                )
                """).param("id", UUID.randomUUID()).param("userId", userA).update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Removed prepaid group / removed sub_type fail V11 CHECK constraints
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, last_seq
                ) VALUES (
                    :id, :userId, 'prepaid', 'transit_card', 'transit_card', '公交卡',
                    true, 0, NULL,
                    1, 2, 3
                )
                """).param("id", UUID.randomUUID()).param("userId", userA).update())
                .isInstanceOf(DataIntegrityViolationException.class);

        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, last_seq
                ) VALUES (
                    :id, :userId, 'fund', 'yuebao', 'yuebao', '余额宝',
                    true, 0, NULL,
                    1, 2, 3
                )
                """).param("id", UUID.randomUUID()).param("userId", userA).update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Soft-deleting releases the active name slot for the same user
        jdbcClient.sql("UPDATE accounts SET deleted_at = NOW() WHERE id = :id")
                .param("id", acc1).update();

        jdbcClient.sql("""
                INSERT INTO accounts (
                    id, user_id, account_group, sub_type, icon_key, name,
                    include_in_net_worth, opening_balance_cent, opening_effective_date,
                    account_balance_version, sort, last_seq
                ) VALUES (
                    :id, :userId, 'fund', 'bank_card', 'bank_cmb', '招行储蓄卡',
                    true, 0, NULL,
                    1, 2, 4
                )
                """).param("id", UUID.randomUUID()).param("userId", userA).update();
    }

    @Test
    void transactionsTableEnforcesAllFourFormsAndUniqueConstraintsInRealPg16() {
        UUID userId = UUID.randomUUID();
        UUID ledgerId = UUID.randomUUID();
        UUID acc1 = UUID.randomUUID();
        UUID acc2 = UUID.randomUUID();
        UUID expCatId = UUID.randomUUID();

        jdbcClient.sql("INSERT INTO users (id, email, password_hash, nickname, is_admin) VALUES (:id, 'tx@example.com', '{bcrypt}h', 'TxUser', false)")
                .param("id", userId).update();
        jdbcClient.sql("INSERT INTO ledgers (id, name, ledger_type, cover_key, is_initial, ledger_version, content_epoch) VALUES (:id, '日常账本', 'daily', 'cover_electric_blue', true, 1, 1)")
                .param("id", ledgerId).update();
        jdbcClient.sql("INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq) VALUES (:id, :lid, 'expense', NULL, '餐饮', 'food', 1, 1)")
                .param("id", expCatId).param("lid", ledgerId).update();
        jdbcClient.sql("""
                INSERT INTO accounts (id, user_id, account_group, sub_type, icon_key, name, opening_balance_cent, account_balance_version, sort, last_seq)
                VALUES (:id, :uid, 'fund', 'bank_card', 'bank_cmb', '卡A', 100000, 1, 0, 1)
                """).param("id", acc1).param("uid", userId).update();
        jdbcClient.sql("""
                INSERT INTO accounts (id, user_id, account_group, sub_type, icon_key, name, opening_balance_cent, account_balance_version, sort, last_seq)
                VALUES (:id, :uid, 'fund', 'alipay', 'alipay', '卡B', 50000, 1, 1, 2)
                """).param("id", acc2).param("uid", userId).update();

        // Form 1: Normal ledger expense succeeds
        UUID form1Id = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, category_id, source, biz_date, biz_time, created_by, last_seq)
                VALUES (:id, 'ledger', :uid, :lid, false, 'expense', 3500, :acc1, :cat, 'manual', DATE '2026-03-10', '12:30', :uid, 1)
                """).param("id", form1Id).param("uid", userId).param("lid", ledgerId).param("acc1", acc1).param("cat", expCatId).update();

        // Form 2: Exited member frozen history succeeds (author_detached=true, account_id=NULL)
        jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, category_id, source, biz_date, created_by, last_seq)
                VALUES (:id, 'ledger', :uid, :lid, true, 'expense', 2000, NULL, :cat, 'manual', DATE '2026-03-11', :uid, 2)
                """).param("id", UUID.randomUUID()).param("uid", userId).param("lid", ledgerId).param("cat", expCatId).update();

        // Form 3: Personal transfer succeeds (scope='user', type='transfer', acc1 != acc2, category_id=NULL)
        jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, to_account_id, source, biz_date, created_by, last_seq)
                VALUES (:id, 'user', :uid, :lid, false, 'transfer', 10000, :acc1, :acc2, 'manual', DATE '2026-03-12', :uid, 3)
                """).param("id", UUID.randomUUID()).param("uid", userId).param("lid", ledgerId).param("acc1", acc1).param("acc2", acc2).update();

        // Form 4: Personal archive succeeds + unique index blocks duplicate (owner, origin_ledger, origin_transaction)
        jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, origin_ledger_id, origin_transaction_id, detached_ledger_name, detached_category_name, detached_at,
                    source, biz_date, created_by, last_seq)
                VALUES (:id, 'user', :uid, NULL, false, 'expense', 3500, :acc1, :lid, :origTx, '日常账本', '餐饮', NOW(),
                    'manual', DATE '2026-03-10', :uid, 4)
                """).param("id", UUID.randomUUID()).param("uid", userId).param("acc1", acc1).param("lid", ledgerId).param("origTx", form1Id).update();

        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, origin_ledger_id, origin_transaction_id, detached_ledger_name, detached_category_name, detached_at,
                    source, biz_date, created_by, last_seq)
                VALUES (:id, 'user', :uid, NULL, false, 'expense', 3500, :acc1, :lid, :origTx, '日常账本', '餐饮', NOW(),
                    'manual', DATE '2026-03-10', :uid, 5)
                """).param("id", UUID.randomUUID()).param("uid", userId).param("acc1", acc1).param("lid", ledgerId).param("origTx", form1Id).update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Same-account transfer MUST fail CHECK constraint
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, to_account_id, source, biz_date, created_by, last_seq)
                VALUES (:id, 'user', :uid, NULL, false, 'transfer', 1000, :acc1, :acc1, 'manual', DATE '2026-03-12', :uid, 6)
                """).param("id", UUID.randomUUID()).param("uid", userId).param("acc1", acc1).update())
                .isInstanceOf(DataIntegrityViolationException.class);

        // Amount <= 0 or > 99,999,999,999 MUST fail CHECK constraint
        assertThatThrownBy(() -> jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, category_id, source, biz_date, created_by, last_seq)
                VALUES (:id, 'ledger', :uid, :lid, false, 'expense', 0, :acc1, :cat, 'manual', DATE '2026-03-10', :uid, 7)
                """).param("id", UUID.randomUUID()).param("uid", userId).param("lid", ledgerId).param("acc1", acc1).param("cat", expCatId).update())
                .isInstanceOf(DataIntegrityViolationException.class);
    }
}
