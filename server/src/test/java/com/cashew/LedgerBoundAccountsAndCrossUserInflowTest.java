package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import com.cashew.support.OpenApiSchemaValidator;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

class LedgerBoundAccountsAndCrossUserInflowTest extends AbstractIntegrationTest {

    private record AuthSession(UUID userId, String accessToken, UUID ledgerId, String instanceId) {
    }

    private AuthSession registerUser(String email, String nickname) throws Exception {
        String regInviteCode = "REG-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase();
        UUID creatorId = jdbcClient.sql("SELECT id FROM users ORDER BY created_at ASC LIMIT 1")
                .query(UUID.class).optional().orElse(null);

        if (creatorId == null) {
            creatorId = UUID.randomUUID();
            jdbcClient.sql("""
                    INSERT INTO users (id, email, password_hash, nickname, is_admin)
                    VALUES (:id, :email, '$2a$10$abcdefghijklmnopqrstuvABCDEFGHIJKLMNOPQRSTUVWXYZ01234', 'Admin', true)
                    """)
                    .param("id", creatorId)
                    .param("email", "admin-" + creatorId.toString().substring(0, 6) + "@example.com")
                    .update();
        }
        jdbcClient.sql("""
                INSERT INTO registration_invite_codes (id, code, created_by)
                VALUES (:id, :code, :createdBy)
                """)
                .param("id", UUID.randomUUID())
                .param("code", regInviteCode)
                .param("createdBy", creatorId)
                .update();

        HttpResponse<String> resp = postJson("/api/v1/auth/register", Map.of(
                "email", email,
                "password", "SecurePass123!",
                "nickname", nickname,
                "invite_code", regInviteCode
        ), null);
        assertThat(resp.statusCode()).isEqualTo(201);
        JsonNode body = objectMapper.readTree(resp.body());
        return new AuthSession(
                UUID.fromString(body.get("user").get("id").asText()),
                body.get("access_token").asText(),
                UUID.fromString(body.get("initial_ledger").get("ledger").get("id").asText()),
                body.get("instance_id").asText()
        );
    }

    private UUID createAccount(AuthSession user, String name, String group, String subType, long openingCent, Long creditLimitCent) throws Exception {
        UUID id = UUID.randomUUID();
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("id", id.toString());
        body.put("mutation_id", UUID.randomUUID().toString());
        body.put("instance_id", user.instanceId());
        body.put("sync_epoch", "1");
        body.put("account_group", group);
        body.put("sub_type", subType);
        body.put("icon_key", "bank_card".equals(subType) ? "bank_cmb" : subType);
        body.put("name", name);
        body.put("include_in_net_worth", true);
        body.put("sort", 0);
        body.put("opening_balance_cent", openingCent);
        body.put("opening_effective_date", openingCent == 0 ? null : "2026-01-01");
        if (creditLimitCent != null) {
            body.put("credit_limit_cent", creditLimitCent);
        }
        HttpResponse<String> r = postJson("/api/v1/accounts", body, user.accessToken());
        assertThat(r.statusCode()).isEqualTo(201);
        return id;
    }

    private String currentLedgerVersion(UUID ledgerId) {
        return Long.toString(jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", ledgerId).query(Long.class).single());
    }

    private UUID firstCategory(UUID ledgerId, String kind) {
        return jdbcClient.sql("SELECT id FROM categories WHERE ledger_id = :lid AND kind = :k AND deleted_at IS NULL LIMIT 1")
                .param("lid", ledgerId).param("k", kind).query(UUID.class).single();
    }

    @Test
    void fullBoundAccountsCrossUserInflowReadOnlyBalanceAndExitLifecycle() throws Exception {
        AuthSession ownerA = registerUser("owner-bound@example.com", "金小满A");
        AuthSession memberB = registerUser("member-bound@example.com", "林小满B");

        UUID accABound = createAccount(ownerA, "A招行储蓄", "fund", "bank_card", 100000L, null);
        UUID accAUnbound = createAccount(ownerA, "A私密现金", "fund", "cash", 50000L, null);
        UUID accBBound = createAccount(memberB, "B支付宝", "fund", "alipay", 20000L, null);
        UUID accBCredit = createAccount(memberB, "B招行信用卡", "credit", "credit_card", -10000L, 500000L);

        // Invite memberB to ownerA's ledger
        HttpResponse<String> inviteResp = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/invites", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", currentLedgerVersion(ownerA.ledgerId())
        ), ownerA.accessToken());
        assertThat(inviteResp.statusCode()).isEqualTo(201);
        String inviteCode = objectMapper.readTree(inviteResp.body()).get("invite").get("code").asText();

