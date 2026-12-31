package com.cashew.ledger;

import com.cashew.command.OnlineCommandIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.LedgerDtos.StandardLedgerCommandBase;
import com.cashew.meta.AppMetaRepository;
import com.cashew.transaction.TransactionRepository;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import tools.jackson.databind.node.ObjectNode;
import tools.jackson.databind.ObjectMapper;

import java.sql.Timestamp;
import java.time.Clock;
import java.util.List;
import java.util.UUID;

@Service
public class LedgerLifecycleService {
    private final JdbcClient db;
    private final TransactionRepository transactions;
    private final AppMetaRepository meta;
    private final WriteTransactionLockOrderer locks;
    private final OnlineCommandIdempotencyService commands;
    private final Clock clock;
    private final ObjectMapper json;
    private final LedgerArchiveService archives;
    private final LedgerReadService reads;

    public LedgerLifecycleService(JdbcClient db, TransactionRepository transactions, AppMetaRepository meta,
                                  WriteTransactionLockOrderer locks, OnlineCommandIdempotencyService commands,
                                  Clock clock, ObjectMapper json, LedgerArchiveService archives, LedgerReadService reads) {
        this.reads = reads;
        this.archives = archives;
        this.db = db;
        this.transactions = transactions;
        this.meta = meta;
        this.locks = locks;
        this.commands = commands;
        this.clock = clock;
        this.json = json;
    }

