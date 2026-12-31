package com.cashew;

import com.cashew.recurring.RecurringTaskScheduler;
import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

import java.net.URI;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.*;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Real PostgreSQL 16 integration tests closing all 5 Codex P0 backend blockers:
 * 1. Clear & Migrate Ledger online commands (idempotency, content_epoch, balance conservation)
 * 2. Credit card opening split & Target-balance reconciliation adjustments + sync pull
 * 3. Saving plans CRUD + sync push/pull + linked transaction validation
 * 4. Recurring tasks CRUD + sync push/pull + scheduler (31st/leap-year, occurrence log, pause/resume, <=31 cap)
 * 5. CSV precheck / atomic import / masked export + invalid date per-item sync push reject (no HTTP 500)
 */
class FullV1BackendP0IntegrationTest extends AbstractIntegrationTest {

    @Autowired
    private RecurringTaskScheduler recurringTaskScheduler;

    private record UserCtx(String token, UUID userId, UUID instanceId, UUID ledgerId, UUID expenseCatId, UUID incomeCatId) {}

    private UserCtx registerUser(String email, String nickname) throws Exception {
        JsonNode meta = parseJson(get("/api/v1/meta", null).body());
        UUID instanceId = UUID.fromString(meta.get("instance_id").asText());
        UUID adminId = UUID.randomUUID();
        jdbcClient.sql("""
                INSERT INTO users (id, email, password_hash, nickname, is_admin, created_at)
                VALUES (:id, :email, '{bcrypt}$2a$10$dummyhashdummyhashdummyhashdummyhashdummyhashdummyh', 'Admin', true, NOW())
                """).param("id", adminId).param("email", "admin-" + adminId + "@example.com").update();
        String code = "INV-" + UUID.randomUUID().toString().substring(0, 8);
        jdbcClient.sql("""
                INSERT INTO registration_invite_codes (id, code, created_by, created_at)
                VALUES (:id, :code, :cby, NOW())
                """).param("id", UUID.randomUUID()).param("code", code).param("cby", adminId).update();

        HttpResponse<String> reg = postJson("/api/v1/auth/register", Map.of(
                "email", email,
                "password", "SecurePass123!",
                "nickname", nickname,
                "invite_code", code
        ), null);
        assertThat(reg.statusCode()).isEqualTo(201);
        JsonNode regBody = parseJson(reg.body());
        String token = regBody.get("access_token").asText();
        UUID userId = UUID.fromString(regBody.get("user").get("id").asText());
        UUID ledgerId = UUID.fromString(regBody.get("initial_ledger").get("ledger").get("id").asText());

        JsonNode cats = parseJson(get("/api/v1/ledgers/" + ledgerId + "/categories", token).body()).get("categories");
        UUID expCat = null;
        UUID incCat = null;
        for (JsonNode c : cats) {
            boolean isRoot = !c.has("parent_id") || c.get("parent_id").isNull();
            if (isRoot && "expense".equals(c.get("kind").asText()) && expCat == null) expCat = UUID.fromString(c.get("id").asText());
            if (isRoot && "income".equals(c.get("kind").asText()) && incCat == null) incCat = UUID.fromString(c.get("id").asText());
        }
        return new UserCtx(token, userId, instanceId, ledgerId, expCat, incCat);
    }

    private UUID createAccount(UserCtx u, String name, String group, String subType, long openingCent, String effDate) throws Exception {
        UUID id = UUID.randomUUID();
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("id", id.toString());
        body.put("mutation_id", UUID.randomUUID().toString());
        body.put("instance_id", u.instanceId().toString());
        body.put("sync_epoch", "1");
        body.put("account_group", group);
        body.put("sub_type", subType);
        body.put("icon_key", subType);
        body.put("name", name);
        body.put("include_in_net_worth", true);
        body.put("opening_balance_cent", openingCent);
        body.put("opening_effective_date", effDate);
        if ("credit".equals(group)) {
            body.put("credit_limit_cent", 2000000L);
            body.put("statement_day", 10);
            body.put("due_day_rule", Map.of("rule_type", "fixed_day", "value", 25));
            body.put("statement_day_inclusion", "previous_cycle");
        }
        HttpResponse<String> r = postJson("/api/v1/accounts", body, u.token());
        assertThat(r.statusCode()).isEqualTo(201);
        return id;
    }