        HttpResponse<String> joinResp = postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "invite_code", inviteCode
        ), memberB.accessToken());
        assertThat(joinResp.statusCode()).isEqualTo(200);

        // 1. Bind own accounts: A binds accABound, B binds accBBound & accBCredit
        HttpResponse<String> bindA = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/accounts", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", currentLedgerVersion(ownerA.ledgerId()),
                "account_id", accABound.toString()
        ), ownerA.accessToken());
        assertThat(bindA.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(bindA.body()), "LedgerBoundAccountCommandResponse");

        // Member B cannot bind Owner A's account
        HttpResponse<String> badBindForeign = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/accounts", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", currentLedgerVersion(ownerA.ledgerId()),
                "account_id", accAUnbound.toString()
        ), memberB.accessToken());
        assertThat(badBindForeign.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(badBindForeign.body()).get("error_code").asText())
                .isEqualTo("FOREIGN_ACCOUNT_FORBIDDEN");

        HttpResponse<String> bindB1 = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/accounts", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", currentLedgerVersion(ownerA.ledgerId()),
                "account_id", accBBound.toString()
        ), memberB.accessToken());
        assertThat(bindB1.statusCode()).isEqualTo(200);

        HttpResponse<String> bindB2 = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/accounts", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", currentLedgerVersion(ownerA.ledgerId()),
                "account_id", accBCredit.toString()
        ), memberB.accessToken());
        assertThat(bindB2.statusCode()).isEqualTo(200);

        // Member B cannot unbind Owner A's account
        HttpResponse<String> bUnbindA = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/accounts/" + accABound + "/unbind", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", currentLedgerVersion(ownerA.ledgerId())
        ), memberB.accessToken());
        assertThat(bUnbindA.statusCode()).isEqualTo(403);

        // GET bound accounts verifies full read-only visibility of balances & credit limit (Q4=C)
        HttpResponse<String> listBound = get("/api/v1/ledgers/" + ownerA.ledgerId() + "/accounts", ownerA.accessToken());
        assertThat(listBound.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(listBound.body()), "LedgerBoundAccountListResponse");
        JsonNode accountsArr = objectMapper.readTree(listBound.body()).get("accounts");
        assertThat(accountsArr.size()).isEqualTo(3);

        UUID expCat = firstCategory(ownerA.ledgerId(), "expense");
        UUID incCat = firstCategory(ownerA.ledgerId(), "income");

        // 2. Unbound own account rejected with ACCOUNT_NOT_BOUND_TO_LEDGER
        HttpResponse<String> unboundExp = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "expense"),
                Map.entry("amount_cent", 1000),
                Map.entry("account_id", accAUnbound.toString()),
                Map.entry("category_id", expCat.toString()),
                Map.entry("biz_date", "2026-04-10")
        ), ownerA.accessToken());
        assertThat(unboundExp.statusCode()).isEqualTo(409);
        assertThat(objectMapper.readTree(unboundExp.body()).get("error_code").asText())
                .isEqualTo("ACCOUNT_NOT_BOUND_TO_LEDGER");

        // 3. Spending from another member's bound account rejected with ACCOUNT_INFLOW_ONLY
        HttpResponse<String> spendForeign = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "expense"),
                Map.entry("amount_cent", 1000),
                Map.entry("account_id", accBBound.toString()),
                Map.entry("category_id", expCat.toString()),
                Map.entry("biz_date", "2026-04-10")
        ), ownerA.accessToken());
        assertThat(spendForeign.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(spendForeign.body()).get("error_code").asText())
                .isEqualTo("ACCOUNT_INFLOW_ONLY");

        // 4. Transferring OUT from another member's bound account rejected with ACCOUNT_INFLOW_ONLY
        HttpResponse<String> transferOutForeign = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "transfer"),
                Map.entry("amount_cent", 1000),
                Map.entry("account_id", accBBound.toString()),
                Map.entry("to_account_id", accABound.toString()),
                Map.entry("biz_date", "2026-04-10")
        ), ownerA.accessToken());
        assertThat(transferOutForeign.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(transferOutForeign.body()).get("error_code").asText())
                .isEqualTo("ACCOUNT_INFLOW_ONLY");

        // 5. Cross-user inflows succeed: (a) transfer A -> B, (b) income into B, (c) refund into B
        UUID txTransferAB = UUID.randomUUID();
        HttpResponse<String> transferOk = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", txTransferAB.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "transfer"),
                Map.entry("amount_cent", 30000),
                Map.entry("account_id", accABound.toString()),
                Map.entry("to_account_id", accBBound.toString()),
                Map.entry("biz_date", "2026-04-10"),
                Map.entry("note", "房租AA打款")
        ), ownerA.accessToken());
        assertThat(transferOk.statusCode()).isEqualTo(201);

        UUID txIncomeB = UUID.randomUUID();
        HttpResponse<String> incomeIntoB = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", txIncomeB.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "income"),
                Map.entry("amount_cent", 5000),
                Map.entry("account_id", accBBound.toString()),
                Map.entry("category_id", incCat.toString()),
                Map.entry("biz_date", "2026-04-10"),
                Map.entry("note", "共同收入入B卡")
        ), ownerA.accessToken());
        assertThat(incomeIntoB.statusCode()).isEqualTo(201);
        String txIncomeBSeq = objectMapper.readTree(incomeIntoB.body()).get("transaction").get("last_seq").asText();

        UUID txExpenseA = UUID.randomUUID();
        HttpResponse<String> expenseA = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", txExpenseA.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "expense"),
                Map.entry("amount_cent", 10000),
                Map.entry("account_id", accABound.toString()),
                Map.entry("category_id", expCat.toString()),
                Map.entry("biz_date", "2026-04-10")
        ), ownerA.accessToken());
        assertThat(expenseA.statusCode()).isEqualTo(201);

        UUID txRefundToBCredit = UUID.randomUUID();
        HttpResponse<String> refundToB = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", txRefundToBCredit.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "refund"),
                Map.entry("amount_cent", 4000),
                Map.entry("account_id", accBCredit.toString()),
                Map.entry("original_transaction_id", txExpenseA.toString()),
                Map.entry("biz_date", "2026-04-11"),
                Map.entry("note", "退回B信用卡")
        ), ownerA.accessToken());
        assertThat(refundToB.statusCode()).isEqualTo(201);

        // Verify real server-computed balances via sync pull/ledger bound_accounts:
        // accABound: 100000 - 30000 - 10000 = 60000
        // accBBound: 20000 + 30000 + 5000 = 55000
        // accBCredit: -10000 + 4000 = -6000
        HttpResponse<String> roundResp = postJson("/api/v1/sync/rounds", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "ledger_ids", List.of(ownerA.ledgerId().toString())
        ), memberB.accessToken());
        assertThat(roundResp.statusCode()).isEqualTo(201);
        String roundId = objectMapper.readTree(roundResp.body()).get("sync_round_id").asText();

        HttpResponse<String> pullResp = postJson("/api/v1/sync/pull/ledger", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", roundId,
                "ledger_id", ownerA.ledgerId().toString(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "since_seq", "0"
        ), memberB.accessToken());
        assertThat(pullResp.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(pullResp.body()), "SyncPullLedgerResponse");
        JsonNode boundAfter = objectMapper.readTree(pullResp.body()).get("bound_accounts");
        Map<String, Long> balById = new LinkedHashMap<>();
        for (JsonNode b : boundAfter) {
            balById.put(b.get("account_id").asText(), b.get("current_balance_cent").asLong());
        }
        assertThat(balById.get(accABound.toString())).isEqualTo(60000L);
        assertThat(balById.get(accBBound.toString())).isEqualTo(55000L);
        assertThat(balById.get(accBCredit.toString())).isEqualTo(-6000L);

        // 6. Target account owner B CAN delete A's income into B's account (Q8=A)
        HttpResponse<String> bDelIncome = deleteJson("/api/v1/transactions/" + txIncomeB, Map.of(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "base_seq", txIncomeBSeq,
                "membership_epoch", "1",
                "content_epoch", "1"
        ), memberB.accessToken());
        assertThat(bDelIncome.statusCode()).isEqualTo(200);

        // 7. Clear ledger blocked because ledger still contains transactions affecting memberB's accounts
        HttpResponse<String> clearPreview = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/clear-transactions/preview",
                Map.of(), ownerA.accessToken());
        assertThat(clearPreview.statusCode()).isEqualTo(200);
        assertThat(objectMapper.readTree(clearPreview.body()).get("can_execute").asBoolean()).isFalse();
        assertThat(objectMapper.readTree(clearPreview.body()).get("blocked_reason").asText())
                .isEqualTo("SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS");

        // 8. Member B leaves ledger -> B's accounts auto-unbound & Form 5 transfer + refund archived with zero balance jump
        HttpResponse<String> leaveResp = postJson("/api/v1/ledgers/" + ownerA.ledgerId() + "/leave", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", currentLedgerVersion(ownerA.ledgerId())
        ), memberB.accessToken());
        assertThat(leaveResp.statusCode()).isEqualTo(200);

        // Remaining bound accounts on ledger only include ownerA's account
        JsonNode boundPostLeave = objectMapper.readTree(
                get("/api/v1/ledgers/" + ownerA.ledgerId() + "/accounts", ownerA.accessToken()).body()
        ).get("accounts");
        assertThat(boundPostLeave.size()).isEqualTo(1);
        assertThat(boundPostLeave.get(0).get("account_id").asText()).isEqualTo(accABound.toString());
        // Owner A's balance remains 60000 (archived sender leg preserves -30000)
        assertThat(boundPostLeave.get(0).get("current_balance_cent").asLong()).isEqualTo(60000L);

        // Member B's personal archive contains the +30000 transfer-in and +4000 refund
        Integer bArchived = jdbcClient.sql("""
                SELECT COUNT(*) FROM transactions
                WHERE scope = 'user' AND owner_user_id = :uid AND origin_ledger_id = :lid AND deleted_at IS NULL
                """).param("uid", memberB.userId()).param("lid", ownerA.ledgerId()).query(Integer.class).single();
        assertThat(bArchived).isEqualTo(2);
    }
}
