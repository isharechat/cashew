package com.cashew;

import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;

class TransactionLifecycleAndConcurrencyTest extends AbstractIntegrationTest {

    @Autowired
    private WriteTransactionLockOrderer lockOrderer;

    private record TestActor(
            UUID userId,
            String token,
            UUID instanceId,
            String syncEpoch,
            UUID dailyLedgerId,
            String dailyMembershipEpoch,
            String dailyContentEpoch,
            UUID expenseCategoryId,
            UUID incomeCategoryId
    ) {
    }

    private TestActor registerAndPrepare(String email, String nickname) throws Exception {
        String code = "TXINV-" + UUID.randomUUID().toString().substring(0, 8);
        UUID adminId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, :email, '{bcrypt}$2a$10$dummyhashdummyhashdummyhashdummyhashdummyhashdummyha', 'Admin', true)
                """).param("id", adminId).param("email", "admin_" + code.toLowerCase() + "@example.com").update();
        jdbcClient.sql("""
                INSERT INTO registration_invite_codes (id, code, note, created_by)
                VALUES (:id, :code, 'tx test', :adminId)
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
        UUID expCat = null;
        UUID incCat = null;
        for (JsonNode c : cats) {
            if ("expense".equals(c.get("kind").asText()) && expCat == null) {
                expCat = UUID.fromString(c.get("id").asText());
            } else if ("income".equals(c.get("kind").asText()) && incCat == null) {
                incCat = UUID.fromString(c.get("id").asText());
            }
        }
        assertThat(expCat).isNotNull();
        assertThat(incCat).isNotNull();

        return new TestActor(userId, token, instanceId, syncEpoch, ledgerId, membershipEpoch, contentEpoch, expCat, incCat);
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
    void createLedgerExpenseIncomeAndListWithOrderingAndPrivacyMasking() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_tx@example.com", "Alice");
        TestActor bob = registerAndPrepare("bob_tx@example.com", "Bob");

        // Add Bob as active member of Alice's daily ledger to test privacy masking
        jdbcClient.sql("""
                INSERT INTO ledger_members (id, ledger_id, user_id, role, status, membership_epoch)
                VALUES (:id, :lid, :uid, 'member', 'active', 1)
                """).param("id", UUID.randomUUID()).param("lid", alice.dailyLedgerId()).param("uid", bob.userId()).update();

        JsonNode cmb = createAccount(alice, "招行储蓄卡", 500000L, "2026-03-01");
        UUID cmbId = UUID.fromString(cmb.get("id").asText());

        // 1. Create ledger expense on 2026-03-10 09:30
        UUID tx1Id = UUID.randomUUID();
        HttpResponse<String> tx1Res = postJson("/api/v1/transactions", bodyMap(
                "id", tx1Id,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 3500L,
                "account_id", cmbId,
                "category_id", alice.expenseCategoryId(),
                "note", "早餐",
                "biz_date", "2026-03-10",
                "biz_time", "09:30"
        ), alice.token());
        assertThat(tx1Res.statusCode()).isEqualTo(201);
        JsonNode tx1Body = validateResponse(tx1Res, "TransactionMutationResponse");
        assertThat(tx1Body.get("transaction").get("account_masked").asBoolean()).isFalse();
        assertThat(tx1Body.get("transaction").get("account_id").asText()).isEqualTo(cmbId.toString());
        assertThat(tx1Body.get("account_balance_versions").get(cmbId.toString()).asText()).isEqualTo("2");

        // 2. Create ledger income on 2026-03-10 18:15 (later same day -> sorts before 09:30)
        UUID tx2Id = UUID.randomUUID();
        HttpResponse<String> tx2Res = postJson("/api/v1/transactions", bodyMap(
                "id", tx2Id,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "income",
                "amount_cent", 80000L,
                "account_id", cmbId,
                "category_id", alice.incomeCategoryId(),
                "biz_date", "2026-03-10",
                "biz_time", "18:15"
        ), alice.token());
        assertThat(tx2Res.statusCode()).isEqualTo(201);
        JsonNode tx2Body = validateResponse(tx2Res, "TransactionMutationResponse");
        assertThat(tx2Body.get("account_balance_versions").get(cmbId.toString()).asText()).isEqualTo("3");

