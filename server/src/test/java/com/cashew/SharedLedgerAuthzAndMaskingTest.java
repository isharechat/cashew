package com.cashew;

import com.cashew.support.AbstractIntegrationTest;
import com.cashew.support.OpenApiSchemaValidator;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;

class SharedLedgerAuthzAndMaskingTest extends AbstractIntegrationTest {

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

    @Test
    void ownerGeneratesListsRevokesInviteAndMemberJoinsWithIdempotencyAndZeroLeakage() throws Exception {
        AuthSession ownerA = registerUser("owner-a@example.com", "Owner A");
        AuthSession memberB = registerUser("member-b@example.com", "Member B");
        AuthSession outsiderC = registerUser("outsider-c@example.com", "Outsider C");

        // Non-member cannot list members or invites (zero object leakage)
        HttpResponse<String> outsiderMembers = get("/api/v1/ledgers/" + ownerA.ledgerId() + "/members", outsiderC.accessToken());
        assertThat(outsiderMembers.statusCode()).isEqualTo(403);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(outsiderMembers.body()), "ErrorResponse");
        assertThat(outsiderMembers.body()).doesNotContain(ownerA.ledgerId().toString()).doesNotContain("Owner A");

        HttpResponse<String> outsiderInvites = get("/api/v1/ledgers/" + ownerA.ledgerId() + "/invites", outsiderC.accessToken());
        assertThat(outsiderInvites.statusCode()).isEqualTo(403);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(outsiderInvites.body()), "ErrorResponse");

        // Owner A creates a ledger invite with expiry
        UUID createCmdId = UUID.randomUUID();
        String expiresAt = OffsetDateTime.ofInstant(mutableClock.instant().plus(Duration.ofHours(24)), ZoneOffset.ofHours(8)).toString();
        Map<String, Object> createPayload = new LinkedHashMap<>();
        createPayload.put("command_id", createCmdId.toString());
        createPayload.put("sync_epoch", "1");
        createPayload.put("membership_epoch", "1");
        createPayload.put("expected_ledger_version", "1");
        createPayload.put("expires_at", expiresAt);

        HttpResponse<String> createResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites",
                createPayload,
                ownerA.accessToken()
        );
        assertThat(createResp.statusCode()).isEqualTo(201);
        JsonNode createNode = objectMapper.readTree(createResp.body());
        OpenApiSchemaValidator.assertMatchesSchema(createNode, "LedgerInviteCommandResponse");
        assertThat(createNode.get("idempotent_replay").asBoolean()).isFalse();
        assertThat(createNode.get("ledger_version").asText()).isEqualTo("2");
        String inviteCode = createNode.get("invite").get("code").asText();
        String inviteId = createNode.get("invite").get("id").asText();
        assertThat(inviteCode).isNotBlank();

        // Idempotent replay with same command_id & same payload -> replays exact summary, no version bump
        HttpResponse<String> replayCreateResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites",
                createPayload,
                ownerA.accessToken()
        );
        assertThat(replayCreateResp.statusCode()).isEqualTo(201);
        JsonNode replayCreateNode = objectMapper.readTree(replayCreateResp.body());
        OpenApiSchemaValidator.assertMatchesSchema(replayCreateNode, "LedgerInviteCommandResponse");
        assertThat(replayCreateNode.get("idempotent_replay").asBoolean()).isTrue();
        assertThat(replayCreateNode.get("invite").get("id").asText()).isEqualTo(inviteId);
        assertThat(replayCreateNode.get("ledger_version").asText()).isEqualTo("2");

        // Same command_id with modified payload -> 409 IDEMPOTENCY_PAYLOAD_MISMATCH
        Map<String, Object> mutatedPayload = new LinkedHashMap<>(createPayload);
        mutatedPayload.put("expires_at", null);
        HttpResponse<String> mismatchCreateResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites",
                mutatedPayload,
                ownerA.accessToken()
        );
        assertThat(mismatchCreateResp.statusCode()).isEqualTo(409);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(mismatchCreateResp.body()), "ErrorResponse");
        assertThat(objectMapper.readTree(mismatchCreateResp.body()).get("error_code").asText())
                .isEqualTo("IDEMPOTENCY_PAYLOAD_MISMATCH");

        // Registration invite code CANNOT be used to join a ledger (complete isolation)
        String regOnlyCode = jdbcClient.sql("SELECT code FROM registration_invite_codes LIMIT 1")
                .query(String.class).single();
        HttpResponse<String> wrongTableJoin = postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "invite_code", regOnlyCode
        ), memberB.accessToken());
        assertThat(wrongTableJoin.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(wrongTableJoin.body()).get("error_code").asText())
                .isEqualTo("LEDGER_INVITE_INVALID");

        // Member B joins Owner A's ledger via valid ledger invite code
        UUID joinCmdId = UUID.randomUUID();
        Map<String, Object> joinPayload = Map.of(
                "sync_epoch", "1",
                "command_id", joinCmdId.toString(),
                "invite_code", inviteCode
        );
        HttpResponse<String> joinResp = postJson("/api/v1/ledgers/join", joinPayload, memberB.accessToken());
        assertThat(joinResp.statusCode()).isEqualTo(200);
        JsonNode joinNode = objectMapper.readTree(joinResp.body());
        OpenApiSchemaValidator.assertMatchesSchema(joinNode, "LedgerCommandResponse");
        assertThat(joinNode.get("idempotent_replay").asBoolean()).isFalse();
        assertThat(joinNode.get("ledger").get("id").asText()).isEqualTo(ownerA.ledgerId().toString());
        assertThat(joinNode.get("ledger").get("ledger_version").asText()).isEqualTo("3");
        assertThat(joinNode.get("membership").get("role").asText()).isEqualTo("member");
        assertThat(joinNode.get("membership").get("membership_epoch").asText()).isEqualTo("1");

        // Retry join with same command_id & same payload -> idempotent replay
        HttpResponse<String> replayJoinResp = postJson("/api/v1/ledgers/join", joinPayload, memberB.accessToken());
        assertThat(replayJoinResp.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(replayJoinResp.body()), "LedgerCommandResponse");
        assertThat(objectMapper.readTree(replayJoinResp.body()).get("idempotent_replay").asBoolean()).isTrue();
        assertThat(objectMapper.readTree(replayJoinResp.body()).get("ledger").get("ledger_version").asText()).isEqualTo("3");

        // Retry join with same command_id & modified payload -> 409 IDEMPOTENCY_PAYLOAD_MISMATCH
        HttpResponse<String> mismatchJoinResp = postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", joinCmdId.toString(),
                "invite_code", "OTHER-CODE"
        ), memberB.accessToken());
        assertThat(mismatchJoinResp.statusCode()).isEqualTo(409);
        assertThat(objectMapper.readTree(mismatchJoinResp.body()).get("error_code").asText())
                .isEqualTo("IDEMPOTENCY_PAYLOAD_MISMATCH");

        // Member B can list members, but CANNOT list/create/revoke invites
        HttpResponse<String> membersResp = get("/api/v1/ledgers/" + ownerA.ledgerId() + "/members", memberB.accessToken());
        assertThat(membersResp.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(membersResp.body()), "LedgerMemberListResponse");
        assertThat(objectMapper.readTree(membersResp.body()).get("members").size()).isEqualTo(2);

        HttpResponse<String> memberListInvites = get("/api/v1/ledgers/" + ownerA.ledgerId() + "/invites", memberB.accessToken());
        assertThat(memberListInvites.statusCode()).isEqualTo(403);
        assertThat(memberListInvites.body()).doesNotContain(inviteCode);

        // Owner A revokes the invite -> Outsider C can no longer join with revoked code
        HttpResponse<String> revokeResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites/" + inviteId + "/revoke",
                Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", "3"
                ),
                ownerA.accessToken()
        );
        assertThat(revokeResp.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(revokeResp.body()), "LedgerInviteCommandResponse");
        assertThat(objectMapper.readTree(revokeResp.body()).get("invite").get("revoked_at").isNull()).isFalse();

        HttpResponse<String> joinRevoked = postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "invite_code", inviteCode
        ), outsiderC.accessToken());
        assertThat(joinRevoked.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(joinRevoked.body()).get("error_code").asText())
                .isEqualTo("LEDGER_INVITE_INVALID");

        // Owner A creates a short-lived invite, clock advances past expiry -> Outsider C cannot join
        String shortExpiry = OffsetDateTime.ofInstant(mutableClock.instant().plus(Duration.ofMinutes(5)), ZoneOffset.ofHours(8)).toString();
        HttpResponse<String> shortInviteResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites",
                Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", "4",
                        "expires_at", shortExpiry
                ),
                ownerA.accessToken()
        );
        assertThat(shortInviteResp.statusCode()).isEqualTo(201);
        String expiredCode = objectMapper.readTree(shortInviteResp.body()).get("invite").get("code").asText();

        mutableClock.advanceBy(Duration.ofMinutes(6));
        HttpResponse<String> joinExpired = postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "invite_code", expiredCode
        ), outsiderC.accessToken());
        assertThat(joinExpired.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(joinExpired.body()).get("error_code").asText())
                .isEqualTo("LEDGER_INVITE_INVALID");
    }

    @Test
    void sharedLedgerMaskingCreatorOnlyEditDeleteCrossMemberRefundAndPersonalTransferIsolation() throws Exception {
        AuthSession ownerA = registerUser("owner-mask@example.com", "Owner A");
        AuthSession memberB = registerUser("member-mask@example.com", "Member B");

        // Owner A creates two private accounts with sensitive notes
        String secretAccountNote = "SECRET-BANK-PIN-9988";
        UUID accA1 = createAccount(ownerA, "招行私密主卡", secretAccountNote);
        UUID accA2 = createAccount(ownerA, "工行私密副卡", "SECRET-CARD-2");

        // Fetch an expense category in Owner A's ledger
        UUID expenseCatId = findCategoryId(ownerA.accessToken(), ownerA.ledgerId(), "expense");

        // Owner A records ¥100.00 expense E1 in shared ledger
        UUID expenseE1 = UUID.randomUUID();
        HttpResponse<String> createE1 = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", expenseE1.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "expense"),
                Map.entry("amount_cent", 10000),
                Map.entry("account_id", accA1.toString()),
                Map.entry("category_id", expenseCatId.toString()),
                Map.entry("note", "聚餐"),
                Map.entry("biz_date", "2026-04-10"),
                Map.entry("biz_time", "19:30")
        ), ownerA.accessToken());
        assertThat(createE1.statusCode()).isEqualTo(201);
        String e1Seq = objectMapper.readTree(createE1.body()).get("transaction").get("last_seq").asText();

        // Owner A records personal transfer T1 (¥50.00) attached to shared ledger_id
        UUID transferT1 = UUID.randomUUID();
        HttpResponse<String> createT1 = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", transferT1.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "user"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "transfer"),
                Map.entry("amount_cent", 5000),
                Map.entry("account_id", accA1.toString()),
                Map.entry("to_account_id", accA2.toString()),
                Map.entry("note", "个人私密转账"),
                Map.entry("biz_date", "2026-04-10"),
                Map.entry("biz_time", "20:00")
        ), ownerA.accessToken());
        assertThat(createT1.statusCode()).isEqualTo(201);

        // Owner A invites Member B
        long currentLedgerVer = jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", ownerA.ledgerId()).query(Long.class).single();
        HttpResponse<String> inviteResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites",
                Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", Long.toString(currentLedgerVer)
                ),
                ownerA.accessToken()
        );
        assertThat(inviteResp.statusCode()).isEqualTo(201);
        String inviteCode = objectMapper.readTree(inviteResp.body()).get("invite").get("code").asText();

        HttpResponse<String> joinResp = postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "invite_code", inviteCode
        ), memberB.accessToken());
        assertThat(joinResp.statusCode()).isEqualTo(200);

        // Member B pulls ledger via direct GET and sync round -> masked projection + whitelist + zero transfer leak
        HttpResponse<String> bListResp = get("/api/v1/ledgers/" + ownerA.ledgerId() + "/transactions", memberB.accessToken());
        assertThat(bListResp.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(bListResp.body()), "TransactionListResponse");
        assertThat(bListResp.body())
                .doesNotContain(accA1.toString())
                .doesNotContain(accA2.toString())
                .doesNotContain(secretAccountNote)
                .doesNotContain("招行私密主卡")
                .doesNotContain(transferT1.toString())
                .doesNotContain("个人私密转账");

        JsonNode bTxns = objectMapper.readTree(bListResp.body()).get("transactions");
        assertThat(bTxns.size()).isEqualTo(1);
        JsonNode maskedE1 = bTxns.get(0);
        assertThat(maskedE1.get("id").asText()).isEqualTo(expenseE1.toString());
        assertThat(maskedE1.get("account_masked").asBoolean()).isTrue();
        assertThat(maskedE1.get("author_detached").asBoolean()).isFalse();
        assertThat(maskedE1.get("account_id").isNull()).isTrue();
        assertThat(maskedE1.get("saving_plan_id").isNull()).isTrue();
        assertThat(maskedE1.has("account_note")).isFalse();

        // Sync pull for Member B also masks E1 and excludes personal transfer T1
        HttpResponse<String> roundResp = postJson("/api/v1/sync/rounds", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "ledger_ids", java.util.List.of(ownerA.ledgerId().toString())
        ), memberB.accessToken());
        assertThat(roundResp.statusCode()).isEqualTo(201);
        String roundId = objectMapper.readTree(roundResp.body()).get("sync_round_id").asText();

        HttpResponse<String> pullLedgerResp = postJson("/api/v1/sync/pull/ledger", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", roundId,
                "ledger_id", ownerA.ledgerId().toString(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "since_seq", "0"
        ), memberB.accessToken());
        assertThat(pullLedgerResp.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(pullLedgerResp.body()), "SyncPullLedgerResponse");
        assertThat(pullLedgerResp.body())
                .doesNotContain(accA1.toString())
                .doesNotContain(secretAccountNote)
                .doesNotContain(transferT1.toString());

        // Member B creates own private account B1
        UUID accB1 = createAccount(memberB, "成员B支付宝", "B-PRIVATE-NOTE");

        // Member B CANNOT edit or delete Owner A's expense E1
        HttpResponse<String> bEditA = patchJson("/api/v1/transactions/" + expenseE1, Map.ofEntries(
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", memberB.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("base_seq", e1Seq),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("amount_cent", 8000),
                Map.entry("account_id", accB1.toString()),
                Map.entry("category_id", expenseCatId.toString()),
                Map.entry("biz_date", "2026-04-10")
        ), memberB.accessToken());
        assertThat(bEditA.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(bEditA.body()).get("error_code").asText()).isEqualTo("TRANSACTION_CREATOR_ONLY");
        assertThat(bEditA.body()).doesNotContain(accA1.toString()).doesNotContain("聚餐");

        HttpResponse<String> bDeleteA = deleteJson("/api/v1/transactions/" + expenseE1, Map.of(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "base_seq", e1Seq,
                "membership_epoch", "1",
                "content_epoch", "1"
        ), memberB.accessToken());
        assertThat(bDeleteA.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(bDeleteA.body()).get("error_code").asText()).isEqualTo("TRANSACTION_CREATOR_ONLY");

        // Member B CAN record a ¥30.00 refund against Owner A's ¥100.00 expense into B1
        UUID refundR1 = UUID.randomUUID();
        HttpResponse<String> bRefundA = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", refundR1.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", memberB.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "refund"),
                Map.entry("amount_cent", 3000),
                Map.entry("account_id", accB1.toString()),
                Map.entry("original_transaction_id", expenseE1.toString()),
                Map.entry("note", "AA分摊退款"),
                Map.entry("biz_date", "2026-04-11")
        ), memberB.accessToken());
        assertThat(bRefundA.statusCode()).isEqualTo(201);
        String r1Seq = objectMapper.readTree(bRefundA.body()).get("transaction").get("last_seq").asText();

        // Owner A CANNOT edit or delete Member B's refund R1 (even Owner is blocked!)
        HttpResponse<String> aDeleteB = deleteJson("/api/v1/transactions/" + refundR1, Map.of(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", ownerA.instanceId(),
                "sync_epoch", "1",
                "base_seq", r1Seq,
                "membership_epoch", "1",
                "content_epoch", "1"
        ), ownerA.accessToken());
        assertThat(aDeleteB.statusCode()).isEqualTo(403);
        assertThat(objectMapper.readTree(aDeleteB.body()).get("error_code").asText()).isEqualTo("TRANSACTION_CREATOR_ONLY");
        assertThat(aDeleteB.body()).doesNotContain(accB1.toString()).doesNotContain("B-PRIVATE-NOTE");

        // Owner A CANNOT delete E1 while B's ¥30.00 refund is active
        HttpResponse<String> aDeleteE1 = deleteJson("/api/v1/transactions/" + expenseE1, Map.of(
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", ownerA.instanceId(),
                "sync_epoch", "1",
                "base_seq", e1Seq,
                "membership_epoch", "1",
                "content_epoch", "1"
        ), ownerA.accessToken());
        assertThat(aDeleteE1.statusCode()).isEqualTo(409);
        assertThat(objectMapper.readTree(aDeleteE1.body()).get("error_code").asText())
                .isEqualTo("REFUND_ORIGINAL_HAS_ACTIVE_REFUNDS");

        // Qianji mode: Owner A IS allowed to lower E1 below ¥30.00 (2999 cents); surplus becomes refund income.
        HttpResponse<String> aLowerAllowed = patchJson("/api/v1/transactions/" + expenseE1, Map.ofEntries(
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("base_seq", e1Seq),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("amount_cent", 2999),
                Map.entry("account_id", accA1.toString()),
                Map.entry("category_id", expenseCatId.toString()),
                Map.entry("biz_date", "2026-04-10")
        ), ownerA.accessToken());
        assertThat(aLowerAllowed.statusCode()).isEqualTo(200);
    }

    @Test
    void midPaginationRevocationImmediatelyRejectsNextPageWithZeroLeakage() throws Exception {
        AuthSession ownerA = registerUser("owner-page@example.com", "Owner A");
        AuthSession memberB = registerUser("member-page@example.com", "Member B");

        UUID accA1 = createAccount(ownerA, "主卡", "NOTE-A");
        UUID expenseCatId = findCategoryId(ownerA.accessToken(), ownerA.ledgerId(), "expense");

        // Create 3 transactions so pagination with page_size=1 has multiple pages
        for (int i = 1; i <= 3; i++) {
            HttpResponse<String> txResp = postJson("/api/v1/transactions", Map.ofEntries(
                    Map.entry("id", UUID.randomUUID().toString()),
                    Map.entry("mutation_id", UUID.randomUUID().toString()),
                    Map.entry("instance_id", ownerA.instanceId()),
                    Map.entry("sync_epoch", "1"),
                    Map.entry("scope", "ledger"),
                    Map.entry("ledger_id", ownerA.ledgerId().toString()),
                    Map.entry("membership_epoch", "1"),
                    Map.entry("content_epoch", "1"),
                    Map.entry("type", "expense"),
                    Map.entry("amount_cent", 1000 * i),
                    Map.entry("account_id", accA1.toString()),
                    Map.entry("category_id", expenseCatId.toString()),
                    Map.entry("note", "Bill #" + i),
                    Map.entry("biz_date", "2026-04-1" + i)
            ), ownerA.accessToken());
            assertThat(txResp.statusCode()).isEqualTo(201);
        }

        // Invite and join Member B
        long ledgerVer = jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", ownerA.ledgerId()).query(Long.class).single();
        HttpResponse<String> inviteResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites",
                Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", Long.toString(ledgerVer)
                ),
                ownerA.accessToken()
        );
        String inviteCode = objectMapper.readTree(inviteResp.body()).get("invite").get("code").asText();
        HttpResponse<String> joinResp = postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "invite_code", inviteCode
        ), memberB.accessToken());
        assertThat(joinResp.statusCode()).isEqualTo(200);

        // Open sync round and pull page 1 (page_size = 1)
        HttpResponse<String> roundResp = postJson("/api/v1/sync/rounds", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "ledger_ids", java.util.List.of(ownerA.ledgerId().toString())
        ), memberB.accessToken());
        assertThat(roundResp.statusCode()).isEqualTo(201);
        String roundId = objectMapper.readTree(roundResp.body()).get("sync_round_id").asText();

        HttpResponse<String> page1 = postJson("/api/v1/sync/pull/ledger", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", roundId,
                "ledger_id", ownerA.ledgerId().toString(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "since_seq", "0",
                "page_size", 1
        ), memberB.accessToken());
        assertThat(page1.statusCode()).isEqualTo(200);
        JsonNode page1Node = objectMapper.readTree(page1.body());
        assertThat(page1Node.get("has_more").asBoolean()).isTrue();
        String snapshotId = page1Node.get("snapshot_id").asText();
        String nextToken = page1Node.get("next_page_token").asText();

        // Revoke Member B between page 1 and page 2
        jdbcClient.sql("""
                UPDATE ledger_members SET status = 'removed', updated_at = NOW()
                WHERE ledger_id = :lid AND user_id = :uid AND status = 'active'
                """)
                .param("lid", ownerA.ledgerId())
                .param("uid", memberB.userId())
                .update();

        // Page 2 MUST be rejected immediately with 403 AUTH_FORBIDDEN and zero object leakage
        HttpResponse<String> page2 = postJson("/api/v1/sync/pull/ledger", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "sync_round_id", roundId,
                "snapshot_id", snapshotId,
                "ledger_id", ownerA.ledgerId().toString(),
                "membership_epoch", "1",
                "content_epoch", "1",
                "since_seq", "0",
                "page_size", 1,
                "page_token", nextToken
        ), memberB.accessToken());
        assertThat(page2.statusCode()).isEqualTo(403);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(page2.body()), "ErrorResponse");
        assertThat(objectMapper.readTree(page2.body()).get("error_code").asText()).isEqualTo("AUTH_FORBIDDEN");
        assertThat(page2.body()).doesNotContain("Bill #").doesNotContain("items");
    }

    @Test
    void sharedLedgerSyncPushRejectsNonCreatorWithZeroLeakageAndMasksSavingPlanId() throws Exception {
        AuthSession ownerA = registerUser("owner-sp@example.com", "Owner A");
        AuthSession memberB = registerUser("member-sp@example.com", "Member B");

        UUID accA1 = createAccount(ownerA, "存钱主卡", "SECRET-SAVING-NOTE");
        UUID incomeCatId = findCategoryId(ownerA.accessToken(), ownerA.ledgerId(), "income");
        UUID secretSavingPlanId = UUID.randomUUID();
        assertThat(postJson("/api/v1/saving-plans", Map.of(
                "id", secretSavingPlanId.toString(),
                "mutation_id", UUID.randomUUID().toString(),
                "instance_id", ownerA.instanceId(),
                "sync_epoch", "1",
                "name", "私密存钱计划",
                "icon", "piggy",
                "target_amount_cent", 200000,
                "account_id", accA1.toString(),
                "start_date", "2026-01-01",
                "end_date", "2026-12-31"
        ), ownerA.accessToken()).statusCode()).isEqualTo(201);
        UUID incomeTxId = UUID.randomUUID();

        HttpResponse<String> createInc = postJson("/api/v1/transactions", Map.ofEntries(
                Map.entry("id", incomeTxId.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", ownerA.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("scope", "ledger"),
                Map.entry("ledger_id", ownerA.ledgerId().toString()),
                Map.entry("membership_epoch", "1"),
                Map.entry("content_epoch", "1"),
                Map.entry("type", "income"),
                Map.entry("amount_cent", 50000),
                Map.entry("account_id", accA1.toString()),
                Map.entry("category_id", incomeCatId.toString()),
                Map.entry("saving_plan_id", secretSavingPlanId.toString()),
                Map.entry("note", "奖金存入"),
                Map.entry("biz_date", "2026-04-12")
        ), ownerA.accessToken());
        assertThat(createInc.statusCode()).isEqualTo(201);
        String incSeq = objectMapper.readTree(createInc.body()).get("transaction").get("last_seq").asText();
        assertThat(objectMapper.readTree(createInc.body()).get("transaction").get("saving_plan_id").asText())
                .isEqualTo(secretSavingPlanId.toString());

        // Invite & join Member B
        long ledgerVer = jdbcClient.sql("SELECT ledger_version FROM ledgers WHERE id = :id")
                .param("id", ownerA.ledgerId()).query(Long.class).single();
        HttpResponse<String> inviteResp = postJson(
                "/api/v1/ledgers/" + ownerA.ledgerId() + "/invites",
                Map.of(
                        "command_id", UUID.randomUUID().toString(),
                        "sync_epoch", "1",
                        "membership_epoch", "1",
                        "expected_ledger_version", Long.toString(ledgerVer)
                ),
                ownerA.accessToken()
        );
        String inviteCode = objectMapper.readTree(inviteResp.body()).get("invite").get("code").asText();
        assertThat(postJson("/api/v1/ledgers/join", Map.of(
                "sync_epoch", "1",
                "command_id", UUID.randomUUID().toString(),
                "invite_code", inviteCode
        ), memberB.accessToken()).statusCode()).isEqualTo(200);

        // Member B sees saving_plan_id stripped and account_masked = true
        HttpResponse<String> bGet = get("/api/v1/ledgers/" + ownerA.ledgerId() + "/transactions", memberB.accessToken());
        assertThat(bGet.statusCode()).isEqualTo(200);
        assertThat(bGet.body())
                .doesNotContain(secretSavingPlanId.toString())
                .doesNotContain(accA1.toString())
                .doesNotContain("SECRET-SAVING-NOTE");
        JsonNode bInc = objectMapper.readTree(bGet.body()).get("transactions").get(0);
        assertThat(bInc.get("account_masked").asBoolean()).isTrue();
        assertThat(bInc.get("author_detached").asBoolean()).isFalse();
        assertThat(bInc.get("account_id").isNull()).isTrue();
        assertThat(bInc.get("saving_plan_id").isNull()).isTrue();

        // Member B tries to delete Owner A's transaction via /api/v1/sync/push -> rejected with zero object leakage
        HttpResponse<String> bPushDelete = postJson("/api/v1/sync/push", Map.of(
                "instance_id", memberB.instanceId(),
                "sync_epoch", "1",
                "mutations", java.util.List.of(Map.of(
                        "mutation_id", UUID.randomUUID().toString(),
                        "scope", "ledger",
                        "ledger_id", ownerA.ledgerId().toString(),
                        "membership_epoch", "1",
                        "content_epoch", "1",
                        "entity_type", "transaction",
                        "operation", "delete",
                        "entity_id", incomeTxId.toString(),
                        "base_seq", incSeq,
                        "payload", Map.of()
                ))
        ), memberB.accessToken());
        assertThat(bPushDelete.statusCode()).isEqualTo(200);
        OpenApiSchemaValidator.assertMatchesSchema(objectMapper.readTree(bPushDelete.body()), "SyncPushResponse");
        JsonNode receipt = objectMapper.readTree(bPushDelete.body()).get("results").get(0);
        assertThat(receipt.get("status").asText()).isEqualTo("rejected");
        assertThat(receipt.get("error_code").asText()).isEqualTo("TRANSACTION_CREATOR_ONLY");
        assertThat(receipt.get("server_record").isNull()).isTrue();
        assertThat(bPushDelete.body()).doesNotContain(secretSavingPlanId.toString()).doesNotContain(accA1.toString());
    }

    @Test
    void creatingLedgersSeedsTwoLevelsOncePerCommand() throws Exception {
        var user = registerUser("templates@example.com", "Owner");
        String path = "/api/v1/ledgers";
        for (String type : java.util.List.of("travel", "daily", "side_hustle", "family", "custom")) {
            var payload = bodyMap("instance_id", user.instanceId(), "sync_epoch", "1", "command_id", UUID.randomUUID(),
                    "name", "新账本", "ledger_type", type, "cover_key", "cover_ocean_wave");
            var response = postJson(path, payload, user.accessToken());
            assertThat(response.statusCode()).as(response.body()).isEqualTo(201);
            var body = validateResponse(response, "LedgerCommandResponse");
            assertThat(body.at("/ledger/ledger_type").asText()).isEqualTo(type);
            assertThat(body.at("/ledger/is_initial").asBoolean()).isFalse();
            assertThat(body.at("/ledger/ledger_version").asText()).isEqualTo("1");
            assertThat(body.at("/membership/role").asText()).isEqualTo("owner");
            String ledger = body.at("/ledger/id").asText();
            var categories = validateResponse(get(path + "/" + ledger + "/categories", user.accessToken()),
                    "CategoryListResponse").get("categories");
            assertThat(categories.toString()).contains("expense", "income");
            assertThat(categories.values()).anyMatch(c -> !c.get("parent_id").isNull());
            if (type.equals("travel")) assertThat(categories.toString()).contains("住宿");
            var replay = validateResponse(postJson(path, payload, user.accessToken()), "LedgerCommandResponse");
            assertThat(replay.at("/ledger/id").asText()).isEqualTo(ledger);
            assertThat(replay.get("idempotent_replay").asBoolean()).isTrue();
            payload.put("name", "其他");
            assertThat(postJson(path, payload, user.accessToken()).body()).contains("IDEMPOTENCY_PAYLOAD_MISMATCH");
        }
        assertThat(validateResponse(get(path, user.accessToken()), "LedgerListResponse").get("ledgers").size()).isEqualTo(6);
    }

    @Test
    void editingPreservesCategoriesAndHidingIsPrivateAndReplaySafe() throws Exception {
        var a = registerUser("edit@example.com", "Owner");
        var b = registerUser("hidden@example.com", "Member");
        join(b, invite(a, 1), 1);
        String path = "/api/v1/ledgers/" + a.ledgerId();
        var before = get(path + "/categories", a.accessToken()).body();
        var edit = command(3, 1);
        edit.putAll(Map.of("name", " 杭州 ", "ledger_type", "travel", "cover_key", "cover_sunset_glass"));
        assertThat(patchJson(path, edit, b.accessToken()).statusCode()).isEqualTo(403);
        var result = validateResponse(patchJson(path, edit, a.accessToken()), "LedgerCommandResponse");
        assertThat(result.at("/ledger/name").asText()).isEqualTo("杭州");
        assertThat(result.at("/ledger/ledger_type").asText()).isEqualTo("travel");
        assertThat(result.at("/ledger/cover_key").asText()).isEqualTo("cover_sunset_glass");
        assertThat(result.at("/ledger/ledger_version").asText()).isEqualTo("4");
        assertThat(get(path + "/categories", a.accessToken()).body()).isEqualTo(before);
        var hide = command(3, 1);
        hide.put("hidden", true);
        assertThat(postJson(path + "/hide", hide, b.accessToken()).body()).contains("LEDGER_VERSION_MISMATCH");
        hide.put("expected_ledger_version", "4");
        var hidden = validateResponse(postJson(path + "/hide", hide, b.accessToken()), "LedgerCommandResponse");
        assertThat(hidden.at("/membership/hidden_at").isTextual()).isTrue();
        assertThat(hidden.at("/ledger/ledger_version").asText()).isEqualTo("5");
        assertThat(parseJson(get("/api/v1/ledgers", a.accessToken()).body()).at("/ledgers/0/membership/hidden_at").isNull()).isTrue();
        for (var member : parseJson(get(path + "/members", a.accessToken()).body()).get("members")) {
            assertThat(member.get("hidden_at").isNull()).isTrue();
        }
        var show = command(5, 1);
        show.put("hidden", false);
        assertThat(validateResponse(postJson(path + "/hide", show, b.accessToken()), "LedgerCommandResponse")
                .at("/membership/hidden_at").isNull()).isTrue();
        assertThat(parseJson(postJson(path + "/hide", hide, b.accessToken()).body()).get("idempotent_replay").asBoolean()).isTrue();
        assertThat(postJson(path + "/leave", command(6, 1), b.accessToken()).statusCode()).isEqualTo(200);
        assertThat(postJson(path + "/hide", hide, b.accessToken()).statusCode()).isEqualTo(403);
    }

    private Map<String, Object> categoryMutation(AuthSession user, JsonNode current) {
        var payload = bodyMap("instance_id", user.instanceId(), "sync_epoch", "1", "mutation_id", UUID.randomUUID(),
                "membership_epoch", "1", "content_epoch", "1");
        if (current != null) payload.put("base_seq", current.get("last_seq").asText());
        return payload;
    }

    private Map<String, Object> newCategory(AuthSession user, String name, JsonNode parent) {
        var payload = categoryMutation(user, null);
        payload.putAll(Map.of("id", UUID.randomUUID(), "kind", "expense", "name", name, "icon", "shopping"));
        if (parent != null) payload.put("parent_id", parent.get("id").asText());
        return payload;
    }

    @Test
    void categoryTreeIsOwnerOnlyAndProtectsDepthUniquenessAndHistory() throws Exception {
        var a = registerUser("category@example.com", "Owner");
        var b = registerUser("reader@example.com", "Member");
        join(b, invite(a, 1), 1);
        String path = "/api/v1/ledgers/" + a.ledgerId() + "/categories";
        String token = a.accessToken();
        UUID otherRoot = findCategoryId(token, a.ledgerId(), "expense");
        var data = newCategory(a, " 露营 ", null);
        assertThat(postJson(path, data, b.accessToken()).statusCode()).isEqualTo(403);
        var response = postJson(path, data, token);
        assertThat(response.statusCode()).as(response.body()).isEqualTo(201);
        var root = validateResponse(response, "CategoryDto");
        assertThat(root.get("name").asText()).isEqualTo("露营");
        assertThat(parseJson(postJson(path, data, token).body())).isEqualTo(root);
        assertThat(postJson(path, newCategory(a, "露营", null), token).body()).contains("CATEGORY_NAME_CONFLICT");
        var child = validateResponse(postJson(path, newCategory(a, "装备", root), token), "CategoryDto");
        assertThat(postJson(path, newCategory(a, "帐篷", child), token).body()).contains("CATEGORY_DEPTH_EXCEEDED");
        var wrong = newCategory(a, "房租", root);
        wrong.put("kind", "income");
        assertThat(postJson(path, wrong, token).statusCode()).isEqualTo(400);
        assertThat(postJson("/api/v1/ledgers/" + b.ledgerId() + "/categories", newCategory(b, "野餐", root), b.accessToken())
                .body()).contains("CROSS_LEDGER_REFERENCE_FORBIDDEN");
        String rootPath = path + "/" + root.get("id").asText();
        String childPath = path + "/" + child.get("id").asText();
        assertThat(deleteJson(rootPath, categoryMutation(a, root), token).body()).contains("CATEGORY_HAS_ACTIVE_CHILDREN");
        var move = categoryMutation(a, root);
        move.putAll(Map.of("name", "露营", "icon", "transport", "sort", 3, "parent_id", root.get("id").asText()));
        assertThat(patchJson(rootPath, move, token).body()).contains("CATEGORY_CYCLE_FORBIDDEN");
        move.put("parent_id", otherRoot);
        assertThat(patchJson(rootPath, move, token).body()).contains("CATEGORY_HAS_ACTIVE_CHILDREN");
        var edit = categoryMutation(a, child);
        edit.putAll(Map.of("name", "租赁", "icon", "housing", "sort", 7));
        var updated = validateResponse(patchJson(childPath, edit, token), "CategoryDto");
        assertThat(updated.get("parent_id").asText()).isEqualTo(root.get("id").asText());
        assertThat(updated.get("sort").asInt()).isEqualTo(7);
        assertThat(updated.get("icon").asText()).isEqualTo("housing");
        assertThat(deleteJson(childPath, categoryMutation(a, child), token).body()).contains("BASE_SEQ_CONFLICT");
        assertThat(validateResponse(deleteJson(childPath, categoryMutation(a, updated), token), "CategoryDto")
                .get("deleted_at").isTextual()).isTrue();
        assertThat(deleteJson(childPath, categoryMutation(a, updated), token).body()).contains("TOMBSTONE_CONFLICT");
        assertThat(deleteJson(rootPath, categoryMutation(a, root), token).statusCode()).isEqualTo(200);
    }

    @Test
    void categoryArchivePausesEveryOwnersTasksWithoutExposingTheirIdsOrReapplying() throws Exception {
        var a = registerUser("archivecat@example.com", "Owner");
        var b = registerUser("taskcat@example.com", "Member");
        join(b, invite(a, 1), 1);
        String base = "/api/v1/ledgers/" + a.ledgerId() + "/categories";
        String token = a.accessToken();
        var root = validateResponse(postJson(base, newCategory(a, "田径", null), token), "CategoryDto");
        var child = validateResponse(postJson(base, newCategory(a, "跑步", root), token), "CategoryDto");
        String childPath = base + "/" + child.get("id").asText();
        UUID ownTask = UUID.randomUUID();
        UUID otherTask = UUID.randomUUID();
        for (var user : java.util.List.of(a, b)) {
            var account = createAccount(user, "运动", "private");
            jdbcClient.sql("""
                    WITH seq AS (UPDATE user_seq_counters SET current_seq=current_seq+1 WHERE user_id=:user RETURNING current_seq)
                    INSERT INTO recurring_tasks(id,user_id,name,ledger_id,txn_template,rule,start_date,enabled,last_seq)
                    SELECT :id,:user,'运动',:ledger,jsonb_build_object('type','expense','amount_cent',200,
                           'account_id',:account,'category_id',:category),'{"frequency":"daily"}',DATE '2027-01-01',true,current_seq FROM seq
                    """).param("user", user.userId()).param("id", user == a ? ownTask : otherTask)
                    .param("ledger", a.ledgerId()).param("account", account).param("category", child.get("id").asText()).update();
        }
        assertThat(deleteJson(childPath, categoryMutation(a, child), token).body()).contains("ENTITY_REFERENCED_ARCHIVE_ONLY");
        var archive = categoryMutation(a, root);
        String path = base + "/" + root.get("id").asText() + "/archive";
        var result = validateResponse(postJson(path, archive, token), "CategoryArchiveResponse");
        assertThat(result.at("/category/archived_at").isTextual()).isTrue();
        assertThat(result.at("/cascaded_child_ids/0").asText()).isEqualTo(child.get("id").asText());
        assertThat(result.get("paused_recurring_task_ids").toString()).contains(ownTask.toString()).doesNotContain(otherTask.toString());
        assertThat(personalRecords(b).toString()).contains(otherTask.toString(), "category_archived");
        assertThat(postJson(base, newCategory(a, "越野", root), token).body()).contains("CATEGORY_ARCHIVED");
        assertThat(parseJson(postJson(path, archive, token).body())).isEqualTo(result);
        var mutation = bodyMap("mutation_id", archive.get("mutation_id"), "scope", "ledger", "entity_type", "category",
                "entity_id", root.get("id").asText(), "ledger_id", a.ledgerId(), "membership_epoch", "1", "content_epoch", "1",
                "base_seq", root.get("last_seq").asText(), "operation", "archive", "payload", Map.of());
        var push = Map.of("instance_id", a.instanceId(), "sync_epoch", "1", "mutations", java.util.List.of(mutation));
        var replay = validateResponse(postJson("/api/v1/sync/push", push, token), "SyncPushResponse").at("/results/0");
        assertThat(replay.get("status").asText()).isEqualTo("idempotent_replay");
        assertThat(replay.get("assigned_seq").asText()).isEqualTo(result.at("/category/last_seq").asText());
        mutation.put("mutation_id", UUID.randomUUID());
        var stale = validateResponse(postJson("/api/v1/sync/push", push, token), "SyncPushResponse").at("/results/0");
        assertThat(stale.get("status").asText()).isEqualTo("conflict");
        assertThat(stale.get("server_record")).isEqualTo(result.get("category"));
        assertThat(parseJson(get("/api/v1/ledgers", token).body()).at("/ledgers/0/ledger/ledger_version").asText()).isEqualTo("6");
    }

    @Test
    void concurrentRootCreatesRollBackTheLosingSequenceAndDeletedBillsStillProtectCategories() throws Exception {
        var a = registerUser("racecat@example.com", "Owner");
        String base = "/api/v1/ledgers/" + a.ledgerId() + "/categories";
        var token = a.accessToken();
        var barrier = new CyclicBarrier(2);
        long before = jdbcClient.sql("SELECT current_seq FROM ledger_seq_counters WHERE ledger_id=:id")
                .param("id", a.ledgerId()).query(Long.class).single();
        try (var pool = Executors.newFixedThreadPool(2)) {
            var results = java.util.List.of("摄影", " 摄影 ").stream().map(name -> pool.submit(() -> {
                var payload = newCategory(a, name, null);
                barrier.await(10, TimeUnit.SECONDS);
                return postJson(base, payload, token);
            })).toList();
            var first = results.getFirst().get(15, TimeUnit.SECONDS);
            var second = results.getLast().get(15, TimeUnit.SECONDS);
            assertThat(java.util.List.of(first.statusCode(), second.statusCode())).containsExactlyInAnyOrder(201, 409);
            var category = validateResponse(first.statusCode() == 201 ? first : second, "CategoryDto");
            var next = validateResponse(postJson(base, newCategory(a, "冲印", category), token), "CategoryDto");
            assertThat(next.get("last_seq").asLong()).isEqualTo(before + 2);
            UUID id = UUID.fromString(next.get("id").asText());
            var tx = writeTxn(a, a.ledgerId(), 1, createAccount(a, "现金", "private"), "expense", 800, id);
            var delete = categoryMutation(a, null);
            delete.put("base_seq", Long.toString(before + 3));
            assertThat(deleteJson("/api/v1/transactions/" + tx, delete, token).statusCode()).isEqualTo(200);
            assertThat(deleteJson(base + "/" + id, categoryMutation(a, next), token).body())
                    .contains("ENTITY_REFERENCED_ARCHIVE_ONLY");
        }
    }

    private Map<String, Object> command(int version, int epoch) {
        return new LinkedHashMap<>(Map.of("command_id", UUID.randomUUID(), "sync_epoch", "1",
                "membership_epoch", Integer.toString(epoch), "expected_ledger_version", Integer.toString(version)));
    }

    private String invite(AuthSession owner, int version) throws Exception {
        var payload = command(version, 1);
        payload.put("expires_at", null);
        var response = postJson("/api/v1/ledgers/" + owner.ledgerId() + "/invites", payload, owner.accessToken());
        assertThat(response.statusCode()).as(response.body()).isEqualTo(201);
        return objectMapper.readTree(response.body()).at("/invite/code").asText();
    }

    private void join(AuthSession member, String code, int epoch) throws Exception {
        var response = postJson("/api/v1/ledgers/join", Map.of("command_id", UUID.randomUUID(),
                "sync_epoch", "1", "invite_code", code), member.accessToken());
        assertThat(response.statusCode()).as(response.body()).isEqualTo(200);
        assertThat(objectMapper.readTree(response.body()).at("/membership/membership_epoch").asText())
                .isEqualTo(Integer.toString(epoch));
    }

    @Test
    void leaveProtectsOwnerAndReplaysOnlySummaryAfterRevocation() throws Exception {
        var owner = registerUser("owner@example.com", "Owner");
        var member = registerUser("member@example.com", "Member");
        String base = "/api/v1/ledgers/" + owner.ledgerId();
        String path = base + "/leave";
        var refused = postJson(path, command(1, 1), owner.accessToken());
        assertThat(refused.statusCode()).isEqualTo(409);
        assertThat(objectMapper.readTree(refused.body()).get("error_code").asText()).isEqualTo("LAST_OWNER_PROTECTED");
        join(member, invite(owner, 1), 1);
        var leave = command(3, 1);
        for (boolean replay : new boolean[]{false, true}) {
            var response = postJson(path, leave, member.accessToken());
            assertThat(response.statusCode()).as(response.body()).isEqualTo(200);
            var result = objectMapper.readTree(response.body());
            OpenApiSchemaValidator.assertMatchesSchema(result, "MembershipMutationCommandResponse");
            assertThat(result.get("idempotent_replay").asBoolean()).isEqualTo(replay);
            assertThat(result.get("archived_transaction_count").asInt()).isZero();
            assertThat(response.body()).doesNotContain("Owner", "日常账本");
            assertThat(get(base + "/members", member.accessToken()).statusCode()).isEqualTo(403);
        }
        leave.put("expected_ledger_version", "4");
        var mismatch = postJson(path, leave, member.accessToken());
        assertThat(mismatch.statusCode()).isEqualTo(409);
        assertThat(mismatch.body()).contains("IDEMPOTENCY_PAYLOAD_MISMATCH");
    }

    @Test
    void competingTransfersCommitExactlyOneNewOwner() throws Exception {
        var a = registerUser("alice@example.com", "Alice");
        var b = registerUser("bob@example.com", "Bob");
        var c = registerUser("carol@example.com", "Carol");
        String code = invite(a, 1);
        join(b, code, 1);
        join(c, code, 1);
        var start = new CyclicBarrier(2);
        String path = "/api/v1/ledgers/" + a.ledgerId() + "/transfer-ownership";
        try (var pool = Executors.newFixedThreadPool(2)) {
            var results = java.util.List.of(b, c).stream().map(target -> pool.submit(() -> {
                var request = command(4, 1);
                request.put("new_owner_user_id", target.userId());
                start.await(5, TimeUnit.SECONDS);
                return postJson(path, request, a.accessToken()).statusCode();
            })).toList();
            int first = results.getFirst().get(15, TimeUnit.SECONDS);
            int second = results.getLast().get(15, TimeUnit.SECONDS);
            assertThat(java.util.List.of(first, second)).containsExactlyInAnyOrder(200, 403);
            assertThat(jdbcClient.sql("""
                    SELECT user_id FROM ledger_members
                    WHERE ledger_id=:ledger AND status='active' AND role='owner'
                    """).param("ledger", a.ledgerId()).query(UUID.class).list())
                    .containsExactly(first == 200 ? b.userId() : c.userId());
        }
    }

    @Test
    void transferOwnerIsAtomicAndOldOwnerLosesManagementRights() throws Exception {
        var a = registerUser("alice@example.com", "Alice");
        var b = registerUser("bob@example.com", "Bob");
        join(b, invite(a, 1), 1);
        String base = "/api/v1/ledgers/" + a.ledgerId();
        String path = base + "/transfer-ownership";
        var request = command(3, 1);
        request.put("new_owner_user_id", a.userId());
        assertThat(postJson(path, request, a.accessToken()).body()).contains("LAST_OWNER_PROTECTED");
        request.put("new_owner_user_id", b.userId());
        for (boolean replay : new boolean[]{false, true}) {
            var response = postJson(path, request, a.accessToken());
            assertThat(response.statusCode()).as(response.body()).isEqualTo(200);
            var result = objectMapper.readTree(response.body());
            OpenApiSchemaValidator.assertMatchesSchema(result, "LedgerCommandResponse");
            assertThat(result.get("idempotent_replay").asBoolean()).isEqualTo(replay);
            assertThat(result.at("/membership/role").asText()).isEqualTo("member");
            assertThat(result.at("/ledger/ledger_version").asText()).isEqualTo("4");
        }
        assertThat(get(base + "/invites", a.accessToken()).statusCode()).isEqualTo(403);
        assertThat(get(base + "/invites", b.accessToken()).statusCode()).isEqualTo(200);
        assertThat(get(base + "/members", b.accessToken()).body()).containsOnlyOnce("\"role\":\"owner\"");
        var delete = command(4, 1);
        delete.put("content_epoch", "1");
        assertThat(postJson(base + "/delete", delete, b.accessToken()).statusCode()).isEqualTo(200);
        assertThat(postJson(path, request, a.accessToken()).statusCode()).isEqualTo(403);
    }

    private UUID writeTxn(AuthSession user, UUID ledger, int epoch, UUID account, String type,
                          int amount, UUID reference) throws Exception {
        var id = UUID.randomUUID();
        var body = new LinkedHashMap<String, Object>(Map.of("id", id, "mutation_id", UUID.randomUUID(),
                "instance_id", user.instanceId(), "sync_epoch", "1", "scope", type.equals("transfer") ? "user" : "ledger",
                "ledger_id", ledger, "membership_epoch", Integer.toString(epoch), "content_epoch", "1",
                "type", type, "amount_cent", amount));
        body.put("account_id", account);
        body.put("biz_date", "2026-04-10");
        body.put(switch (type) {
            case "transfer" -> "to_account_id";
            case "refund" -> "original_transaction_id";
            default -> "category_id";
        }, reference);
        var response = postJson("/api/v1/transactions", body, user.accessToken());
        assertThat(response.statusCode()).as(response.body()).isEqualTo(201);
        return id;
    }

    private JsonNode personalRecords(AuthSession user) throws Exception {
        var round = postJson("/api/v1/sync/rounds", Map.of("instance_id", user.instanceId(), "sync_epoch", "1",
                "ledger_ids", java.util.List.of()), user.accessToken());
        assertThat(round.statusCode()).as(round.body()).isEqualTo(201);
        var pull = postJson("/api/v1/sync/pull/user", Map.of("instance_id", user.instanceId(), "sync_epoch", "1",
                "sync_round_id", objectMapper.readTree(round.body()).get("sync_round_id").asText(), "since_seq", "0"), user.accessToken());
        assertThat(pull.statusCode()).as(pull.body()).isEqualTo(200);
        var response = objectMapper.readTree(pull.body());
        OpenApiSchemaValidator.assertMatchesSchema(response, "SyncPullUserResponse");
        return response.get("items");
    }

    @org.junit.jupiter.params.ParameterizedTest
    @org.junit.jupiter.params.provider.CsvSource({"8000,128000,true", "3000,123000,false"})
    void exitRejoinRemoveDeletePreservesPrivateFactsAndNoDuplicateArchives(
            int refundCent, long expectedBalance, boolean remove) throws Exception {
        var a = registerUser("alice@example.com", "Alice");
        var b = registerUser("bob@example.com", "Bob");
        var c = registerUser("carol@example.com", "Carol");
        var ledger = a.ledgerId();
        String base = "/api/v1/ledgers/" + ledger;
        String code = invite(a, 1);
        join(b, code, 1);
        join(c, code, 1);
        var category = findCategoryId(a.accessToken(), ledger, "expense");
        var incomeCat = findCategoryId(a.accessToken(), ledger, "income");
        var b1 = createAccount(b, "B1", "private", 100000);
        var b2 = createAccount(b, "B2", "private");
        var c1 = createAccount(c, "C1", "private");
        var expense = writeTxn(a, ledger, 1, createAccount(a, "A1", "private"), "expense", 10000, category);
        var income = writeTxn(b, ledger, 1, b1, "income", 30000, incomeCat);
        var refund = writeTxn(b, ledger, 1, b1, "refund", refundCent, expense);
        writeTxn(b, ledger, 1, b1, "transfer", 10000, b2);
        writeTxn(c, ledger, 1, c1, "transfer", 5000, createAccount(c, "C2", "private"));
        for (var account : java.util.List.of(b1, c1)) {
            jdbcClient.sql("""
                    WITH seq AS (UPDATE user_seq_counters SET current_seq=current_seq+1
                        WHERE user_id=(SELECT user_id FROM accounts WHERE id=:account) RETURNING user_id,current_seq)
                    INSERT INTO recurring_tasks(id,user_id,name,ledger_id,txn_template,rule,start_date,enabled,last_seq)
                    SELECT gen_random_uuid(),user_id,'早餐',:ledger,
                        jsonb_build_object('type','expense','amount_cent',900,'account_id',:account,'category_id',:category),
                        '{"frequency":"daily"}',DATE '2027-01-01',true,current_seq FROM seq
                    """).param("ledger", ledger).param("account", account).param("category", category).update();
        }
        // Seed a real saving plan owned by B bound to b1 so V14 FK & ownership invariants hold.
        var plan = UUID.randomUUID();
        jdbcClient.sql("""
                WITH seq AS (UPDATE user_seq_counters SET current_seq = current_seq + 1
                    WHERE user_id = :uid RETURNING current_seq)
                INSERT INTO saving_plans (id, user_id, name, icon, target_amount_cent, account_id, start_date, end_date, status, last_seq)
                SELECT :plan, :uid, '历史存钱计划', 'compass', 100000, :acc, DATE '2026-01-01', DATE '2027-12-31', 'active', current_seq FROM seq
                """).param("plan", plan).param("uid", b.userId()).param("acc", b1).update();
        jdbcClient.sql("UPDATE transactions SET saving_plan_id = :plan WHERE id = :income")
                .param("plan", plan).param("income", income).update();
        assertPrivateFacts(b, b1, plan, expectedBalance, 0);
        var leave = postJson(base + "/leave", command(7, 1), b.accessToken());
        assertThat(leave.statusCode()).as(leave.body()).isEqualTo(200);
        var summary = objectMapper.readTree(leave.body());
        assertThat(summary.get("archived_transaction_count").asInt()).isEqualTo(2);
        assertThat(summary.get("detached_transfer_count").asInt()).isOne();
        assertThat(summary.get("paused_recurring_task_count").asInt()).isOne();
        var records = personalRecords(b);
        assertThat(records.toString()).contains("ledger_revoked").doesNotContain(category.toString());
        var saved = new java.util.HashMap<String, JsonNode>();
        for (var item : records) {
            if (item.get("entity_type").asText().equals("transaction")) {
                var tx = item.get("record");
                assertThat(tx.get("ledger_id").isNull()).isTrue();
                assertThat(tx.get("detached_ledger_name").asText()).isNotBlank();
                saved.put(tx.get("type").asText(), tx);
            }
        }
        assertThat(saved).containsOnlyKeys("income", "refund", "transfer");
        assertThat(saved.get("income").get("origin_transaction_id").asText()).isEqualTo(income.toString());
        assertThat(saved.get("income").get("saving_plan_id").asText()).isEqualTo(plan.toString());
        assertThat(saved.get("refund").get("origin_transaction_id").asText()).isEqualTo(refund.toString());
        assertThat(saved.get("refund").get("original_transaction_id").isNull()).isTrue();
        assertThat(saved.get("refund").get("detached_category_name").asText()).isEqualTo(
                jdbcClient.sql("SELECT name FROM categories WHERE id=:id").param("id", category).query(String.class).single());
        assertThat(saved.get("refund").get("amount_cent").asInt()).isEqualTo(refundCent);
        assertPrivateFacts(b, b1, plan, expectedBalance, 2);
        join(b, code, 2);
        assertPrivateFacts(b, b1, plan, expectedBalance, 2);
        var frozen = new LinkedHashMap<String, Object>(Map.of("instance_id", b.instanceId(), "sync_epoch", "1",
                "membership_epoch", "2", "content_epoch", "1", "base_seq", "1", "mutation_id", UUID.randomUUID()));
        String url = "/api/v1/transactions/" + income;
        assertThat(deleteJson(url, frozen, b.accessToken()).body()).contains("TRANSACTION_FROZEN_READ_ONLY");
        frozen.putAll(Map.of("mutation_id", UUID.randomUUID(), "amount_cent", 200, "account_id", b1,
                "category_id", incomeCat, "biz_date", "2026-04-10"));
        assertThat(patchJson(url, frozen, b.accessToken()).body()).contains("TRANSACTION_FROZEN_READ_ONLY");
        var ledgerRows = get(base + "/transactions", b.accessToken());
        assertThat(ledgerRows.body()).contains("\"author_detached\":true").doesNotContain(b1.toString(), plan.toString());
        writeTxn(b, ledger, 2, b2, "expense", 5000, category);
        assertThat(postJson(base + "/leave", command(10, 1), b.accessToken()).body()).contains("MEMBERSHIP_EPOCH_MISMATCH");
        var removal = remove ? postJson(base + "/members/" + b.userId() + "/remove", command(10, 1), a.accessToken())
                : postJson(base + "/leave", command(10, 2), b.accessToken());
        assertThat(removal.statusCode()).as(removal.body()).isEqualTo(200);
        assertThat(objectMapper.readTree(removal.body()).get("archived_transaction_count").asInt()).isOne();
        assertPrivateFacts(b, b1, plan, expectedBalance, 3);
        var delete = command(11, 1);
        delete.put("content_epoch", "2");
        assertThat(postJson(base + "/delete", delete, a.accessToken()).body()).contains("CONTENT_EPOCH_MISMATCH");
        delete.put("content_epoch", "1");
        for (boolean replay : new boolean[]{false, true}) {
            var response = postJson(base + "/delete", delete, a.accessToken());
            assertThat(response.statusCode()).as(response.body()).isEqualTo(200);
            var result = objectMapper.readTree(response.body());
            OpenApiSchemaValidator.assertMatchesSchema(result, "DeleteLedgerCommandResponse");
            assertThat(result.get("idempotent_replay").asBoolean()).isEqualTo(replay);
            assertThat(result.get("archived_transaction_count").asInt()).isOne();
            assertThat(result.get("detached_transfer_count").asInt()).isOne();
        }
        assertPrivateFacts(b, b1, plan, expectedBalance, 3);
        assertThat(personalRecords(b).toString()).containsOnlyOnce(income.toString()).containsOnlyOnce(refund.toString());
        assertThat(personalRecords(c).toString()).contains("ledger_deleted", "\"enabled\":false")
                .doesNotContain(ledger.toString(), category.toString());
    }

    // Independent fixture totals across both PostgreSQL domains, including the pre-exit ledger copy.
    private void assertPrivateFacts(AuthSession b, UUID account, UUID plan, long balance, int archives) {
        var totals = jdbcClient.sql("""
                SELECT a.opening_balance_cent + sum(CASE WHEN t.account_id IS DISTINCT FROM a.id THEN 0
                    WHEN t.type IN ('income','refund') THEN t.amount_cent ELSE -t.amount_cent END) AS balance,
                    sum(t.amount_cent) FILTER (WHERE t.saving_plan_id = :plan) AS saved,
                    count(t.origin_transaction_id) AS archives
                FROM accounts a JOIN transactions t ON t.owner_user_id=a.user_id AND t.deleted_at IS NULL
                WHERE a.id=:account AND a.user_id=:user GROUP BY a.id
                """).param("account", account).param("user", b.userId()).param("plan", plan).query().singleRow();
        assertThat(((Number) totals.get("balance")).longValue()).isEqualTo(balance);
        assertThat(((Number) totals.get("saved")).longValue()).isEqualTo(30000);
        assertThat(((Number) totals.get("archives")).intValue()).isEqualTo(archives);
        System.out.printf("Private facts verified: balance=%d plan=30000 archives=%d%n", balance, archives);
    }

    private UUID createAccount(AuthSession session, String name, String note) throws Exception {
        return createAccount(session, name, note, 0);
    }

    private UUID createAccount(AuthSession session, String name, String note, long opening) throws Exception {
        UUID id = UUID.randomUUID();
        var body = new LinkedHashMap<String, Object>(Map.ofEntries(
                Map.entry("id", id.toString()),
                Map.entry("mutation_id", UUID.randomUUID().toString()),
                Map.entry("instance_id", session.instanceId()),
                Map.entry("sync_epoch", "1"),
                Map.entry("account_group", "fund"),
                Map.entry("sub_type", "bank_card"),
                Map.entry("icon_key", "bank_cmb"),
                Map.entry("name", name),
                Map.entry("note", note),
                Map.entry("include_in_net_worth", true),
                Map.entry("opening_balance_cent", opening),
                Map.entry("opening_effective_date", "2026-01-01")
        ));
        if (opening == 0) body.remove("opening_effective_date");
        var resp = postJson("/api/v1/accounts", body, session.accessToken());
        assertThat(resp.statusCode()).as(resp.body()).isEqualTo(201);
        return id;
    }

    private UUID findCategoryId(String token, UUID ledgerId, String kind) throws Exception {
        HttpResponse<String> resp = get("/api/v1/ledgers/" + ledgerId + "/categories", token);
        assertThat(resp.statusCode()).isEqualTo(200);
        for (JsonNode cat : objectMapper.readTree(resp.body()).get("categories")) {
            if (kind.equals(cat.get("kind").asText())) {
                return UUID.fromString(cat.get("id").asText());
            }
        }
        throw new IllegalStateException("No category found for kind=" + kind);
    }
}
