package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.time.Instant;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

@TestPropertySource(properties = {
        "cashew.auth.open-registration=true"
})
class CoreLedgerSecurityAndConsistencyTest extends AbstractIntegrationTest {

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

    @Test
    void savingPlanIdorAndExpenseLinkRejectedAndArchiveBlocksWithoutFlag() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("sp-alice@example.com", "Alice");
        Actor bob = register("sp-bob@example.com", "Bob");

        JsonNode aAcc = createAccount(alice, "A储蓄", "secret-a", 10000L);
        UUID aAccId = UUID.fromString(aAcc.get("id").stringValue());
        UUID bAccId = UUID.fromString(createAccount(bob, "B储蓄", "secret-b", 10000L).get("id").stringValue());

        UUID bobPlanId = UUID.randomUUID();
        HttpResponse<String> createPlan = postJson("/api/v1/saving-plans", bodyMap(
                "id", bobPlanId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", bob.instanceId(),
                "sync_epoch", "1",
                "name", "Bob旅行基金",
                "icon", "compass",
                "target_amount_cent", 50000L,
                "account_id", bAccId,
                "start_date", "2026-01-01",
                "end_date", "2026-12-31"
        ), bob.token());
        assertThat(createPlan.statusCode()).as(createPlan.body()).isEqualTo(201);

        UUID incCat = firstCategory(alice.ledgerId(), "income");
        UUID expCat = firstCategory(alice.ledgerId(), "expense");