        // Verify ledger_version incremented twice (from 1 to 3)
        Long ledgerVersion = jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", alice.dailyLedgerId()).query(Long.class).single();
        assertThat(ledgerVersion).isEqualTo(3L);

        // 3. List as creator (Alice) -> unmasked, sorted (18:15 before 09:30)
        HttpResponse<String> aliceListRes = get("/api/v1/ledgers/" + alice.dailyLedgerId() + "/transactions", alice.token());
        assertThat(aliceListRes.statusCode()).isEqualTo(200);
        JsonNode aliceList = validateResponse(aliceListRes, "TransactionListResponse");
        assertThat(aliceList.get("transactions").size()).isEqualTo(2);
        assertThat(aliceList.get("transactions").get(0).get("id").asText()).isEqualTo(tx2Id.toString());
        assertThat(aliceList.get("transactions").get(1).get("id").asText()).isEqualTo(tx1Id.toString());
        assertThat(aliceList.get("transactions").get(0).get("account_masked").asBoolean()).isFalse();
        assertThat(aliceList.get("transactions").get(0).get("account_id").asText()).isEqualTo(cmbId.toString());

        // 4. List as another member (Bob) -> privacy masked!
        HttpResponse<String> bobListRes = get("/api/v1/ledgers/" + alice.dailyLedgerId() + "/transactions", bob.token());
        assertThat(bobListRes.statusCode()).isEqualTo(200);
        JsonNode bobList = validateResponse(bobListRes, "TransactionListResponse");
        assertThat(bobList.get("transactions").size()).isEqualTo(2);
        assertThat(bobList.get("transactions").get(0).get("account_masked").asBoolean()).isTrue();
        assertThat(bobList.get("transactions").get(0).get("account_id").isNull()).isTrue();

