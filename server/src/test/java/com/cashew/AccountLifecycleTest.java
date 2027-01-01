package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

class AccountLifecycleTest extends AbstractIntegrationTest {

    private record RegisteredUser(String accessToken, String userId, String instanceId, String syncEpoch) {}

    private RegisteredUser registerUser(String email, String nickname) throws Exception {
        // Seed an active registration invite directly for test user registration
        String adminEmail = "admin_" + UUID.randomUUID() + "@example.com";
        UUID adminId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, :email, '{bcrypt}dummy', 'Admin', true)
                """).param("id", adminId).param("email", adminEmail).update();
        String inviteCode = "INV-" + UUID.randomUUID().toString().substring(0, 8);
        jdbcClient.sql("""
                INSERT INTO registration_invite_codes (id, code, note, created_by)
                VALUES (:id, :code, 'test', :createdBy)
                """).param("id", UUID.randomUUID()).param("code", inviteCode).param("createdBy", adminId).update();

        HttpResponse<String> res = postJson("/api/v1/auth/register", bodyMap(
                "email", email,
                "password", "StrongPass!2026",
                "nickname", nickname,
                "invite_code", inviteCode
        ), null);
        assertThat(res.statusCode()).isEqualTo(201);
        JsonNode json = parseJson(res.body());
        return new RegisteredUser(
                json.get("access_token").asText(),
                json.get("user").get("id").asText(),
                json.get("instance_id").asText(),
                json.get("sync_epoch").asText()
        );
    }

    @Test
    void createTwoAccountGroupsEnforcesUniqueTrimmedNameAndUserIsolation() throws Exception {
        RegisteredUser alice = registerUser("alice_acc@example.com", "Alice");
        RegisteredUser bob = registerUser("bob_acc@example.com", "Bob");

        UUID fundId = UUID.randomUUID();
        HttpResponse<String> createFund = postJson("/api/v1/accounts", bodyMap(
                "id", fundId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", "  招行储蓄卡  ",
                "note", "工资卡",
                "include_in_net_worth", true,
                "opening_balance_cent", 500000L,
                "opening_effective_date", "2026-03-01",
                "sort", 1
        ), alice.accessToken());
        assertThat(createFund.statusCode()).isEqualTo(201);
        JsonNode fundDto = validateResponse(createFund, "AccountDto");
        assertThat(fundDto.get("name").asText()).isEqualTo("招行储蓄卡");
        assertThat(fundDto.get("account_balance_version").asText()).isEqualTo("1");
        assertThat(fundDto.get("last_seq").asText()).isEqualTo("1");
        assertThat(fundDto.get("opening_effective_date").asText()).isEqualTo("2026-03-01");

        UUID creditId = UUID.randomUUID();
        HttpResponse<String> createCredit = postJson("/api/v1/accounts", bodyMap(
                "id", creditId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "credit",
                "sub_type", "credit_card",
                "icon_key", "bank_cmb",
                "name", "招行信用卡",
                "note", null,
                "include_in_net_worth", true,
                "opening_balance_cent", -20000L,
                "opening_effective_date", "2026-03-01",
                "sort", 2,
                "credit_limit_cent", 5000000L,
                "statement_day", 5,
                "due_day_rule", Map.of("rule_type", "fixed_day", "value", 25),
                "statement_day_inclusion", "previous_cycle"
        ), alice.accessToken());
        assertThat(createCredit.statusCode()).isEqualTo(201);
        JsonNode creditDto = validateResponse(createCredit, "AccountDto");
        assertThat(creditDto.get("debt_baseline_state").asText()).isEqualTo("pending_split");
        assertThat(creditDto.get("last_seq").asText()).isEqualTo("2");

        UUID huabeiId = UUID.randomUUID();
        HttpResponse<String> createHuabei = postJson("/api/v1/accounts", bodyMap(
                "id", huabeiId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "credit",
                "sub_type", "huabei",
                "icon_key", "huabei",
                "name", "蚂蚁花呗",
                "note", null,
                "include_in_net_worth", false,
                "opening_balance_cent", 0L,
                "opening_effective_date", null,
                "sort", 3
        ), alice.accessToken());
        assertThat(createHuabei.statusCode()).isEqualTo(201);
        JsonNode huabeiDto = validateResponse(createHuabei, "AccountDto");
        assertThat(huabeiDto.get("include_in_net_worth").asBoolean()).isFalse();
        assertThat(huabeiDto.get("opening_effective_date").isNull()).isTrue();
        assertThat(huabeiDto.get("last_seq").asText()).isEqualTo("3");

        // Removed account groups/sub_types are rejected with 400 VALIDATION_FAILED
        HttpResponse<String> removedPrepaid = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "prepaid",
                "sub_type", "transit_card",
                "icon_key", "transit_card",
                "name", "羊城通",
                "include_in_net_worth", false,
                "opening_balance_cent", 0L,
                "opening_effective_date", null
        ), alice.accessToken());
        assertThat(removedPrepaid.statusCode()).isEqualTo(400);
        assertThat(validateResponse(removedPrepaid, "ErrorResponse").get("error_code").asText())
                .isEqualTo("VALIDATION_FAILED");

        HttpResponse<String> removedFundSubType = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "yuebao",
                "icon_key", "yuebao",
                "name", "余额宝账户",
                "include_in_net_worth", true,
                "opening_balance_cent", 0L,
                "opening_effective_date", null
        ), alice.accessToken());
        assertThat(removedFundSubType.statusCode()).isEqualTo(400);
        assertThat(validateResponse(removedFundSubType, "ErrorResponse").get("error_code").asText())
                .isEqualTo("VALIDATION_FAILED");

        HttpResponse<String> removedCreditSubType = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "credit",
                "sub_type", "other_credit",
                "icon_key", "other_credit",
                "name", "其他信用账户",
                "include_in_net_worth", true,
                "opening_balance_cent", 0L,
                "opening_effective_date", null
        ), alice.accessToken());
        assertThat(removedCreditSubType.statusCode()).isEqualTo(400);
        assertThat(validateResponse(removedCreditSubType, "ErrorResponse").get("error_code").asText())
                .isEqualTo("VALIDATION_FAILED");

        // Duplicate trimmed name for Alice is rejected with 409 ACCOUNT_NAME_CONFLICT
        HttpResponse<String> dupRes = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "cash",
                "icon_key", "cash",
                "name", "招行储蓄卡",
                "include_in_net_worth", true,
                "opening_balance_cent", 0L,
                "opening_effective_date", null
        ), alice.accessToken());
        assertThat(dupRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(dupRes, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ACCOUNT_NAME_CONFLICT");

        // Bob can create an account with the exact same name, and cannot see or touch Alice's accounts
        HttpResponse<String> bobCreate = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", bob.instanceId(),
                "sync_epoch", bob.syncEpoch(),
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", "招行储蓄卡",
                "include_in_net_worth", true,
                "opening_balance_cent", 0L,
                "opening_effective_date", null
        ), bob.accessToken());
        assertThat(bobCreate.statusCode()).isEqualTo(201);

        HttpResponse<String> bobList = get("/api/v1/accounts", bob.accessToken());
        assertThat(bobList.statusCode()).isEqualTo(200);
        JsonNode bobAccounts = validateResponse(bobList, "AccountListResponse").get("accounts");
        assertThat(bobAccounts).hasSize(1);

        HttpResponse<String> bobPatchAlice = patchJson("/api/v1/accounts/" + fundId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", bob.instanceId(),
                "sync_epoch", bob.syncEpoch(),
                "base_seq", "1",
                "name", "盗改",
                "icon_key", "cash",
                "include_in_net_worth", true,
                "opening_balance_cent", 0L,
                "opening_effective_date", null,
                "sort", 1
        ), bob.accessToken());
        assertThat(bobPatchAlice.statusCode()).isEqualTo(404);
        assertThat(validateResponse(bobPatchAlice, "ErrorResponse").get("error_code").asText())
                .isEqualTo("RESOURCE_NOT_FOUND");

        // Soft-deleting Alice's unreferenced huabei account releases its name slot
        HttpResponse<String> deleteHuabei = deleteJson("/api/v1/accounts/" + huabeiId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "3"
        ), alice.accessToken());
        assertThat(deleteHuabei.statusCode()).isEqualTo(200);
        JsonNode deletedDto = validateResponse(deleteHuabei, "AccountDto");
        assertThat(deletedDto.get("deleted_at").isNull()).isFalse();
        assertThat(deletedDto.get("last_seq").asText()).isEqualTo("4");

        // Reuse "蚂蚁花呗" after soft-delete succeeds
        HttpResponse<String> reuseName = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "credit",
                "sub_type", "huabei",
                "icon_key", "huabei",
                "name", "蚂蚁花呗",
                "include_in_net_worth", true,
                "opening_balance_cent", 0L,
                "opening_effective_date", null
        ), alice.accessToken());
        assertThat(reuseName.statusCode()).isEqualTo(201);
    }

    @Test
    void openingEffectiveDatePreservesClientOfflineBizDateAndRejectsNonNullForZeroBalance() throws Exception {
        // Server clock is 2026-03-12 10:00+08:00 (2026-03-12T02:00:00Z)
        mutableClock.freezeAt(Instant.parse("2026-03-12T02:00:00Z"));
        RegisteredUser alice = registerUser("alice_date@example.com", "Alice");

        // Zero-balance with non-null opening_effective_date MUST be rejected
        HttpResponse<String> badZero = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "cash",
                "icon_key", "cash",
                "name", "非法零余额",
                "include_in_net_worth", true,
                "opening_balance_cent", 0L,
                "opening_effective_date", "2026-03-10"
        ), alice.accessToken());
        assertThat(badZero.statusCode()).isEqualTo(400);
        assertThat(validateResponse(badZero, "ErrorResponse").get("error_code").asText())
                .isEqualTo("OPENING_EFFECTIVE_DATE_VIOLATION");

        // Non-zero offline account created on 2026-03-10, uploaded on 2026-03-12 -> preserves 2026-03-10!
        HttpResponse<String> offlineNonZero = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "alipay",
                "icon_key", "alipay",
                "name", "离线支付宝",
                "include_in_net_worth", true,
                "opening_balance_cent", 100000L,
                "opening_effective_date", "2026-03-10"
        ), alice.accessToken());
        assertThat(offlineNonZero.statusCode()).isEqualTo(201);
        JsonNode offlineDto = validateResponse(offlineNonZero, "AccountDto");
        assertThat(offlineDto.get("opening_effective_date").asText()).isEqualTo("2026-03-10");

        // Non-zero online account without explicit date -> defaults to server Asia/Shanghai biz_date 2026-03-12
        HttpResponse<String> onlineNonZero = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "wechat",
                "icon_key", "wechat",
                "name", "在线微信",
                "include_in_net_worth", true,
                "opening_balance_cent", 50000L,
                "opening_effective_date", null
        ), alice.accessToken());
        assertThat(onlineNonZero.statusCode()).isEqualTo(201);
        JsonNode onlineDto = validateResponse(onlineNonZero, "AccountDto");
        assertThat(onlineDto.get("opening_effective_date").asText()).isEqualTo("2026-03-12");
    }

    @Test
    void metadataEditDoesNotBumpAccountBalanceVersionWhileOpeningBalanceEditDoes() throws Exception {
        RegisteredUser alice = registerUser("alice_ver@example.com", "Alice");
        UUID accountId = UUID.randomUUID();

        HttpResponse<String> createRes = postJson("/api/v1/accounts", bodyMap(
                "id", accountId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", "招行卡",
                "note", "旧备注",
                "include_in_net_worth", true,
                "opening_balance_cent", 100000L,
                "opening_effective_date", "2026-03-10",
                "sort", 1
        ), alice.accessToken());
        assertThat(createRes.statusCode()).isEqualTo(201);
        JsonNode created = validateResponse(createRes, "AccountDto");
        assertThat(created.get("last_seq").asText()).isEqualTo("1");
        assertThat(created.get("account_balance_version").asText()).isEqualTo("1");

        // Edit name + note + include_in_net_worth ONLY -> last_seq=2, account_balance_version stays 1!
        HttpResponse<String> metaEdit = patchJson("/api/v1/accounts/" + accountId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "1",
                "name", "招行主卡",
                "icon_key", "bank_cmb",
                "note", "新备注",
                "include_in_net_worth", false,
                "opening_balance_cent", 100000L,
                "opening_effective_date", "2026-03-10",
                "sort", 2
        ), alice.accessToken());
        assertThat(metaEdit.statusCode()).isEqualTo(200);
        JsonNode afterMeta = validateResponse(metaEdit, "AccountDto");
        assertThat(afterMeta.get("name").asText()).isEqualTo("招行主卡");
        assertThat(afterMeta.get("note").asText()).isEqualTo("新备注");
        assertThat(afterMeta.get("include_in_net_worth").asBoolean()).isFalse();
        assertThat(afterMeta.get("last_seq").asText()).isEqualTo("2");
        assertThat(afterMeta.get("account_balance_version").asText()).isEqualTo("1");

        // Stale base_seq = 1 rejected with 409 BASE_SEQ_CONFLICT
        HttpResponse<String> staleEdit = patchJson("/api/v1/accounts/" + accountId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "1",
                "name", "过期修改",
                "icon_key", "bank_cmb",
                "note", "x",
                "include_in_net_worth", false,
                "opening_balance_cent", 100000L,
                "opening_effective_date", "2026-03-10",
                "sort", 2
        ), alice.accessToken());
        assertThat(staleEdit.statusCode()).isEqualTo(409);
        assertThat(validateResponse(staleEdit, "ErrorResponse").get("error_code").asText())
                .isEqualTo("BASE_SEQ_CONFLICT");

        // Edit opening_balance_cent (100000 -> 120000) & shift opening_effective_date back to 2026-03-01
        // -> last_seq=3 AND account_balance_version=2!
        HttpResponse<String> balanceEdit = patchJson("/api/v1/accounts/" + accountId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "2",
                "name", "招行主卡",
                "icon_key", "bank_cmb",
                "note", "新备注",
                "include_in_net_worth", false,
                "opening_balance_cent", 120000L,
                "opening_effective_date", "2026-03-01",
                "sort", 2
        ), alice.accessToken());
        assertThat(balanceEdit.statusCode()).isEqualTo(200);
        JsonNode afterBalance = validateResponse(balanceEdit, "AccountDto");
        assertThat(afterBalance.get("opening_balance_cent").asLong()).isEqualTo(120000L);
        assertThat(afterBalance.get("opening_effective_date").asText()).isEqualTo("2026-03-01");
        assertThat(afterBalance.get("last_seq").asText()).isEqualTo("3");
        assertThat(afterBalance.get("account_balance_version").asText()).isEqualTo("2");
    }

    @Test
    void referencedAccountBlocksSoftDeleteAllowsArchiveAndBlocksIllegalForwardDateShift() throws Exception {
        RegisteredUser alice = registerUser("alice_ref@example.com", "Alice");
        UUID accountId = UUID.randomUUID();

        HttpResponse<String> createRes = postJson("/api/v1/accounts", bodyMap(
                "id", accountId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", "已用招行卡",
                "include_in_net_worth", true,
                "opening_balance_cent", 120000L,
                "opening_effective_date", "2026-03-01",
                "sort", 1
        ), alice.accessToken());
        assertThat(createRes.statusCode()).isEqualTo(201);

        // Insert a real V3 ledger expense transaction referencing this account on 2026-03-05
        UUID ledgerId = jdbcClient.sql("""
                SELECT ledger_id FROM ledger_members WHERE user_id = :uid AND status = 'active' LIMIT 1
                """).param("uid", UUID.fromString(alice.userId())).query(UUID.class).single();
        UUID expCatId = jdbcClient.sql("""
                SELECT id FROM categories WHERE ledger_id = :lid AND kind = 'expense' LIMIT 1
                """).param("lid", ledgerId).query(UUID.class).single();
        jdbcClient.sql("""
                INSERT INTO transactions (
                    id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, category_id, source, biz_date, created_by, last_seq
                ) VALUES (
                    :txId, 'ledger', :uid, :lid, false, 'expense', 3500,
                    :accId, :catId, 'manual', DATE '2026-03-05', :uid, 1
                )
                """)
                .param("txId", UUID.randomUUID())
                .param("uid", UUID.fromString(alice.userId()))
                .param("lid", ledgerId)
                .param("accId", accountId)
                .param("catId", expCatId)
                .update();

        // Moving opening_effective_date later than 2026-03-05 (to 2026-03-06) MUST fail with OPENING_EFFECTIVE_DATE_VIOLATION
        HttpResponse<String> illegalForwardShift = patchJson("/api/v1/accounts/" + accountId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "1",
                "name", "已用招行卡",
                "icon_key", "bank_cmb",
                "include_in_net_worth", true,
                "opening_balance_cent", 120000L,
                "opening_effective_date", "2026-03-06",
                "sort", 1
        ), alice.accessToken());
        assertThat(illegalForwardShift.statusCode()).isEqualTo(409);
        assertThat(validateResponse(illegalForwardShift, "ErrorResponse").get("error_code").asText())
                .isEqualTo("OPENING_EFFECTIVE_DATE_VIOLATION");

        // Soft-deleting a referenced account MUST fail with 409 ENTITY_REFERENCED_ARCHIVE_ONLY
        HttpResponse<String> deleteRef = deleteJson("/api/v1/accounts/" + accountId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "1"
        ), alice.accessToken());
        assertThat(deleteRef.statusCode()).isEqualTo(409);
        assertThat(validateResponse(deleteRef, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ENTITY_REFERENCED_ARCHIVE_ONLY");

        // Archiving the referenced account succeeds
        HttpResponse<String> archiveRes = postJson("/api/v1/accounts/" + accountId + "/archive", bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "1"
        ), alice.accessToken());
        assertThat(archiveRes.statusCode()).isEqualTo(200);
        JsonNode archived = validateResponse(archiveRes, "AccountDto");
        assertThat(archived.get("archived_at").isNull()).isFalse();
        assertThat(archived.get("last_seq").asText()).isEqualTo("2");
        assertThat(archived.get("account_balance_version").asText()).isEqualTo("1");

        // Changing opening balance on an archived account is rejected with 409 ACCOUNT_ARCHIVED
        HttpResponse<String> editArchivedBalance = patchJson("/api/v1/accounts/" + accountId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "2",
                "name", "已用招行卡",
                "icon_key", "bank_cmb",
                "include_in_net_worth", true,
                "opening_balance_cent", 150000L,
                "opening_effective_date", "2026-03-01",
                "sort", 1
        ), alice.accessToken());
        assertThat(editArchivedBalance.statusCode()).isEqualTo(409);
        assertThat(validateResponse(editArchivedBalance, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ACCOUNT_ARCHIVED");

        // Restoring the archived account clears archived_at and allows balance edits again
        HttpResponse<String> unarchiveRes = postJson("/api/v1/accounts/" + accountId + "/unarchive", bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "2"
        ), alice.accessToken());
        assertThat(unarchiveRes.statusCode()).isEqualTo(200);
        JsonNode unarchived = validateResponse(unarchiveRes, "AccountDto");
        assertThat(unarchived.get("archived_at").isNull()).isTrue();
        assertThat(unarchived.get("last_seq").asText()).isEqualTo("3");
        assertThat(unarchived.get("account_balance_version").asText()).isEqualTo("1");
    }

    @Test
    void softDeleteBlockedWhenReferencedByAdjustmentSavingPlanOrRecurringTask() throws Exception {
        RegisteredUser alice = registerUser("alice_ref_all@example.com", "Alice");

        UUID accAdj = UUID.randomUUID();
        UUID accPlan = UUID.randomUUID();
        UUID accRec = UUID.randomUUID();
        for (Map.Entry<UUID, String> entry : Map.of(
                accAdj, "有对账账户",
                accPlan, "有计划账户",
                accRec, "有周期账户"
        ).entrySet()) {
            HttpResponse<String> r = postJson("/api/v1/accounts", bodyMap(
                    "id", entry.getKey().toString(),
                    "mutation_id", UUID.randomUUID().toString(),
                    "instance_id", alice.instanceId(),
                    "sync_epoch", alice.syncEpoch(),
                    "account_group", "fund",
                    "sub_type", "cash",
                    "icon_key", "cash",
                    "name", entry.getValue(),
                    "include_in_net_worth", true,
                    "opening_balance_cent", 0L,
                    "opening_effective_date", null
            ), alice.accessToken());
            assertThat(r.statusCode()).isEqualTo(201);
        }

        // Fetch current seqs
        HttpResponse<String> listRes = get("/api/v1/accounts", alice.accessToken());
        JsonNode accounts = parseJson(listRes.body()).get("accounts");
        Map<String, String> seqById = new java.util.HashMap<>();
        for (JsonNode a : accounts) {
            seqById.put(a.get("id").asText(), a.get("last_seq").asText());
        }

        jdbcClient.sql("""
                INSERT INTO account_adjustments (
                    id, user_id, account_id, delta_cent, target_balance_cent,
                    effective_date, baseline_account_version, last_seq
                ) VALUES (:id, :uid, :accId, 100, 100, DATE '2026-03-04', 1, 1)
                """).param("id", UUID.randomUUID()).param("uid", UUID.fromString(alice.userId()))
                .param("accId", accAdj).update();
        jdbcClient.sql("""
                INSERT INTO saving_plans (
                    id, user_id, name, icon, target_amount_cent, account_id, start_date, status, last_seq
                ) VALUES (:id, :uid, '测试计划', 'compass', 100000, :accId, DATE '2026-03-01', 'active', 2)
                """).param("id", UUID.randomUUID()).param("uid", UUID.fromString(alice.userId()))
                .param("accId", accPlan).update();
        jdbcClient.sql("""
                INSERT INTO recurring_tasks (id, user_id, name, txn_template, rule, start_date, enabled, last_seq)
                VALUES (:id, :uid, '定期', CAST(:tpl AS jsonb), '{"frequency":"daily"}', DATE '2026-03-04', false, 3)
                """).param("uid", UUID.fromString(alice.userId()))
                .param("id", UUID.randomUUID())
                .param("tpl", "{\"type\":\"expense\",\"account_id\":\"" + accRec + "\"}")
                .update();

        for (UUID accId : new UUID[]{accAdj, accPlan, accRec}) {
            HttpResponse<String> del = deleteJson("/api/v1/accounts/" + accId, bodyMap(
                    "mutation_id", UUID.randomUUID().toString(),
                    "instance_id", alice.instanceId(),
                    "sync_epoch", alice.syncEpoch(),
                    "base_seq", seqById.get(accId.toString())
            ), alice.accessToken());
            assertThat(del.statusCode()).isEqualTo(409);
            assertThat(validateResponse(del, "ErrorResponse").get("error_code").asText())
                    .isEqualTo("ENTITY_REFERENCED_ARCHIVE_ONLY");
        }
    }

    @Test
    void creditOpeningBilledDebtIsInitializationInputAndGuardedAgainstConcurrentBookkeeping() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-12T02:00:00Z"));
        RegisteredUser alice = registerUser("alice_init@example.com", "Alice");
        UUID cardId = UUID.randomUUID();

        // 1. Opening billed debt is accepted at creation -> confirmed first-statement baseline (2026-03-05)
        HttpResponse<String> createRes = postJson("/api/v1/accounts", bodyMap(
                "id", cardId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "credit",
                "sub_type", "credit_card",
                "icon_key", "bank_cmb",
                "name", "建户确认卡",
                "include_in_net_worth", true,
                "opening_balance_cent", -100000L,
                "opening_effective_date", "2026-03-06",
                "statement_day", 5,
                "due_day_rule", Map.of("rule_type", "fixed_day", "value", 25),
                "statement_day_inclusion", "previous_cycle",
                "opening_billed_debt_cent", 80000L,
                "sort", 0
        ), alice.accessToken());
        assertThat(createRes.statusCode()).isEqualTo(201);
        JsonNode created = validateResponse(createRes, "AccountDto");
        assertThat(created.get("debt_baseline_state").asText()).isEqualTo("confirmed");
        assertThat(created.get("baseline_statement_date").asText()).isEqualTo("2026-03-05");
        assertThat(created.get("opening_billed_debt_cent").asLong()).isEqualTo(80000L);

        // 2. Billed debt above total opening debt is rejected
        HttpResponse<String> overBilled = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "account_group", "credit",
                "sub_type", "credit_card",
                "icon_key", "bank_cmb",
                "name", "超额已出账卡",
                "include_in_net_worth", true,
                "opening_balance_cent", -10000L,
                "opening_effective_date", "2026-03-06",
                "opening_billed_debt_cent", 20000L
        ), alice.accessToken());
        assertThat(overBilled.statusCode()).isEqualTo(400);
        assertThat(validateResponse(overBilled, "ErrorResponse").get("error_code").asText())
                .isEqualTo("INVALID_OPENING_BILLED_DEBT");

        // 3. Pre-bookkeeping opening edit is an initialization edit guarded by balance version
        HttpResponse<String> raise = patchJson("/api/v1/accounts/" + cardId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "1",
                "name", "建户确认卡",
                "icon_key", "bank_cmb",
                "include_in_net_worth", true,
                "opening_balance_cent", -120000L,
                "sort", 0,
                "statement_day", 5,
                "due_day_rule", Map.of("rule_type", "fixed_day", "value", 25),
                "statement_day_inclusion", "previous_cycle",
                "initialization_only", true,
                "expected_account_balance_version", "1"
        ), alice.accessToken());
        assertThat(raise.statusCode()).isEqualTo(200);
        JsonNode afterRaise = validateResponse(raise, "AccountDto");
        assertThat(afterRaise.get("opening_balance_cent").asLong()).isEqualTo(-120000L);
        assertThat(afterRaise.get("debt_baseline_state").asText()).isEqualTo("confirmed");
        assertThat(afterRaise.get("opening_billed_debt_cent").asLong()).isEqualTo(80000L);
        assertThat(afterRaise.get("baseline_statement_date").asText()).isEqualTo("2026-03-05");
        assertThat(afterRaise.get("account_balance_version").asText()).isEqualTo("2");

        // 4. Stale expected version is rejected even before any bookkeeping record exists
        HttpResponse<String> stale = patchJson("/api/v1/accounts/" + cardId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "2",
                "name", "建户确认卡",
                "icon_key", "bank_cmb",
                "include_in_net_worth", true,
                "opening_balance_cent", -110000L,
                "sort", 0,
                "statement_day", 5,
                "due_day_rule", Map.of("rule_type", "fixed_day", "value", 25),
                "statement_day_inclusion", "previous_cycle",
                "initialization_only", true,
                "expected_account_balance_version", "1"
        ), alice.accessToken());
        assertThat(stale.statusCode()).isEqualTo(409);
        assertThat(validateResponse(stale, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ACCOUNT_BALANCE_VERSION_MISMATCH");

        // 5. Shrinking debt below the confirmed billed amount resets the split to pending
        HttpResponse<String> shrink = patchJson("/api/v1/accounts/" + cardId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "2",
                "name", "建户确认卡",
                "icon_key", "bank_cmb",
                "include_in_net_worth", true,
                "opening_balance_cent", -60000L,
                "sort", 0,
                "statement_day", 5,
                "due_day_rule", Map.of("rule_type", "fixed_day", "value", 25),
                "statement_day_inclusion", "previous_cycle",
                "initialization_only", true,
                "expected_account_balance_version", "2"
        ), alice.accessToken());
        assertThat(shrink.statusCode()).isEqualTo(200);
        JsonNode afterShrink = validateResponse(shrink, "AccountDto");
        assertThat(afterShrink.get("debt_baseline_state").asText()).isEqualTo("pending_split");
        assertThat(afterShrink.get("opening_billed_debt_cent").isNull()).isTrue();
        assertThat(afterShrink.get("baseline_statement_date").isNull()).isTrue();

        // 6. A real bookkeeping record blocks initialization-only edits
        UUID ledgerId = jdbcClient.sql("""
                SELECT ledger_id FROM ledger_members WHERE user_id = :uid AND status = 'active' LIMIT 1
                """).param("uid", UUID.fromString(alice.userId())).query(UUID.class).single();
        UUID expCatId = jdbcClient.sql("""
                SELECT id FROM categories WHERE ledger_id = :lid AND kind = 'expense' LIMIT 1
                """).param("lid", ledgerId).query(UUID.class).single();
        jdbcClient.sql("""
                INSERT INTO transactions (
                    id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, category_id, source, biz_date, created_by, last_seq
                ) VALUES (
                    :txId, 'ledger', :uid, :lid, false, 'expense', 3500,
                    :accId, :catId, 'manual', DATE '2026-03-10', :uid, 1
                )
                """)
                .param("txId", UUID.randomUUID())
                .param("uid", UUID.fromString(alice.userId()))
                .param("lid", ledgerId)
                .param("accId", cardId)
                .param("catId", expCatId)
                .update();
        HttpResponse<String> blocked = patchJson("/api/v1/accounts/" + cardId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "3",
                "name", "建户确认卡",
                "icon_key", "bank_cmb",
                "include_in_net_worth", true,
                "opening_balance_cent", -50000L,
                "sort", 0,
                "statement_day", 5,
                "due_day_rule", Map.of("rule_type", "fixed_day", "value", 25),
                "statement_day_inclusion", "previous_cycle",
                "initialization_only", true,
                "expected_account_balance_version", "3"
        ), alice.accessToken());
        assertThat(blocked.statusCode()).isEqualTo(409);
        assertThat(validateResponse(blocked, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ACCOUNT_BALANCE_VERSION_MISMATCH");

        // 7. Booked accounts still allow historical opening shifts when the guard flag is absent
        HttpResponse<String> legacy = patchJson("/api/v1/accounts/" + cardId, bodyMap(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", "3",
                "name", "建户确认卡",
                "icon_key", "bank_cmb",
                "include_in_net_worth", true,
                "opening_balance_cent", -50000L,
                "sort", 0,
                "statement_day", 5,
                "due_day_rule", Map.of("rule_type", "fixed_day", "value", 25),
                "statement_day_inclusion", "previous_cycle"
        ), alice.accessToken());
        assertThat(legacy.statusCode()).isEqualTo(200);
        assertThat(validateResponse(legacy, "AccountDto").get("opening_balance_cent").asLong())
                .isEqualTo(-50000L);
    }
}
