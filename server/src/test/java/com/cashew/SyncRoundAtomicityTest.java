package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;

@TestPropertySource(properties = {
        "cashew.auth.open-registration=true"
})
class SyncRoundAtomicityTest extends AbstractIntegrationTest {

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

    private Map<String, Object> openBody(Actor actor, String syncEpoch) {
        return bodyMap(
                "instance_id", actor.instanceId(),
                "sync_epoch", syncEpoch,
                "ledger_ids", List.of(actor.ledgerId())
        );
    }

    private HttpResponse<String> openRound(Actor actor, String syncEpoch) throws Exception {
        return postJson("/api/v1/sync/rounds", openBody(actor, syncEpoch), actor.token());
    }

    private int activeRoundCount(UUID userId) {
        Integer count = jdbcClient.sql("""
                        SELECT COUNT(*) FROM sync_rounds
                        WHERE user_id = :uid AND invalidated_at IS NULL
                        """)
                .param("uid", userId)
                .query(Integer.class)
                .single();
        return count == null ? 0 : count;
    }

    @Test
    void failedOpenWithWrongEpochDoesNotInvalidateExistingRounds() throws Exception {
        Actor alice = register("round-fail-alice@example.com", "Alice");
        for (int i = 0; i < 3; i++) {
            HttpResponse<String> res = openRound(alice, "1");
            assertThat(res.statusCode()).as(res.body()).isEqualTo(201);
        }
        assertThat(activeRoundCount(alice.userId())).isEqualTo(3);

        HttpResponse<String> failed = openRound(alice, "999");
        assertThat(failed.statusCode()).as(failed.body()).isEqualTo(409);
        assertThat(parseJson(failed.body()).get("error_code").stringValue()).isEqualTo("SYNC_EPOCH_MISMATCH");

        // The failed open must roll back its pruning step; all three existing rounds stay valid.
        assertThat(activeRoundCount(alice.userId())).isEqualTo(3);
    }

    @Test
    void failedSecondBatchRollsBackPruningAndSuccessfulRetryKeepsOrder() throws Exception {
        Actor actor = register("round-batch@example.com", "Batch");
        UUID account = UUID.randomUUID();
        var created = postJson("/api/v1/accounts", bodyMap(
                "id", account, "mutation_id", UUID.randomUUID(), "instance_id", actor.instanceId(),
                "sync_epoch", "1", "account_group", "fund", "sub_type", "bank_card", "icon_key", "bank_cmb",
                "name", "Batch", "include_in_net_worth", true, "opening_balance_cent", 0, "sort", 0), actor.token());
        assertThat(created.statusCode()).as(created.body()).isEqualTo(201);
        for (int i = 0; i < 3; i++) assertThat(openRound(actor, "1").statusCode()).isEqualTo(201);
        var before = jdbcClient.sql("SELECT id FROM sync_rounds WHERE invalidated_at IS NULL").query(UUID.class).list();
        jdbcClient.sql("""
                INSERT INTO transactions (id, scope, owner_user_id, ledger_id, type, amount_cent,
                    account_id, category_id, biz_date, created_by, last_seq)
                SELECT gen_random_uuid(), 'ledger', :uid, :lid, 'expense', 100, :aid,
                    (SELECT id FROM categories WHERE ledger_id = :lid AND kind = 'expense' LIMIT 1),
                    CURRENT_DATE, :uid, n FROM generate_series(1001, 2100) n
                """).param("uid", actor.userId()).param("lid", actor.ledgerId()).param("aid", account).update();
        jdbcClient.sql("UPDATE ledger_seq_counters SET current_seq = 2100 WHERE ledger_id = :lid")
                .param("lid", actor.ledgerId()).update();
        jdbcClient.sql("ALTER TABLE sync_round_items ADD CONSTRAINT test_batch CHECK (item_order < 500) NOT VALID").update();
        try {
            assertThat(openRound(actor, "1").statusCode()).isGreaterThanOrEqualTo(400);
            assertThat(jdbcClient.sql("SELECT id FROM sync_rounds WHERE invalidated_at IS NULL").query(UUID.class).list())
                    .containsExactlyInAnyOrderElementsOf(before);
        } finally {
            jdbcClient.sql("ALTER TABLE sync_round_items DROP CONSTRAINT test_batch").update();
        }
        var response = openRound(actor, "1");
        assertThat(response.statusCode()).as(response.body()).isEqualTo(201);
        UUID round = UUID.fromString(parseJson(response.body()).get("sync_round_id").stringValue());
        assertThat(jdbcClient.sql("""
                SELECT seq FROM sync_round_items WHERE sync_round_id = :rid AND entity_type = 'transaction'
                ORDER BY item_order
                """).param("rid", round).query(Long.class).list())
                .containsExactlyElementsOf(java.util.stream.LongStream.rangeClosed(1001, 2100).boxed().toList());
        assertThat(activeRoundCount(actor.userId())).isEqualTo(3);
    }

    @Test
    void concurrentRoundOpensRespectActiveRoundCap() throws Exception {
        Actor alice = register("round-race-alice@example.com", "Alice");
        assertThat(openRound(alice, "1").statusCode()).isEqualTo(201);
        assertThat(openRound(alice, "1").statusCode()).isEqualTo(201);
        assertThat(activeRoundCount(alice.userId())).isEqualTo(2);

        int callers = 5;
        CountDownLatch ready = new CountDownLatch(callers);
        CountDownLatch start = new CountDownLatch(1);
        try (ExecutorService pool = Executors.newFixedThreadPool(callers)) {
            List<Future<HttpResponse<String>>> futures = new java.util.ArrayList<>();
            for (int i = 0; i < callers; i++) {
                futures.add(pool.submit(() -> {
                    ready.countDown();
                    start.await();
                    return openRound(alice, "1");
                }));
            }
            ready.await();
            start.countDown();
            for (Future<HttpResponse<String>> future : futures) {
                HttpResponse<String> res = future.get();
                assertThat(res.statusCode()).as(res.body()).isEqualTo(201);
            }
        }

        assertThat(activeRoundCount(alice.userId())).isEqualTo(3);
    }
}
