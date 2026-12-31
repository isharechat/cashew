package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;

class TransactionEditDeleteRefundTest extends AbstractIntegrationTest {

    private record TestActor(
            UUID userId,
            String token,
            UUID instanceId,
            String syncEpoch,
            UUID dailyLedgerId,
            String dailyMembershipEpoch,
            String dailyContentEpoch,
            UUID expenseCat1Id,
            UUID expenseCat2Id,
            UUID incomeCatId
    ) {
    }

    private TestActor registerAndPrepare(String email, String nickname) throws Exception {
        String code = "REF-" + UUID.randomUUID().toString().substring(0, 8);
        UUID adminId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, :email, '{bcrypt}$2a$10$dummyhashdummyhashdummyhashdummyhashdummyhashdummyha', 'Admin', true)
                """).param("id", adminId).param("email", "admin_" + code.toLowerCase() + "@example.com").update();
        jdbcClient.sql("""
                INSERT INTO registration_invite_codes (id, code, note, created_by)
                VALUES (:id, :code, 'refund test', :adminId)
                """).param("id", UUID.randomUUID()).param("code", code).param("adminId", adminId).update();

        HttpResponse<String> regRes = postJson("/api/v1/auth/register", bodyMap(
                "email", email,
                "password", "StrongPass123!",
                "nickname", nickname,
                "invite_code", code
        ), null);
        assertThat(regRes.statusCode()).isEqualTo(201);
        JsonNode reg = parseJson(regRes.body());
        UUID userId = UUID.fromString(reg.get("user").get("id").asText());
        String token = reg.get("access_token").asText();
        UUID instanceId = UUID.fromString(reg.get("instance_id").asText());
        String syncEpoch = reg.get("sync_epoch").asText();
        JsonNode initialLedger = reg.get("initial_ledger");
        UUID ledgerId = UUID.fromString(initialLedger.get("ledger").get("id").asText());
        String membershipEpoch = initialLedger.get("membership").get("membership_epoch").asText();
        String contentEpoch = initialLedger.get("ledger").get("content_epoch").asText();

        HttpResponse<String> catRes = get("/api/v1/ledgers/" + ledgerId + "/categories", token);
        assertThat(catRes.statusCode()).isEqualTo(200);
        JsonNode cats = parseJson(catRes.body()).get("categories");
        List<UUID> expCats = new ArrayList<>();
        UUID incCat = null;
        for (JsonNode c : cats) {
            if ("expense".equals(c.get("kind").asText()) && c.get("parent_id").isNull()) {
                expCats.add(UUID.fromString(c.get("id").asText()));
            } else if ("income".equals(c.get("kind").asText()) && incCat == null) {
                incCat = UUID.fromString(c.get("id").asText());
            }
        }
        assertThat(expCats.size()).isGreaterThanOrEqualTo(2);
        assertThat(incCat).isNotNull();

        return new TestActor(
                userId, token, instanceId, syncEpoch, ledgerId,
                membershipEpoch, contentEpoch, expCats.get(0), expCats.get(1), incCat
        );
    }

    private JsonNode createAccount(TestActor actor, String name, long openingCent, String openingDate) throws Exception {
        HttpResponse<String> res = postJson("/api/v1/accounts", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", actor.instanceId(),
                "sync_epoch", actor.syncEpoch(),
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", name,
                "include_in_net_worth", true,
                "opening_balance_cent", openingCent,
                "opening_effective_date", openingDate,
                "sort", 0
        ), actor.token());
        assertThat(res.statusCode()).isEqualTo(201);
        return parseJson(res.body());
    }

    @Test
    void refundLifecycleHeadroomProtectionAndCategoryReclassification() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_ref1@example.com", "Alice");

        UUID accCard = UUID.fromString(createAccount(alice, "招行信用卡", 0L, null).get("id").asText());
        UUID accDebit = UUID.fromString(createAccount(alice, "招行储蓄卡", 50000L, "2026-02-01").get("id").asText());

        // 1. Original expense: 100.00 (10000 cents) on accCard, 2026-02-26, cat1
        UUID origId = UUID.randomUUID();
        HttpResponse<String> origRes = postJson("/api/v1/transactions", bodyMap(
                "id", origId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 10000L,
                "account_id", accCard,
                "category_id", alice.expenseCat1Id(),
                "biz_date", "2026-02-26",
                "note", "大餐"
        ), alice.token());
        assertThat(origRes.statusCode()).isEqualTo(201);
        String origSeq = parseJson(origRes.body()).get("transaction").get("last_seq").asText();

        // 2. Partial refund: 30.00 (3000 cents) to DIFFERENT account (accDebit) on 2026-02-28
        UUID refId = UUID.randomUUID();
        HttpResponse<String> refRes = postJson("/api/v1/transactions", bodyMap(
                "id", refId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "refund",
                "amount_cent", 3000L,
                "account_id", accDebit,
                "category_id", null,
                "original_transaction_id", origId,
                "biz_date", "2026-02-28",
                "note", "部分退款"
        ), alice.token());
        assertThat(refRes.statusCode()).isEqualTo(201);
        JsonNode refBody = validateResponse(refRes, "TransactionMutationResponse");
        assertThat(refBody.get("transaction").get("type").asText()).isEqualTo("refund");
        assertThat(refBody.get("transaction").get("category_id").isNull()).isTrue();
        assertThat(refBody.get("transaction").get("original_transaction_id").asText()).isEqualTo(origId.toString());
        assertThat(refBody.get("transaction").get("account_id").asText()).isEqualTo(accDebit.toString());
        String refSeq = refBody.get("transaction").get("last_seq").asText();

        // 3. Lower original expense to 80.00 (8000 >= 3000) & reclassify to cat2 -> ALLOWED
        HttpResponse<String> lowerOkRes = patchJson("/api/v1/transactions/" + origId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", origSeq,
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "amount_cent", 8000L,
                "account_id", accCard,
                "category_id", alice.expenseCat2Id(),
                "biz_date", "2026-02-26",
                "note", "降额改分类"
        ), alice.token());
        assertThat(lowerOkRes.statusCode()).isEqualTo(200);
        JsonNode lowered = validateResponse(lowerOkRes, "TransactionMutationResponse");
        assertThat(lowered.get("transaction").get("amount_cent").asLong()).isEqualTo(8000L);
        assertThat(lowered.get("transaction").get("category_id").asText()).isEqualTo(alice.expenseCat2Id().toString());
        origSeq = lowered.get("transaction").get("last_seq").asText();

        // 4. Attempt to lower original expense to 20.00 (2000 < 3000) -> REJECTED
        HttpResponse<String> lowerFailRes = patchJson("/api/v1/transactions/" + origId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", origSeq,
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "amount_cent", 2000L,
                "account_id", accCard,
                "category_id", alice.expenseCat2Id(),
                "biz_date", "2026-02-26"
        ), alice.token());
        // Qianji mode: lowering original expense below refunded total is allowed (surplus -> refund income).
        assertThat(lowerFailRes.statusCode()).isEqualTo(200);
        String loweredOrigSeq = validateResponse(lowerFailRes, "TransactionMutationResponse")
                .get("transaction").get("last_seq").asText();

        // 5. Deleting original expense cascades soft-deleting Alice's own linked refund (Qianji mode).
        HttpResponse<String> delOrigOkRes = deleteJson("/api/v1/transactions/" + origId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", loweredOrigSeq,
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch()
        ), alice.token());
        assertThat(delOrigOkRes.statusCode()).isEqualTo(200);
        assertThat(validateResponse(delOrigOkRes, "TransactionMutationResponse")
                .get("transaction").get("deleted_at").isNull()).isFalse();

        // Linked refund must also be soft-deleted atomically.
        Integer activeRefundsLeft = jdbcClient.sql("""
                SELECT COUNT(*) FROM transactions WHERE id = :id AND deleted_at IS NULL
                """).param("id", refId).query(Integer.class).single();
        assertThat(activeRefundsLeft).isEqualTo(0);
    }

    @Test
    void rejectsInvalidRefundTargetsDatesAndImmutableFields() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_ref2@example.com", "Alice");

        UUID acc1 = UUID.fromString(createAccount(alice, "储蓄卡A", 50000L, "2026-01-01").get("id").asText());
        UUID acc2 = UUID.fromString(createAccount(alice, "储蓄卡B", 50000L, "2026-01-01").get("id").asText());

        // Create expense, income, and transfer
        UUID expId = UUID.randomUUID();
        HttpResponse<String> expRes = postJson("/api/v1/transactions", bodyMap(
                "id", expId, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "expense", "amount_cent", 10000L, "account_id", acc1,
                "category_id", alice.expenseCat1Id(), "biz_date", "2026-03-10"
        ), alice.token());
        assertThat(expRes.statusCode()).isEqualTo(201);
        String expSeq = parseJson(expRes.body()).get("transaction").get("last_seq").asText();

        UUID incId = UUID.randomUUID();
        postJson("/api/v1/transactions", bodyMap(
                "id", incId, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "income", "amount_cent", 10000L, "account_id", acc1,
                "category_id", alice.incomeCatId(), "biz_date", "2026-03-10"
        ), alice.token());

        UUID trfId = UUID.randomUUID();
        postJson("/api/v1/transactions", bodyMap(
                "id", trfId, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "user", "type", "transfer", "amount_cent", 5000L,
                "account_id", acc1, "to_account_id", acc2, "biz_date", "2026-03-10"
        ), alice.token());

        // Valid refund to test refund-on-refund & immutable original_transaction_id
        UUID refId = UUID.randomUUID();
        HttpResponse<String> refRes = postJson("/api/v1/transactions", bodyMap(
                "id", refId, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "refund", "amount_cent", 2000L, "account_id", acc1,
                "original_transaction_id", expId, "biz_date", "2026-03-10"
        ), alice.token());
        assertThat(refRes.statusCode()).isEqualTo(201);
        String refSeq = parseJson(refRes.body()).get("transaction").get("last_seq").asText();

        // 1. Refund date before original -> REFUND_DATE_BEFORE_ORIGINAL
        HttpResponse<String> earlyRef = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(), "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "refund", "amount_cent", 1000L, "account_id", acc1,
                "original_transaction_id", expId, "biz_date", "2026-03-09"
        ), alice.token());
        assertThat(earlyRef.statusCode()).isEqualTo(409);
        assertThat(validateResponse(earlyRef, "ErrorResponse").get("error_code").asText())
                .isEqualTo("REFUND_DATE_BEFORE_ORIGINAL");

        // 2. Refund against income / transfer / refund -> REFUND_ORIGINAL_INVALID
        for (UUID badOrig : List.of(incId, trfId, refId)) {
            HttpResponse<String> badRes = postJson("/api/v1/transactions", bodyMap(
                    "id", UUID.randomUUID(), "mutation_id", UUID.randomUUID(),
                    "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                    "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                    "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                    "type", "refund", "amount_cent", 1000L, "account_id", acc1,
                    "original_transaction_id", badOrig, "biz_date", "2026-03-11"
            ), alice.token());
            assertThat(badRes.statusCode()).isEqualTo(409);
            assertThat(validateResponse(badRes, "ErrorResponse").get("error_code").asText())
                    .isEqualTo("REFUND_ORIGINAL_INVALID");
        }

        // 3. Changing transaction type via sync push -> TRANSACTION_TYPE_IMMUTABLE
        HttpResponse<String> typeChangePush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "update",
                        "entity_id", expId,
                        "ledger_id", alice.dailyLedgerId(),
                        "base_seq", expSeq,
                        "membership_epoch", alice.dailyMembershipEpoch(),
                        "content_epoch", alice.dailyContentEpoch(),
                        "payload", bodyMap(
                                "type", "income",
                                "amount_cent", 10000L,
                                "account_id", acc1,
                                "category_id", alice.incomeCatId(),
                                "biz_date", "2026-03-10"
                        )
                ))
        ), alice.token());
        assertThat(typeChangePush.statusCode()).isEqualTo(200);
        JsonNode typeReceipt = parseJson(typeChangePush.body()).get("results").get(0);
        assertThat(typeReceipt.get("status").asText()).isEqualTo("rejected");
        assertThat(typeReceipt.get("error_code").asText()).isEqualTo("TRANSACTION_TYPE_IMMUTABLE");

        // 4. Changing refund original_transaction_id via sync push -> REFUND_ORIGINAL_IMMUTABLE
        HttpResponse<String> origChangePush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "update",
                        "entity_id", refId,
                        "ledger_id", alice.dailyLedgerId(),
                        "base_seq", refSeq,
                        "membership_epoch", alice.dailyMembershipEpoch(),
                        "content_epoch", alice.dailyContentEpoch(),
                        "payload", bodyMap(
                                "amount_cent", 2000L,
                                "account_id", acc1,
                                "original_transaction_id", UUID.randomUUID(),
                                "biz_date", "2026-03-10"
                        )
                ))
        ), alice.token());
        assertThat(origChangePush.statusCode()).isEqualTo(200);
        JsonNode origReceipt = parseJson(origChangePush.body()).get("results").get(0);
        assertThat(origReceipt.get("status").asText()).isEqualTo("rejected");
        assertThat(origReceipt.get("error_code").asText()).isEqualTo("REFUND_ORIGINAL_IMMUTABLE");
    }

    @Test
    void editAccountSwitchLocksBothAccountsAndEnforcesArchivedBoundary() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_arch_edit@example.com", "Alice");

        JsonNode accA = createAccount(alice, "账户A", 50000L, "2026-01-01");
        JsonNode accB = createAccount(alice, "账户B", 50000L, "2026-01-01");
        UUID accAId = UUID.fromString(accA.get("id").asText());
        UUID accBId = UUID.fromString(accB.get("id").asText());

        // Create expense on accA
        UUID txId = UUID.randomUUID();
        HttpResponse<String> createRes = postJson("/api/v1/transactions", bodyMap(
                "id", txId, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "expense", "amount_cent", 5000L, "account_id", accAId,
                "category_id", alice.expenseCat1Id(), "biz_date", "2026-03-10", "note", "初始备注"
        ), alice.token());
        assertThat(createRes.statusCode()).isEqualTo(201);
        String txSeq = parseJson(createRes.body()).get("transaction").get("last_seq").asText();

        // Switch account from accA -> accB: BOTH accA and accB must increment account_balance_version
        HttpResponse<String> switchRes = patchJson("/api/v1/transactions/" + txId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", txSeq,
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "amount_cent", 5000L,
                "account_id", accBId,
                "category_id", alice.expenseCat1Id(),
                "biz_date", "2026-03-10",
                "note", "换到账户B"
        ), alice.token());
        assertThat(switchRes.statusCode()).isEqualTo(200);
        JsonNode switchBody = validateResponse(switchRes, "TransactionMutationResponse");
        assertThat(switchBody.get("account_balance_versions").get(accAId.toString()).asText()).isEqualTo("3");
        assertThat(switchBody.get("account_balance_versions").get(accBId.toString()).asText()).isEqualTo("2");
        txSeq = switchBody.get("transaction").get("last_seq").asText();

        // Archive accB
        HttpResponse<String> archRes = postJson("/api/v1/accounts/" + accBId + "/archive", bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", accB.get("last_seq").asText()
        ), alice.token());
        assertThat(archRes.statusCode()).isEqualTo(200);

        // 1. Editing NOTE ONLY on historical txn referencing archived accB -> ALLOWED
        HttpResponse<String> noteEditRes = patchJson("/api/v1/transactions/" + txId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", txSeq,
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "amount_cent", 5000L,
                "account_id", accBId,
                "category_id", alice.expenseCat1Id(),
                "biz_date", "2026-03-10",
                "note", "归档账户历史流水补备注"
        ), alice.token());
        assertThat(noteEditRes.statusCode()).isEqualTo(200);
        txSeq = parseJson(noteEditRes.body()).get("transaction").get("last_seq").asText();

        // 2. Editing AMOUNT on historical txn referencing archived accB -> REJECTED (ACCOUNT_ARCHIVED)
        HttpResponse<String> amtEditRes = patchJson("/api/v1/transactions/" + txId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", txSeq,
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "amount_cent", 6000L,
                "account_id", accBId,
                "category_id", alice.expenseCat1Id(),
                "biz_date", "2026-03-10",
                "note", "试图改金额"
        ), alice.token());
        assertThat(amtEditRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(amtEditRes, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ACCOUNT_ARCHIVED");

        // 3. Switching another txn INTO archived accB -> REJECTED (ACCOUNT_ARCHIVED)
        UUID tx2Id = UUID.randomUUID();
        HttpResponse<String> tx2Res = postJson("/api/v1/transactions", bodyMap(
                "id", tx2Id, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "expense", "amount_cent", 1000L, "account_id", accAId,
                "category_id", alice.expenseCat1Id(), "biz_date", "2026-03-11"
        ), alice.token());
        String tx2Seq = parseJson(tx2Res.body()).get("transaction").get("last_seq").asText();

        HttpResponse<String> switchIntoArchRes = patchJson("/api/v1/transactions/" + tx2Id, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", tx2Seq,
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "amount_cent", 1000L,
                "account_id", accBId,
                "category_id", alice.expenseCat1Id(),
                "biz_date", "2026-03-11"
        ), alice.token());
        assertThat(switchIntoArchRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(switchIntoArchRes, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ACCOUNT_ARCHIVED");
    }

    @Test
    void concurrent60Plus60RefundsOn100ExpenseAllowAtMostOneSuccessInRealPg() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_conc_ref@example.com", "Alice");

        UUID acc1 = UUID.fromString(createAccount(alice, "招行卡", 50000L, "2026-01-01").get("id").asText());
        UUID acc2 = UUID.fromString(createAccount(alice, "支付宝", 50000L, "2026-01-01").get("id").asText());

        // Original 100.00 (10000 cent) expense
        UUID origId = UUID.randomUUID();
        HttpResponse<String> origRes = postJson("/api/v1/transactions", bodyMap(
                "id", origId, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "ledger", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "expense", "amount_cent", 10000L, "account_id", acc1,
                "category_id", alice.expenseCat1Id(), "biz_date", "2026-03-10"
        ), alice.token());
        assertThat(origRes.statusCode()).isEqualTo(201);

        // Two devices concurrently push 60.00 (6000 cent) refunds via /api/v1/sync/push
        // Targeting two different destination accounts to also exercise unified lock ordering
        CountDownLatch ready = new CountDownLatch(2);
        CountDownLatch start = new CountDownLatch(1);
        ExecutorService pool = Executors.newFixedThreadPool(2);
        AtomicInteger acceptedCount = new AtomicInteger();
        AtomicInteger rejectedOverlimitCount = new AtomicInteger();

        Callable<JsonNode> task1 = () -> {
            ready.countDown();
            start.await();
            HttpResponse<String> res = postJson("/api/v1/sync/push", bodyMap(
                    "instance_id", alice.instanceId(),
                    "sync_epoch", alice.syncEpoch(),
                    "mutations", List.of(bodyMap(
                            "mutation_id", UUID.randomUUID(),
                            "scope", "ledger",
                            "entity_type", "transaction",
                            "operation", "create",
                            "entity_id", UUID.randomUUID(),
                            "ledger_id", alice.dailyLedgerId(),
                            "membership_epoch", alice.dailyMembershipEpoch(),
                            "content_epoch", alice.dailyContentEpoch(),
                            "payload", bodyMap(
                                    "type", "refund",
                                    "amount_cent", 6000L,
                                    "account_id", acc1,
                                    "original_transaction_id", origId,
                                    "biz_date", "2026-03-12",
                                    "note", "设备1退款60"
                            )
                    ))
            ), alice.token());
            assertThat(res.statusCode()).isEqualTo(200);
            return parseJson(res.body()).get("results").get(0);
        };

        Callable<JsonNode> task2 = () -> {
            ready.countDown();
            start.await();
            HttpResponse<String> res = postJson("/api/v1/sync/push", bodyMap(
                    "instance_id", alice.instanceId(),
                    "sync_epoch", alice.syncEpoch(),
                    "mutations", List.of(bodyMap(
                            "mutation_id", UUID.randomUUID(),
                            "scope", "ledger",
                            "entity_type", "transaction",
                            "operation", "create",
                            "entity_id", UUID.randomUUID(),
                            "ledger_id", alice.dailyLedgerId(),
                            "membership_epoch", alice.dailyMembershipEpoch(),
                            "content_epoch", alice.dailyContentEpoch(),
                            "payload", bodyMap(
                                    "type", "refund",
                                    "amount_cent", 6000L,
                                    "account_id", acc2,
                                    "original_transaction_id", origId,
                                    "biz_date", "2026-03-12",
                                    "note", "设备2退款60"
                            )
                    ))
            ), alice.token());
            assertThat(res.statusCode()).isEqualTo(200);
            return parseJson(res.body()).get("results").get(0);
        };

        try {
            Future<JsonNode> f1 = pool.submit(task1);
            Future<JsonNode> f2 = pool.submit(task2);
            ready.await();
            start.countDown();

            for (JsonNode receipt : List.of(f1.get(), f2.get())) {
                String status = receipt.get("status").asText();
                if ("accepted".equals(status)) {
                    acceptedCount.incrementAndGet();
                } else {
                    rejectedOverlimitCount.incrementAndGet();
                }
            }
        } finally {
            pool.shutdownNow();
        }

        // Qianji mode: both 60.00 refunds on a 100.00 expense are allowed (surplus 20.00 becomes refund income).
        assertThat(acceptedCount.get()).isEqualTo(2);
        assertThat(rejectedOverlimitCount.get()).isEqualTo(0);

        Long dbSum = jdbcClient.sql("""
                SELECT COALESCE(SUM(amount_cent), 0)
                FROM transactions
                WHERE original_transaction_id = :origId AND type = 'refund' AND deleted_at IS NULL
                """).param("origId", origId).query(Long.class).single();
        assertThat(dbSum).isEqualTo(12000L);
    }

    @Test
    void personalTransferEditAndSoftDeleteIncrementBothAccountVersions() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_trf_ed@example.com", "Alice");

        UUID acc1 = UUID.fromString(createAccount(alice, "招行", 50000L, "2026-01-01").get("id").asText());
        UUID acc2 = UUID.fromString(createAccount(alice, "支付宝", 20000L, "2026-01-01").get("id").asText());
        UUID acc3 = UUID.fromString(createAccount(alice, "微信", 10000L, "2026-01-01").get("id").asText());

        UUID trfId = UUID.randomUUID();
        HttpResponse<String> createRes = postJson("/api/v1/transactions", bodyMap(
                "id", trfId, "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(), "sync_epoch", alice.syncEpoch(),
                "scope", "user", "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(), "content_epoch", alice.dailyContentEpoch(),
                "type", "transfer", "amount_cent", 10000L,
                "account_id", acc1, "to_account_id", acc2, "biz_date", "2026-03-10"
        ), alice.token());
        assertThat(createRes.statusCode()).isEqualTo(201);
        String trfSeq = parseJson(createRes.body()).get("transaction").get("last_seq").asText();

        // Edit transfer destination acc2 -> acc3: locks and increments acc1, acc2, acc3
        HttpResponse<String> editRes = patchJson("/api/v1/transactions/" + trfId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", trfSeq,
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "amount_cent", 10000L,
                "account_id", acc1,
                "to_account_id", acc3,
                "biz_date", "2026-03-10",
                "note", "改转入微信"
        ), alice.token());
        assertThat(editRes.statusCode()).isEqualTo(200);
        JsonNode editBody = validateResponse(editRes, "TransactionMutationResponse");
        assertThat(editBody.get("account_balance_versions").get(acc1.toString()).asText()).isEqualTo("3");
        assertThat(editBody.get("account_balance_versions").get(acc2.toString()).asText()).isEqualTo("3");
        assertThat(editBody.get("account_balance_versions").get(acc3.toString()).asText()).isEqualTo("2");
        trfSeq = editBody.get("transaction").get("last_seq").asText();

        // Soft-delete transfer: increments acc1 and acc3
        HttpResponse<String> delRes = deleteJson("/api/v1/transactions/" + trfId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", trfSeq
        ), alice.token());
        assertThat(delRes.statusCode()).isEqualTo(200);
        JsonNode delBody = validateResponse(delRes, "TransactionMutationResponse");
        assertThat(delBody.get("transaction").get("deleted_at").isNull()).isFalse();
        assertThat(delBody.get("account_balance_versions").get(acc1.toString()).asText()).isEqualTo("4");
        assertThat(delBody.get("account_balance_versions").get(acc3.toString()).asText()).isEqualTo("3");
    }
}
