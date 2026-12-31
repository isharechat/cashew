package com.cashew.ledger;

import com.cashew.common.WriteTransactionLockOrderer.LockPlan;
import com.cashew.common.WriteTransactionLockOrderer.LockSetChangedException;
import com.cashew.common.WriteTransactionLockOrderer.LockedResources;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.HashSet;
import java.util.List;
import java.util.UUID;

@Service
class LedgerArchiveService {
    private final JdbcClient db;

    LedgerArchiveService(JdbcClient db) {
        this.db = db;
    }

    record Counts(int archived, int transfers, int tasks) {}
    private record Item(
            UUID id,
            UUID user,
            String kind,
            String txType,
            UUID account,
            UUID destination,
            UUID fromOwner,
            UUID toOwner
    ) {}
    private record CrossUserTaskRef(UUID id, UUID userId) {}

    // A transfer, cross-user inflow, or never-run task can be a user's only link to this ledger.
    private List<Item> affected(UUID ledger, UUID target) {
        return db.sql("""
                SELECT t.id,
                       CASE
                           WHEN t.scope = 'user' THEN t.owner_user_id
                           WHEN a_to.user_id IS NOT NULL AND (:all OR a_to.user_id = :target) AND (a_from.user_id IS NULL OR a_from.user_id <> a_to.user_id)
                               THEN a_to.user_id
                           WHEN a_from.user_id IS NOT NULL THEN a_from.user_id
                           ELSE t.owner_user_id
                       END AS uid,
                       t.scope AS kind,
                       t.type AS tx_type,
                       t.account_id,
                       t.to_account_id,
                       a_from.user_id AS from_owner,
                       a_to.user_id AS to_owner
                FROM transactions t
                LEFT JOIN accounts a_from ON a_from.id = t.account_id
                LEFT JOIN accounts a_to ON a_to.id = t.to_account_id
                WHERE t.ledger_id = :ledger
                  AND t.deleted_at IS NULL
                  AND (
                      :all
                      OR t.owner_user_id = :target
                      OR a_from.user_id = :target
                      OR a_to.user_id = :target
                  )
                  AND (t.scope = 'user' OR NOT t.author_detached)
                UNION ALL
                SELECT id,
                       user_id,
                       'task',
                       NULL,
                       CASE WHEN COALESCE(txn_template->>'account_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                            THEN (txn_template->>'account_id')::uuid END,
                       CASE WHEN COALESCE(txn_template->>'to_account_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                            THEN (txn_template->>'to_account_id')::uuid END,
                       NULL,
                       NULL
                FROM recurring_tasks
                WHERE ledger_id = :ledger
                  AND deleted_at IS NULL
                  AND (:all OR user_id = :target)
                ORDER BY uid, id
                """).param("ledger", ledger).param("all", target == null).param("target", target)
                .query((rs, row) -> new Item(
                        rs.getObject(1, UUID.class),
                        rs.getObject(2, UUID.class),
                        rs.getString(3),
                        rs.getString(4),
                        rs.getObject(5, UUID.class),
                        rs.getObject(6, UUID.class),
                        rs.getObject(7, UUID.class),
                        rs.getObject(8, UUID.class)
                )).list();
    }

    private List<CrossUserTaskRef> otherMembersTasksUsingDepartingBoundAccounts(UUID ledger, UUID target) {
        if (target == null) return List.of();
        return db.sql("""
                SELECT rt.id, rt.user_id
                FROM recurring_tasks rt
                JOIN accounts a ON a.user_id = :target AND a.deleted_at IS NULL
                JOIN ledger_accounts la ON la.ledger_id = :ledger AND la.account_id = a.id
                WHERE rt.ledger_id = :ledger
                  AND rt.deleted_at IS NULL
                  AND rt.enabled = TRUE
                  AND rt.user_id <> :target
                  AND (rt.txn_template->>'account_id' = a.id::text
                       OR rt.txn_template->>'to_account_id' = a.id::text)
                ORDER BY rt.user_id ASC, rt.id ASC
                """)
                .param("ledger", ledger)
                .param("target", target)
                .query((rs, rn) -> new CrossUserTaskRef(rs.getObject("id", UUID.class), rs.getObject("user_id", UUID.class)))
                .list();
    }

