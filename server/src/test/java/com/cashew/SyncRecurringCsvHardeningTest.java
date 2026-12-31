package com.cashew;

import com.cashew.csv.CsvService;
import com.cashew.recurring.RecurringTaskScheduler;
import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

@TestPropertySource(properties = {
        "cashew.auth.open-registration=true"
})
class SyncRecurringCsvHardeningTest extends AbstractIntegrationTest {

    @Autowired
    private RecurringTaskScheduler recurringTaskScheduler;

    private record Actor(UUID userId, String token, UUID ledgerId, String instanceId) {}

    private Actor register(String email, String nickname) throws Exception {
        HttpResponse<String> reg = postJson("/api/v1/auth/register", bodyMap(
                "email", email,
                "password", "SecurePass!2026",
                "nickname", nickname
        ), null);
        assertThat(reg.statusCode()).as(reg.body()).isEqualTo(201);
        JsonNode body = parseJson(reg.body());
        return new Actor(
                UUID.fromString(body.at("/user/id").stringValue()),
                body.get("access_token").stringValue(),
                UUID.fromString(body.at("/initial_ledger/ledger/id").stringValue()),
                body.get("instance_id").stringValue()
        );
    }

    private JsonNode createAccount(Actor actor, String name, String note, long openingCent) throws Exception {
        UUID id = UUID.randomUUID();
        Map<String, Object> body = bodyMap(
                "id", id,
                "mutation_id", UUID.randomUUID(),
                "instance_id", actor.instanceId(),
                "sync_epoch", "1",
                "account_group", "fund",
                "sub_type", "bank_card",
                "icon_key", "bank_cmb",
                "name", name,
                "note", note,
                "include_in_net_worth", true,
                "opening_balance_cent", openingCent,
                "sort", 0
        );
        if (openingCent != 0) body.put("opening_effective_date", "2026-01-01");
        HttpResponse<String> res = postJson("/api/v1/accounts", body, actor.token());
        assertThat(res.statusCode()).as(res.body()).isEqualTo(201);
        return validateResponse(res, "AccountDto");
    }