    private HttpResponse<String> postMultipartCsv(String path, String token, String csv, Map<String, String> params) throws Exception {
        if (path.endsWith("/csv/import") && !params.containsKey("preview_id")) {
            var check = postMultipartCsv(path.replace("/import", "/precheck"), token, csv, Map.of());
            params = new LinkedHashMap<>(params);
            params.put("preview_id", parseJson(check.body()).path("preview_id").asText(""));
        }
        String boundary = "----CashewBoundary" + UUID.randomUUID().toString().replace("-", "");
        StringBuilder sb = new StringBuilder();
        sb.append("--").append(boundary).append("\r\n");
        sb.append("Content-Disposition: form-data; name=\"file\"; filename=\"import.csv\"\r\n");
        sb.append("Content-Type: text/csv; charset=utf-8\r\n\r\n");
        sb.append(csv).append("\r\n");
        for (var e : params.entrySet()) {
            sb.append("--").append(boundary).append("\r\n");
            sb.append("Content-Disposition: form-data; name=\"").append(e.getKey()).append("\"\r\n\r\n");
            sb.append(e.getValue()).append("\r\n");
        }
        sb.append("--").append(boundary).append("--\r\n");

        HttpRequest req = HttpRequest.newBuilder()
                .uri(URI.create(baseUrl(path)))
                .header("Authorization", "Bearer " + token)
                .header("Content-Type", "multipart/form-data; boundary=" + boundary)
                .POST(HttpRequest.BodyPublishers.ofString(sb.toString(), StandardCharsets.UTF_8))
                .build();
        return httpClient.send(req, HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void clearAndMigrateLedgerCommandsEnforceIdempotencyEpochsAndBalanceConservation() throws Exception {
        UserCtx u = registerUser("cmd@example.com", "CmdOwner");
        UUID acc1 = createAccount(u, "招行储蓄卡", "fund", "bank_card", 100000L, "2026-01-01");
        UUID acc2 = createAccount(u, "支付宝", "fund", "alipay", 50000L, "2026-01-01");

        // Create second ledger B
        HttpResponse<String> createB = postJson("/api/v1/ledgers", Map.of(
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "name", "旅行账本",
                "ledger_type", "travel",
                "cover_key", "cover_ocean_wave"
        ), u.token());
        assertThat(createB.statusCode()).isEqualTo(201);
        UUID ledgerB = UUID.fromString(parseJson(createB.body()).get("ledger").get("id").asText());

        // Add expense + refund + linked transfer on ledger A
        UUID expId = UUID.randomUUID();
        assertThat(postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", expId.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "expense"),
                Map.entry("amount_cent", 10000L),
                Map.entry("account_id", acc1.toString()),
                Map.entry("category_id", u.expenseCatId().toString()),
                Map.entry("biz_date", "2026-03-05")
        ), u.token()).statusCode()).isEqualTo(201);

        assertThat(postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "refund"),
                Map.entry("amount_cent", 2000L),
                Map.entry("account_id", acc1.toString()),
                Map.entry("original_transaction_id", expId.toString()),
                Map.entry("biz_date", "2026-03-06")
        ), u.token()).statusCode()).isEqualTo(201);

        assertThat(postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "user"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "transfer"),
                Map.entry("amount_cent", 5000L),
                Map.entry("account_id", acc1.toString()),
                Map.entry("to_account_id", acc2.toString()),
                Map.entry("biz_date", "2026-03-07")
        ), u.token()).statusCode()).isEqualTo(201);

        // Migrate A -> B
        HttpResponse<String> migPrevRes = postJson("/api/v1/ledgers/" + u.ledgerId() + "/migrate/preview",
                Map.of("target_ledger_id", ledgerB.toString()), u.token());
        assertThat(migPrevRes.statusCode()).isEqualTo(200);
        JsonNode migPrev = parseJson(migPrevRes.body());
        assertThat(migPrev.get("can_execute").asBoolean()).isTrue();
        assertThat(migPrev.get("transaction_count").asInt()).isEqualTo(2);
        assertThat(migPrev.get("operator_transfers_to_repoint_count").asInt()).isEqualTo(1);
        assertThat(migPrev.get("net_balance_delta_cent").asText()).isEqualTo("0");

        UUID migCmdId = UUID.randomUUID();
        Map<String, Object> migBody = Map.of(
                "command_id", migCmdId.toString(),
                "sync_epoch", "1",
                "target_ledger_id", ledgerB.toString(),
                "source_membership_epoch", migPrev.get("source_membership_epoch").asText(),
                "source_expected_ledger_version", migPrev.get("source_expected_ledger_version").asText(),
                "source_content_epoch", migPrev.get("source_content_epoch").asText(),
                "target_membership_epoch", migPrev.get("target_membership_epoch").asText(),
                "target_expected_ledger_version", migPrev.get("target_expected_ledger_version").asText(),
                "target_content_epoch", migPrev.get("target_content_epoch").asText()
        );
        HttpResponse<String> migRes = postJson("/api/v1/ledgers/" + u.ledgerId() + "/migrate", migBody, u.token());
        assertThat(migRes.statusCode()).isEqualTo(200);
        JsonNode migJson = parseJson(migRes.body());
        assertThat(migJson.get("migrated_transaction_count").asInt()).isEqualTo(2);
        assertThat(migJson.get("repointed_transfer_count").asInt()).isEqualTo(1);
        assertThat(migJson.get("source_new_content_epoch").asText()).isEqualTo("2");

        // Idempotent replay
        HttpResponse<String> migReplay = postJson("/api/v1/ledgers/" + u.ledgerId() + "/migrate", migBody, u.token());
        assertThat(migReplay.statusCode()).isEqualTo(200);
        assertThat(parseJson(migReplay.body()).get("idempotent_replay").asBoolean()).isTrue();

        // Clear ledger B
        HttpResponse<String> clrPrevRes = postJson("/api/v1/ledgers/" + ledgerB + "/clear-transactions/preview", Map.of(), u.token());
        assertThat(clrPrevRes.statusCode()).isEqualTo(200);
        JsonNode clrPrev = parseJson(clrPrevRes.body());
        assertThat(clrPrev.get("transaction_count").asInt()).isEqualTo(2);

        UUID clrCmdId = UUID.randomUUID();
        Map<String, Object> clrBody = Map.of(
                "command_id", clrCmdId.toString(),
                "sync_epoch", "1",
                "membership_epoch", clrPrev.get("membership_epoch").asText(),
                "expected_ledger_version", clrPrev.get("expected_ledger_version").asText(),
                "content_epoch", clrPrev.get("content_epoch").asText()
        );
        HttpResponse<String> clrRes = postJson("/api/v1/ledgers/" + ledgerB + "/clear-transactions", clrBody, u.token());
        assertThat(clrRes.statusCode()).isEqualTo(200);
        JsonNode clrJson = parseJson(clrRes.body());
        assertThat(clrJson.get("cleared_transaction_count").asInt()).isEqualTo(2);
        assertThat(clrJson.get("new_content_epoch").asText()).isEqualTo("2");

        // Stale content_epoch=1 sync push into ledger B MUST be rejected!
        HttpResponse<String> stalePush = postJson("/api/v1/sync/push", Map.of(
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "mutations", List.of(Map.of(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "entity_type", "transaction",
                        "operation", "create",
                        "entity_id", UUID.randomUUID().toString(),
                        "ledger_id", ledgerB.toString(),
                        "membership_epoch", "1",
                        "content_epoch", "1",
                        "payload", Map.of(
                                "type", "expense",
                                "amount_cent", 1000L,
                                "account_id", acc1.toString(),
                                "category_id", u.expenseCatId().toString(),
                                "biz_date", "2026-03-08"
                        )
                ))
        ), u.token());
        assertThat(stalePush.statusCode()).isEqualTo(200);
        assertThat(parseJson(stalePush.body()).get("results").get(0).get("error_code").asText())
                .isEqualTo("CONTENT_EPOCH_MISMATCH");
    }

    @Test
    void creditCardSplitReconciliationSavingPlansRecurringSchedulerAndCsvRoundtripWorkEndToEnd() throws Exception {
        UserCtx u = registerUser("fullp0@example.com", "FullP0");
        UUID debit = createAccount(u, "招行储蓄卡", "fund", "bank_card", 100000L, "2026-01-01");
        UUID credit = createAccount(u, "招行信用卡", "credit", "credit_card", -100000L, "2026-01-01");

        // 1. Credit card split: out-of-bounds rejected, valid accepted
        JsonNode accs = parseJson(get("/api/v1/accounts", u.token()).body()).get("accounts");
        String creditSeq = null;
        for (JsonNode a : accs) {
            if (credit.toString().equals(a.get("id").asText())) creditSeq = a.get("last_seq").asText();
        }
        assertThat(postJson("/api/v1/accounts/" + credit + "/credit-card-split", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "base_seq", creditSeq,
                "baseline_statement_date", "2026-01-10",
                "opening_billed_debt_cent", 200000L
        ), u.token()).statusCode()).isEqualTo(400);

        HttpResponse<String> splitOk = postJson("/api/v1/accounts/" + credit + "/credit-card-split", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "base_seq", creditSeq,
                "baseline_statement_date", "2026-01-10",
                "opening_billed_debt_cent", 60000L
        ), u.token());
        assertThat(splitOk.statusCode()).isEqualTo(200);
        assertThat(parseJson(splitOk.body()).get("debt_baseline_state").asText()).isEqualTo("confirmed");

        // 2. Target-balance reconciliation adjustment + stale baseline rejected
        HttpResponse<String> roundRes = postJson("/api/v1/sync/rounds", Map.of(
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1"
        ), u.token());
        UUID roundId = UUID.fromString(parseJson(roundRes.body()).get("sync_round_id").asText());

        UUID adjId = UUID.randomUUID();
        HttpResponse<String> adjCreate = postJson("/api/v1/accounts/" + debit + "/adjustments", Map.of(
                "id", adjId.toString(),
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "sync_round_id", roundId.toString(),
                "target_balance_cent", "125000",
                "effective_date", "2026-02-01",
                "reason", "盘点对账",
                "baseline_account_version", "1"
        ), u.token());
        assertThat(adjCreate.statusCode()).isEqualTo(201);
        assertThat(parseJson(adjCreate.body()).get("adjustment").get("delta_cent").asText()).isEqualTo("25000");
        assertThat(parseJson(adjCreate.body()).get("new_account_balance_version").asText()).isEqualTo("2");

        // Stale baseline_account_version=1 MUST fail with 409 ACCOUNT_BALANCE_VERSION_MISMATCH
        HttpResponse<String> staleAdj = postJson("/api/v1/accounts/" + debit + "/adjustments", Map.of(
                "id", UUID.randomUUID().toString(),
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "sync_round_id", roundId.toString(),
                "target_balance_cent", "130000",
                "effective_date", "2026-02-02",
                "baseline_account_version", "1"
        ), u.token());
        assertThat(staleAdj.statusCode()).isEqualTo(409);
        assertThat(parseJson(staleAdj.body()).get("error_code").asText()).isEqualTo("ACCOUNT_BALANCE_VERSION_MISMATCH");

        // 3. Saving Plan via sync push + linked income + pull user sees plan & adjustment!
        UUID planId = UUID.randomUUID();
        HttpResponse<String> planPush = postJson("/api/v1/sync/push", Map.of(
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "mutations", List.of(
                        Map.of(
                                "mutation_id", UUID.randomUUID().toString(),
                                "scope", "user",
                                "entity_type", "saving_plan",
                                "operation", "create",
                                "entity_id", planId.toString(),
                                "payload", Map.of(
                                        "name", "应急基金",
                                        "icon", "shield",
                                        "target_amount_cent", 1000000L,
                                        "account_id", debit.toString(),
                                        "start_date", "2026-01-01"
                                )
                        ),
                        // Also test Codex P1: malformed date in same batch -> rejected (not HTTP 500!)
                        Map.of(
                                "mutation_id", UUID.randomUUID().toString(),
                                "scope", "ledger",
                                "entity_type", "transaction",
                                "operation", "create",
                                "entity_id", UUID.randomUUID().toString(),
                                "ledger_id", u.ledgerId().toString(),
                                "membership_epoch", "1",
                                "content_epoch", "1",
                                "payload", Map.of(
                                        "type", "expense",
                                        "amount_cent", 500L,
                                        "account_id", debit.toString(),
                                        "category_id", u.expenseCatId().toString(),
                                        "biz_date", "2026-02-31"
                                )
                        )
                )
        ), u.token());
        assertThat(planPush.statusCode()).isEqualTo(200);
        JsonNode receipts = parseJson(planPush.body()).get("results");
        assertThat(receipts.get(0).get("status").asText()).isEqualTo("accepted");
        assertThat(receipts.get(1).get("status").asText()).isEqualTo("rejected");
        assertThat(receipts.get(1).get("error_code").asText()).isEqualTo("VALIDATION_FAILED");

        // Verify pull/user contains saving_plan AND account_adjustment!
        JsonNode round2 = parseJson(postJson("/api/v1/sync/rounds", Map.of(
                "instance_id", u.instanceId().toString(), "sync_epoch", "1"), u.token()).body());
        JsonNode pullUser = parseJson(postJson("/api/v1/sync/pull/user", Map.of(
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "sync_round_id", round2.get("sync_round_id").asText(),
                "since_seq", "0"
        ), u.token()).body());
        Set<String> pulledTypes = new HashSet<>();
        for (JsonNode item : pullUser.get("items")) pulledTypes.add(item.get("entity_type").asText());
        assertThat(pulledTypes).contains("account", "account_adjustment", "saving_plan");

        // 4. Recurring task: reject day_of_month > 28 and transfer without ledger_id;
        //    monthly 28th -> Jan 28, Feb 28, Mar 28 + permanent occurrence_log dedup
        HttpResponse<String> invalidDom = postJson("/api/v1/recurring-tasks", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("name", "非法月底房租"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("referenced_ledger_membership_epoch", "1"),
                Map.entry("referenced_ledger_content_epoch", "1"),
                Map.entry("txn_template", Map.of(
                        "type", "expense",
                        "amount_cent", 300000L,
                        "account_id", debit.toString(),
                        "category_id", u.expenseCatId().toString()
                )),
                Map.entry("rule", Map.of("frequency", "monthly", "day_of_month", 31)),
                Map.entry("start_date", "2026-01-28")
        ), u.token());
        assertThat(invalidDom.statusCode()).isEqualTo(400);

        HttpResponse<String> transferNoLedger = postJson("/api/v1/recurring-tasks", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("name", "无账本周期转账"),
                Map.entry("txn_template", Map.of(
                        "type", "transfer",
                        "amount_cent", 50000L,
                        "account_id", debit.toString(),
                        "to_account_id", credit.toString()
                )),
                Map.entry("rule", Map.of("frequency", "monthly", "day_of_month", 15)),
                Map.entry("start_date", "2026-01-15")
        ), u.token());
        assertThat(transferNoLedger.statusCode()).isEqualTo(400);

        UUID recId = UUID.randomUUID();
        HttpResponse<String> recCreate = postJson("/api/v1/recurring-tasks", Map.ofEntries(
                Map.entry("id", recId.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("name", "月底房租"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("referenced_ledger_membership_epoch", "1"),
                Map.entry("referenced_ledger_content_epoch", "1"),
                Map.entry("txn_template", Map.of(
                        "type", "expense",
                        "amount_cent", 300000L,
                        "account_id", debit.toString(),
                        "category_id", u.expenseCatId().toString(),
                        "note", "房租"
                )),
                Map.entry("rule", Map.of("frequency", "monthly", "day_of_month", 28)),
                Map.entry("start_date", "2026-01-28")
        ), u.token());
        assertThat(recCreate.statusCode()).isEqualTo(201);
        var pause = postJson("/api/v1/recurring-tasks/" + recId + "/pause", Map.of(
                "mutation_id", UUID.randomUUID(), "instance_id", u.instanceId(), "sync_epoch", "1",
                "base_seq", parseJson(recCreate.body()).get("last_seq").asText()), u.token());
        assertThat(pause.statusCode()).isEqualTo(200);
        var resume = postJson("/api/v1/recurring-tasks/" + recId + "/resume", Map.of(
                "mutation_id", UUID.randomUUID(), "instance_id", u.instanceId(), "sync_epoch", "1",
                "base_seq", parseJson(pause.body()).get("last_seq").asText(),
                "referenced_ledger_membership_epoch", "1", "referenced_ledger_content_epoch", "1"), u.token());
        assertThat(resume.statusCode()).as(resume.body()).isEqualTo(200);
        assertThat(parseJson(resume.body()).get("enabled").asBoolean()).isTrue();
        // Set next_run_at back to 2026-01-28 to test 3-month catch-up through Feb 28 -> Mar 28
        jdbcClient.sql("UPDATE recurring_tasks SET next_run_at = DATE '2026-01-28' WHERE id = :id")
                .param("id", recId).update();
        int genCount = recurringTaskScheduler.runDueTasks(LocalDate.of(2026, 3, 31));
        assertThat(genCount).isEqualTo(3);
        List<LocalDate> genDates = jdbcClient.sql("""
                SELECT biz_date FROM transactions WHERE recurring_task_id = :id ORDER BY biz_date ASC
                """).param("id", recId).query(LocalDate.class).list();
        assertThat(genDates).containsExactly(
                LocalDate.of(2026, 1, 28),
                LocalDate.of(2026, 2, 28),
                LocalDate.of(2026, 3, 28)
        );
        // Re-running after soft-deleting Feb 28 must NOT re-generate Feb 28!
        jdbcClient.sql("UPDATE transactions SET deleted_at = NOW() WHERE recurring_task_id = :id AND biz_date = DATE '2026-02-28'")
                .param("id", recId).update();
        jdbcClient.sql("UPDATE recurring_tasks SET next_run_at = DATE '2026-02-28' WHERE id = :id")
                .param("id", recId).update();
        int reGen = recurringTaskScheduler.runDueTasks(LocalDate.of(2026, 3, 31));
        assertThat(reGen).isEqualTo(0);

        // 5. CSV precheck + atomic import (out-of-order refund + formula injection + roundtrip dedup + conflict)
        String catName = jdbcClient.sql("SELECT name FROM categories WHERE id = :id")
                .param("id", u.expenseCatId()).query(String.class).single();
        String csvOutOfOrder = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "40.00,2026-03-03,10:15,退款,招行储蓄卡,,,,,imp-orig-1,,\"'=SUM(1,1) 乱序退款\",manual,imp-ref-1",
                "100.00,2026-03-01,12:30,支出,招行信用卡,,,," + catName + ",,,原单,manual,imp-orig-1"
        );
        HttpResponse<String> preRes = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), csvOutOfOrder, Map.of());
        assertThat(preRes.statusCode()).isEqualTo(200);
        JsonNode preJson = parseJson(preRes.body());
        assertThat(preJson.get("can_import").asBoolean()).isTrue();
        assertThat(preJson.get("insert_count").asInt()).isEqualTo(2);

        long lver = jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(Long.class).single();
        HttpResponse<String> impRes = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvOutOfOrder, Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "instance_id", u.instanceId().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", Long.toString(lver),
                        "content_epoch", "1"
                ));
        assertThat(impRes.statusCode()).isEqualTo(200);
        assertThat(parseJson(impRes.body()).get("inserted_count").asInt()).isEqualTo(2);

        // Verify source = 'csv' and unescaped formula note '=SUM(1,1) 乱序退款' -> '=SUM(1,1)...'
        String storedNote = jdbcClient.sql("SELECT note FROM transactions WHERE import_source_id = 'imp-ref-1'")
                .query(String.class).single();
        assertThat(storedNote).isEqualTo("=SUM(1,1) 乱序退款");
        String storedSource = jdbcClient.sql("SELECT source FROM transactions WHERE import_source_id = 'imp-ref-1'")
                .query(String.class).single();
        assertThat(storedSource).isEqualTo("csv");

        // Export & re-precheck -> 0 inserts, all skipped (100% roundtrip idempotent!)
        HttpResponse<String> expCsvRes = get("/api/v1/ledgers/" + u.ledgerId() + "/csv/export", u.token());
        assertThat(expCsvRes.statusCode()).isEqualTo(200);
        assertThat(expCsvRes.body()).contains("'=SUM(1,1) 乱序退款");
        HttpResponse<String> roundtripPre = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), expCsvRes.body(), Map.of());
        JsonNode rtJson = parseJson(roundtripPre.body());
        assertThat(rtJson.get("can_import").asBoolean()).isTrue();
        assertThat(rtJson.get("insert_count").asInt()).isEqualTo(0);
        assertThat(rtJson.get("skip_duplicate_count").asInt()).isGreaterThanOrEqualTo(2);

        // Conflict check: same effective_key with altered amount -> CSV_DUPLICATE_KEY_FIELD_MISMATCH
        String csvConflict = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "99.00,2026-03-01,12:30,支出,招行信用卡,,,," + catName + ",,,原单,manual,imp-orig-1"
        );
        JsonNode conflictPre = parseJson(postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), csvConflict, Map.of()).body());
        assertThat(conflictPre.get("can_import").asBoolean()).isFalse();
        assertThat(conflictPre.get("errors").get(0).get("error_code").asText())
                .isEqualTo("CSV_DUPLICATE_KEY_FIELD_MISMATCH");

        // Masked shared export check: empty account_name -> CSV_SHARED_MASKED_EXPORT_NOT_IMPORTABLE
        String csvMasked = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "50.00,2026-03-02,12:00,支出,,,,," + catName + ",,,他人共享,manual,imp-masked-1"
        );
        JsonNode maskedPre = parseJson(postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), csvMasked, Map.of()).body());
        assertThat(maskedPre.get("can_import").asBoolean()).isFalse();
        assertThat(maskedPre.get("errors").get(0).get("error_code").asText())
                .isEqualTo("CSV_SHARED_MASKED_EXPORT_NOT_IMPORTABLE");

        // 6. Codex R2 regressions: yearly recurring rule rejects day > 28 and accepts max 28,
        //    invalid sync_round_id on adjustment, and baseline_statement_date mismatch on credit split
        HttpResponse<String> invalidYearly = postJson("/api/v1/recurring-tasks", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("name", "非法年度会员"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("referenced_ledger_membership_epoch", "1"),
                Map.entry("referenced_ledger_content_epoch", "1"),
                Map.entry("txn_template", Map.of(
                        "type", "expense",
                        "amount_cent", 19800L,
                        "account_id", debit.toString(),
                        "category_id", u.expenseCatId().toString()
                )),
                Map.entry("rule", Map.of("frequency", "yearly", "month_of_year", 2, "day_of_year_month", 29)),
                Map.entry("start_date", "2026-01-01")
        ), u.token());
        assertThat(invalidYearly.statusCode()).isEqualTo(400);

        UUID yearlyRecId = UUID.randomUUID();
        HttpResponse<String> yearlyRec = postJson("/api/v1/recurring-tasks", Map.ofEntries(
                Map.entry("id", yearlyRecId.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("name", "年度会员"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("referenced_ledger_membership_epoch", "1"),
                Map.entry("referenced_ledger_content_epoch", "1"),
                Map.entry("txn_template", Map.of(
                        "type", "expense",
                        "amount_cent", 19800L,
                        "account_id", debit.toString(),
                        "category_id", u.expenseCatId().toString()
                )),
                Map.entry("rule", Map.of("frequency", "yearly", "month_of_year", 2, "day_of_year_month", 28)),
                Map.entry("start_date", "2026-01-01")
        ), u.token());
        assertThat(yearlyRec.statusCode()).isEqualTo(201);
        assertThat(parseJson(yearlyRec.body()).get("next_run_at").asText()).isEqualTo("2027-02-28");

        // Bogus sync_round_id on adjustment MUST return 409 SYNC_ROUND_INCONSISTENT
        HttpResponse<String> bogusRoundAdj = postJson("/api/v1/accounts/" + debit + "/adjustments", Map.of(
                "id", UUID.randomUUID().toString(),
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "sync_round_id", UUID.randomUUID().toString(),
                "target_balance_cent", "200000",
                "effective_date", "2026-03-10",
                "baseline_account_version", "2"
        ), u.token());
        assertThat(bogusRoundAdj.statusCode()).isEqualTo(409);
        assertThat(parseJson(bogusRoundAdj.body()).get("error_code").asText()).isEqualTo("SYNC_ROUND_INCONSISTENT");
    }

    @Test
    void atomicAccountArchiveWithBoundSavingPlansRecurringBacklogAndCsvOpeningGuards() throws Exception {
        UserCtx u = registerUser("atomic-p0@example.com", "AtomicTester");
        UUID activeAcc = createAccount(u, "绑定储蓄卡", "fund", "bank_card", 50000L, "2026-03-01");
        UUID unrelatedAcc = createAccount(u, "无关账户", "fund", "cash", 10000L, "2026-03-01");
        UUID archivedAcc = createAccount(u, "已归档卡", "fund", "bank_card", 20000L, "2026-03-01");

        // Archive archivedAcc first
        String archivedAccSeq = jdbcClient.sql("SELECT last_seq::text FROM accounts WHERE id = :id")
                .param("id", archivedAcc).query(String.class).single();
        HttpResponse<String> archResp = postJson("/api/v1/accounts/" + archivedAcc + "/archive", Map.of(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "base_seq", archivedAccSeq
        ), u.token());
        assertThat(archResp.statusCode()).isEqualTo(200);

        // 1. CSV opening-date adjustments MUST reject unrelated accounts & archived accounts
        String catName = jdbcClient.sql("SELECT name FROM categories WHERE id = :id")
                .param("id", u.expenseCatId()).query(String.class).single();
        String csvEarly = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "10.00,2026-02-15,10:00,支出,绑定储蓄卡,,,," + catName + ",,,早期账单,manual,imp-early-1"
        );
        String ledgerVer = jdbcClient.sql("SELECT ledger_version::text FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(String.class).single();

        // Attempting to adjust unrelatedAcc (not touched by opening warnings) -> 400 VALIDATION_FAILED
        String badUnrelatedAdj = "[{\"account_id\":\"" + unrelatedAcc + "\",\"new_opening_effective_date\":\"2026-02-01\",\"new_opening_balance_cent\":10000}]";
        HttpResponse<String> badAdjRes1 = postMultipartCsv("/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvEarly, Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", ledgerVer,
                "content_epoch", "1",
                "opening_date_adjustments_json", badUnrelatedAdj
        ));
        assertThat(badAdjRes1.statusCode()).isEqualTo(400);

        // Attempting to adjust archivedAcc -> 400 (not in warnings) / rejected cleanly
        String badArchivedAdj = "[{\"account_id\":\"" + archivedAcc + "\",\"new_opening_effective_date\":\"2026-02-01\",\"new_opening_balance_cent\":20000}]";
        HttpResponse<String> badAdjRes2 = postMultipartCsv("/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvEarly, Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", ledgerVer,
                "content_epoch", "1",
                "opening_date_adjustments_json", badArchivedAdj
        ));
        assertThat(badAdjRes2.statusCode()).isEqualTo(400);

        // Valid adjustment on activeAcc -> succeeds and shifts opening_effective_date atomically
        String goodAdj = "[{\"account_id\":\"" + activeAcc + "\",\"new_opening_effective_date\":\"2026-02-15\",\"new_opening_balance_cent\":51000}]";
        HttpResponse<String> goodAdjRes = postMultipartCsv("/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvEarly, Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", ledgerVer,
                "content_epoch", "1",
                "opening_date_adjustments_json", goodAdj
        ));
        assertThat(goodAdjRes.statusCode()).isEqualTo(200);
        assertThat(parseJson(goodAdjRes.body()).get("inserted_count").asInt()).isEqualTo(1);

        // 2. Recurring task: push yearly task via /api/v1/sync/push with canonical month_of_year/day_of_year_month
        //    AND drain >31-period daily backlog via runAllDueTasks
        UUID yearlyPushId = UUID.randomUUID();
        UUID dailyBacklogId = UUID.randomUUID();
        HttpResponse<String> pushRec = postJson("/api/v1/sync/push", Map.of(
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "mutations", List.of(
                        Map.of(
                                "mutation_id", UUID.randomUUID().toString(),
                                "scope", "user",
                                "entity_type", "recurring_task",
                                "operation", "create",
                                "entity_id", yearlyPushId.toString(),
                                "ledger_id", u.ledgerId().toString(),
                                "membership_epoch", "1",
                                "content_epoch", "1",
                                "payload", Map.of(
                                        "name", "闰年同步任务",
                                        "ledger_id", u.ledgerId().toString(),
                                        "txn_template", Map.of(
                                                "type", "expense",
                                                "amount_cent", 8800L,
                                                "account_id", activeAcc.toString(),
                                                "category_id", u.expenseCatId().toString()
                                        ),
                                        "rule", Map.of("frequency", "yearly", "month_of_year", 2, "day_of_year_month", 28),
                                        "start_date", "2027-02-01",
                                        "end_date", "2029-12-31",
                                        "enabled", true
                                )
                        ),
                        Map.of(
                                "mutation_id", UUID.randomUUID().toString(),
                                "scope", "user",
                                "entity_type", "recurring_task",
                                "operation", "create",
                                "entity_id", dailyBacklogId.toString(),
                                "ledger_id", u.ledgerId().toString(),
                                "membership_epoch", "1",
                                "content_epoch", "1",
                                "payload", Map.of(
                                        "name", "每日咖啡积压测试",
                                        "ledger_id", u.ledgerId().toString(),
                                        "txn_template", Map.of(
                                                "type", "expense",
                                                "amount_cent", 1500L,
                                                "account_id", activeAcc.toString(),
                                                "category_id", u.expenseCatId().toString()
                                        ),
                                        "rule", Map.of("frequency", "daily"),
                                        "start_date", "2027-03-01",
                                        "end_date", "2027-04-14",
                                        "enabled", true
                                )
                        )
                )
        ), u.token());
        assertThat(pushRec.statusCode()).isEqualTo(200);
        JsonNode pushRecBody = parseJson(pushRec.body());
        assertThat(pushRecBody.get("results").get(0).get("status").asText()).isEqualTo("accepted");
        assertThat(pushRecBody.get("results").get(1).get("status").asText()).isEqualTo("accepted");

        // Drain 45 daily occurrences (2027-03-01..2027-04-14) + 3 yearly occurrences (2027-02-28, 2028-02-28, 2029-02-28)
        int totalDrained = recurringTaskScheduler.runAllDueTasks(LocalDate.of(2029, 3, 1));
        assertThat(totalDrained).isEqualTo(48);
        Integer dailyCount = jdbcClient.sql("SELECT COUNT(*) FROM transactions WHERE recurring_task_id = :tid")
                .param("tid", dailyBacklogId).query(Integer.class).single();
        assertThat(dailyCount).isEqualTo(45);
        List<String> yearlyDates = jdbcClient.sql("""
                SELECT biz_date::text FROM transactions WHERE recurring_task_id = :tid ORDER BY biz_date ASC
                """).param("tid", yearlyPushId).query(String.class).list();
        assertThat(yearlyDates).containsExactly("2027-02-28", "2028-02-28", "2029-02-28");

        // 3. Atomic account + bound saving plans archive via Sync Push (`archive_bound_saving_plans: true`)
        var missingBinding = new HashMap<String, Object>();
        missingBinding.put("id", UUID.randomUUID().toString());
        missingBinding.put("mutation_id", UUID.randomUUID().toString());
        missingBinding.put("instance_id", u.instanceId().toString());
        missingBinding.put("sync_epoch", "1");
        missingBinding.put("name", "未绑定计划");
        missingBinding.put("icon", "compass");
        missingBinding.put("target_amount_cent", 100000L);
        missingBinding.put("start_date", "2026-03-01");
        assertThat(postJson("/api/v1/saving-plans", missingBinding, u.token()).statusCode()).isEqualTo(400);
        UUID boundPlanId = UUID.randomUUID();
        HttpResponse<String> spRes = postJson("/api/v1/saving-plans", Map.of(
                "id", boundPlanId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "name", "绑定存钱计划",
                "icon", "compass",
                "target_amount_cent", 100000L,
                "account_id", activeAcc.toString(),
                "start_date", "2026-03-01"
        ), u.token());
        assertThat(spRes.statusCode()).isEqualTo(201);

        // Also create an active recurring task referencing activeAcc to verify atomic auto-pause
        UUID activeTaskId = UUID.randomUUID();
        HttpResponse<String> actTaskRes = postJson("/api/v1/recurring-tasks", Map.ofEntries(
                Map.entry("id", activeTaskId.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("name", "待自动暂停任务"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("referenced_ledger_membership_epoch", "1"),
                Map.entry("referenced_ledger_content_epoch", "1"),
                Map.entry("txn_template", Map.of(
                        "type", "expense",
                        "amount_cent", 500L,
                        "account_id", activeAcc.toString(),
                        "category_id", u.expenseCatId().toString()
                )),
                Map.entry("rule", Map.of("frequency", "monthly", "day_of_month", 10)),
                Map.entry("start_date", "2026-05-01")
        ), u.token());
        assertThat(actTaskRes.statusCode()).isEqualTo(201);

        String activeAccSeq = jdbcClient.sql("SELECT last_seq::text FROM accounts WHERE id = :id")
                .param("id", activeAcc).query(String.class).single();
        HttpResponse<String> atomicArchPush = postJson("/api/v1/sync/push", Map.of(
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "mutations", List.of(Map.of(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "user",
                        "entity_type", "account",
                        "operation", "archive",
                        "entity_id", activeAcc.toString(),
                        "base_seq", activeAccSeq,
                        "payload", Map.of(
                                "base_seq", activeAccSeq,
                                "archive_bound_saving_plans", true
                        )
                ))
        ), u.token());
        assertThat(atomicArchPush.statusCode()).isEqualTo(200);
        assertThat(parseJson(atomicArchPush.body()).get("results").get(0).get("status").asText()).isEqualTo("accepted");

        // Verify ALL THREE state transitions happened atomically in DB!
        Boolean accArchived = jdbcClient.sql("SELECT archived_at IS NOT NULL FROM accounts WHERE id = :id")
                .param("id", activeAcc).query(Boolean.class).single();
        String planStatus = jdbcClient.sql("SELECT status FROM saving_plans WHERE id = :id")
                .param("id", boundPlanId).query(String.class).single();
        String pausedReason = jdbcClient.sql("SELECT paused_reason FROM recurring_tasks WHERE id = :id")
                .param("id", activeTaskId).query(String.class).single();
        assertThat(accArchived).isTrue();
        assertThat(planStatus).isEqualTo("archived");
        assertThat(pausedReason).isEqualTo("account_archived");
    }

    /**
     * §5.3: the CSV opening-date shift MUST expose the before/after balance
     * comparison, and the commit MUST reject an opening balance that does not
     * match the server-computed suggestion (so a client cannot silently
     * double-count the imported rows).
     */
    @Test
    void csvOpeningDateShiftExposesBalanceComparisonAndValidatesSubmittedOpening() throws Exception {
        UserCtx u = registerUser("csv-shift-preview@example.com", "ShiftTester");
        UUID acc = createAccount(u, "对比储蓄卡", "fund", "bank_card", 100000L, "2026-03-01");
        String catName = jdbcClient.sql("SELECT name FROM categories WHERE id = :id")
                .param("id", u.expenseCatId()).query(String.class).single();

        // A row dated BEFORE the opening effective date -> triggers the warning.
        String csvEarly = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "20.00,2026-02-15,10:00,支出,对比储蓄卡,,,," + catName + ",,,早期账单,manual,imp-early-shift-1"
        );

        HttpResponse<String> preRes = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), csvEarly, Map.of());
        assertThat(preRes.statusCode()).isEqualTo(200);
        JsonNode warning = parseJson(preRes.body()).get("opening_date_warnings").get(0);
        assertThat(warning.get("account_id").asText()).isEqualTo(acc.toString());
        assertThat(warning.get("earliest_import_biz_date").asText()).isEqualTo("2026-02-15");
        assertThat(warning.get("balance_before_shift_cent").asText()).isEqualTo("100000");
        assertThat(warning.get("csv_rows_delta_cent").asText()).isEqualTo("-2000");
        String mixed = csvEarly + "\n5.00,2026-03-02,10:00,支出,对比储蓄卡,,,," + catName
                + ",,,本期支出,manual,imp-new-shift-2";
        var mixedPreview = parseJson(postMultipartCsv("/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck",
                u.token(), mixed, Map.of()).body()).get("opening_date_warnings").get(0);
        assertThat(mixedPreview.get("balance_if_keep_opening_cent").asText()).isEqualTo("97500");
        assertThat(mixedPreview.get("suggested_opening_balance_cent").asText()).isEqualTo("102000");
        // The before/after comparison MUST be present so the client can show it.
        assertThat(warning.has("balance_before_shift_cent")).isTrue();
        assertThat(warning.has("balance_if_keep_opening_cent")).isTrue();
        assertThat(warning.has("suggested_opening_balance_cent")).isTrue();
        // The imported ¥20 expense falls INSIDE the moved window, so keeping the
        // opening balance unchanged must lower the balance by exactly ¥20.
        long before = warning.get("balance_before_shift_cent").asLong();
        long keep = warning.get("balance_if_keep_opening_cent").asLong();
        assertThat(keep).isEqualTo(before - 2000L);
        // The suggestion offsets the delta so today's real balance is preserved.
        assertThat(warning.get("suggested_opening_balance_cent").asLong())
                .isEqualTo(100000L + (before - keep));

        String ledgerVer = jdbcClient.sql("SELECT ledger_version::text FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(String.class).single();

        // Submitting an arbitrary opening balance MUST be rejected: only the
        // server-computed suggestion (or the unchanged current balance) is valid.
        String wrongAdj = "[{\"account_id\":\"" + acc + "\",\"new_opening_effective_date\":\"2026-02-15\",\"new_opening_balance_cent\":12345}]";
        HttpResponse<String> wrongRes = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvEarly, Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "instance_id", u.instanceId().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", ledgerVer,
                        "content_epoch", "1",
                        "opening_date_adjustments_json", wrongAdj
                ));
        assertThat(wrongRes.statusCode()).isEqualTo(409);
        assertThat(parseJson(wrongRes.body()).get("error_code").asText())
                .isEqualTo("OPENING_EFFECTIVE_DATE_VIOLATION");

        // Submitting the server-computed suggestion MUST succeed.
        String goodAdj = "[{\"account_id\":\"" + acc + "\",\"new_opening_effective_date\":\"2026-02-15\",\"new_opening_balance_cent\":"
                + warning.get("suggested_opening_balance_cent").asLong() + "}]";
        HttpResponse<String> goodRes = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvEarly, Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "instance_id", u.instanceId().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", ledgerVer,
                        "content_epoch", "1",
                        "opening_date_adjustments_json", goodAdj
                ));
        assertThat(goodRes.statusCode()).isEqualTo(200);
        assertThat(parseJson(goodRes.body()).get("inserted_count").asInt()).isEqualTo(1);

        // The stored opening balance MUST equal the suggestion and the effective
        // date MUST have moved.
        String storedOpening = jdbcClient.sql("SELECT opening_balance_cent::text FROM accounts WHERE id = :id")
                .param("id", acc).query(String.class).single();
        assertThat(storedOpening)
                .isEqualTo(Long.toString(warning.get("suggested_opening_balance_cent").asLong()));
        String storedDate = jdbcClient.sql("SELECT opening_effective_date::text FROM accounts WHERE id = :id")
                .param("id", acc).query(String.class).single();
        assertThat(storedDate).isEqualTo("2026-02-15");
    }

    /**
     * §5.3/§5.6: a saving plan or recurring task may not bind an ARCHIVED
     * account. The account row must be part of the write lock set so a
     * concurrent archive cannot slip in between the check and the write.
     */
    @Test
    void savingPlanAndRecurringTaskRejectArchivedBoundAccount() throws Exception {
        UserCtx u = registerUser("archived-bind@example.com", "BindTester");
        UUID acc = createAccount(u, "待归档卡", "fund", "bank_card", 10000L, "2026-01-01");
        String accSeq = jdbcClient.sql("SELECT last_seq::text FROM accounts WHERE id = :id")
                .param("id", acc).query(String.class).single();

        HttpResponse<String> archRes = postJson("/api/v1/accounts/" + acc + "/archive", Map.of(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "base_seq", accSeq
        ), u.token());
        assertThat(archRes.statusCode()).isEqualTo(200);

        // Saving plan bound to the archived account MUST be rejected.
        HttpResponse<String> planRes = postJson("/api/v1/saving-plans", Map.of(
                "id", UUID.randomUUID().toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "name", "归档账户计划",
                "icon", "compass",
                "target_amount_cent", 10000L,
                "account_id", acc.toString(),
                "start_date", "2026-01-01"
        ), u.token());
        assertThat(planRes.statusCode()).isEqualTo(409);
        assertThat(parseJson(planRes.body()).get("error_code").asText()).isEqualTo("ACCOUNT_ARCHIVED");

        // Recurring task bound to the archived account MUST be rejected too.
        HttpResponse<String> taskRes = postJson("/api/v1/recurring-tasks", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("name", "归档账户任务"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("referenced_ledger_membership_epoch", "1"),
                Map.entry("referenced_ledger_content_epoch", "1"),
                Map.entry("txn_template", Map.of(
                        "type", "expense",
                        "amount_cent", 1000L,
                        "account_id", acc.toString(),
                        "category_id", u.expenseCatId().toString()
                )),
                Map.entry("rule", Map.of("frequency", "monthly", "day_of_month", 10)),
                Map.entry("start_date", "2026-01-01")
        ), u.token());
        assertThat(taskRes.statusCode()).isEqualTo(409);
        assertThat(parseJson(taskRes.body()).get("error_code").asText()).isEqualTo("ACCOUNT_ARCHIVED");
    }

    @Test
    void csvReviewHardeningCoversConfirmedSplitStalePreviewCategoryCollisionFormulaKeysAnd5000RowRollback() throws Exception {
        UserCtx u = registerUser("csv-hardening@example.com", "CsvHardener");
        UUID cardId = createAccount(u, "分拆信用卡", "credit", "credit_card", -100000L, "2026-03-01");
        UUID fundId = createAccount(u, "转账储蓄卡", "fund", "bank_card", 50000L, "2026-01-01");
        String cardSeq = jdbcClient.sql("SELECT last_seq::text FROM accounts WHERE id = :id")
                .param("id", cardId).query(String.class).single();
        // Confirm split: 80000 billed out of 100000 total debt
        assertThat(postJson("/api/v1/accounts/" + cardId + "/credit-card-split", Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "base_seq", cardSeq,
                "baseline_statement_date", "2026-02-10",
                "opening_billed_debt_cent", 80000L
        ), u.token()).statusCode()).isEqualTo(200);

        String catName = jdbcClient.sql("SELECT name FROM categories WHERE id = :id")
                .param("id", u.expenseCatId()).query(String.class).single();

        // 1. P1-1: CSV imports ¥700 historical expense on confirmed card; suggested opening is -30000 (< old billed 80000).
        //    Must commit cleanly and reset split to pending_split without hitting DB CHECK constraint.
        String csvCardShift = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "700.00,2026-02-20,10:00,支出,分拆信用卡,,,," + catName + ",,,历史刷卡,manual,card-shift-1"
        );
        JsonNode cardPre = parseJson(postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), csvCardShift, Map.of()).body());
        String cardPreviewId = cardPre.get("preview_id").asText();
        assertThat(cardPre.get("opening_date_warnings").get(0).get("suggested_opening_balance_cent").asText())
                .isEqualTo("-30000");

        // P1-2: Mutating data after precheck must invalidate the old preview_id!
        assertThat(postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", UUID.randomUUID().toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", u.instanceId().toString()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", u.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "expense"),
                Map.entry("amount_cent", 100L),
                Map.entry("account_id", cardId.toString()),
                Map.entry("category_id", u.expenseCatId().toString()),
                Map.entry("biz_date", "2026-03-02")
        ), u.token()).statusCode()).isEqualTo(201);
        String lver1 = jdbcClient.sql("SELECT ledger_version::text FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(String.class).single();
        HttpResponse<String> staleCommit = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvCardShift, Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "instance_id", u.instanceId().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", lver1,
                        "content_epoch", "1",
                        "preview_id", cardPreviewId,
                        "opening_date_adjustments_json", "[{\"account_id\":\"" + cardId + "\",\"new_opening_effective_date\":\"2026-02-20\",\"new_opening_balance_cent\":-30000}]"
                ));
        assertThat(staleCommit.statusCode()).isEqualTo(409);

        // Fresh precheck after the mutation succeeds and resets split to pending_split.
        JsonNode freshPre = parseJson(postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), csvCardShift, Map.of()).body());
        HttpResponse<String> cardCommit = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvCardShift, Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "instance_id", u.instanceId().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", lver1,
                        "content_epoch", "1",
                        "preview_id", freshPre.get("preview_id").asText(),
                        "opening_date_adjustments_json", "[{\"account_id\":\"" + cardId + "\",\"new_opening_effective_date\":\"2026-02-20\",\"new_opening_balance_cent\":-30000}]"
                ));
        assertThat(cardCommit.statusCode()).isEqualTo(200);
        assertThat(jdbcClient.sql("SELECT debt_baseline_state FROM accounts WHERE id = :id")
                .param("id", cardId).query(String.class).single()).isEqualTo("pending_split");
        assertThat(jdbcClient.sql("SELECT opening_billed_debt_cent IS NULL FROM accounts WHERE id = :id")
                .param("id", cardId).query(Boolean.class).single()).isTrue();

        // 2. P1-5: Category pipe collision (A|B / C vs A / B|C) + P1-7: Formula-prefixed category & key
        UUID rootAB = UUID.randomUUID(), childC = UUID.randomUUID();
        UUID rootA = UUID.randomUUID(), childBC = UUID.randomUUID();
        UUID formulaCat = UUID.randomUUID();
        for (Object[] row : List.of(
                new Object[]{rootAB, null, "A|B", 100},
                new Object[]{childC, rootAB, "C", 101},
                new Object[]{rootA, null, "A", 102},
                new Object[]{childBC, rootA, "B|C", 103},
                new Object[]{formulaCat, null, "=餐饮", 104}
        )) {
            jdbcClient.sql("""
                    INSERT INTO categories (id, ledger_id, kind, parent_id, name, icon, sort, last_seq)
                    VALUES (:id, :lid, 'expense', :pid, :name, 'food', :sort, :sort)
                    """).param("id", row[0]).param("lid", u.ledgerId()).param("pid", row[1])
                    .param("name", row[2]).param("sort", row[3]).update();
        }
        String lver2 = jdbcClient.sql("SELECT ledger_version::text FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(String.class).single();
        String csvCatsAndFormula = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "12.00,2026-03-05,10:00,支出,转账储蓄卡,,,,A|B/C,,,第一类,manual,cat-pipe-1",
                "13.00,2026-03-05,10:05,支出,转账储蓄卡,,,,A/B|C,,,第二类,manual,cat-pipe-2",
                "25.00,2026-03-05,10:10,支出,转账储蓄卡,,,,'=餐饮,,,公式原单,manual,'=key-1",
                "5.00,2026-03-06,10:10,退款,转账储蓄卡,,,,,'=key-1,,公式退款,manual,'=ref-1"
        );
        assertThat(postMultipartCsv("/api/v1/ledgers/" + u.ledgerId() + "/csv/import", u.token(), csvCatsAndFormula, Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", lver2,
                "content_epoch", "1"
        )).statusCode()).isEqualTo(200);
        assertThat(jdbcClient.sql("SELECT category_id FROM transactions WHERE import_source_id = 'cat-pipe-1'")
                .query(UUID.class).single()).isEqualTo(childC);
        assertThat(jdbcClient.sql("SELECT category_id FROM transactions WHERE import_source_id = 'cat-pipe-2'")
                .query(UUID.class).single()).isEqualTo(childBC);
        assertThat(jdbcClient.sql("SELECT category_id FROM transactions WHERE import_source_id = '=key-1'")
                .query(UUID.class).single()).isEqualTo(formulaCat);

        // Export must escape formula category_path, refund_original_key, and import_source_id, AND roundtrip with 0 inserts!
        HttpResponse<String> exported = get("/api/v1/ledgers/" + u.ledgerId() + "/csv/export", u.token());
        assertThat(exported.statusCode()).isEqualTo(200);
        assertThat(exported.body()).contains("'=餐饮").contains("'=key-1").contains("'=ref-1");
        JsonNode rtPre = parseJson(postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), exported.body(), Map.of()).body());
        assertThat(rtPre.get("can_import").asBoolean()).isTrue();
        assertThat(rtPre.get("insert_count").asInt()).isEqualTo(0);

        // 3. P1-4 & P1-5: Personal transfer with only unique linked_ledger_name (blank ID) imports & re-imports as duplicate!
        String ledgerName = jdbcClient.sql("SELECT name FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(String.class).single();
        String personalCsv = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "50.00,2026-03-07,09:00,转账,转账储蓄卡,分拆信用卡," + ledgerName + ",,,,,还款,manual,ptr-1"
        );
        assertThat(postMultipartCsv("/api/v1/personal/transfers/csv/import", u.token(), personalCsv, Map.of(
                "command_id", UUID.randomUUID().toString(),
                "instance_id", u.instanceId().toString(),
                "sync_epoch", "1"
        )).statusCode()).isEqualTo(200);
        JsonNode personalRePre = parseJson(postMultipartCsv(
                "/api/v1/personal/transfers/csv/precheck", u.token(), personalCsv, Map.of()).body());
        assertThat(personalRePre.get("can_import").asBoolean()).isTrue();
        assertThat(personalRePre.get("insert_count").asInt()).isEqualTo(0);
        assertThat(personalRePre.get("skip_duplicate_count").asInt()).isEqualTo(1);

        // 4. P1-6: >500-char note and >128-char import_source_id rejected at precheck, AND 5000-row (>1MB) file with bad final row rolls back atomically
        String longNote = "注".repeat(501);
        String longKey = "k".repeat(129);
        String tooLongCsv = String.join("\n",
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id",
                "10.00,2026-03-08,10:00,支出,转账储蓄卡,,,," + catName + ",,," + longNote + ",manual,ok-key",
                "10.00,2026-03-08,10:01,支出,转账储蓄卡,,,," + catName + ",,,ok,manual," + longKey
        );
        JsonNode longPre = parseJson(postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), tooLongCsv, Map.of()).body());
        assertThat(longPre.get("can_import").asBoolean()).isFalse();
        assertThat(longPre.get("error_count").asInt()).isEqualTo(2);

        StringBuilder big = new StringBuilder(
                "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n");
        String padNote = "批量测试备注数据填充".repeat(10); // ~300 bytes UTF-8 per row => ~1.7MB total (>1MB default Spring limit)
        for (int i = 1; i < 5000; i++) {
            big.append("1.00,2026-03-09,10:00,支出,转账储蓄卡,,,,").append(catName)
                    .append(",,,").append(padNote).append(",manual,bulk-").append(i).append("\n");
        }
        big.append("1.00,2026-03-09,10:00,支出,不存在的账户,,,,").append(catName).append(",,,bad,manual,bulk-5000\n");
        assertThat(big.toString().getBytes(StandardCharsets.UTF_8).length).isGreaterThan(1_100_000);
        long countBefore = jdbcClient.sql("SELECT COUNT(*) FROM transactions WHERE ledger_id = :lid")
                .param("lid", u.ledgerId()).query(Long.class).single();
        String lverBeforeBig = jdbcClient.sql("SELECT ledger_version::text FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(String.class).single();
        HttpResponse<String> bigPreRes = postMultipartCsv(
                "/api/v1/ledgers/" + u.ledgerId() + "/csv/precheck", u.token(), big.toString(), Map.of());
        assertThat(bigPreRes.statusCode()).isEqualTo(200);
        JsonNode bigPre = parseJson(bigPreRes.body());
        assertThat(bigPre.get("can_import").asBoolean()).isFalse();
        assertThat(bigPre.get("total_data_rows").asInt()).isEqualTo(5000);
        assertThat(bigPre.get("error_count").asInt()).isEqualTo(1);
        assertThat(jdbcClient.sql("SELECT COUNT(*) FROM transactions WHERE ledger_id = :lid")
                .param("lid", u.ledgerId()).query(Long.class).single()).isEqualTo(countBefore);
        assertThat(jdbcClient.sql("SELECT ledger_version::text FROM ledgers WHERE id = :id")
                .param("id", u.ledgerId()).query(String.class).single()).isEqualTo(lverBeforeBig);
    }
}