    LockPlan lockPlan(UUID actor, UUID ledger, UUID target) {
        var users = new HashSet<UUID>();
        var accounts = new HashSet<UUID>();
        users.add(actor);
        if (target == null) {
            users.addAll(db.sql("SELECT user_id FROM ledger_members WHERE ledger_id=:id AND status='active'")
                    .param("id", ledger).query(UUID.class).list());
        } else {
            users.add(target);
        }
        for (var item : affected(ledger, target)) {
            users.add(item.user());
            if (item.fromOwner() != null) users.add(item.fromOwner());
            if (item.toOwner() != null) users.add(item.toOwner());
            accounts.add(item.account());
            accounts.add(item.destination());
        }
        for (var crossTask : otherMembersTasksUsingDepartingBoundAccounts(ledger, target)) {
            users.add(crossTask.userId());
        }
        return LockPlan.of(accounts, users, List.of(ledger));
    }

    Counts detach(LockedResources locked, UUID actor, UUID ledger, UUID target, Instant now) {
        var items = affected(ledger, target);
        var crossTasks = otherMembersTasksUsingDepartingBoundAccounts(ledger, target);

        var neededUsers = new HashSet<UUID>();
        neededUsers.add(actor);
        if (target != null) neededUsers.add(target);
        var neededAccounts = new HashSet<UUID>();
        for (var item : items) {
            neededUsers.add(item.user());
            if (item.fromOwner() != null) neededUsers.add(item.fromOwner());
            if (item.toOwner() != null) neededUsers.add(item.toOwner());
            if (item.account() != null) neededAccounts.add(item.account());
            if (item.destination() != null) neededAccounts.add(item.destination());
        }
        for (var crossTask : crossTasks) {
            neededUsers.add(crossTask.userId());
        }
        if (!neededUsers.stream().allMatch(locked::hasLockedUser)
                || !neededAccounts.stream().allMatch(locked::hasLockedAccount)) {
            throw new LockSetChangedException("Ledger references changed");
        }

        // Pause other members' active recurring tasks pointing to departing user's bound accounts BEFORE deleting bindings
        for (var crossTask : crossTasks) {
            long seq = locked.incrementUserSeq(crossTask.userId(), now);
            db.sql("""
                    UPDATE recurring_tasks
                    SET enabled = FALSE, next_run_at = NULL, paused_reason = 'account_unbound',
                        last_seq = :seq, updated_at = :now
                    WHERE id = :id
                    """)
                    .param("seq", seq)
                    .param("now", Timestamp.from(now))
                    .param("id", crossTask.id())
                    .update();
        }

        // Automatically unbind departing user's accounts (or all bound accounts on ledger delete)
        if (target == null) {
            db.sql("DELETE FROM ledger_accounts WHERE ledger_id = :ledger")
                    .param("ledger", ledger).update();
        } else {
            db.sql("""
                    DELETE FROM ledger_accounts
                    WHERE ledger_id = :ledger
                      AND account_id IN (SELECT id FROM accounts WHERE user_id = :target)
                    """).param("ledger", ledger).param("target", target).update();
        }
        String name = db.sql("SELECT name FROM ledgers WHERE id=:id").param("id", ledger).query(String.class).single();
        int archived = 0, transfers = 0, tasks = 0;
        var changedAccounts = new HashSet<UUID>();
        for (var item : items) {
            if (item.kind().equals("task")) {
                long seq = locked.incrementUserSeq(item.user(), now);
                tasks += db.sql("""
                        UPDATE recurring_tasks t SET ledger_id = NULL, enabled = false, next_run_at = NULL,
                            paused_reason = :reason, detached_ledger_name = :name,
                            detached_category_name = (SELECT c.name FROM categories c
                                WHERE c.id::text = t.txn_template->>'category_id' AND c.ledger_id = t.ledger_id),
                            txn_template = txn_template - 'category_id', last_seq = :seq, updated_at = :now
                        WHERE id = :id
                        """).param("reason", target == null ? "ledger_deleted" : "ledger_revoked")
                        .param("name", name).param("seq", seq).param("now", Timestamp.from(now)).param("id", item.id()).update();
                continue;
            }
            if (item.kind().equals("user")) {
                // Metadata-only ledger unlink on personal transfer does not change account balances
                long seq = locked.incrementUserSeq(item.user(), now);
                transfers += db.sql("""
                        UPDATE transactions SET ledger_id = NULL, detached_ledger_name = :name,
                            last_seq = :seq, updated_at = :now WHERE id = :id
                        """).param("name", name).param("seq", seq).param("now", Timestamp.from(now)).param("id", item.id()).update();
                continue;
            }
            changedAccounts.add(item.account());
            // Ledger-scope transaction: Form 5 cross-user transfer vs Form 1 expense/income/refund
            if ("transfer".equals(item.txType())) {
                changedAccounts.add(item.destination());
                UUID fromOwner = item.fromOwner();
                UUID toOwner = item.toOwner();
                if (fromOwner != null) {
                    long seq = locked.incrementUserSeq(fromOwner, now);
                    archived += db.sql("""
                            INSERT INTO transactions (id, scope, owner_user_id, type, amount_cent, account_id,
                                origin_ledger_id, origin_transaction_id, detached_ledger_name, detached_category_name, detached_at,
                                note, source, biz_date, biz_time, created_by, created_at, updated_at, last_seq)
                            SELECT :archive, 'user', :uid, 'expense', t.amount_cent, t.account_id,
                                t.ledger_id, t.id, :name, '跨用户转出', :now,
                                t.note, t.source, t.biz_date, t.biz_time, t.created_by, t.created_at, :now, :seq
                            FROM transactions t WHERE t.id = :id
                            ON CONFLICT DO NOTHING
                            """).param("archive", UUID.randomUUID()).param("uid", fromOwner).param("name", name)
                            .param("now", Timestamp.from(now)).param("seq", seq).param("id", item.id()).update();
                }
                if (toOwner != null) {
                    long seq = locked.incrementUserSeq(toOwner, now);
                    archived += db.sql("""
                            INSERT INTO transactions (id, scope, owner_user_id, type, amount_cent, account_id,
                                origin_ledger_id, origin_transaction_id, detached_ledger_name, detached_category_name, detached_at,
                                note, source, biz_date, biz_time, created_by, created_at, updated_at, last_seq)
                            SELECT :archive, 'user', :uid, 'income', t.amount_cent, t.to_account_id,
                                t.ledger_id, t.id, :name, '跨用户转入', :now,
                                t.note, t.source, t.biz_date, t.biz_time, t.created_by, t.created_at, :now, :seq
                            FROM transactions t WHERE t.id = :id
                            ON CONFLICT DO NOTHING
                            """).param("archive", UUID.randomUUID()).param("uid", toOwner).param("name", name)
                            .param("now", Timestamp.from(now)).param("seq", seq).param("id", item.id()).update();
                }
                db.sql("""
                        UPDATE transactions SET author_detached = true, account_id = NULL, to_account_id = NULL, saving_plan_id = NULL,
                            updated_at = :now, last_seq = :seq WHERE id = :id
                        """).param("seq", locked.incrementLedgerSeq(ledger, now)).param("now", Timestamp.from(now))
                        .param("id", item.id()).update();
                continue;
            }
            // Keep the original creation instant for deterministic account replay. Refunds snapshot
            // the category, without retaining a private-domain FK to another person's expense.
            UUID accOwner = item.fromOwner() != null ? item.fromOwner() : item.user();
            long seq = locked.incrementUserSeq(accOwner, now);
            archived += db.sql("""
                    INSERT INTO transactions (id, scope, owner_user_id, type, amount_cent, account_id,
                        recurring_task_id, planned_occurrence, saving_plan_id, origin_ledger_id, origin_transaction_id,
                        detached_ledger_name, detached_category_name, detached_at, note, source,
                        biz_date, biz_time, created_by, created_at, updated_at, last_seq)
                    SELECT :archive, 'user', :accOwner, t.type, t.amount_cent, t.account_id,
                        t.recurring_task_id, t.planned_occurrence, t.saving_plan_id, t.ledger_id, t.id,
                        :name, c.name, :now, t.note, t.source, t.biz_date, t.biz_time, t.created_by, t.created_at, :now, :seq
                    FROM transactions t LEFT JOIN transactions original ON original.id = t.original_transaction_id
                    LEFT JOIN categories c ON c.id = coalesce(t.category_id, original.category_id) AND c.ledger_id = t.ledger_id
                    WHERE t.id = :id
                    ON CONFLICT DO NOTHING
                    """).param("archive", UUID.randomUUID()).param("accOwner", accOwner).param("name", name)
                    .param("now", Timestamp.from(now)).param("seq", seq).param("id", item.id()).update();
            db.sql("""
                    UPDATE transactions SET author_detached = true, account_id = NULL, saving_plan_id = NULL,
                        updated_at = :now, last_seq = :seq WHERE id = :id
                    """).param("seq", locked.incrementLedgerSeq(ledger, now)).param("now", Timestamp.from(now))
                    .param("id", item.id()).update();
        }
        changedAccounts.forEach(id -> {
            if (id != null) locked.incrementAccountBalanceVersion(id, now);
        });
        return new Counts(archived, transfers, tasks);
    }
}