    public LedgerDtos.LedgerCommandResponse transfer(UUID actor, UUID ledger, UUID target, StandardLedgerCommandBase req) {
        String hash = commands.computePayloadHash(List.of("transfer-ownership", ledger, req, target));
        return locks.execute(() -> WriteTransactionLockOrderer.LockPlan.of(List.of(),
                transactions.findActiveLedgerMembership(ledger, target).isPresent() ? List.of(actor, target) : List.of(actor),
                List.of(ledger)), locked -> {
            check(req.syncEpoch(), meta.getMeta().syncEpoch(), ErrorCode.SYNC_EPOCH_MISMATCH);
            var member = transactions.findActiveLedgerMembership(ledger, actor).orElseThrow(this::forbidden);
            check(req.membershipEpoch(), member.membershipEpoch(), ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
            // A successful transfer demotes the caller. Replays still require the original active membership.
            var replay = commands.findReplayOrThrowMismatch(actor, req.commandId(), hash, LedgerDtos.LedgerCommandResponse.class);
            if (replay.isPresent()) {
                var stored = replay.get();
                return new LedgerDtos.LedgerCommandResponse(req.commandId(), true, stored.ledger(), stored.membership());
            }
            if (!member.role().equals("owner")) throw forbidden();
            check(req.expectedLedgerVersion(), member.ledgerVersion(), ErrorCode.LEDGER_VERSION_MISMATCH);
            if (target.equals(actor)) {
                throw new ApiException(HttpStatus.CONFLICT, ErrorCode.LAST_OWNER_PROTECTED, "Choose another member");
            }
            transactions.findActiveLedgerMembership(ledger, target).orElseThrow(this::forbidden);
            if (!locked.hasLockedUser(target)) throw new WriteTransactionLockOrderer.LockSetChangedException("Member joined");
            var now = clock.instant();
            // Demote first to respect the unique active-owner index. Both changes commit together.
            for (UUID user : List.of(actor, target)) {
                int changed = db.sql("""
                        UPDATE ledger_members SET role=:role, updated_at=:now
                        WHERE ledger_id=:ledger AND user_id=:user AND status='active'
                        """).param("role", user.equals(actor) ? "member" : "owner").param("now", Timestamp.from(now))
                        .param("ledger", ledger).param("user", user).update();
                if (changed != 1) throw forbidden();
            }
            transactions.incrementLedgerVersion(ledger, now);
            var summary = reads.summaries(actor, ledger).getFirst();
            var result = new LedgerDtos.LedgerCommandResponse(req.commandId(), false, summary.ledger(), summary.membership());
            commands.save(actor, req.commandId(), hash, result, now);
            return result;
        });
    }

    public ObjectNode exit(UUID actor, UUID ledger, UUID target, StandardLedgerCommandBase req,
                           String contentEpoch, boolean voluntary) {
        boolean deleting = contentEpoch != null;
        String kind = deleting ? "delete" : voluntary ? "leave" : "remove";
        String hash = commands.computePayloadHash(List.of(kind, ledger, req,
                deleting ? contentEpoch : target.toString()));
        return locks.execute(() -> {
            var access = transactions.findActiveLedgerMembership(ledger, actor);
            if (access.isEmpty() || (!voluntary && !access.get().role().equals("owner"))
                    || (target != null && transactions.findActiveLedgerMembership(ledger, target).isEmpty())) {
                return WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(actor), List.of(ledger));
            }
            return archives.lockPlan(actor, ledger, target);
        }, locked -> {
            check(req.syncEpoch(), meta.getMeta().syncEpoch(), ErrorCode.SYNC_EPOCH_MISMATCH);
            var replay = commands.findReplayOrThrowMismatch(actor, req.commandId(), hash, ObjectNode.class);
            if (replay.isPresent()) return replay.get().put("idempotent_replay", true);
            var member = authorize(actor, ledger, req, !voluntary);
            if (deleting) {
                check(contentEpoch, member.contentEpoch(), ErrorCode.CONTENT_EPOCH_MISMATCH);
            } else {
                var leaving = transactions.findActiveLedgerMembership(ledger, target).orElseThrow(this::forbidden);
                if (leaving.role().equals("owner")) {
                    throw new ApiException(HttpStatus.CONFLICT, ErrorCode.LAST_OWNER_PROTECTED, "Transfer ownership first");
                }
            }
            var now = clock.instant();
            var counts = archives.detach(locked, actor, ledger, target, now);
            var result = json.createObjectNode().put("command_id", req.commandId().toString())
                    .put("idempotent_replay", false).put("ledger_id", ledger.toString())
                    .put("archived_transaction_count", counts.archived()).put("detached_transfer_count", counts.transfers())
                    .put("paused_recurring_task_count", counts.tasks());
            if (deleting) {
                db.sql("UPDATE ledgers SET deleted_at = :now WHERE id = :id")
                        .param("now", Timestamp.from(now)).param("id", ledger).update();
                result.put("deleted", true);
            } else {
                result.put("target_user_id", target.toString());
            }
            db.sql("""
                    UPDATE ledger_members SET status = :status, updated_at = :now
                    WHERE ledger_id = :ledger AND status = 'active' AND (:allMembers OR user_id = :target)
                    """).param("status", voluntary ? "left" : "removed").param("now", Timestamp.from(now))
                    .param("ledger", ledger).param("allMembers", deleting).param("target", target).update();
            transactions.incrementLedgerVersion(ledger, now);
            commands.save(actor, req.commandId(), hash, result, now);
            return result;
        });
    }

    private TransactionRepository.LedgerMembershipSnapshot authorize(UUID actor, UUID ledger,
            StandardLedgerCommandBase req, boolean requireOwner) {
        var member = transactions.findActiveLedgerMembership(ledger, actor).orElseThrow(this::forbidden);
        if (requireOwner && !member.role().equals("owner")) throw forbidden();
        check(req.membershipEpoch(), member.membershipEpoch(), ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
        check(req.expectedLedgerVersion(), member.ledgerVersion(), ErrorCode.LEDGER_VERSION_MISMATCH);
        return member;
    }

    private void check(String supplied, long expected, ErrorCode error) {
        if (!Long.toString(expected).equals(supplied)) throw new ApiException(HttpStatus.CONFLICT, error, "Version mismatch");
    }

    private ApiException forbidden() {
        return new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Insufficient permissions");
    }
}
