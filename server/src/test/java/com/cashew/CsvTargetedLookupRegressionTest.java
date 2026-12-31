package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.net.URI;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Regression coverage for candidate-scoped CSV existing-transaction lookups:
 * keyed dedup, unkeyed fingerprint dedup, soft-deleted tombstones, refund
 * validation against existing originals/active refunds, and confirm-time
 * reuse of the precheck lookup across opening-date adjustments.
 */
@TestPropertySource(properties = {
        "cashew.auth.open-registration=true"
})
class CsvTargetedLookupRegressionTest extends AbstractIntegrationTest {

    private static final String HEADER =
            "amount,biz_date,biz_time,type,account_name,to_account_name,linked_ledger_name,"
                    + "linked_ledger_id,category_path,refund_original_key,saving_plan_name,note,source,import_source_id\n";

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

    private UUID createAccount(Actor actor, String name, long openingCent, String openingEffectiveDate) throws Exception {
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
                "include_in_net_worth", true,
                "opening_balance_cent", openingCent,
                "sort", 0
        );
        if (openingEffectiveDate != null) {
            body.put("opening_effective_date", openingEffectiveDate);
        }
        HttpResponse<String> res = postJson("/api/v1/accounts", body, actor.token());
        assertThat(res.statusCode()).as(res.body()).isEqualTo(201);
        return UUID.fromString(validateResponse(res, "AccountDto").get("id").stringValue());
    }

    private void bindAccount(Actor actor, UUID accountId) throws Exception {
        HttpResponse<String> res = postJson("/api/v1/ledgers/" + actor.ledgerId() + "/accounts", bodyMap(
                "command_id", UUID.randomUUID(),
                "sync_epoch", "1",
                "membership_epoch", "1",
                "expected_ledger_version", ledgerVersion(actor.ledgerId()),
                "account_id", accountId
        ), actor.token());
        assertThat(res.statusCode()).as(res.body()).isEqualTo(200);
    }

    private String ledgerVersion(UUID ledgerId) {
        return Long.toString(jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", ledgerId).query(Long.class).single());
    }

    private UUID firstCategory(UUID ledgerId, String kind) {
        return jdbcClient.sql("SELECT id FROM categories WHERE ledger_id = :lid AND kind = :k AND parent_id IS NULL AND deleted_at IS NULL LIMIT 1")
                .param("lid", ledgerId).param("k", kind).query(UUID.class).single();
    }

    private String categoryName(UUID categoryId) {
        return jdbcClient.sql("SELECT name FROM categories WHERE id = :id")
                .param("id", categoryId).query(String.class).single();
    }

    private UUID insertLedgerTx(
            Actor actor,
            UUID accountId,
            UUID categoryId,
            String type,
            long amountCent,
            LocalDate bizDate,
            String note,
            String importSourceId,
            UUID originalTxId,
            boolean deleted
    ) {
        UUID id = UUID.randomUUID();
        long seq = jdbcClient.sql("""
                UPDATE ledger_seq_counters
                SET current_seq = current_seq + 1, updated_at = NOW()
                WHERE ledger_id = :lid
                RETURNING current_seq
                """).param("lid", actor.ledgerId()).query(Long.class).single();
        jdbcClient.sql("""
                INSERT INTO transactions (
                    id, scope, owner_user_id, ledger_id, author_detached, type, amount_cent,
                    account_id, to_account_id, category_id, original_transaction_id,
                    saving_plan_id, note, source, import_source_id, biz_date, biz_time,
                    created_by, created_at, updated_at, deleted_at, last_seq
                ) VALUES (
                    :id, 'ledger', :uid, :lid, FALSE, :type, :amt,
                    :acc, NULL, :cat, :orig,
                    NULL, :note, 'csv', :imp, :bdate, NULL,
                    :uid, NOW(), NOW(), CASE WHEN :deleted THEN NOW() ELSE NULL END, :seq
                )
                """)
                .param("id", id)
                .param("uid", actor.userId())
                .param("lid", actor.ledgerId())
                .param("type", type)
                .param("amt", amountCent)
                .param("acc", accountId)
                .param("cat", categoryId)
                .param("orig", originalTxId)
                .param("note", note)
                .param("imp", importSourceId)
                .param("bdate", java.sql.Date.valueOf(bizDate))
                .param("deleted", deleted)
                .param("seq", seq)
                .update();
        return id;
    }

    private static String row(String... cols) {
        return String.join(",", cols) + "\n";
    }

    private HttpResponse<String> postCsv(String path, Actor actor, String csv, Map<String, String> params) throws Exception {
        if (path.endsWith("/csv/import") && !params.containsKey("preview_id")) {
            var check = postCsv(path.replace("/import", "/precheck"), actor, csv, Map.of());
            assertThat(check.statusCode()).as(check.body()).isEqualTo(200);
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
                .header("Authorization", "Bearer " + actor.token())
                .header("Content-Type", "multipart/form-data; boundary=" + boundary)
                .POST(HttpRequest.BodyPublishers.ofString(sb.toString(), StandardCharsets.UTF_8))
                .build();
        return httpClient.send(req, HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void candidateScopedLookupPreservesDedupSoftDeleteAndRefundSemanticsAcrossConfirm() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("csv-target-ledger@example.com", "Alice");
        UUID accountId = createAccount(alice, "主卡", 50000L, "2026-01-01");
        bindAccount(alice, accountId);
        UUID earlyAccountId = createAccount(alice, "早期卡", 50000L, "2026-04-10");
        bindAccount(alice, earlyAccountId);
        UUID expenseCategoryId = firstCategory(alice.ledgerId(), "expense");
        String categoryName = categoryName(expenseCategoryId);

        // Unrelated transaction history that must not affect results.
        insertLedgerTx(alice, accountId, expenseCategoryId, "expense", 9999L,
                LocalDate.of(2026, 3, 1), "unrelated-1", "unrelated-key-1", null, false);
        insertLedgerTx(alice, accountId, expenseCategoryId, "expense", 8888L,
                LocalDate.of(2026, 3, 2), "unrelated-2", "unrelated-key-2", null, false);

        // Keyed active row and keyed soft-deleted tombstone.
        insertLedgerTx(alice, accountId, expenseCategoryId, "expense", 1000L,
                LocalDate.of(2026, 4, 2), "active", "k-active", null, false);
        insertLedgerTx(alice, accountId, expenseCategoryId, "expense", 2000L,
                LocalDate.of(2026, 4, 2), "deleted", "k-deleted", null, true);

        // Original with 24 active refunds + 1 soft-deleted refund (24 active must count, deleted must not).
        UUID orig24 = insertLedgerTx(alice, accountId, expenseCategoryId, "expense", 10000L,
                LocalDate.of(2026, 4, 1), "orig24", "orig-24", null, false);
        for (int i = 1; i <= 24; i++) {
            insertLedgerTx(alice, accountId, null, "refund", 100L,
                    LocalDate.of(2026, 4, 2), "r24-" + i, "r24-" + i, orig24, false);
        }
        insertLedgerTx(alice, accountId, null, "refund", 100L,
                LocalDate.of(2026, 4, 2), "r24-deleted", "r24-deleted", orig24, true);

        // Original already at the 25-refund cap.
        UUID orig25 = insertLedgerTx(alice, accountId, expenseCategoryId, "expense", 10000L,
                LocalDate.of(2026, 4, 1), "orig25", "orig-25", null, false);
        for (int i = 1; i <= 25; i++) {
            insertLedgerTx(alice, accountId, null, "refund", 100L,
                    LocalDate.of(2026, 4, 2), "r25-" + i, "r25-" + i, orig25, false);
        }

        String precheckCsv = HEADER
                + row("10.00", "2026-04-02", "", "支出", "主卡", "", "", "", categoryName, "", "", "active", "manual", "k-active")
                + row("20.00", "2026-04-02", "", "支出", "主卡", "", "", "", categoryName, "", "", "deleted", "manual", "k-deleted")
                + row("1.00", "2026-04-02", "", "退款", "主卡", "", "", "", "", "orig-24", "", "r24-1", "manual", "r24-1")
                + row("1.00", "2026-04-03", "", "退款", "主卡", "", "", "", "", "orig-24", "", "allowed-25th", "manual", "new-r24")
                + row("1.00", "2026-04-03", "", "退款", "主卡", "", "", "", "", "orig-25", "", "over-cap", "manual", "new-r25");

        HttpResponse<String> preRes = postCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck", alice, precheckCsv, Map.of());
        assertThat(preRes.statusCode()).as(preRes.body()).isEqualTo(200);
        JsonNode pre = parseJson(preRes.body());
        assertThat(pre.get("skip_duplicate_count").asInt()).isEqualTo(3);
        assertThat(pre.get("insert_count").asInt()).isEqualTo(1);
        assertThat(pre.get("errors").size()).isEqualTo(1);
        assertThat(pre.at("/errors/0/error_code").stringValue()).isEqualTo("REFUND_COUNT_LIMIT_REACHED");

        // DB-vs-file signature mismatch on an existing keyed row.
        String mismatchCsv = HEADER
                + row("11.00", "2026-04-02", "", "支出", "主卡", "", "", "", categoryName, "", "", "active", "manual", "k-active");
        JsonNode mismatch = parseJson(postCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck", alice, mismatchCsv, Map.of()).body());
        assertThat(mismatch.get("can_import").asBoolean()).isFalse();
        assertThat(mismatch.at("/errors/0/error_code").stringValue())
                .isEqualTo("CSV_DUPLICATE_KEY_FIELD_MISMATCH");

        // Confirm-time path: opening-date adjustment mutates the account between precheck and
        // final analysis; existing fingerprint reuse must still skip duplicates/soft-deleted rows
        // and validate refunds against the candidate original.
        String confirmCsv = HEADER
                + row("10.00", "2026-04-02", "", "支出", "主卡", "", "", "", categoryName, "", "", "active", "manual", "k-active")
                + row("20.00", "2026-04-02", "", "支出", "主卡", "", "", "", categoryName, "", "", "deleted", "manual", "k-deleted")
                + row("1.00", "2026-04-03", "", "退款", "主卡", "", "", "", "", "orig-24", "", "confirm-refund", "manual", "confirm-ref")
                + row("10.00", "2026-04-05", "", "支出", "早期卡", "", "", "", categoryName, "", "", "early", "manual", "early-new");

        HttpResponse<String> confirmPreRes = postCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck", alice, confirmCsv, Map.of());
        assertThat(confirmPreRes.statusCode()).as(confirmPreRes.body()).isEqualTo(200);
        JsonNode confirmPre = parseJson(confirmPreRes.body());
        assertThat(confirmPre.get("can_import").asBoolean()).isTrue();
        assertThat(confirmPre.get("opening_date_warnings").size()).isEqualTo(1);
        assertThat(confirmPre.at("/opening_date_warnings/0/earliest_import_biz_date").stringValue())
                .isEqualTo("2026-04-05");
        assertThat(confirmPre.get("skip_duplicate_count").asInt()).isEqualTo(2);
        assertThat(confirmPre.get("insert_count").asInt()).isEqualTo(2);

        String adjustments = "[{\"account_id\":\"" + earlyAccountId
                + "\",\"new_opening_effective_date\":\"2026-04-05\",\"new_opening_balance_cent\":50000}]";
        Map<String, String> importParams = new LinkedHashMap<>();
        importParams.put("command_id", UUID.randomUUID().toString());
        importParams.put("instance_id", alice.instanceId());
        importParams.put("sync_epoch", "1");
        importParams.put("membership_epoch", "1");
        importParams.put("expected_ledger_version", ledgerVersion(alice.ledgerId()));
        importParams.put("content_epoch", "1");
        importParams.put("preview_id", confirmPre.get("preview_id").stringValue());
        importParams.put("opening_date_adjustments_json", adjustments);
        HttpResponse<String> importRes = postCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/import", alice, confirmCsv, importParams);
        assertThat(importRes.statusCode()).as(importRes.body()).isEqualTo(200);
        JsonNode imported = parseJson(importRes.body());
        assertThat(imported.get("inserted_count").asInt()).isEqualTo(2);
        assertThat(imported.get("skipped_duplicate_count").asInt()).isEqualTo(2);

        Integer inserted = jdbcClient.sql("SELECT COUNT(*) FROM transactions WHERE import_source_id IN ('early-new', 'confirm-ref')")
                .query(Integer.class).single();
        assertThat(inserted).isEqualTo(2);
        Integer duplicateRows = jdbcClient.sql("SELECT COUNT(*) FROM transactions WHERE import_source_id IN ('k-active', 'k-deleted')")
                .query(Integer.class).single();
        assertThat(duplicateRows).isEqualTo(2);

        // Unkeyed fingerprint dedup on ledger import: precheck repeated unkeyed rows must skip after import.
        String unkeyedCsv = HEADER
                + row("12.34", "2026-04-06", "", "支出", "主卡", "", "", "", categoryName, "", "", "unkeyed fp", "manual", "");
        Map<String, String> unkeyedParams = new LinkedHashMap<>();
        unkeyedParams.put("command_id", UUID.randomUUID().toString());
        unkeyedParams.put("instance_id", alice.instanceId());
        unkeyedParams.put("sync_epoch", "1");
        unkeyedParams.put("membership_epoch", "1");
        unkeyedParams.put("expected_ledger_version", ledgerVersion(alice.ledgerId()));
        unkeyedParams.put("content_epoch", "1");
        unkeyedParams.put("confirm_unkeyed_fingerprint", "true");
        HttpResponse<String> unkeyedImport = postCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/import", alice, unkeyedCsv, unkeyedParams);
        assertThat(unkeyedImport.statusCode()).as(unkeyedImport.body()).isEqualTo(200);
        assertThat(parseJson(unkeyedImport.body()).get("inserted_count").asInt()).isEqualTo(1);

        JsonNode unkeyedRecheck = parseJson(postCsv(
                "/api/v1/ledgers/" + alice.ledgerId() + "/csv/precheck", alice, unkeyedCsv, Map.of()).body());
        assertThat(unkeyedRecheck.get("can_import").asBoolean()).isTrue();
        assertThat(unkeyedRecheck.get("insert_count").asInt()).isZero();
        assertThat(unkeyedRecheck.get("skip_duplicate_count").asInt()).isEqualTo(1);
    }

    @Test
    void personalTransferImportDedupAndSoftDeletedTombstoneUseScopedCandidateLookup() throws Exception {
        mutableClock.freezeAt(Instant.parse("2026-04-10T04:00:00Z"));
        Actor alice = register("csv-target-personal@example.com", "Alice");
        createAccount(alice, "个人A", 50000L, "2026-01-01");
        createAccount(alice, "个人B", 50000L, "2026-01-01");

        String personalCsv = HEADER
                + row("12.34", "2026-04-05", "", "转账", "个人A", "个人B", "", "", "", "", "", "pt note", "manual", "pt-key-1");

        Map<String, String> importParams = new LinkedHashMap<>();
        importParams.put("command_id", UUID.randomUUID().toString());
        importParams.put("instance_id", alice.instanceId());
        importParams.put("sync_epoch", "1");
        HttpResponse<String> importRes = postCsv(
                "/api/v1/personal/transfers/csv/import", alice, personalCsv, importParams);
        assertThat(importRes.statusCode()).as(importRes.body()).isEqualTo(200);
        assertThat(parseJson(importRes.body()).get("inserted_count").asInt()).isEqualTo(1);

        JsonNode recheck = parseJson(postCsv(
                "/api/v1/personal/transfers/csv/precheck", alice, personalCsv, Map.of()).body());
        assertThat(recheck.get("skip_duplicate_count").asInt()).isEqualTo(1);
        assertThat(recheck.get("insert_count").asInt()).isZero();

        // Soft-delete the transfer; the tombstone must still deduplicate in personal scope.
        jdbcClient.sql("UPDATE transactions SET deleted_at = NOW() WHERE import_source_id = 'pt-key-1'").update();
        JsonNode tombstoneRecheck = parseJson(postCsv(
                "/api/v1/personal/transfers/csv/precheck", alice, personalCsv, Map.of()).body());
        assertThat(tombstoneRecheck.get("skip_duplicate_count").asInt()).isEqualTo(1);
        assertThat(tombstoneRecheck.get("insert_count").asInt()).isZero();
    }
}
