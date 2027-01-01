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

import static org.assertj.core.api.Assertions.assertThat;

class DualDomainSyncIntegrationTest extends AbstractIntegrationTest {

    private record SyncActor(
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

    private SyncActor registerAndPrepare(String email, String nickname) throws Exception {
        String code = "SYNCINV-" + UUID.randomUUID().toString().substring(0, 8);
        UUID adminId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin)
                VALUES (:id, :email, '{bcrypt}$2a$10$dummyhashdummyhashdummyhashdummyhashdummyhashdummyha', 'Admin', true)
                """).param("id", adminId).param("email", "admin_" + code.toLowerCase() + "@example.com").update();
        jdbcClient.sql("""
                INSERT INTO registration_invite_codes (id, code, note, created_by)
                VALUES (:id, :code, 'sync test', :adminId)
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

        return new SyncActor(userId, token, instanceId, syncEpoch, ledgerId, membershipEpoch, contentEpoch, expCat, incCat);
    }

    @Test
    void handshakeReturnsManifestRevokedLedgersAndRejectsMismatchedInstanceOrProtocol() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        SyncActor alice = registerAndPrepare("alice_hs@example.com", "Alice");
        UUID revokedLedgerId = UUID.randomUUID();

        HttpResponse<String> res = postJson("/api/v1/sync/handshake", bodyMap(
                "instance_id", alice.instanceId(),
                "client_protocol_version", 1,
                "client_version", "1.1.0",
                "client_sync_epoch", alice.syncEpoch(),
                "known_ledger_ids", List.of(alice.dailyLedgerId(), revokedLedgerId)
        ), alice.token());

        assertThat(res.statusCode()).isEqualTo(200);
        JsonNode body = validateResponse(res, "SyncHandshakeResponse");
        assertThat(body.get("instance_id").asText()).isEqualTo(alice.instanceId().toString());
        assertThat(body.get("sync_epoch").asText()).isEqualTo("1");
        assertThat(body.get("sync_epoch_changed").asBoolean()).isFalse();
        assertThat(body.get("user_latest_seq").asText()).isEqualTo("0");
        assertThat(body.get("ledgers").size()).isEqualTo(1);
        assertThat(body.get("ledgers").get(0).get("ledger_id").asText()).isEqualTo(alice.dailyLedgerId().toString());
        assertThat(body.get("ledgers").get(0).get("membership_epoch").asText()).isEqualTo("1");
        assertThat(body.get("ledgers").get(0).get("content_epoch").asText()).isEqualTo("1");
        assertThat(body.get("revoked_ledger_ids").size()).isEqualTo(1);
        assertThat(body.get("revoked_ledger_ids").get(0).asText()).isEqualTo(revokedLedgerId.toString());

        // Mismatched instance_id -> 409 INSTANCE_ID_MISMATCH
        HttpResponse<String> badInstance = postJson("/api/v1/sync/handshake", bodyMap(
                "instance_id", UUID.randomUUID(),
                "client_protocol_version", 1,
                "client_version", "1.1.0",
                "client_sync_epoch", alice.syncEpoch(),
                "known_ledger_ids", List.of()
        ), alice.token());
        assertThat(badInstance.statusCode()).isEqualTo(409);
        assertThat(validateResponse(badInstance, "ErrorResponse").get("error_code").asText())
                .isEqualTo("INSTANCE_ID_MISMATCH");

        // Unsupported protocol version -> 426 PROTOCOL_VERSION_UNSUPPORTED
        HttpResponse<String> badProto = postJson("/api/v1/sync/handshake", bodyMap(
                "instance_id", alice.instanceId(),
                "client_protocol_version", 99,
                "client_version", "1.1.0",
                "client_sync_epoch", alice.syncEpoch(),
                "known_ledger_ids", List.of()
        ), alice.token());
        assertThat(badProto.statusCode()).isEqualTo(426);
        assertThat(validateResponse(badProto, "ErrorResponse").get("error_code").asText())
                .isEqualTo("PROTOCOL_VERSION_UNSUPPORTED");

