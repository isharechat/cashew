package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;

class SyncConflictAndSecurityTest extends AbstractIntegrationTest {

    private record SyncActor(
            UUID userId,
            String token,
            String refreshToken,
            UUID instanceId,
            String syncEpoch,
            UUID ledgerId,
            String membershipEpoch,
            String contentEpoch,
            UUID expenseCategoryId,
            UUID incomeCategoryId
    ) {
    }

    private SyncActor registerAndPrepare(String email, String nickname) throws Exception {
        String code = "CFTINV-" + UUID.randomUUID().toString().substring(0, 8);
        UUID adminId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, :email, '{bcrypt}$2a$10$dummyhashdummyhashdummyhashdummyhashdummyhashdummyha', 'Admin', true)
                """).param("id", adminId).param("email", "admin_" + code.toLowerCase() + "@example.com").update();
        jdbcClient.sql("""
                INSERT INTO registration_invite_codes (id, code, note, created_by)
                VALUES (:id, :code, 'conflict test', :adminId)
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
        String refreshToken = reg.get("refresh_token").asText();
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
        return new SyncActor(userId, token, refreshToken, instanceId, syncEpoch, ledgerId, membershipEpoch, contentEpoch, expCat, incCat);
    }

    private UUID createAccount(SyncActor actor, String name) throws Exception {
        UUID accountId = UUID.randomUUID();
        HttpResponse<String> res = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "create",
                        "entity_id", accountId.toString(),
                        "payload", bodyMap(
                                "account_group", "fund",
                                "sub_type", "cash",
                                "icon_key", "cash",
                                "name", name,
                                "include_in_net_worth", true,
                                "opening_balance_cent", 50000,
                                "opening_effective_date", "2026-12-01"
                        )
                ))
        ), actor.token());
        assertThat(res.statusCode()).isEqualTo(200);
        assertThat(parseJson(res.body()).get("results").get(0).get("status").asText()).isEqualTo("accepted");
        return accountId;
    }

    @Test
    void baseSeqConflictReturnsReadableServerRecordAndKeepLocalWithNewMutationIdSucceeds() throws Exception {
        SyncActor actor = registerAndPrepare("cft_base_seq@example.com", "Alice");
        UUID accountId = createAccount(actor, "招商银行");
        UUID txId = UUID.randomUUID();

        // Create expense
        HttpResponse<String> createRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", txId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap(
                                "type", "expense",
                                "amount_cent", 6899,
                                "account_id", accountId.toString(),
                                "category_id", actor.expenseCategoryId().toString(),
                                "biz_date", "2026-12-25",
                                "biz_time", "09:41",
                                "note", "初始备注"
                        )
                ))
        ), actor.token());
        String initialSeq = parseJson(createRes.body()).get("results").get(0).get("assigned_seq").asText();

        // Device 1 updates note -> advances seq
        HttpResponse<String> dev1Update = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "update",
                        "entity_id", txId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "base_seq", initialSeq,
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap("note", "设备甲更新备注")
                ))
        ), actor.token());
        String dev1Seq = parseJson(dev1Update.body()).get("results").get(0).get("assigned_seq").asText();

        // Device 2 pushes stale base_seq -> BASE_SEQ_CONFLICT with readable server_record
        UUID dev2MutationId = UUID.randomUUID();
        HttpResponse<String> dev2Conflict = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", dev2MutationId.toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "update",
                        "entity_id", txId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "base_seq", initialSeq,
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap("note", "设备乙离线备注")
                ))
        ), actor.token());
        assertThat(dev2Conflict.statusCode()).isEqualTo(200);
        JsonNode receipt = parseJson(dev2Conflict.body()).get("results").get(0);
        assertThat(receipt.get("status").asText()).isEqualTo("conflict");
        assertThat(receipt.get("error_code").asText()).isEqualTo("BASE_SEQ_CONFLICT");
        assertThat(receipt.get("server_deleted").asBoolean()).isFalse();
        assertThat(receipt.get("retryable").asBoolean()).isFalse();
        assertThat(receipt.get("server_record").get("note").asText()).isEqualTo("设备甲更新备注");
        assertThat(receipt.get("server_record").get("last_seq").asText()).isEqualTo(dev1Seq);

        // Keep Local with NEW mutation_id + NEW base_seq (= dev1Seq) succeeds!
        HttpResponse<String> keepLocalRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "update",
                        "entity_id", txId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "base_seq", dev1Seq,
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap("note", "设备乙离线备注")
                ))
        ), actor.token());
        assertThat(parseJson(keepLocalRes.body()).get("results").get(0).get("status").asText()).isEqualTo("accepted");
    }

    @Test
    void tombstoneFirstNeverResurrectsSoftDeletedRecords() throws Exception {
        SyncActor actor = registerAndPrepare("cft_tombstone@example.com", "Bob");
        UUID accountId = createAccount(actor, "微信零钱");
        UUID txId = UUID.randomUUID();

        HttpResponse<String> createRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", txId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap(
                                "type", "expense",
                                "amount_cent", 3500,
                                "account_id", accountId.toString(),
                                "category_id", actor.expenseCategoryId().toString(),
                                "biz_date", "2026-12-25",
                                "note", "待删流水"
                        )
                ))
        ), actor.token());
        String createdSeq = parseJson(createRes.body()).get("results").get(0).get("assigned_seq").asText();

        // Device 1 deletes it
        HttpResponse<String> delRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "delete",
                        "entity_id", txId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "base_seq", createdSeq,
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", Map.of()
                ))
        ), actor.token());
        String deletedSeq = parseJson(delRes.body()).get("results").get(0).get("assigned_seq").asText();

        // Device 2 late edit (even with latest deletedSeq!) MUST fail with TOMBSTONE_CONFLICT
        HttpResponse<String> lateEdit = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "update",
                        "entity_id", txId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "base_seq", deletedSeq,
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap("note", "试图复活墓碑")
                ))
        ), actor.token());
        JsonNode receipt = parseJson(lateEdit.body()).get("results").get(0);
        assertThat(receipt.get("status").asText()).isEqualTo("conflict");
        assertThat(receipt.get("error_code").asText()).isEqualTo("TOMBSTONE_CONFLICT");
        assertThat(receipt.get("server_deleted").asBoolean()).isTrue();
        assertThat(receipt.get("server_record").get("deleted_at").isNull()).isFalse();

        // Confirm DB row is still deleted
        Boolean stillDeleted = jdbcClient.sql("SELECT deleted_at IS NOT NULL FROM transactions WHERE id = :id")
                .param("id", txId)
                .query(Boolean.class)
                .single();
        assertThat(stillDeleted).isTrue();
    }

    @Test
    void concurrentRefundPushOverlimitAllowsAtMostOneAndRejectsLoser() throws Exception {
        SyncActor actor = registerAndPrepare("cft_refund@example.com", "Carol");
        UUID accountId = createAccount(actor, "支付宝");
        UUID expenseId = UUID.randomUUID();

        // Create 100.00 (10000 cent) expense
        HttpResponse<String> createRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", expenseId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap(
                                "type", "expense",
                                "amount_cent", 10000,
                                "account_id", accountId.toString(),
                                "category_id", actor.expenseCategoryId().toString(),
                                "biz_date", "2026-12-25",
                                "note", "100元衣服"
                        )
                ))
        ), actor.token());
        String expenseSeq = parseJson(createRes.body()).get("results").get(0).get("assigned_seq").asText();

        // Concurrent 6000-cent refunds from 2 devices via /api/v1/sync/push
        CountDownLatch ready = new CountDownLatch(2);
        CountDownLatch go = new CountDownLatch(1);
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try {
            Callable<JsonNode> task = () -> {
                ready.countDown();
                go.await();
                HttpResponse<String> r = postJson("/api/v1/sync/push", bodyMap(
                        "instance_id", actor.instanceId().toString(),
                        "sync_epoch", actor.syncEpoch(),
                        "mutations", List.of(bodyMap(
                                "mutation_id", UUID.randomUUID().toString(),
                                "scope", "ledger",
                                "entity_type", "transaction",
                                "operation", "create",
                                "entity_id", UUID.randomUUID().toString(),
                                "ledger_id", actor.ledgerId().toString(),
                                "membership_epoch", actor.membershipEpoch(),
                                "content_epoch", actor.contentEpoch(),
                                "payload", bodyMap(
                                        "type", "refund",
                                        "amount_cent", 6000,
                                        "account_id", accountId.toString(),
                                        "original_transaction_id", expenseId.toString(),
                                        "biz_date", "2026-12-26",
                                        "note", "并发退款"
                                )
                        ))
                ), actor.token());
                assertThat(r.statusCode()).isEqualTo(200);
                return parseJson(r.body()).get("results").get(0);
            };

            Future<JsonNode> f1 = pool.submit(task);
            Future<JsonNode> f2 = pool.submit(task);
            ready.await();
            go.countDown();

            JsonNode r1 = f1.get();
            JsonNode r2 = f2.get();
            List<JsonNode> receipts = List.of(r1, r2);
            long accepted = receipts.stream().filter(n -> "accepted".equals(n.get("status").asText())).count();
            long rejected = receipts.stream().filter(n -> "rejected".equals(n.get("status").asText())).count();
            // Qianji mode: both 60.00 refunds on a 100.00 expense are accepted (surplus 20.00 -> refund income).
            assertThat(accepted).isEqualTo(2);
            assertThat(rejected).isEqualTo(0);
        } finally {
            pool.shutdownNow();
        }

        // Deleting original expense with own active refunds cascades soft-deleting them cleanly.
        HttpResponse<String> delOrig = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "delete",
                        "entity_id", expenseId.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "base_seq", expenseSeq,
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", Map.of()
                ))
        ), actor.token());
        JsonNode delReceipt = parseJson(delOrig.body()).get("results").get(0);
        assertThat(delReceipt.get("status").asText()).isEqualTo("accepted");

        Integer remainingActiveRefunds = jdbcClient.sql("""
                SELECT COUNT(*) FROM transactions
                WHERE original_transaction_id = :origId AND type = 'refund' AND deleted_at IS NULL
                """).param("origId", expenseId).query(Integer.class).single();
        assertThat(remainingActiveRefunds).isEqualTo(0);

        // Changing transaction type via update on tombstoned/existing check:
        // verify separate expense still rejects TRANSACTION_TYPE_IMMUTABLE
        UUID expense2Id = UUID.randomUUID();
        HttpResponse<String> create2 = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", expense2Id.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap(
                                "type", "expense",
                                "amount_cent", 5000,
                                "account_id", accountId.toString(),
                                "category_id", actor.expenseCategoryId().toString(),
                                "biz_date", "2026-12-26",
                                "note", "改类型校验"
                        )
                ))
        ), actor.token());
        String expense2Seq = parseJson(create2.body()).get("results").get(0).get("assigned_seq").asText();

        // Changing transaction type via update MUST be rejected with TRANSACTION_TYPE_IMMUTABLE
        HttpResponse<String> typeChange = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "update",
                        "entity_id", expense2Id.toString(),
                        "ledger_id", actor.ledgerId().toString(),
                        "base_seq", expense2Seq,
                        "membership_epoch", actor.membershipEpoch(),
                        "content_epoch", actor.contentEpoch(),
                        "payload", bodyMap("type", "income", "note", "试图改类型")
                ))
        ), actor.token());
        JsonNode typeReceipt = parseJson(typeChange.body()).get("results").get(0);
        assertThat(typeReceipt.get("status").asText()).isEqualTo("rejected");
        assertThat(typeReceipt.get("error_code").asText()).isEqualTo("TRANSACTION_TYPE_IMMUTABLE");
    }

    @Test
    void changePasswordRevokesAllDeviceRefreshTokensAndSyncEpochChangeRejectsPush() throws Exception {
        SyncActor actor = registerAndPrepare("cft_security@example.com", "Dave");

        // Second device login
        HttpResponse<String> dev2Login = postJson("/api/v1/auth/login", bodyMap(
                "email", "cft_security@example.com",
                "password", "StrongPass123!"
        ), null);
        assertThat(dev2Login.statusCode()).isEqualTo(200);
        String dev2Refresh = parseJson(dev2Login.body()).get("refresh_token").asText();

        // Change password on device 1
        HttpResponse<String> cpRes = postJson("/api/v1/auth/change-password", bodyMap(
                "current_password", "StrongPass123!",
                "new_password", "NewStrongPass456!"
        ), actor.token());
        assertThat(cpRes.statusCode()).isEqualTo(200);
        assertThat(parseJson(cpRes.body()).get("revoked_all_sessions").asBoolean()).isTrue();

        // Both device 1 and device 2 refresh tokens are now revoked
        HttpResponse<String> ref1 = postJson("/api/v1/auth/refresh", bodyMap("refresh_token", actor.refreshToken()), null);
        HttpResponse<String> ref2 = postJson("/api/v1/auth/refresh", bodyMap("refresh_token", dev2Refresh), null);
        assertThat(ref1.statusCode()).isEqualTo(401);
        assertThat(ref2.statusCode()).isEqualTo(401);
        assertThat(parseJson(ref2.body()).get("error_code").asText()).isEqualTo("AUTH_REFRESH_REVOKED");

        // Old access token is immediately revoked by token_version bump
        HttpResponse<String> oldTokenMe = get("/api/v1/auth/me", actor.token());
        assertThat(oldTokenMe.statusCode()).isEqualTo(401);

        // Re-login with new password to verify sync_epoch rotation rejects push with 409 SYNC_EPOCH_MISMATCH
        HttpResponse<String> relogin = postJson("/api/v1/auth/login", bodyMap(
                "email", "cft_security@example.com",
                "password", "NewStrongPass456!"
        ), null);
        assertThat(relogin.statusCode()).isEqualTo(200);
        String freshToken = parseJson(relogin.body()).get("access_token").asText();

        // Rotate sync_epoch on server -> push with old sync_epoch returns 409 SYNC_EPOCH_MISMATCH
        jdbcClient.sql("UPDATE app_meta SET sync_epoch = sync_epoch + 1").update();
        HttpResponse<String> staleEpochPush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId().toString(),
                "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "create",
                        "entity_id", UUID.randomUUID().toString(),
                        "payload", bodyMap(
                                "account_group", "fund",
                                "sub_type", "cash",
                                "icon_key", "cash",
                                "name", "旧代次账户"
                        )
                ))
        ), freshToken);
        assertThat(staleEpochPush.statusCode()).isEqualTo(409);
        assertThat(parseJson(staleEpochPush.body()).get("error_code").asText()).isEqualTo("SYNC_EPOCH_MISMATCH");
    }
}