    private String ledgerVersion(UUID ledgerId) {
        return Long.toString(jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", ledgerId).query(Long.class).single());
    }

    private UUID firstCategory(UUID ledgerId, String kind) {
        return jdbcClient.sql("SELECT id FROM categories WHERE ledger_id = :lid AND kind = :k AND deleted_at IS NULL LIMIT 1")
                .param("lid", ledgerId).param("k", kind).query(UUID.class).single();
    }

    private void inviteAndJoin(Actor owner, Actor member, UUID ledgerId) throws Exception {
        HttpResponse<String> inv = postJson("/api/v1/ledgers/" + ledgerId + "/invites", bodyMap(
                "command_id", UUID.randomUUID(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", ledgerVersion(ledgerId)
        ), owner.token());
        assertThat(inv.statusCode()).as(inv.body()).isEqualTo(201);
        String code = parseJson(inv.body()).at("/invite/code").stringValue();

        HttpResponse<String> join = postJson("/api/v1/ledgers/join", bodyMap(
                "command_id", UUID.randomUUID(),
                "sync_epoch", "1",
                "invite_code", code
        ), member.token());
        assertThat(join.statusCode()).as(join.body()).isEqualTo(200);
    }

    private void bindAccount(Actor actor, UUID ledgerId, UUID accountId) throws Exception {
        HttpResponse<String> res = postJson("/api/v1/ledgers/" + ledgerId + "/accounts", bodyMap(
                "command_id", UUID.randomUUID(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", ledgerVersion(ledgerId),
                "account_id", accountId
        ), actor.token());
        assertThat(res.statusCode()).as(res.body()).isEqualTo(200);
    }

    private HttpResponse<String> postMultipartCsv(String path, byte[] fileBytes, String token) throws Exception {
        String boundary = "----CashewBoundary" + UUID.randomUUID().toString().replace("-", "");
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        out.write(("--" + boundary + "\r\n").getBytes(StandardCharsets.UTF_8));
        out.write("Content-Disposition: form-data; name=\"file\"; filename=\"upload.csv\"\r\n".getBytes(StandardCharsets.UTF_8));
        out.write("Content-Type: text/csv; charset=utf-8\r\n\r\n".getBytes(StandardCharsets.UTF_8));
        out.write(fileBytes);
        out.write(("\r\n--" + boundary + "--\r\n").getBytes(StandardCharsets.UTF_8));
        HttpRequest req = HttpRequest.newBuilder()
                .uri(URI.create(baseUrl(path)))
                .header("Authorization", "Bearer " + token)
                .header("Content-Type", "multipart/form-data; boundary=" + boundary)
                .POST(HttpRequest.BodyPublishers.ofByteArray(out.toByteArray()))
                .build();
        return httpClient.send(req, HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void handshakeSemVerPrereleaseRejectedAndKnownLedgersBounded() throws Exception {
        Actor alice = register("hs-alice@example.com", "Alice");

        // 1. SemVer prerelease 1.0.0-alpha.1 MUST be treated as < 1.0.0 -> 426 PROTOCOL_VERSION_UNSUPPORTED
        HttpResponse<String> preRes = postJson("/api/v1/sync/handshake", bodyMap(
                "instance_id", alice.instanceId(),
                "client_protocol_version", 1,
                "client_version", "1.0.0-alpha.1",
                "client_sync_epoch", "1",
                "known_ledger_ids", List.of(alice.ledgerId())
        ), alice.token());
        assertThat(preRes.statusCode()).as(preRes.body()).isEqualTo(426);
        assertThat(parseJson(preRes.body()).at("/error_code").stringValue()).isEqualTo("PROTOCOL_VERSION_UNSUPPORTED");

        // 2. known_ledger_ids > 500 MUST be rejected with 400
        List<UUID> tooMany = new ArrayList<>();
        for (int i = 0; i < 501; i++) tooMany.add(UUID.randomUUID());
        HttpResponse<String> boundedRes = postJson("/api/v1/sync/handshake", bodyMap(
                "instance_id", alice.instanceId(),
                "client_protocol_version", 1,
                "client_version", "1.0.0",
                "client_sync_epoch", "1",
                "known_ledger_ids", tooMany
        ), alice.token());
        assertThat(boundedRes.statusCode()).as(boundedRes.body()).isEqualTo(400);
    }

    @Test
    void syncRoundSinceSeqMaterializationFrozenBoundAccountsAndRecurringDto() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("sr-alice@example.com", "Alice");
        Actor bob = register("sr-bob@example.com", "Bob");
        inviteAndJoin(alice, bob, alice.ledgerId());

        JsonNode aAcc = createAccount(alice, "A卡", "alice-private-note", 10000L);
        UUID aAccId = UUID.fromString(aAcc.get("id").stringValue());
        bindAccount(alice, alice.ledgerId(), aAccId);

        JsonNode bAcc = createAccount(bob, "B卡", "bob-private-note", 10000L);
        UUID bAccId = UUID.fromString(bAcc.get("id").stringValue());
        bindAccount(bob, alice.ledgerId(), bAccId);

        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        // Create a recurring task so pull/user returns recurring_task
        UUID recId = UUID.randomUUID();
        HttpResponse<String> recRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", recId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "每月物业",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 10000L,
                        "account_id", aAccId,
                        "category_id", expCat,
                        "note", "物业费"
                ),
                "rule", bodyMap("frequency", "monthly", "day_of_month", 15),
                "start_date", "2026-04-15"
        ), alice.token());
        assertThat(recRes.statusCode()).as(recRes.body()).isEqualTo(201);
        String afterRecSeq = parseJson(recRes.body()).get("last_seq").stringValue();

        // 1. Open round with user_since_seq = afterRecSeq: older seq pull MUST fail with 409 SYNC_ROUND_INCONSISTENT
        HttpResponse<String> incRoundRes = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "ledger_ids", List.of(alice.ledgerId()),
                "user_since_seq", afterRecSeq
        ), alice.token());
        assertThat(incRoundRes.statusCode()).as(incRoundRes.body()).isEqualTo(201);
        String incRoundId = parseJson(incRoundRes.body()).get("sync_round_id").stringValue();