        // Sync epoch rotation -> sync_epoch_changed = true
        jdbcClient.sql("UPDATE app_meta SET sync_epoch = 2 WHERE singleton_id = 1").update();
        HttpResponse<String> epochChanged = postJson("/api/v1/sync/handshake", bodyMap(
                "instance_id", alice.instanceId(),
                "client_protocol_version", 1,
                "client_version", "1.1.0",
                "client_sync_epoch", "1",
                "known_ledger_ids", List.of(alice.dailyLedgerId())
        ), alice.token());
        assertThat(epochChanged.statusCode()).isEqualTo(200);
        JsonNode epochBody = validateResponse(epochChanged, "SyncHandshakeResponse");
        assertThat(epochBody.get("sync_epoch").asText()).isEqualTo("2");
        assertThat(epochBody.get("sync_epoch_changed").asBoolean()).isTrue();
    }

    @Test
    void invalidCreditRuleDoesNotAbortOtherPushItems() throws Exception {
        SyncActor actor = registerAndPrepare("credit_sync@example.com", "Credit");
        var mutations = List.of("current_cycle", "previous_cycle").stream().map(inclusion -> bodyMap(
                "mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                "operation", "create", "entity_id", UUID.randomUUID(),
                "payload", bodyMap("account_group", "credit", "sub_type", "credit_card",
                        "icon_key", "bank_citic", "name", inclusion, "opening_balance_cent", 0L,
                        "statement_day", 15, "statement_day_inclusion", inclusion,
                        "due_day_rule", bodyMap("rule_type", "days_after_statement", "value", 20))
        )).toList();
        var response = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", mutations), actor.token());
        assertThat(response.statusCode()).isEqualTo(200);
        var results = validateResponse(response, "SyncPushResponse").get("results");
        assertThat(results.get(0).get("status").asText()).isEqualTo("rejected");
        assertThat(results.get(0).get("error_code").asText()).isEqualTo("VALIDATION_FAILED");
        assertThat(results.get(1).get("status").asText()).isEqualTo("accepted");
        assertThat(results.get(1).get("assigned_seq").asText()).isEqualTo("1");

        // P1-8: empty/whitespace enum tokens and non-integral numbers must be rejected per item
        var malformedBatch = List.of(
                bodyMap("mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "create", "entity_id", UUID.randomUUID(),
                        "payload", bodyMap("account_group", "credit", "sub_type", "credit_card",
                                "icon_key", "bank_citic", "name", "blank_inc", "opening_balance_cent", 0L,
                                "statement_day", 15, "statement_day_inclusion", "",
                                "due_day_rule", bodyMap("rule_type", "days_after_statement", "value", 20))),
                bodyMap("mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "create", "entity_id", UUID.randomUUID(),
                        "payload", bodyMap("account_group", "credit", "sub_type", "credit_card",
                                "icon_key", "bank_citic", "name", "padded_inc", "opening_balance_cent", 0L,
                                "statement_day", 15, "statement_day_inclusion", " previous_cycle ",
                                "due_day_rule", bodyMap("rule_type", "days_after_statement", "value", 20))),
                bodyMap("mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "create", "entity_id", UUID.randomUUID(),
                        "payload", bodyMap("account_group", "credit", "sub_type", "credit_card",
                                "icon_key", "bank_citic", "name", "str_limit", "opening_balance_cent", 0L,
                                "credit_limit_cent", "not-a-number")),
                bodyMap("mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "create", "entity_id", UUID.randomUUID(),
                        "payload", bodyMap("account_group", "credit", "sub_type", "credit_card",
                                "icon_key", "bank_citic", "name", "frac_day", "opening_balance_cent", 0L,
                                "statement_day", 15.5,
                                "due_day_rule", bodyMap("rule_type", "days_after_statement", "value", 20))),
                bodyMap("mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "create", "entity_id", UUID.randomUUID(),
                        "payload", bodyMap("account_group", "fund", "sub_type", "cash",
                                "icon_key", "cash", "name", "valid_tail", "opening_balance_cent", 0L))
        );
        var malformedRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", malformedBatch), actor.token());
        assertThat(malformedRes.statusCode()).isEqualTo(200);
        var malResults = validateResponse(malformedRes, "SyncPushResponse").get("results");
        for (int i = 0; i < 4; i++) {
            assertThat(malResults.get(i).get("status").asText()).isEqualTo("rejected");
            assertThat(malResults.get(i).get("error_code").asText()).isEqualTo("VALIDATION_FAILED");
        }
        assertThat(malResults.get(4).get("status").asText()).isEqualTo("accepted");
    }

    @Test
    void openingBalanceEditOnConfirmedCardResetsSplitWithoutAbortingBatch() throws Exception {
        SyncActor actor = registerAndPrepare("split_sync@example.com", "SplitSync");
        UUID cardId = UUID.randomUUID();
        var createRes = postJson("/api/v1/accounts", bodyMap(
                "id", cardId, "mutation_id", UUID.randomUUID(),
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "account_group", "credit", "sub_type", "credit_card",
                "icon_key", "bank_cmb", "name", "招行分拆卡",
                "include_in_net_worth", true,
                "opening_balance_cent", -100000L, "opening_effective_date", "2026-01-10",
                "credit_limit_cent", 2000000L, "statement_day", 15,
                "due_day_rule", bodyMap("rule_type", "days_after_statement", "value", 20),
                "statement_day_inclusion", "previous_cycle"
        ), actor.token());
        assertThat(createRes.statusCode()).isEqualTo(201);
        String seq1 = parseJson(createRes.body()).get("last_seq").asText();

        var splitRes = postJson("/api/v1/accounts/" + cardId + "/credit-card-split", bodyMap(
                "command_id", UUID.randomUUID(), "instance_id", actor.instanceId(),
                "sync_epoch", actor.syncEpoch(), "base_seq", seq1,
                "baseline_statement_date", "2026-01-15", "opening_billed_debt_cent", 80000L
        ), actor.token());
        assertThat(splitRes.statusCode()).isEqualTo(200);
        String seq2 = parseJson(splitRes.body()).get("last_seq").asText();

        // P1-1: raise opening balance from -100000 to -30000 (less than old billed 80000)
        // along with a second unrelated account creation in the same batch.
        UUID siblingId = UUID.randomUUID();
        var pushRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(
                        bodyMap("mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                                "operation", "update", "entity_id", cardId, "base_seq", seq2,
                                "payload", bodyMap("name", "招行分拆卡", "icon_key", "bank_cmb",
                                        "opening_balance_cent", -30000L, "opening_effective_date", "2026-01-10")),
                        bodyMap("mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                                "operation", "create", "entity_id", siblingId,
                                "payload", bodyMap("account_group", "fund", "sub_type", "cash",
                                        "icon_key", "cash", "name", "同批现金", "opening_balance_cent", 0L))
                )), actor.token());
        assertThat(pushRes.statusCode()).isEqualTo(200);
        var results = validateResponse(pushRes, "SyncPushResponse").get("results");
        assertThat(results.get(0).get("status").asText()).isEqualTo("accepted");
        assertThat(results.get(1).get("status").asText()).isEqualTo("accepted");

        String state = jdbcClient.sql("SELECT debt_baseline_state FROM accounts WHERE id = :id")
                .param("id", cardId).query(String.class).single();
        Boolean billedCleared = jdbcClient.sql("SELECT opening_billed_debt_cent IS NULL FROM accounts WHERE id = :id")
                .param("id", cardId).query(Boolean.class).single();
        assertThat(state).isEqualTo("pending_split");
        assertThat(billedCleared).isTrue();
    }

    @Test
    void pushDependencySequenceIdempotencyConcurrencyReauthAndItemIsolation() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        SyncActor alice = registerAndPrepare("alice_push@example.com", "Alice");

        UUID accountAId = UUID.randomUUID();
        UUID mutCreateA = UUID.randomUUID();
        UUID txExpenseId = UUID.randomUUID();
        UUID mutExpense = UUID.randomUUID();
        UUID mutArchiveA = UUID.randomUUID();

        // 1. Push create A
        Map<String, Object> createAPayload = bodyMap(
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", "招行储蓄卡",
                "note", "主卡",
                "include_in_net_worth", true,
                "opening_balance_cent", 50000L,
                "opening_effective_date", "2026-03-01",
                "sort", 0
        );
        HttpResponse<String> push1 = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", mutCreateA,
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "create",
                        "entity_id", accountAId,
                        "payload", createAPayload
                ))
        ), alice.token());
        assertThat(push1.statusCode()).isEqualTo(200);
        JsonNode push1Body = validateResponse(push1, "SyncPushResponse");
        JsonNode rCreateA = push1Body.get("results").get(0);
        assertThat(rCreateA.get("status").asText()).isEqualTo("accepted");
        String seqCreateA = rCreateA.get("assigned_seq").asText();
        assertThat(seqCreateA).isEqualTo("1");
        assertThat(rCreateA.get("account_balance_versions").get(accountAId.toString()).asText()).isEqualTo("1");

        // 2. Push expense on A -> archive A in dependency order (same batch)
        Map<String, Object> expensePayload = bodyMap(
                "type", "expense",
                "amount_cent", 12500L,
                "account_id", accountAId,
                "category_id", alice.expenseCategoryId(),
                "biz_date", "2026-03-10",
                "biz_time", "12:30",
                "note", "午餐"
        );
        HttpResponse<String> push2 = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(
                        bodyMap(
                                "mutation_id", mutExpense,
                                "scope", "ledger",
                                "entity_type", "transaction",
                                "operation", "create",
                                "entity_id", txExpenseId,
                                "ledger_id", alice.dailyLedgerId(),
                                "membership_epoch", alice.dailyMembershipEpoch(),
                                "content_epoch", alice.dailyContentEpoch(),
                                "payload", expensePayload
                        ),
                        bodyMap(
                                "mutation_id", mutArchiveA,
                                "scope", "user",
                                "entity_type", "account",
                                "operation", "archive",
                                "entity_id", accountAId,
                                "base_seq", seqCreateA,
                                "payload", bodyMap()
                        )
                )
        ), alice.token());
        assertThat(push2.statusCode()).isEqualTo(200);
        JsonNode push2Body = validateResponse(push2, "SyncPushResponse");
        assertThat(push2Body.get("results").get(0).get("status").asText()).isEqualTo("accepted");
        assertThat(push2Body.get("results").get(0).get("account_balance_versions").get(accountAId.toString()).asText())
                .isEqualTo("2");
        assertThat(push2Body.get("results").get(1).get("status").asText()).isEqualTo("accepted");
        assertThat(push2Body.get("results").get(1).get("assigned_seq").asText()).isEqualTo("2");

        // 3. Idempotent replay (same mutation_id, different key order) -> idempotent_replay, no new seq!
        Map<String, Object> reorderedPayload = bodyMap(
                "sort", 0,
                "opening_effective_date", "2026-03-01",
                "opening_balance_cent", 50000L,
                "include_in_net_worth", true,
                "note", "主卡",
                "name", "招行储蓄卡",
                "icon_key", "bank_cmb",
                "sub_type", "bank_card",
                "account_group", "fund"
        );
        HttpResponse<String> replay = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", mutCreateA,
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "create",
                        "entity_id", accountAId,
                        "payload", reorderedPayload
                ))
        ), alice.token());
        assertThat(replay.statusCode()).isEqualTo(200);
        JsonNode replayBody = validateResponse(replay, "SyncPushResponse");
        assertThat(replayBody.get("results").get(0).get("status").asText()).isEqualTo("idempotent_replay");
        assertThat(replayBody.get("results").get(0).get("assigned_seq").asText()).isEqualTo(seqCreateA);
        long userSeqAfterReplay = jdbcClient.sql("SELECT current_seq FROM user_seq_counters WHERE user_id = :uid")
                .param("uid", alice.userId()).query(Long.class).single();
        assertThat(userSeqAfterReplay).isEqualTo(2L);

        // 4. Same mutation_id, DIFFERENT payload -> rejected with IDEMPOTENCY_PAYLOAD_MISMATCH
        Map<String, Object> tamperedPayload = bodyMap(
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", "篡改名称",
                "note", "主卡",
                "include_in_net_worth", true,
                "opening_balance_cent", 50000L,
                "opening_effective_date", "2026-03-01",
                "sort", 0
        );
        HttpResponse<String> mismatch = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", mutCreateA,
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "create",
                        "entity_id", accountAId,
                        "payload", tamperedPayload
                ))
        ), alice.token());
        assertThat(mismatch.statusCode()).isEqualTo(200);
        JsonNode mismatchBody = validateResponse(mismatch, "SyncPushResponse");
        assertThat(mismatchBody.get("results").get(0).get("status").asText()).isEqualTo("rejected");
        assertThat(mismatchBody.get("results").get(0).get("error_code").asText()).isEqualTo("IDEMPOTENCY_PAYLOAD_MISMATCH");

        // 5. Concurrent same mutation_id from 2 connections -> exactly 1 accepted, 1 idempotent_replay, 1 seq increment
        UUID accountBId = UUID.randomUUID();
        UUID concurrentMutId = UUID.randomUUID();
        Map<String, Object> createBReq = bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", concurrentMutId,
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "create",
                        "entity_id", accountBId,
                        "payload", bodyMap(
                                "account_group", "fund",
                                "sub_type", "alipay",
                                "icon_key", "alipay",
                                "name", "支付宝",
                                "include_in_net_worth", true,
                                "opening_balance_cent", 20000L,
                                "opening_effective_date", "2026-03-01",
                                "sort", 1
                        )
                ))
        );
        CountDownLatch ready = new CountDownLatch(2);
        CountDownLatch start = new CountDownLatch(1);
        ExecutorService pool = Executors.newFixedThreadPool(2);
        List<Future<HttpResponse<String>>> futures = new ArrayList<>();
        for (int i = 0; i < 2; i++) {
            Callable<HttpResponse<String>> task = () -> {
                ready.countDown();
                start.await();
                return postJson("/api/v1/sync/push", createBReq, alice.token());
            };
            futures.add(pool.submit(task));
        }
        ready.await();
        start.countDown();
        List<String> statuses = new ArrayList<>();
        List<String> seqs = new ArrayList<>();
        for (Future<HttpResponse<String>> f : futures) {
            HttpResponse<String> r = f.get();
            assertThat(r.statusCode()).isEqualTo(200);
            JsonNode item = validateResponse(r, "SyncPushResponse").get("results").get(0);
            statuses.add(item.get("status").asText());
            seqs.add(item.get("assigned_seq").asText());
        }
        pool.shutdown();
        assertThat(statuses).containsExactlyInAnyOrder("accepted", "idempotent_replay");
        assertThat(seqs).containsExactly("3", "3");
        long userSeqAfterConcurrent = jdbcClient.sql("SELECT current_seq FROM user_seq_counters WHERE user_id = :uid")
                .param("uid", alice.userId()).query(Long.class).single();
        assertThat(userSeqAfterConcurrent).isEqualTo(3L);

        // 6. Mixed batch: stale base_seq conflict on account B + valid account C creation in same batch
        UUID accountCId = UUID.randomUUID();
        HttpResponse<String> mixed = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(
                        bodyMap(
                                "mutation_id", UUID.randomUUID(),
                                "scope", "user",
                                "entity_type", "account",
                                "operation", "update",
                                "entity_id", accountBId,
                                "base_seq", "999",
                                "payload", bodyMap(
                                        "name", "支付宝改名",
                                        "icon_key", "alipay",
                                        "include_in_net_worth", true,
                                        "opening_balance_cent", 20000L,
                                        "opening_effective_date", "2026-03-01",
                                        "sort", 1
                                )
                        ),
                        bodyMap(
                                "mutation_id", UUID.randomUUID(),
                                "scope", "user",
                                "entity_type", "account",
                                "operation", "create",
                                "entity_id", accountCId,
                                "payload", bodyMap(
                                        "account_group", "fund",
                                        "sub_type", "wechat",
                                        "icon_key", "wechat",
                                        "name", "微信零钱",
                                        "include_in_net_worth", true,
                                        "opening_balance_cent", 10000L,
                                        "opening_effective_date", "2026-03-01",
                                        "sort", 2
                                )
                        )
                )
        ), alice.token());
        assertThat(mixed.statusCode()).isEqualTo(200);
        JsonNode mixedBody = validateResponse(mixed, "SyncPushResponse");
        JsonNode conflictItem = mixedBody.get("results").get(0);
        assertThat(conflictItem.get("status").asText()).isEqualTo("conflict");
        assertThat(conflictItem.get("error_code").asText()).isEqualTo("BASE_SEQ_CONFLICT");
        assertThat(conflictItem.get("server_deleted").asBoolean()).isFalse();
        assertThat(conflictItem.get("server_record").get("last_seq").asText()).isEqualTo("3");
        assertThat(mixedBody.get("results").get(1).get("status").asText()).isEqualTo("accepted");

        // 7. User-scope transfer referencing ledger with stale content_epoch -> rejected with CONTENT_EPOCH_MISMATCH
        HttpResponse<String> staleRef = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "user",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", UUID.randomUUID(),
                        "referenced_ledger_id", alice.dailyLedgerId(),
                        "referenced_ledger_membership_epoch", alice.dailyMembershipEpoch(),
                        "referenced_ledger_content_epoch", "999",
                        "payload", bodyMap(
                                "type", "transfer",
                                "amount_cent", 5000L,
                                "account_id", accountBId,
                                "to_account_id", accountCId,
                                "ledger_id", alice.dailyLedgerId(),
                                "biz_date", "2026-03-11",
                                "biz_time", "10:00"
                        )
                ))
        ), alice.token());
        assertThat(staleRef.statusCode()).isEqualTo(200);
        JsonNode staleRefItem = validateResponse(staleRef, "SyncPushResponse").get("results").get(0);
        assertThat(staleRefItem.get("status").asText()).isEqualTo("rejected");
        assertThat(staleRefItem.get("error_code").asText()).isEqualTo("CONTENT_EPOCH_MISMATCH");

        // 8. Re-auth before replay: revoke Alice's membership on dailyLedger, then replay mutExpense -> AUTH_FORBIDDEN
        jdbcClient.sql("UPDATE ledger_members SET status = 'removed' WHERE ledger_id = :lid AND user_id = :uid")
                .param("lid", alice.dailyLedgerId()).param("uid", alice.userId()).update();
        HttpResponse<String> replayAfterRevoke = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", mutExpense,
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", txExpenseId,
                        "ledger_id", alice.dailyLedgerId(),
                        "membership_epoch", alice.dailyMembershipEpoch(),
                        "content_epoch", alice.dailyContentEpoch(),
                        "payload", expensePayload
                ))
        ), alice.token());
        assertThat(replayAfterRevoke.statusCode()).isEqualTo(200);
        JsonNode revokedItem = validateResponse(replayAfterRevoke, "SyncPushResponse").get("results").get(0);
        assertThat(revokedItem.get("status").asText()).isEqualTo("rejected");
        assertThat(revokedItem.get("error_code").asText()).isEqualTo("AUTH_FORBIDDEN");
    }

    @Test
    void consistentRoundPaginationExpiryPerPageReauthAndMigrationViewIsolation() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        SyncActor alice = registerAndPrepare("alice_round@example.com", "Alice");

        // Create account X (opening 50,000 cent)
        UUID accountXId = UUID.randomUUID();
        HttpResponse<String> accPush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "create",
                        "entity_id", accountXId,
                        "payload", bodyMap(
                                "account_group", "fund",
                                "sub_type", "bank_card",
                                "icon_key", "bank_cmb",
                                "name", "招行X卡",
                                "include_in_net_worth", true,
                                "opening_balance_cent", 50000L,
                                "opening_effective_date", "2026-03-01",
                                "sort", 0
                        )
                ))
        ), alice.token());
        assertThat(accPush.statusCode()).isEqualTo(200);

        // Seed 520 ledger transactions directly to verify > 500 bounded pagination
        long seq = jdbcClient.sql("SELECT current_seq FROM ledger_seq_counters WHERE ledger_id = :lid")
                .param("lid", alice.dailyLedgerId()).query(Long.class).single();
        for (int i = 1; i <= 520; i++) {
            seq++;
            jdbcClient.sql("""
                    INSERT INTO transactions (
                        id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                        account_id, category_id, note, source, biz_date, biz_time,
                        created_by, created_at, updated_at, last_seq
                    ) VALUES (
                        :id, 'ledger', :uid, :lid, false, 'expense', 100,
                        :accId, :catId, :note, 'manual', DATE '2026-03-10', '10:00',
                        :uid, NOW(), NOW(), :seq
                    )
                    """)
                    .param("id", UUID.randomUUID())
                    .param("uid", alice.userId())
                    .param("lid", alice.dailyLedgerId())
                    .param("accId", accountXId)
                    .param("catId", alice.expenseCategoryId())
                    .param("note", "tx-" + i)
                    .param("seq", seq)
                    .update();
        }
        jdbcClient.sql("UPDATE ledger_seq_counters SET current_seq = :seq WHERE ledger_id = :lid")
                .param("seq", seq).param("lid", alice.dailyLedgerId()).update();

        // 1. Open consistent sync round (201)
        HttpResponse<String> roundRes = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "ledger_ids", List.of(alice.dailyLedgerId())
        ), alice.token());
        assertThat(roundRes.statusCode()).isEqualTo(201);
        JsonNode roundBody = validateResponse(roundRes, "SyncRoundResponse");
        String roundId = roundBody.get("sync_round_id").asText();
        assertThat(roundBody.get("user_high_watermark").asText()).isEqualTo("1");
        assertThat(roundBody.get("account_balance_versions").get(accountXId.toString()).asText()).isEqualTo("1");
        assertThat(roundBody.get("ledgers").size()).isEqualTo(1);
        String ledgerWatermark = roundBody.get("ledgers").get(0).get("high_watermark").asText();
        assertThat(Long.parseLong(ledgerWatermark)).isEqualTo(seq);

        // 2. Pull user scope
        HttpResponse<String> userPull = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "sync_round_id", roundId,
                "since_seq", "0",
                "page_size", 500
        ), alice.token());
        assertThat(userPull.statusCode()).isEqualTo(200);
        JsonNode userPullBody = validateResponse(userPull, "SyncPullUserResponse");
        assertThat(userPullBody.get("has_more").asBoolean()).isFalse();
        assertThat(userPullBody.get("items").size()).isEqualTo(1);
        assertThat(userPullBody.get("items").get(0).get("entity_type").asText()).isEqualTo("account");

        // 3. Pull ledger scope across multiple pages (> 500 items: categories + 520 txns)
        int totalLedgerItems = 0;
        String snapshotId = null;
        String pageToken = null;
        int pageCount = 0;
        boolean hasMore = true;
        while (hasMore) {
            pageCount++;
            HttpResponse<String> pageRes = postJson("/api/v1/sync/pull/ledger", bodyMap(
                    "instance_id", alice.instanceId(),
                    "sync_epoch", alice.syncEpoch(),
                    "sync_round_id", roundId,
                    "ledger_id", alice.dailyLedgerId(),
                    "membership_epoch", alice.dailyMembershipEpoch(),
                    "content_epoch", alice.dailyContentEpoch(),
                    "since_seq", "0",
                    "snapshot_id", snapshotId,
                    "page_token", pageToken,
                    "page_size", 500
            ), alice.token());
            assertThat(pageRes.statusCode()).isEqualTo(200);
            JsonNode pageBody = validateResponse(pageRes, "SyncPullLedgerResponse");
            snapshotId = pageBody.get("snapshot_id").asText();
            hasMore = pageBody.get("has_more").asBoolean();
            pageToken = pageBody.get("next_page_token").isNull() ? null : pageBody.get("next_page_token").asText();
            totalLedgerItems += pageBody.get("items").size();
            assertThat(pageBody.get("items").size()).isLessThanOrEqualTo(500);
        }
        assertThat(pageCount).isGreaterThanOrEqualTo(2);
        assertThat(totalLedgerItems).isGreaterThan(520);

        // 4. Advance clock past expires_at -> 410 SNAPSHOT_EXPIRED
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:10:00Z"));
        HttpResponse<String> expiredRes = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "sync_round_id", roundId,
                "since_seq", "0",
                "page_size", 500
        ), alice.token());
        assertThat(expiredRes.statusCode()).isEqualTo(410);
        assertThat(validateResponse(expiredRes, "ErrorResponse").get("error_code").asText())
                .isEqualTo("SNAPSHOT_EXPIRED");

        // 5. Mid-pagination content_epoch bump (simulated migration) -> 409 CONTENT_EPOCH_MISMATCH + invalidates round
        HttpResponse<String> round2Res = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "ledger_ids", List.of(alice.dailyLedgerId())
        ), alice.token());
        assertThat(round2Res.statusCode()).isEqualTo(201);
        String round2Id = parseJson(round2Res.body()).get("sync_round_id").asText();

        // Pull page 1 OK
        HttpResponse<String> r2p1 = postJson("/api/v1/sync/pull/ledger", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "sync_round_id", round2Id,
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "since_seq", "0",
                "page_size", 200
        ), alice.token());
        assertThat(r2p1.statusCode()).isEqualTo(200);
        JsonNode r2p1Body = parseJson(r2p1.body());

        // Bump content_epoch on ledger before page 2
        jdbcClient.sql("UPDATE ledgers SET content_epoch = content_epoch + 1 WHERE id = :lid")
                .param("lid", alice.dailyLedgerId()).update();

        HttpResponse<String> r2p2 = postJson("/api/v1/sync/pull/ledger", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "sync_round_id", round2Id,
                "ledger_id", alice.dailyLedgerId(),
                "membership_epoch", alice.dailyMembershipEpoch(),
                "content_epoch", alice.dailyContentEpoch(),
                "since_seq", "0",
                "snapshot_id", r2p1Body.get("snapshot_id").asText(),
                "page_token", r2p1Body.get("next_page_token").asText(),
                "page_size", 200
        ), alice.token());
        assertThat(r2p2.statusCode()).isEqualTo(409);
        assertThat(validateResponse(r2p2, "ErrorResponse").get("error_code").asText())
                .isEqualTo("CONTENT_EPOCH_MISMATCH");

        // Whole round is now invalidated -> pull/user on round2Id also returns 410 SNAPSHOT_EXPIRED
        HttpResponse<String> r2User = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "sync_round_id", round2Id,
                "since_seq", "0",
                "page_size", 500
        ), alice.token());
        assertThat(r2User.statusCode()).isEqualTo(410);
    }

    @Test
    void migrationConsistentRoundNeverProducesDoubleCountOrZeroCountAcrossLedgers() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        SyncActor alice = registerAndPrepare("alice_mig@example.com", "Alice");

        // Create second ledger B with matching expense category
        UUID ledgerBId = UUID.randomUUID();
        UUID catBId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO ledgers (id, name, ledger_type, cover_key, is_initial, ledger_version, content_epoch)
                VALUES (:id, '旅行账本', 'travel', 'cover_blue', false, 1, 1)
                """).param("id", ledgerBId).update();
        jdbcClient.sql("INSERT INTO ledger_seq_counters (ledger_id, current_seq) VALUES (:id, 1)")
                .param("id", ledgerBId).update();
        jdbcClient.sql("""
                INSERT INTO ledger_members (id, ledger_id, user_id, role, status, membership_epoch)
                VALUES (:id, :lid, :uid, 'owner', 'active', 1)
                """).param("id", UUID.randomUUID()).param("lid", ledgerBId).param("uid", alice.userId()).update();
        jdbcClient.sql("""
                INSERT INTO categories (id, ledger_id, kind, name, icon, sort, last_seq)
                VALUES (:id, :lid, 'expense', '餐饮', 'food', 0, 1)
                """).param("id", catBId).param("lid", ledgerBId).update();

        // Create Account X (50,000 cent) and 10,000 cent expense in Ledger A
        UUID accXId = UUID.randomUUID();
        UUID txAId = UUID.randomUUID();
        HttpResponse<String> pushSetup = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "mutations", List.of(
                        bodyMap(
                                "mutation_id", UUID.randomUUID(),
                                "scope", "user",
                                "entity_type", "account",
                                "operation", "create",
                                "entity_id", accXId,
                                "payload", bodyMap(
                                        "account_group", "fund",
                                        "sub_type", "bank_card",
                                        "icon_key", "bank_cmb",
                                        "name", "账户X",
                                        "include_in_net_worth", true,
                                        "opening_balance_cent", 50000L,
                                        "opening_effective_date", "2026-03-01",
                                        "sort", 0
                                )
                        ),
                        bodyMap(
                                "mutation_id", UUID.randomUUID(),
                                "scope", "ledger",
                                "entity_type", "transaction",
                                "operation", "create",
                                "entity_id", txAId,
                                "ledger_id", alice.dailyLedgerId(),
                                "membership_epoch", alice.dailyMembershipEpoch(),
                                "content_epoch", alice.dailyContentEpoch(),
                                "payload", bodyMap(
                                        "type", "expense",
                                        "amount_cent", 10000L,
                                        "account_id", accXId,
                                        "category_id", alice.expenseCategoryId(),
                                        "biz_date", "2026-03-10",
                                        "biz_time", "12:00",
                                        "note", "迁移测试支出"
                                )
                        )
                )
        ), alice.token());
        assertThat(pushSetup.statusCode()).isEqualTo(200);

        // Open sync_round_id BEFORE migration
        HttpResponse<String> preMigRoundRes = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "ledger_ids", List.of(alice.dailyLedgerId(), ledgerBId)
        ), alice.token());
        assertThat(preMigRoundRes.statusCode()).isEqualTo(201);
        String preMigRoundId = parseJson(preMigRoundRes.body()).get("sync_round_id").asText();

        // Simulate atomic migration A -> B (tombstone in A, new tx in B) AFTER preMigRound opened
        long seqA = jdbcClient.sql("SELECT current_seq FROM ledger_seq_counters WHERE ledger_id = :lid")
                .param("lid", alice.dailyLedgerId()).query(Long.class).single() + 1;
        jdbcClient.sql("UPDATE transactions SET deleted_at = NOW(), last_seq = :seq WHERE id = :id")
                .param("seq", seqA).param("id", txAId).update();
        jdbcClient.sql("UPDATE ledger_seq_counters SET current_seq = :seq WHERE ledger_id = :lid")
                .param("seq", seqA).param("lid", alice.dailyLedgerId()).update();

        long seqB = 2L;
        jdbcClient.sql("""
                INSERT INTO transactions (
                    id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, category_id, note, source, biz_date, biz_time,
                    created_by, created_at, updated_at, last_seq
                ) VALUES (
                    :id, 'ledger', :uid, :lid, false, 'expense', 10000,
                    :accId, :catId, '迁移测试支出', 'manual', DATE '2026-03-10', '12:00',
                    :uid, NOW(), NOW(), :seq
                )
                """)
                .param("id", UUID.randomUUID())
                .param("uid", alice.userId())
                .param("lid", ledgerBId)
                .param("accId", accXId)
                .param("catId", catBId)
                .param("seq", seqB)
                .update();
        jdbcClient.sql("UPDATE ledger_seq_counters SET current_seq = :seq WHERE ledger_id = :lid")
                .param("seq", seqB).param("lid", ledgerBId).update();

        // Pull both A and B from preMigRound -> MUST see A_old + B_old (total active spend = 10,000, balance = 40,000)
        long preMigSpend = sumActiveExpenseInPull(alice, preMigRoundId, alice.dailyLedgerId())
                + sumActiveExpenseInPull(alice, preMigRoundId, ledgerBId);
        assertThat(preMigSpend).isEqualTo(10000L);

        // Open new round AFTER migration -> MUST see A_new + B_new (total active spend = 10,000, balance = 40,000)
        HttpResponse<String> postMigRoundRes = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", alice.syncEpoch(),
                "ledger_ids", List.of(alice.dailyLedgerId(), ledgerBId)
        ), alice.token());
        assertThat(postMigRoundRes.statusCode()).isEqualTo(201);
        String postMigRoundId = parseJson(postMigRoundRes.body()).get("sync_round_id").asText();

        long postMigSpend = sumActiveExpenseInPull(alice, postMigRoundId, alice.dailyLedgerId())
                + sumActiveExpenseInPull(alice, postMigRoundId, ledgerBId);
        assertThat(postMigSpend).isEqualTo(10000L);
    }

    @Test
    void syncPushAcceptsCreditInitializationSplitAndBlocksStaleInitializationUpdate() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-03-15T04:00:00Z"));
        SyncActor actor = registerAndPrepare("init_push@example.com", "InitPush");
        UUID cardId = UUID.randomUUID();

        // 1. Sync-created credit account can confirm its first-statement billed debt at creation
        HttpResponse<String> createRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "create", "entity_id", cardId,
                        "payload", bodyMap(
                                "account_group", "credit", "sub_type", "credit_card",
                                "icon_key", "bank_cmb", "name", "同步建户卡",
                                "include_in_net_worth", true,
                                "opening_balance_cent", -100000L,
                                "opening_effective_date", "2026-03-06",
                                "statement_day", 5,
                                "due_day_rule", bodyMap("rule_type", "fixed_day", "value", 25),
                                "statement_day_inclusion", "previous_cycle",
                                "opening_billed_debt_cent", 80000L
                        )
                ))
        ), actor.token());
        assertThat(createRes.statusCode()).isEqualTo(200);
        assertThat(validateResponse(createRes, "SyncPushResponse").get("results").get(0).get("status").asText())
                .isEqualTo("accepted");
        assertThat(jdbcClient.sql("SELECT debt_baseline_state FROM accounts WHERE id = :id")
                .param("id", cardId).query(String.class).single()).isEqualTo("confirmed");
        assertThat(jdbcClient.sql("SELECT opening_billed_debt_cent FROM accounts WHERE id = :id")
                .param("id", cardId).query(Long.class).single()).isEqualTo(80000L);
        assertThat(jdbcClient.sql("SELECT baseline_statement_date::text FROM accounts WHERE id = :id")
                .param("id", cardId).query(String.class).single()).isEqualTo("2026-03-05");

        // 2. Pre-bookkeeping opening edit carrying the guard is accepted and bumps balance version
        HttpResponse<String> initUpdate = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "update", "entity_id", cardId, "base_seq", "1",
                        "payload", bodyMap(
                                "name", "同步建户卡", "icon_key", "bank_cmb",
                                "opening_balance_cent", -120000L,
                                "opening_effective_date", "2026-03-06",
                                "initialization_only", true,
                                "expected_account_balance_version", "1"
                        )
                ))
        ), actor.token());
        assertThat(initUpdate.statusCode()).isEqualTo(200);
        JsonNode initResult = validateResponse(initUpdate, "SyncPushResponse").get("results").get(0);
        assertThat(initResult.get("status").asText()).isEqualTo("accepted");
        assertThat(initResult.get("account_balance_versions").get(cardId.toString()).asText()).isEqualTo("2");
        assertThat(jdbcClient.sql("SELECT debt_baseline_state FROM accounts WHERE id = :id")
                .param("id", cardId).query(String.class).single()).isEqualTo("confirmed");
        assertThat(jdbcClient.sql("SELECT opening_billed_debt_cent FROM accounts WHERE id = :id")
                .param("id", cardId).query(Long.class).single()).isEqualTo(80000L);

        // 3. A first bookkeeping transaction only bumps account_balance_version (not accounts.last_seq)
        HttpResponse<String> txPush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(), "scope", "ledger", "entity_type", "transaction",
                        "operation", "create", "entity_id", UUID.randomUUID(),
                        "ledger_id", actor.dailyLedgerId(),
                        "membership_epoch", actor.dailyMembershipEpoch(),
                        "content_epoch", actor.dailyContentEpoch(),
                        "payload", bodyMap(
                                "type", "expense",
                                "amount_cent", 12500L,
                                "account_id", cardId,
                                "category_id", actor.expenseCategoryId(),
                                "biz_date", "2026-03-10",
                                "biz_time", "12:30"
                        )
                ))
        ), actor.token());
        assertThat(txPush.statusCode()).isEqualTo(200);
        assertThat(validateResponse(txPush, "SyncPushResponse").get("results").get(0).get("status").asText())
                .isEqualTo("accepted");
        assertThat(jdbcClient.sql("SELECT last_seq FROM accounts WHERE id = :id")
                .param("id", cardId).query(Long.class).single()).isEqualTo(2L);
        assertThat(jdbcClient.sql("SELECT account_balance_version FROM accounts WHERE id = :id")
                .param("id", cardId).query(Long.class).single()).isEqualTo(3L);

        // 4. Later initialization-only update from a stale client conflicts instead of overwriting
        HttpResponse<String> stalePush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "update", "entity_id", cardId, "base_seq", "2",
                        "payload", bodyMap(
                                "name", "同步建户卡", "icon_key", "bank_cmb",
                                "opening_balance_cent", -90000L,
                                "opening_effective_date", "2026-03-06",
                                "initialization_only", true,
                                "expected_account_balance_version", "2"
                        )
                ))
        ), actor.token());
        assertThat(stalePush.statusCode()).isEqualTo(200);
        JsonNode staleResult = validateResponse(stalePush, "SyncPushResponse").get("results").get(0);
        assertThat(staleResult.get("status").asText()).isEqualTo("conflict");
        assertThat(staleResult.get("error_code").asText()).isEqualTo("ACCOUNT_BALANCE_VERSION_MISMATCH");
        assertThat(staleResult.get("server_record").get("opening_balance_cent").asLong()).isEqualTo(-120000L);
        assertThat(jdbcClient.sql("SELECT opening_balance_cent FROM accounts WHERE id = :id")
                .param("id", cardId).query(Long.class).single()).isEqualTo(-120000L);

        // 5. Without the guard flag (historical补录 / CSV import), opening edits still apply
        HttpResponse<String> legacyPush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", actor.instanceId(), "sync_epoch", actor.syncEpoch(),
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(), "scope", "user", "entity_type", "account",
                        "operation", "update", "entity_id", cardId, "base_seq", "2",
                        "payload", bodyMap(
                                "name", "同步建户卡", "icon_key", "bank_cmb",
                                "opening_balance_cent", -90000L,
                                "opening_effective_date", "2026-03-06"
                        )
                ))
        ), actor.token());
        assertThat(legacyPush.statusCode()).isEqualTo(200);
        assertThat(validateResponse(legacyPush, "SyncPushResponse").get("results").get(0).get("status").asText())
                .isEqualTo("accepted");
        assertThat(jdbcClient.sql("SELECT opening_balance_cent FROM accounts WHERE id = :id")
                .param("id", cardId).query(Long.class).single()).isEqualTo(-90000L);
    }

    private long sumActiveExpenseInPull(SyncActor actor, String roundId, UUID ledgerId) throws Exception {
        HttpResponse<String> res = postJson("/api/v1/sync/pull/ledger", bodyMap(
                "instance_id", actor.instanceId(),
                "sync_epoch", actor.syncEpoch(),
                "sync_round_id", roundId,
                "ledger_id", ledgerId,
                "membership_epoch", "1",
                "content_epoch", "1",
                "since_seq", "0",
                "page_size", 500
        ), actor.token());
        assertThat(res.statusCode()).isEqualTo(200);
        JsonNode items = validateResponse(res, "SyncPullLedgerResponse").get("items");
        long sum = 0L;
        for (JsonNode item : items) {
            if ("transaction".equals(item.get("entity_type").asText()) && !item.get("deleted").asBoolean()) {
                sum += item.get("record").get("amount_cent").asLong();
            }
        }
        return sum;
    }
}
