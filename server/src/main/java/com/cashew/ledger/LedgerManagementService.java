package com.cashew.ledger;

import com.cashew.auth.UserRecord;
import com.cashew.command.OnlineCommandIdempotencyService;
import com.cashew.common.ApiException;
import com.cashew.common.ErrorCode;
import com.cashew.common.WriteTransactionLockOrderer;
import com.cashew.ledger.LedgerDtos.LedgerCommandResponse;
import com.cashew.ledger.LedgerManagementController.Create;
import com.cashew.meta.AppMetaRepository;
import com.cashew.transaction.TransactionRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import org.springframework.jdbc.core.simple.JdbcClient;

import java.sql.Timestamp;
import java.time.Clock;
import java.util.List;
import java.util.UUID;

@Service
public class LedgerManagementService {
    private final InitialLedgerSeeder seeder;
    private final AppMetaRepository meta;
    private final TransactionRepository transactions;
    private final WriteTransactionLockOrderer locks;
    private final OnlineCommandIdempotencyService commands;
    private final Clock clock;
    private final JdbcClient db;
    private final LedgerReadService reads;

    public LedgerManagementService(InitialLedgerSeeder seeder, AppMetaRepository meta, TransactionRepository transactions,
                                   WriteTransactionLockOrderer locks, OnlineCommandIdempotencyService commands, Clock clock,
                                   JdbcClient db, LedgerReadService reads) {
        this.db = db;
        this.reads = reads;
        this.seeder = seeder;
        this.meta = meta;
        this.transactions = transactions;
        this.locks = locks;
        this.commands = commands;
        this.clock = clock;
    }

    LedgerCommandResponse create(UserRecord actor, Create req) {
        var hash = commands.computePayloadHash(List.of("create-ledger", req));
        return locks.execute(() -> WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(actor.id()), List.of()), locked -> {
            var current = meta.getMeta();
            if (!current.instanceId().equals(req.instanceId())) throw mismatch(ErrorCode.INSTANCE_ID_MISMATCH);
            if (!req.syncEpoch().equals(Long.toString(current.syncEpoch()))) throw mismatch(ErrorCode.SYNC_EPOCH_MISMATCH);
            var replay = commands.findReplayOrThrowMismatch(actor.id(), req.commandId(), hash, LedgerCommandResponse.class);
            if (replay.isPresent()) return replay(actor.id(), replay.get());
            var now = clock.instant();
            var summary = seeder.seed(actor, now, req.name().strip(), req.type(), req.cover(), false);
            var result = new LedgerCommandResponse(req.commandId(), false, summary.ledger(), summary.membership());
            commands.save(actor.id(), req.commandId(), hash, result, now);
            return result;
        });
    }

    LedgerCommandResponse change(UUID actor, UUID ledger, LedgerDtos.StandardLedgerCommandBase req,
                                 LedgerManagementController.Update edit, Boolean hidden) {
        var hash = commands.computePayloadHash(edit == null ? List.of("hide", ledger, req, hidden)
                : List.of("edit", ledger, edit));
        return locks.execute(() -> WriteTransactionLockOrderer.LockPlan.of(List.of(), List.of(actor), List.of(ledger)), locked -> {
            if (!req.syncEpoch().equals(Long.toString(meta.getMeta().syncEpoch()))) throw mismatch(ErrorCode.SYNC_EPOCH_MISMATCH);
            var member = transactions.findActiveLedgerMembership(ledger, actor).orElseThrow(this::forbidden);
            if (!req.membershipEpoch().equals(Long.toString(member.membershipEpoch()))) {
                throw mismatch(ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
            }
            var replay = commands.findReplayOrThrowMismatch(actor, req.commandId(), hash, LedgerCommandResponse.class);
            if (replay.isPresent()) return replay(actor, replay.get());
            if (edit != null && !member.role().equals("owner")) throw forbidden();
            if (!req.expectedLedgerVersion().equals(Long.toString(member.ledgerVersion()))) {
                throw mismatch(ErrorCode.LEDGER_VERSION_MISMATCH);
            }
            var now = clock.instant();
            if (edit == null) {
                db.sql("""
                        UPDATE ledger_members SET hidden_at = CASE WHEN :hidden THEN CAST(:now AS timestamptz) END,
                               updated_at = :now WHERE ledger_id=:ledger AND user_id=:actor AND status='active'
                        """).param("hidden", hidden).param("now", Timestamp.from(now))
                        .param("ledger", ledger).param("actor", actor).update();
            } else {
                if ((edit.name() == null && edit.type() == null && edit.cover() == null)
                        || (edit.name() != null && edit.name().isBlank())) {
                    throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_FAILED, "Invalid ledger details");
                }
                db.sql("""
                        UPDATE ledgers SET name=coalesce(:name, name), ledger_type=coalesce(:type, ledger_type),
                               cover_key=coalesce(:cover, cover_key) WHERE id=:ledger
                        """).param("ledger", ledger).param("name", edit.name() == null ? null : edit.name().strip())
                        .param("type", edit.type()).param("cover", edit.cover()).update();
            }
            transactions.incrementLedgerVersion(ledger, now);
            var summary = reads.summaries(actor, ledger).getFirst();
            var result = new LedgerCommandResponse(req.commandId(), false, summary.ledger(), summary.membership());
            commands.save(actor, req.commandId(), hash, result, now);
            return result;
        });
    }

    private LedgerCommandResponse replay(UUID actor, LedgerCommandResponse stored) {
        var member = transactions.findActiveLedgerMembership(stored.ledger().id(), actor).orElseThrow(this::forbidden);
        if (!stored.membership().membershipEpoch().equals(Long.toString(member.membershipEpoch()))) {
            throw mismatch(ErrorCode.MEMBERSHIP_EPOCH_MISMATCH);
        }
        return new LedgerCommandResponse(stored.commandId(), true, stored.ledger(), stored.membership());
    }

    private ApiException mismatch(ErrorCode code) {
        return new ApiException(HttpStatus.CONFLICT, code, "Ledger precondition mismatch");
    }

    private ApiException forbidden() {
        return new ApiException(HttpStatus.FORBIDDEN, ErrorCode.AUTH_FORBIDDEN, "Insufficient permissions");
    }
}