        HttpResponse<String> olderPull = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", incRoundId,
                "since_seq", "0"
        ), alice.token());
        assertThat(olderPull.statusCode()).as(olderPull.body()).isEqualTo(409);
        assertThat(parseJson(olderPull.body()).get("error_code").stringValue()).isEqualTo("SYNC_ROUND_INCONSISTENT");

        // 2. page_token without snapshot_id MUST return 400
        HttpResponse<String> orphanPage = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", incRoundId,
                "since_seq", afterRecSeq,
                "page_token", "fake-token"
        ), alice.token());
        assertThat(orphanPage.statusCode()).as(orphanPage.body()).isEqualTo(400);

        // 3. Open full round for Alice and verify recurring_task item matches RecurringTaskDto schema
        HttpResponse<String> fullRoundRes = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "ledger_ids", List.of(alice.ledgerId())
        ), alice.token());
        assertThat(fullRoundRes.statusCode()).as(fullRoundRes.body()).isEqualTo(201);
        String fullRoundId = parseJson(fullRoundRes.body()).get("sync_round_id").stringValue();

        HttpResponse<String> pullUser = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", fullRoundId,
                "since_seq", "0",
                "page_size", 1
        ), alice.token());
        assertThat(pullUser.statusCode()).as(pullUser.body()).isEqualTo(200);
        JsonNode p1 = validateResponse(pullUser, "SyncPullUserResponse");
        String snapId = p1.get("snapshot_id").stringValue();
        String pageToken = p1.get("next_page_token").stringValue();

        // Continuation with mismatched since_seq MUST return 409 SYNC_ROUND_INCONSISTENT
        HttpResponse<String> badContinue = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", fullRoundId,
                "since_seq", "1",
                "snapshot_id", snapId,
                "page_token", pageToken
        ), alice.token());
        assertThat(badContinue.statusCode()).as(badContinue.body()).isEqualTo(409);
        assertThat(parseJson(badContinue.body()).get("error_code").stringValue()).isEqualTo("SYNC_ROUND_INCONSISTENT");

        // Pull all items and verify recurring_task matches RecurringTaskDto
        HttpResponse<String> pullAllUser = postJson("/api/v1/sync/pull/user", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", fullRoundId,
                "since_seq", "0"
        ), alice.token());
        assertThat(pullAllUser.statusCode()).isEqualTo(200);
        JsonNode recItem = null;
        for (JsonNode item : parseJson(pullAllUser.body()).get("items")) {
            if ("recurring_task".equals(item.get("entity_type").stringValue())) {
                recItem = item.get("record");
            }
        }
        assertThat(recItem).isNotNull();
        assertThat(recItem.has("txn_template")).isTrue();
        assertThat(recItem.has("rule")).isTrue();
        assertThat(recItem.at("/txn_template/account_id").stringValue()).isEqualTo(aAccId.toString());

        // 4. Frozen bound_accounts in Bob's round: unbind Alice's account AFTER Bob opens round;
        //    Bob's pull/ledger MUST still see frozen bound_accounts with Alice's note masked!
        HttpResponse<String> bobRoundRes = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", bob.instanceId(),
                "sync_epoch", "1",
                "ledger_ids", List.of(alice.ledgerId())
        ), bob.token());
        assertThat(bobRoundRes.statusCode()).as(bobRoundRes.body()).isEqualTo(201);
        String bobRoundId = parseJson(bobRoundRes.body()).get("sync_round_id").stringValue();

        // Unbind Alice's account mid-round
        HttpResponse<String> unbind = postJson("/api/v1/ledgers/" + alice.ledgerId() + "/accounts/" + aAccId + "/unbind", bodyMap(
                "command_id", UUID.randomUUID(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", ledgerVersion(alice.ledgerId())
        ), alice.token());
        assertThat(unbind.statusCode()).as(unbind.body()).isEqualTo(200);

        HttpResponse<String> bobPullLedger = postJson("/api/v1/sync/pull/ledger", bodyMap(
                "instance_id", bob.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", bobRoundId,
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "since_seq", "0"
        ), bob.token());
        assertThat(bobPullLedger.statusCode()).as(bobPullLedger.body()).isEqualTo(200);
        JsonNode boundAccounts = parseJson(bobPullLedger.body()).get("bound_accounts");
        assertThat(boundAccounts.size()).isEqualTo(2);
        for (JsonNode ba : boundAccounts) {
            if (ba.get("account_id").stringValue().equals(aAccId.toString())) {
                assertThat(ba.get("note").isNull()).isTrue();
            } else if (ba.get("account_id").stringValue().equals(bAccId.toString())) {
                assertThat(ba.get("note").stringValue()).isEqualTo("bob-private-note");
            }
        }
    }

    @Test
    void syncPushGuardsIdempotencyAndRecurringFullUpdate() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("spush-alice@example.com", "Alice");
        UUID acc1 = UUID.fromString(createAccount(alice, "储蓄1", null, 50000L).get("id").stringValue());
        UUID acc2 = UUID.fromString(createAccount(alice, "储蓄2", null, 50000L).get("id").stringValue());
        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        // 1. Personal transfer with payload.ledger_id set WITHOUT top-level referenced_ledger_id MUST be rejected (not bypass epochs)
        HttpResponse<String> bypassPush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "user",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", UUID.randomUUID(),
                        "payload", bodyMap(
                                "type", "transfer",
                                "amount_cent", 1000L,
                                "account_id", acc1,
                                "to_account_id", acc2,
                                "ledger_id", alice.ledgerId(),
                                "biz_date", "2026-04-10"
                        )
                ))
        ), alice.token());
        assertThat(bypassPush.statusCode()).isEqualTo(200);
        JsonNode bypassReceipt = parseJson(bypassPush.body()).at("/results/0");
        assertThat(bypassReceipt.get("status").stringValue()).isEqualTo("rejected");

        // 2. Client-spoofed source="recurring" on transaction create MUST be rejected
        HttpResponse<String> spoofPush = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", UUID.randomUUID(),
                        "ledger_id", alice.ledgerId(),
                        "membership_epoch", "1",
                        "content_epoch", "1",
                        "payload", bodyMap(
                                "type", "expense",
                                "amount_cent", 1000L,
                                "account_id", acc1,
                                "category_id", expCat,
                                "biz_date", "2026-04-10",
                                "source", "recurring"
                        )
                ))
        ), alice.token());
        assertThat(spoofPush.statusCode()).isEqualTo(200);
        JsonNode spoofReceipt = parseJson(spoofPush.body()).at("/results/0");
        assertThat(spoofReceipt.get("status").stringValue()).isEqualTo("rejected");
        assertThat(spoofReceipt.get("error_code").stringValue()).isEqualTo("VALIDATION_FAILED");

        // 3. saving_plan update rejected with business error MUST NOT poison sync_user_idempotency
        UUID planId = UUID.randomUUID();
        HttpResponse<String> planCreate = postJson("/api/v1/saving-plans", bodyMap(
                "id", planId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "旅游计划",
                "icon", "compass",
                "target_amount_cent", 100000L,
                "account_id", acc1,
                "start_date", "2026-01-01"
        ), alice.token());
        assertThat(planCreate.statusCode()).isEqualTo(201);
        String planSeq = parseJson(planCreate.body()).get("last_seq").stringValue();

        // Send a saving_plan update with invalid status="bogus" -> rejected, NOT saved as accepted idempotency
        UUID badMutId = UUID.randomUUID();
        Map<String, Object> badPlanUpdate = bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "mutations", List.of(bodyMap(
                        "mutation_id", badMutId,
                        "scope", "user",
                        "entity_type", "saving_plan",
                        "operation", "update",
                        "entity_id", planId,
                        "base_seq", planSeq,
                        "payload", bodyMap("status", "bogus_status")
                ))
        );
        HttpResponse<String> rej1 = postJson("/api/v1/sync/push", badPlanUpdate, alice.token());
        assertThat(parseJson(rej1.body()).at("/results/0/status").stringValue()).isEqualTo("rejected");
        Integer idemRows = jdbcClient.sql("SELECT COUNT(*) FROM sync_user_idempotency WHERE mutation_id = :mid")
                .param("mid", badMutId).query(Integer.class).single();
        assertThat(idemRows).isZero();

        // 4. recurring_task update changing BOTH name and enabled MUST update name (not swallow into pause shortcut)
        UUID recId = UUID.randomUUID();
        HttpResponse<String> recCreate = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", recId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "旧名字",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 5000L,
                        "account_id", acc1,
                        "category_id", expCat
                ),
                "rule", bodyMap("frequency", "monthly", "day_of_month", 10),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(recCreate.statusCode()).isEqualTo(201);
        String recSeq = parseJson(recCreate.body()).get("last_seq").stringValue();

        HttpResponse<String> recUpdate = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "user",
                        "entity_type", "recurring_task",
                        "operation", "update",
                        "entity_id", recId,
                        "base_seq", recSeq,
                        "referenced_ledger_id", alice.ledgerId(),
                        "referenced_ledger_membership_epoch", "1",
                        "referenced_ledger_content_epoch", "1",
                        "payload", bodyMap(
                                "name", "新名字同时暂停",
                                "enabled", false
                        )
                ))
        ), alice.token());
        assertThat(recUpdate.statusCode()).isEqualTo(200);
        assertThat(parseJson(recUpdate.body()).at("/results/0/status").stringValue()).isEqualTo("accepted");

        Map<String, Object> updatedRec = jdbcClient.sql("SELECT name, enabled FROM recurring_tasks WHERE id = :id")
                .param("id", recId).query().singleRow();
        assertThat(updatedRec.get("name")).isEqualTo("新名字同时暂停");
        assertThat(updatedRec.get("enabled")).isEqualTo(Boolean.FALSE);
    }

    @Test
    void recurringSchedulerDetachedLedgerCheckIsolationAndAccountUnbound() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("rec-alice@example.com", "Alice");
        Actor bob = register("rec-bob@example.com", "Bob");
        inviteAndJoin(alice, bob, alice.ledgerId());

        UUID aAcc = UUID.fromString(createAccount(alice, "A卡", null, 50000L).get("id").stringValue());
        UUID aAccKeep = UUID.fromString(createAccount(alice, "A保留卡", null, 50000L).get("id").stringValue());
        UUID bAcc1 = UUID.fromString(createAccount(bob, "B主卡", null, 50000L).get("id").stringValue());
        UUID bAcc2 = UUID.fromString(createAccount(bob, "B副卡", null, 50000L).get("id").stringValue());
        bindAccount(alice, alice.ledgerId(), aAcc);
        bindAccount(alice, alice.ledgerId(), aAccKeep);
        bindAccount(bob, alice.ledgerId(), bAcc1);

        UUID aliceExpCat = firstCategory(alice.ledgerId(), "expense");
        UUID bobOwnExpCat = firstCategory(bob.ledgerId(), "expense");

        // Task 1 (Bob on Alice's ledger): we'll revoke Bob's membership directly in DB to simulate race before scheduler runs
        UUID revokedTaskId = UUID.randomUUID();
        HttpResponse<String> r1 = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", revokedTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", bob.instanceId(),
                "sync_epoch", "1",
                "name", "将被踢账本任务",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 3000L,
                        "account_id", bAcc1,
                        "category_id", aliceExpCat
                ),
                "rule", bodyMap("frequency", "daily"),
                "start_date", "2026-04-10"
        ), bob.token());
        assertThat(r1.statusCode()).as(r1.body()).isEqualTo(201);

        // Task 2 (Alice on Alice's ledger): bound account task that we will later unbind in DB to trigger account_unbound
        UUID unboundTaskId = UUID.randomUUID();
        HttpResponse<String> r2 = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", unboundTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "将解绑账户任务",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 2000L,
                        "account_id", aAcc,
                        "category_id", aliceExpCat
                ),
                "rule", bodyMap("frequency", "daily"),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(r2.statusCode()).as(r2.body()).isEqualTo(201);

        // Task 3 (Bob healthy task on Bob's own ledger): MUST still execute even when Task 1 & Task 2 auto-pause or fail
        UUID healthyTaskId = UUID.randomUUID();
        HttpResponse<String> r3 = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", healthyTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", bob.instanceId(),
                "sync_epoch", "1",
                "name", "正常任务",
                "ledger_id", bob.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 1500L,
                        "account_id", bAcc2,
                        "category_id", bobOwnExpCat
                ),
                "rule", bodyMap("frequency", "daily"),
                "start_date", "2026-04-10"
        ), bob.token());
        assertThat(r3.statusCode()).as(r3.body()).isEqualTo(201);

        // Simulate Bob removed from Alice's ledger + Alice's aAcc unbound while ledger still has bAcc1 bound
        jdbcClient.sql("UPDATE ledger_members SET status = 'removed' WHERE ledger_id = :lid AND user_id = :uid")
                .param("lid", alice.ledgerId()).param("uid", bob.userId()).update();
        jdbcClient.sql("DELETE FROM ledger_accounts WHERE ledger_id = :lid AND account_id = :aid")
                .param("lid", alice.ledgerId()).param("aid", aAcc).update();

        int generated = recurringTaskScheduler.runDueTasks(LocalDate.of(2026, 4, 10));
        assertThat(generated).isEqualTo(1);

        // Verify Task 1 detached cleanly (V6 CHECK satisfied: ledger_id NULL, txn_template.category_id cleared, detached names populated)
        Map<String, Object> t1 = jdbcClient.sql(
                        "SELECT enabled, paused_reason, ledger_id, txn_template->>'category_id' AS template_cat_id, detached_ledger_name FROM recurring_tasks WHERE id = :id")
                .param("id", revokedTaskId).query().singleRow();
        assertThat(t1.get("enabled")).isEqualTo(Boolean.FALSE);
        assertThat(t1.get("paused_reason")).isEqualTo("ledger_revoked");
        assertThat(t1.get("ledger_id")).isNull();
        assertThat(t1.get("template_cat_id")).isNull();
        assertThat(t1.get("detached_ledger_name")).isNotNull();

        // Verify Task 2 paused with account_unbound
        Map<String, Object> t2 = jdbcClient.sql(
                        "SELECT enabled, paused_reason FROM recurring_tasks WHERE id = :id")
                .param("id", unboundTaskId).query().singleRow();
        assertThat(t2.get("enabled")).isEqualTo(Boolean.FALSE);
        assertThat(t2.get("paused_reason")).isEqualTo("account_unbound");

        // Verify Task 3 generated its transaction
        Integer healthyCount = jdbcClient.sql("SELECT COUNT(*) FROM transactions WHERE recurring_task_id = :id")
                .param("id", healthyTaskId).query(Integer.class).single();
        assertThat(healthyCount).isEqualTo(1);
    }

    @Test
    void csvImportStrictUtf8QuotesLimitsAndBoundAccountsAndExportFormula() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("csv-alice@example.com", "Alice");
        UUID boundAcc = UUID.fromString(createAccount(alice, "已绑卡", null, 50000L).get("id").stringValue());
        createAccount(alice, "未绑卡", null, 50000L);
        bindAccount(alice, alice.ledgerId(), boundAcc);

        String header = "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n";

        // 1. Malformed UTF-8 bytes MUST return 400 CSV_SYNTAX_ERROR
        HttpResponse<String> badUtf8 = postMultipartCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck",
                new byte[]{(byte) 0xFF, (byte) 0xFE, 0x41},
                alice.token());
        assertThat(badUtf8.statusCode()).as(badUtf8.body()).isEqualTo(400);
        assertThat(parseJson(badUtf8.body()).get("error_code").stringValue()).isEqualTo("CSV_SYNTAX_ERROR");

        // 2. Invalid mid-field quote MUST be rejected as CSV_SYNTAX_ERROR in precheck
        String badQuoteCsv = header + "10.00,2026-04-10,,expense,已绑卡,,,,餐饮,,,bad\"note,manual,k1\n";
        HttpResponse<String> badQuoteRes = postMultipartCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck",
                badQuoteCsv.getBytes(StandardCharsets.UTF_8),
                alice.token());
        assertThat(badQuoteRes.statusCode()).as(badQuoteRes.body()).isEqualTo(200);
        JsonNode badQuoteBody = parseJson(badQuoteRes.body());
        assertThat(badQuoteBody.get("can_import").asBoolean()).isFalse();
        assertThat(badQuoteBody.at("/errors/0/error_code").stringValue()).isEqualTo("CSV_SYNTAX_ERROR");

        // 3. Non-applicable column (to_account_name on expense), invalid category escape (\x), and unbound account
        String rowErrorsCsv = header
                + "10.00,2026-04-10,,expense,已绑卡,未绑卡,,,餐饮,,,non-applicable,manual,k1\n"
                + "10.00,2026-04-10,,expense,已绑卡,,,,餐饮\\x外卖,,,bad-escape,manual,k2\n"
                + "10.00,2026-04-10,,expense,未绑卡,,,,餐饮,,,unbound-acc,manual,k3\n";
        HttpResponse<String> rowErrorsRes = postMultipartCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck",
                rowErrorsCsv.getBytes(StandardCharsets.UTF_8),
                alice.token());
        assertThat(rowErrorsRes.statusCode()).as(rowErrorsRes.body()).isEqualTo(200);
        JsonNode errors = parseJson(rowErrorsRes.body()).get("errors");
        assertThat(errors.size()).isEqualTo(3);

        // 4. 26th refund against a single expense MUST produce a row error (REFUND_COUNT_LIMIT_REACHED)
        StringBuilder refundLimitCsv = new StringBuilder(header);
        refundLimitCsv.append("100.00,2026-04-01,,expense,已绑卡,,,,餐饮,,,orig,manual,orig-key-1\n");
        for (int i = 1; i <= 26; i++) {
            refundLimitCsv.append("1.00,2026-04-02,,refund,已绑卡,,,,,orig-key-1,,ref-")
                    .append(i).append(",manual,ref-key-").append(i).append("\n");
        }
        HttpResponse<String> refundLimitRes = postMultipartCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck",
                refundLimitCsv.toString().getBytes(StandardCharsets.UTF_8),
                alice.token());
        assertThat(refundLimitRes.statusCode()).as(refundLimitRes.body()).isEqualTo(200);
        JsonNode refErrors = parseJson(refundLimitRes.body()).get("errors");
        assertThat(refErrors.size()).isGreaterThanOrEqualTo(1);
        assertThat(refErrors.toString()).contains("REFUND_COUNT_LIMIT_REACHED");

        // 5. Formula injection escape on export: leading whitespace + '=' and newline + '=' MUST be guarded
        UUID expCat = firstCategory(alice.ledgerId(), "expense");
        HttpResponse<String> txRes = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "scope", "ledger",
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "type", "expense",
                "amount_cent", 1200L,
                "account_id", boundAcc,
                "category_id", expCat,
                "biz_date", "2026-04-10",
                "note", "  =CMD('calc')"
        ), alice.token());
        assertThat(txRes.statusCode()).as(txRes.body()).isEqualTo(201);

        HttpResponse<String> exportRes = get("/api/v1/ledgers/" + alice.ledgerId() + "/csv/export", alice.token());
        assertThat(exportRes.statusCode()).isEqualTo(200);
        assertThat(exportRes.body()).contains("'=CMD('calc')");
        assertThat(CsvService.escapeFormula("  =CMD('calc')")).isEqualTo("'  =CMD('calc')");
        assertThat(CsvService.escapeFormula("\n=CMD('calc')")).isEqualTo("'\n=CMD('calc')");
    }

    @Test
    void recurringDecimalAmountRejectedOnRestAndSyncPush() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("rec-amount-alice@example.com", "Alice");
        UUID acc = UUID.fromString(createAccount(alice, "金额校验卡", null, 50000L).get("id").stringValue());
        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        UUID restTaskId = UUID.randomUUID();
        HttpResponse<String> restRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", restTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "小数金额拒绝",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 123.9,
                        "account_id", acc,
                        "category_id", expCat
                ),
                "rule", bodyMap("frequency", "monthly", "day_of_month", 15),
                "start_date", "2026-04-15"
        ), alice.token());
        assertThat(restRes.statusCode()).as(restRes.body()).isEqualTo(400);
        assertThat(parseJson(restRes.body()).get("error_code").stringValue()).isEqualTo("VALIDATION_FAILED");
        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM recurring_tasks WHERE id = :id")
                .param("id", restTaskId).query(Integer.class).single()).isZero();

        UUID pushTaskId = UUID.randomUUID();
        HttpResponse<String> pushRes = postJson("/api/v1/sync/push", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "mutations", List.of(bodyMap(
                        "mutation_id", UUID.randomUUID(),
                        "scope", "user",
                        "entity_type", "recurring_task",
                        "operation", "create",
                        "entity_id", pushTaskId,
                        "referenced_ledger_id", alice.ledgerId(),
                        "referenced_ledger_membership_epoch", "1",
                        "referenced_ledger_content_epoch", "1",
                        "payload", bodyMap(
                                "name", "同步小数金额拒绝",
                                "ledger_id", alice.ledgerId(),
                                "txn_template", bodyMap(
                                        "type", "expense",
                                        "amount_cent", 123.9,
                                        "account_id", acc,
                                        "category_id", expCat
                                ),
                                "rule", bodyMap("frequency", "monthly", "day_of_month", 15),
                                "start_date", "2026-04-15"
                        )
                ))
        ), alice.token());
        assertThat(pushRes.statusCode()).isEqualTo(200);
        JsonNode receipt = parseJson(pushRes.body()).at("/results/0");
        assertThat(receipt.get("status").stringValue()).isEqualTo("rejected");
        assertThat(receipt.get("error_code").stringValue()).isEqualTo("VALIDATION_FAILED");
        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM recurring_tasks WHERE id = :id")
                .param("id", pushTaskId).query(Integer.class).single()).isZero();
    }

    @Test
    void recurringNoteNormalizedTrimmedAndValidatedOnGeneration() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("rec-note-alice@example.com", "Alice");
        UUID acc = UUID.fromString(createAccount(alice, "备注校验卡", null, 50000L).get("id").stringValue());
        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        String validNote = "a".repeat(500);
        UUID paddedTaskId = UUID.randomUUID();
        HttpResponse<String> paddedRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", paddedTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "备注首尾空白",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 1000L,
                        "account_id", acc,
                        "category_id", expCat,
                        "note", "   " + validNote + "   "
                ),
                "rule", bodyMap("frequency", "daily"),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(paddedRes.statusCode()).as(paddedRes.body()).isEqualTo(201);
        assertThat(parseJson(paddedRes.body()).at("/txn_template/note").stringValue()).isEqualTo(validNote);
        String storedNote = jdbcClient.sql("SELECT txn_template->>'note' FROM recurring_tasks WHERE id = :id")
                .param("id", paddedTaskId).query(String.class).single();
        assertThat(storedNote).isEqualTo(validNote);

        UUID tooLongTaskId = UUID.randomUUID();
        HttpResponse<String> tooLongRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", tooLongTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "备注超长",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 1000L,
                        "account_id", acc,
                        "category_id", expCat,
                        "note", "  " + "b".repeat(501) + "  "
                ),
                "rule", bodyMap("frequency", "daily"),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(tooLongRes.statusCode()).as(tooLongRes.body()).isEqualTo(400);
        assertThat(parseJson(tooLongRes.body()).get("error_code").stringValue()).isEqualTo("VALIDATION_FAILED");
        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM recurring_tasks WHERE id = :id")
                .param("id", tooLongTaskId).query(Integer.class).single()).isZero();

        int generated = recurringTaskScheduler.runDueTasks(LocalDate.of(2026, 4, 10));
        assertThat(generated).isEqualTo(1);
        String generatedNote = jdbcClient.sql("SELECT note FROM transactions WHERE recurring_task_id = :id")
                .param("id", paddedTaskId).query(String.class).single();
        assertThat(generatedNote).isEqualTo(validNote);
    }

    @Test
    void recurringUppercaseUuidTemplateStoredCanonicalAndArchivePausesTask() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("rec-uuid-alice@example.com", "Alice");
        UUID acc = UUID.fromString(createAccount(alice, "UUID校验卡", null, 50000L).get("id").stringValue());
        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        UUID taskId = UUID.randomUUID();
        HttpResponse<String> createRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", taskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "大写UUID任务",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 2000L,
                        "account_id", acc.toString().toUpperCase(java.util.Locale.ROOT),
                        "category_id", expCat.toString().toUpperCase(java.util.Locale.ROOT)
                ),
                "rule", bodyMap("frequency", "monthly", "day_of_month", 15),
                "start_date", "2026-04-15"
        ), alice.token());
        assertThat(createRes.statusCode()).as(createRes.body()).isEqualTo(201);
        JsonNode created = parseJson(createRes.body());
        assertThat(created.at("/txn_template/account_id").stringValue()).isEqualTo(acc.toString());
        assertThat(created.at("/txn_template/category_id").stringValue()).isEqualTo(expCat.toString());

        Map<String, Object> stored = jdbcClient.sql(
                        "SELECT txn_template->>'account_id' AS aid, txn_template->>'category_id' AS cid FROM recurring_tasks WHERE id = :id")
                .param("id", taskId).query().singleRow();
        assertThat(stored.get("aid")).isEqualTo(acc.toString());
        assertThat(stored.get("cid")).isEqualTo(expCat.toString());

        String accSeq = jdbcClient.sql("SELECT last_seq FROM accounts WHERE id = :id")
                .param("id", acc).query(Long.class).single().toString();
        HttpResponse<String> archiveRes = postJson("/api/v1/accounts/" + acc + "/archive", bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "base_seq", accSeq
        ), alice.token());
        assertThat(archiveRes.statusCode()).as(archiveRes.body()).isEqualTo(200);

        Map<String, Object> task = jdbcClient.sql(
                        "SELECT enabled, paused_reason FROM recurring_tasks WHERE id = :id")
                .param("id", taskId).query().singleRow();
        assertThat(task.get("enabled")).isEqualTo(Boolean.FALSE);
        assertThat(task.get("paused_reason")).isEqualTo("account_archived");
    }


    @Test
    void recurringSchedulerPausesLegacyInvalidAmountAndNoteTemplates() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("rec-legacy-alice@example.com", "Alice");
        UUID acc = UUID.fromString(createAccount(alice, "旧数据校验卡", null, 50000L).get("id").stringValue());
        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        UUID decimalTaskId = UUID.randomUUID();
        HttpResponse<String> decimalRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", decimalTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "旧小数金额任务",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 1000L,
                        "account_id", acc,
                        "category_id", expCat
                ),
                "rule", bodyMap("frequency", "daily"),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(decimalRes.statusCode()).as(decimalRes.body()).isEqualTo(201);
        jdbcClient.sql("UPDATE recurring_tasks SET txn_template = jsonb_set(txn_template, '{amount_cent}', '123.9'::jsonb) WHERE id = :id")
                .param("id", decimalTaskId).update();

        UUID longNoteTaskId = UUID.randomUUID();
        HttpResponse<String> noteRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", longNoteTaskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "旧超长备注任务",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 1000L,
                        "account_id", acc,
                        "category_id", expCat
                ),
                "rule", bodyMap("frequency", "daily"),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(noteRes.statusCode()).as(noteRes.body()).isEqualTo(201);
        jdbcClient.sql("UPDATE recurring_tasks SET txn_template = jsonb_set(txn_template, '{note}', to_jsonb(CAST(:note AS text))) WHERE id = :id")
                .param("note", "n".repeat(501)).param("id", longNoteTaskId).update();

        int generated = recurringTaskScheduler.runDueTasks(LocalDate.of(2026, 4, 10));
        assertThat(generated).isZero();
        for (UUID taskId : List.of(decimalTaskId, longNoteTaskId)) {
            Map<String, Object> task = jdbcClient.sql(
                            "SELECT enabled, paused_reason FROM recurring_tasks WHERE id = :id")
                    .param("id", taskId).query().singleRow();
            assertThat(task.get("enabled")).isEqualTo(Boolean.FALSE);
            assertThat(task.get("paused_reason")).isEqualTo("invalid_template");
        }
        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM transactions WHERE recurring_task_id IN (:ids)")
                .param("ids", List.of(decimalTaskId, longNoteTaskId)).query(Integer.class).single()).isZero();
    }

    @Test
    void recurringExecutionTimeIsValidatedAndDrivesDueCutoffAndBizTime() throws Exception {
        // 2026-04-10T04:00:00Z == 2026-04-10 12:00 Asia/Shanghai
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("rec-time-alice@example.com", "Alice");
        UUID acc = UUID.fromString(createAccount(alice, "定时任务卡", null, 50000L).get("id").stringValue());
        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        // 1. Invalid execution_time (24:00) must be rejected with 400
        HttpResponse<String> invalidRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "非法执行时间",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 1000L,
                        "account_id", acc,
                        "category_id", expCat
                ),
                "rule", bodyMap("frequency", "daily", "execution_time", "24:00"),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(invalidRes.statusCode()).as(invalidRes.body()).isEqualTo(400);

        // 2. Valid 09:30 task: not due before 09:30, generated exactly at 09:30 with biz_time = 09:30
        UUID taskId = UUID.randomUUID();
        HttpResponse<String> createRes = postJson("/api/v1/recurring-tasks", bodyMap(
                "id", taskId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "name", "上午定时",
                "ledger_id", alice.ledgerId(),
                "referenced_ledger_membership_epoch", "1",
                "referenced_ledger_content_epoch", "1",
                "txn_template", bodyMap(
                        "type", "expense",
                        "amount_cent", 2500L,
                        "account_id", acc,
                        "category_id", expCat
                ),
                "rule", bodyMap("frequency", "daily", "execution_time", "09:30"),
                "start_date", "2026-04-10"
        ), alice.token());
        assertThat(createRes.statusCode()).as(createRes.body()).isEqualTo(201);
        assertThat(parseJson(createRes.body()).at("/rule/execution_time").stringValue()).isEqualTo("09:30");

        int beforeCutoff = recurringTaskScheduler.runDueTasks(LocalDate.of(2026, 4, 10), LocalTime.of(9, 29));
        assertThat(beforeCutoff).isZero();

        int atCutoff = recurringTaskScheduler.runDueTasks(LocalDate.of(2026, 4, 10), LocalTime.of(9, 30));
        assertThat(atCutoff).isEqualTo(1);
        Map<String, Object> tx = jdbcClient.sql(
                        "SELECT biz_date::text AS biz_date, biz_time FROM transactions WHERE recurring_task_id = :id")
                .param("id", taskId).query().singleRow();
        assertThat(tx.get("biz_date")).isEqualTo("2026-04-10");
        assertThat(tx.get("biz_time")).isEqualTo("09:30");
    }

}