        // 5. Referenced account can no longer be soft-deleted
        HttpResponse<String> delAccRes = deleteJson("/api/v1/accounts/" + cmbId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "base_seq", cmb.get("last_seq").asText()
        ), alice.token());
        assertThat(delAccRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(delAccRes, "ErrorResponse").get("error_code").asText())
                .isEqualTo("ENTITY_REFERENCED_ARCHIVE_ONLY");
    }

    @Test
    void createTransactionRejectsInvalidAmountsForeignAccountsArchivedEntitiesCrossLedgerAndEarlyDates() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_val@example.com", "Alice");
        TestActor bob = registerAndPrepare("bob_val@example.com", "Bob");

        JsonNode aliceAcc = createAccount(alice, "招行卡", 100000L, "2026-03-10");
        UUID aliceAccId = UUID.fromString(aliceAcc.get("id").asText());
        JsonNode bobAcc = createAccount(bob, "Bob卡", 100000L, "2026-03-10");
        UUID bobAccId = UUID.fromString(bobAcc.get("id").asText());

        // Amount <= 0 -> 400 AMOUNT_OUT_OF_RANGE
        HttpResponse<String> zeroRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 0L,
                "account_id", aliceAccId,
                "category_id", alice.expenseCategoryId(),
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(zeroRes.statusCode()).isEqualTo(400);
        assertThat(validateResponse(zeroRes, "ErrorResponse").get("error_code").asText()).isEqualTo("AMOUNT_OUT_OF_RANGE");

        // Amount > 99_999_999_999 -> 400 AMOUNT_OUT_OF_RANGE
        HttpResponse<String> overRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 100_000_000_000L,
                "account_id", aliceAccId,
                "category_id", alice.expenseCategoryId(),
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(overRes.statusCode()).isEqualTo(400);
        assertThat(validateResponse(overRes, "ErrorResponse").get("error_code").asText()).isEqualTo("AMOUNT_OUT_OF_RANGE");

        // Foreign account -> 403 FOREIGN_ACCOUNT_FORBIDDEN
        HttpResponse<String> foreignRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 1000L,
                "account_id", bobAccId,
                "category_id", alice.expenseCategoryId(),
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(foreignRes.statusCode()).isEqualTo(403);
        assertThat(validateResponse(foreignRes, "ErrorResponse").get("error_code").asText()).isEqualTo("FOREIGN_ACCOUNT_FORBIDDEN");

        // Cross-ledger category -> 409 CROSS_LEDGER_REFERENCE_FORBIDDEN
        HttpResponse<String> crossCatRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 1000L,
                "account_id", aliceAccId,
                "category_id", bob.expenseCategoryId(),
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(crossCatRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(crossCatRes, "ErrorResponse").get("error_code").asText()).isEqualTo("CROSS_LEDGER_REFERENCE_FORBIDDEN");

        // Wrong category kind (expense tx with income cat) -> 400 VALIDATION_FAILED
        HttpResponse<String> wrongKindRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 1000L,
                "account_id", aliceAccId,
                "category_id", alice.incomeCategoryId(),
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(wrongKindRes.statusCode()).isEqualTo(400);
        assertThat(validateResponse(wrongKindRes, "ErrorResponse").get("error_code").asText()).isEqualTo("VALIDATION_FAILED");

        // biz_date < opening_effective_date -> 409 OPENING_EFFECTIVE_DATE_VIOLATION
        HttpResponse<String> earlyRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "ledger",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "expense",
                "amount_cent", 1000L,
                "account_id", aliceAccId,
                "category_id", alice.expenseCategoryId(),
                "biz_date", "2026-03-05"
        ), alice.token());
        assertThat(earlyRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(earlyRes, "ErrorResponse").get("error_code").asText()).isEqualTo("OPENING_EFFECTIVE_DATE_VIOLATION");

        // Same-account personal transfer -> 400 SAME_ACCOUNT_TRANSFER_FORBIDDEN
        HttpResponse<String> sameAccRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "user",
                "type", "transfer",
                "amount_cent", 10000L,
                "account_id", aliceAccId,
                "to_account_id", aliceAccId,
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(sameAccRes.statusCode()).isEqualTo(400);
        assertThat(validateResponse(sameAccRes, "ErrorResponse").get("error_code").asText()).isEqualTo("SAME_ACCOUNT_TRANSFER_FORBIDDEN");

        // Linked personal transfer with stale content_epoch -> 409 CONTENT_EPOCH_MISMATCH
        JsonNode aliceAcc2 = createAccount(alice, "支付宝", 50000L, "2026-03-10");
        UUID aliceAcc2Id = UUID.fromString(aliceAcc2.get("id").asText());
        HttpResponse<String> staleEpochRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "user",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", "999",
                "type", "transfer",
                "amount_cent", 10000L,
                "account_id", aliceAccId,
                "to_account_id", aliceAcc2Id,
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(staleEpochRes.statusCode()).isEqualTo(409);
        assertThat(validateResponse(staleEpochRes, "ErrorResponse").get("error_code").asText()).isEqualTo("CONTENT_EPOCH_MISMATCH");

        // Valid linked personal transfer increments user_seq and BOTH accounts' balance_version
        HttpResponse<String> validTrfRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "scope", "user",
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "type", "transfer",
                "amount_cent", 10000L,
                "account_id", aliceAccId,
                "to_account_id", aliceAcc2Id,
                "biz_date", "2026-03-12"
        ), alice.token());
        assertThat(validTrfRes.statusCode()).isEqualTo(201);
        JsonNode trfBody = validateResponse(validTrfRes, "TransactionMutationResponse");
        assertThat(trfBody.get("account_balance_versions").get(aliceAccId.toString()).asText()).isEqualTo("2");
        assertThat(trfBody.get("account_balance_versions").get(aliceAcc2Id.toString()).asText()).isEqualTo("2");
    }

    @Test
    void concurrentOppositeTransfersAndConcurrentArchiveVsExpenseExecuteWithZeroDeadlocks() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        TestActor alice = registerAndPrepare("alice_conc@example.com", "Alice");

        JsonNode accA = createAccount(alice, "账户A", 500000L, "2026-03-01");
        JsonNode accB = createAccount(alice, "账户B", 500000L, "2026-03-01");
        UUID idA = UUID.fromString(accA.get("id").asText());
        UUID idB = UUID.fromString(accB.get("id").asText());

        // 1. 16 concurrent opposite transfers (8 A->B, 8 B->A) against real PG 16
        int pairs = 8;
        int totalTransfers = pairs * 2;
        ExecutorService pool = Executors.newFixedThreadPool(totalTransfers);
        try {
            CountDownLatch ready = new CountDownLatch(totalTransfers);
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> futures = new ArrayList<>();

            for (int i = 0; i < totalTransfers; i++) {
                final boolean aToB = (i % 2 == 0);
                Callable<Integer> task = () -> {
                    ready.countDown();
                    go.await();
                    HttpResponse<String> res = postJson("/api/v1/transactions", bodyMap(
                            "id", UUID.randomUUID(),
                            "mutation_id", UUID.randomUUID(),
                            "instance_id", alice.instanceId(),
                            "sync_epoch", alice.syncEpoch(),
                            "scope", "user",
                            "type", "transfer",
                            "amount_cent", 1000L,
                            "account_id", aToB ? idA : idB,
                            "to_account_id", aToB ? idB : idA,
                            "biz_date", "2026-03-12"
                    ), alice.token());
                    return res.statusCode();
                };
                futures.add(pool.submit(task));
            }
            ready.await();
            go.countDown();

            for (Future<Integer> f : futures) {
                assertThat(f.get()).isEqualTo(201);
            }

            // Both accounts started at version 1 and participated in all 16 transfers -> version 17
            Long verA = jdbcClient.sql("SELECT account_balance_version FROM accounts WHERE id = :id")
                    .param("id", idA).query(Long.class).single();
            Long verB = jdbcClient.sql("SELECT account_balance_version FROM accounts WHERE id = :id")
                    .param("id", idB).query(Long.class).single();
            assertThat(verA).isEqualTo(1L + totalTransfers);
            assertThat(verB).isEqualTo(1L + totalTransfers);

            // 2. Concurrent archive account C + create expense on C
            JsonNode accC = createAccount(alice, "账户C", 200000L, "2026-03-01");
            UUID idC = UUID.fromString(accC.get("id").asText());
            String baseSeqC = accC.get("last_seq").asText();

            CountDownLatch raceReady = new CountDownLatch(2);
            CountDownLatch raceGo = new CountDownLatch(1);

            Future<HttpResponse<String>> archiveFuture = pool.submit(() -> {
                raceReady.countDown();
                raceGo.await();
                return postJson("/api/v1/accounts/" + idC + "/archive", bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "instance_id", alice.instanceId(),
                        "sync_epoch", alice.syncEpoch(),
                        "base_seq", baseSeqC
                ), alice.token());
            });
            Future<HttpResponse<String>> expenseFuture = pool.submit(() -> {
                raceReady.countDown();
                raceGo.await();
                return postJson("/api/v1/transactions", bodyMap(
                        "id", UUID.randomUUID(),
                        "mutation_id", UUID.randomUUID(),
                        "instance_id", alice.instanceId(),
                        "sync_epoch", alice.syncEpoch(),
                        "scope", "ledger",
                        "ledger_id", alice.dailyLedgerId(),
                        "membership_epoch", alice.dailyMembershipEpoch(),
                        "content_epoch", alice.dailyContentEpoch(),
                        "type", "expense",
                        "amount_cent", 5000L,
                        "account_id", idC,
                        "category_id", alice.expenseCategoryId(),
                        "biz_date", "2026-03-12"
                ), alice.token());
            });

            raceReady.await();
            raceGo.countDown();

            HttpResponse<String> archiveRes = archiveFuture.get();
            HttpResponse<String> expenseRes = expenseFuture.get();

            // Zero deadlocks; archive always succeeds (200); expense either ran before archive (201) or was rejected inside lock (409 ACCOUNT_ARCHIVED)
            assertThat(archiveRes.statusCode()).isEqualTo(200);
            if (expenseRes.statusCode() != 201) {
                assertThat(expenseRes.statusCode()).isEqualTo(409);
                assertThat(validateResponse(expenseRes, "ErrorResponse").get("error_code").asText())
                        .isEqualTo("ACCOUNT_ARCHIVED");
            }

            // Any subsequent expense after archive MUST be rejected inside lock with ACCOUNT_ARCHIVED
            HttpResponse<String> afterArchiveRes = postJson("/api/v1/transactions", bodyMap(
                    "id", UUID.randomUUID(),
                    "mutation_id", UUID.randomUUID(),
                    "instance_id", alice.instanceId(),
                    "sync_epoch", alice.syncEpoch(),
                    "scope", "ledger",
                    "ledger_id", alice.dailyLedgerId(),
                    "membership_epoch", alice.dailyMembershipEpoch(),
                    "content_epoch", alice.dailyContentEpoch(),
                    "type", "expense",
                    "amount_cent", 5000L,
                    "account_id", idC,
                    "category_id", alice.expenseCategoryId(),
                    "biz_date", "2026-03-12"
            ), alice.token());
            assertThat(afterArchiveRes.statusCode()).isEqualTo(409);
            assertThat(validateResponse(afterArchiveRes, "ErrorResponse").get("error_code").asText())
                    .isEqualTo("ACCOUNT_ARCHIVED");
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    void lockOrdererRollsBackAndRetriesWhenMissingEarlierLockIsDiscovered() throws Exception {
        TestActor alice = registerAndPrepare("alice_retry@example.com", "Alice");
        JsonNode acc1 = createAccount(alice, "主卡", 10000L, "2026-03-01");
        JsonNode acc2 = createAccount(alice, "副卡", 10000L, "2026-03-01");
        UUID id1 = UUID.fromString(acc1.get("id").asText());
        UUID id2 = UUID.fromString(acc2.get("id").asText());

        AtomicInteger attempts = new AtomicInteger(0);
        String result = lockOrderer.execute(
                () -> attempts.get() == 0
                        ? WriteTransactionLockOrderer.LockPlan.of(List.of(id1), List.of(alice.userId()), List.of())
                        : WriteTransactionLockOrderer.LockPlan.of(List.of(id1, id2), List.of(alice.userId()), List.of()),
                locked -> {
                    int attempt = attempts.incrementAndGet();
                    if (attempt == 1) {
                        // Mutate user_seq then discover id2 is missing -> must roll back & retry!
                        locked.incrementUserSeq(alice.userId(), Instant.now());
                        if (!locked.hasLockedAccount(id2)) {
                            throw new WriteTransactionLockOrderer.LockSetChangedException("Missing account lock " + id2);
                        }
                    }
                    assertThat(locked.hasLockedAccount(id1)).isTrue();
                    assertThat(locked.hasLockedAccount(id2)).isTrue();
                    return "RETRIED_OK";
                }
        );

        assertThat(result).isEqualTo("RETRIED_OK");
        assertThat(attempts.get()).isEqualTo(2);
        // Verify first attempt's user_seq increment was rolled back (still equals 2 from creating 2 accounts)
        Long userSeq = jdbcClient.sql("SELECT current_seq FROM user_seq_counters WHERE user_id = :uid")
                .param("uid", alice.userId()).query(Long.class).single();
        assertThat(userSeq).isEqualTo(2L);
    }
}