        // 1. Alice attempting to attach Bob's saving_plan_id via REST POST /transactions MUST be rejected (403)
        HttpResponse<String> idorIncome = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "scope", "ledger",
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "type", "income",
                "amount_cent", 5000L,
                "account_id", aAccId,
                "category_id", incCat,
                "saving_plan_id", bobPlanId,
                "biz_date", "2026-04-10"
        ), alice.token());
        assertThat(idorIncome.statusCode()).isEqualTo(403);

        // 2. Attaching saving_plan_id on expense MUST be rejected (400 SAVING_PLAN_BINDING_MISMATCH)
        HttpResponse<String> expWithPlan = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "scope", "ledger",
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "type", "expense",
                "amount_cent", 5000L,
                "account_id", aAccId,
                "category_id", expCat,
                "saving_plan_id", bobPlanId,
                "biz_date", "2026-04-10"
        ), alice.token());
        assertThat(expWithPlan.statusCode()).isEqualTo(400);
        assertThat(parseJson(expWithPlan.body()).get("error_code").stringValue()).isEqualTo("SAVING_PLAN_BINDING_MISMATCH");

        // 3. Archiving Bob's account with active bound plan WITHOUT archive_bound_saving_plans=true MUST be rejected (409)
        String bAccSeq = jdbcClient.sql("SELECT last_seq::text FROM accounts WHERE id = :id")
                .param("id", bAccId).query(String.class).single();
        HttpResponse<String> badArchive = postJson("/api/v1/accounts/" + bAccId + "/archive", bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", bob.instanceId(),
                "sync_epoch", "1",
                "base_seq", bAccSeq,
                "archive_bound_saving_plans", false
        ), bob.token());
        assertThat(badArchive.statusCode()).isEqualTo(409);
        assertThat(parseJson(badArchive.body()).get("error_code").stringValue()).isEqualTo("ENTITY_REFERENCED_ARCHIVE_ONLY");
    }

    @Test
    void form5TransferSelfBlockedEditWorksPrivacyNoteMaskedAndOwnerVisibilityAfterUnbind() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("f5-alice@example.com", "Alice");
        Actor bob = register("f5-bob@example.com", "Bob");
        inviteAndJoin(alice, bob, alice.ledgerId());

        UUID a1 = UUID.fromString(createAccount(alice, "A主卡", "A私密卡号6222", 100000L).get("id").stringValue());
        UUID a2 = UUID.fromString(createAccount(alice, "A副卡", "A副卡备注", 50000L).get("id").stringValue());
        UUID b1 = UUID.fromString(createAccount(bob, "B主卡", "B私密密码提示", 20000L).get("id").stringValue());
        UUID b2 = UUID.fromString(createAccount(bob, "B副卡", "B副卡备注", 10000L).get("id").stringValue());
        bindAccount(alice, alice.ledgerId(), a1);
        bindAccount(alice, alice.ledgerId(), a2);
        bindAccount(bob, alice.ledgerId(), b1);
        bindAccount(bob, alice.ledgerId(), b2);

        // 1. Private account `note` MUST be masked for non-owners in bound accounts list
        JsonNode bobViewBound = parseJson(get("/api/v1/ledgers/" + alice.ledgerId() + "/accounts", bob.token()).body())
                .get("accounts");
        for (JsonNode entry : bobViewBound) {
            UUID aid = UUID.fromString(entry.get("account_id").stringValue());
            if (aid.equals(a1) || aid.equals(a2)) {
                assertThat(entry.get("note").isNull()).isTrue();
            } else if (aid.equals(b1)) {
                assertThat(entry.get("note").stringValue()).isEqualTo("B私密密码提示");
            }
        }

        // 2. Unbinding an account NOT bound to this ledger returns 404 (prevents cross-tenant existence probe)
        UUID strangerAcc = UUID.fromString(createAccount(bob, "B未绑定卡", "x", 0L).get("id").stringValue());
        HttpResponse<String> probeUnbind = postJson(
                "/api/v1/ledgers/" + alice.ledgerId() + "/accounts/" + strangerAcc + "/unbind",
                bodyMap(
                        "command_id", UUID.randomUUID(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", ledgerVersion(alice.ledgerId())
                ),
                alice.token()
        );
        assertThat(probeUnbind.statusCode()).isEqualTo(404);

        // 3. Form 5 ledger transfer between Alice's own two accounts MUST be rejected
        HttpResponse<String> selfForm5 = postJson("/api/v1/transactions", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "scope", "ledger",
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "type", "transfer",
                "amount_cent", 5000L,
                "account_id", a1,
                "to_account_id", a2,
                "biz_date", "2026-04-10"
        ), alice.token());
        assertThat(selfForm5.statusCode()).isEqualTo(400);

        // 4. Valid Form 5 transfer A1 -> B1 succeeds, does NOT leak B1's balance version to Alice, and can be edited to B2
        UUID trfId = UUID.randomUUID();
        UUID createMutId = UUID.randomUUID();
        Map<String, Object> createBody = bodyMap(
                "id", trfId,
                "mutation_id", createMutId,
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "scope", "ledger",
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "type", "transfer",
                "amount_cent", 10000L,
                "account_id", a1,
                "to_account_id", b1,
                "biz_date", "2026-04-10",
                "note", "生活费"
        );
        HttpResponse<String> f5Res = postJson("/api/v1/transactions", createBody, alice.token());
        assertThat(f5Res.statusCode()).as(f5Res.body()).isEqualTo(201);
        JsonNode f5Json = validateResponse(f5Res, "TransactionMutationResponse");
        assertThat(f5Json.get("account_balance_versions").has(a1.toString())).isTrue();
        assertThat(f5Json.get("account_balance_versions").has(b1.toString())).isFalse();

        // Idempotent replay with same mutation_id returns identical response without 500
        HttpResponse<String> f5Replay = postJson("/api/v1/transactions", createBody, alice.token());
        assertThat(f5Replay.statusCode()).isEqualTo(201);
        assertThat(parseJson(f5Replay.body())).isEqualTo(f5Json);

        String seq = f5Json.at("/transaction/last_seq").stringValue();
        HttpResponse<String> f5Edit = patchJson("/api/v1/transactions/" + trfId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "base_seq", seq,
                "membership_epoch", "1",
                "content_epoch", "1",
                "amount_cent", 12000L,
                "account_id", a1,
                "to_account_id", b2,
                "biz_date", "2026-04-10",
                "note", "改转B副卡"
        ), alice.token());
        assertThat(f5Edit.statusCode()).as(f5Edit.body()).isEqualTo(200);
        JsonNode edited = validateResponse(f5Edit, "TransactionMutationResponse");
        assertThat(edited.at("/transaction/to_account_id").stringValue()).isEqualTo(b2.toString());
        assertThat(edited.get("account_balance_versions").has(b1.toString())).isFalse();
        assertThat(edited.get("account_balance_versions").has(b2.toString())).isFalse();

        // 5. Bob unbinds B2 -> Bob STILL sees his own B2 account_id (not masked!) in ledger transactions
        HttpResponse<String> unbindB2 = postJson(
                "/api/v1/ledgers/" + alice.ledgerId() + "/accounts/" + b2 + "/unbind",
                bodyMap(
                        "command_id", UUID.randomUUID(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", ledgerVersion(alice.ledgerId())
                ),
                bob.token()
        );
        assertThat(unbindB2.statusCode()).isEqualTo(200);

        JsonNode bobTxns = parseJson(get("/api/v1/ledgers/" + alice.ledgerId() + "/transactions", bob.token()).body())
                .get("transactions");
        assertThat(bobTxns.size()).isEqualTo(1);
        assertThat(bobTxns.get(0).get("to_account_id").stringValue()).isEqualTo(b2.toString());
        assertThat(bobTxns.get(0).get("account_masked").booleanValue()).isFalse();
    }

    @Test
    void categoryIconMagicBytesAndAdjustmentValidationAndDetachedTransferRelink() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("cat-adj@example.com", "Alice");

        // 1. Fake PNG data URI (non-PNG payload) rejected with 400
        String fakePng = "data:image/png;base64," + Base64.getEncoder().encodeToString("not a real png at all!".getBytes());
        HttpResponse<String> badCat = postJson("/api/v1/ledgers/" + alice.ledgerId() + "/categories", bodyMap(
                "id", UUID.randomUUID(),
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "content_epoch", "1",
                "kind", "expense",
                "name", "伪造图标",
                "icon", fakePng
        ), alice.token());
        assertThat(badCat.statusCode()).isEqualTo(400);

        // 2. Adjustment out-of-range target_balance_cent rejected with 400 AMOUNT_OUT_OF_RANGE
        UUID acc1 = UUID.fromString(createAccount(alice, "招行", null, 50000L).get("id").stringValue());
        UUID acc2 = UUID.fromString(createAccount(alice, "微信", null, 10000L).get("id").stringValue());

        HttpResponse<String> round = postJson("/api/v1/sync/rounds", bodyMap(
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "ledger_ids", List.of(alice.ledgerId())
        ), alice.token());
        assertThat(round.statusCode()).isEqualTo(201);
        UUID roundId = UUID.fromString(parseJson(round.body()).get("sync_round_id").stringValue());

        HttpResponse<String> badAdj = postJson("/api/v1/accounts/" + acc1 + "/adjustments", bodyMap(
                "id", UUID.randomUUID(),
                "command_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", roundId,
                "target_balance_cent", "9999999999999",
                "effective_date", "2026-04-10",
                "baseline_account_version", "1"
        ), alice.token());
        assertThat(badAdj.statusCode()).isEqualTo(400);
        assertThat(parseJson(badAdj.body()).get("error_code").stringValue()).isEqualTo("AMOUNT_OUT_OF_RANGE");

        // 3. Re-linking a detached personal transfer back to an active ledger clears detached_ledger_name (no 500 CHECK violation)
        UUID trfId = UUID.randomUUID();
        HttpResponse<String> createTrf = postJson("/api/v1/transactions", bodyMap(
                "id", trfId,
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "scope", "user",
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "type", "transfer",
                "amount_cent", 5000L,
                "account_id", acc1,
                "to_account_id", acc2,
                "biz_date", "2026-04-10"
        ), alice.token());
        assertThat(createTrf.statusCode()).isEqualTo(201);
        String trfSeq = parseJson(createTrf.body()).at("/transaction/last_seq").stringValue();

        // Simulate detached state (ledger_id = NULL, detached_ledger_name = '旧账本')
        jdbcClient.sql("UPDATE transactions SET ledger_id = NULL, detached_ledger_name = '旧账本' WHERE id = :id")
                .param("id", trfId).update();

        HttpResponse<String> relink = patchJson("/api/v1/transactions/" + trfId, bodyMap(
                "mutation_id", UUID.randomUUID(),
                "instance_id", alice.instanceId(),
                "sync_epoch", "1",
                "base_seq", trfSeq,
                "ledger_id", alice.ledgerId(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "amount_cent", 5000L,
                "account_id", acc1,
                "to_account_id", acc2,
                "biz_date", "2026-04-10",
                "note", "重新关联"
        ), alice.token());
        assertThat(relink.statusCode()).as(relink.body()).isEqualTo(200);
        JsonNode relinked = validateResponse(relink, "TransactionMutationResponse");
        assertThat(relinked.at("/transaction/ledger_id").stringValue()).isEqualTo(alice.ledgerId().toString());
        assertThat(relinked.at("/transaction/detached_ledger_name").isNull()).isTrue();
    }
}
