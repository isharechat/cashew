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
    private record Item(UUID id, UUID user, String kind, UUID account, UUID destination) {}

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
                       t.account_id,
                       t.to_account_id
                FROM transactions t
                LEFT JOIN accounts a_from ON a_from.id = t.account_id
                LEFT JOIN accounts a_to ON a_to.id = t.to_account_id
                WHERE t.ledger_id = :ledger
                  AND (
                      :all
                      OR t.owner_user_id = :target
                      OR a_from.user_id = :target
                      OR a_to.user_id = :target
                  )
                  AND (t.scope = 'user' OR (NOT t.author_detached AND t.deleted_at IS NULL))
                UNION ALL
                SELECT id, user_id, 'task', (txn_template->>'account_id')::uuid,
                       (txn_template->>'to_account_id')::uuid
                FROM recurring_tasks WHERE ledger_id = :ledger AND (:all OR user_id = :target)
                ORDER BY uid, id
                """).param("ledger", ledger).param("all", target == null).param("target", target)
                .query((rs, row) -> new Item(rs.getObject(1, UUID.class), rs.getObject(2, UUID.class),
                        rs.getString(3), rs.getObject(4, UUID.class), rs.getObject(5, UUID.class))).list();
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
            accounts.add(item.account());
            accounts.add(item.destination());
        }
        // Also lock owners of both ends of any ledger-scoped transactions involving departing/all users
        users.addAll(db.sql("""
                SELECT DISTINCT a.user_id
                FROM transactions t
                JOIN accounts a ON a.id IN (t.account_id, t.to_account_id)
                WHERE t.ledger_id = :ledger AND t.scope = 'ledger' AND NOT t.author_detached AND t.deleted_at IS NULL
                """).param("ledger", ledger).query(UUID.class).list());
        return LockPlan.of(accounts, users, List.of(ledger));
    }

    Counts detach(LockedResources locked, UUID actor, UUID ledger, UUID target, Instant now) {
        var plan = lockPlan(actor, ledger, target);
        if (!plan.userIds().stream().allMatch(locked::hasLockedUser)
                || !plan.accountIds().stream().allMatch(locked::hasLockedAccount)) {
            throw new LockSetChangedException("Ledger references changed");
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
        for (var item : affected(ledger, target)) {
            if (item.kind().equals("task")) {
                long seq = locked.incrementUserSeq(item.user(), now);
                tasks += db.sql("""
                        UPDATE recurring_tasks t SET ledger_id = NULL, enabled = false, next_run_at = NULL,
                            paused_reason = :reason, detached_ledger_name = :name,
                            detached_category_name = (SELECT c.name FROM categories c
                                WHERE c.id = (t.txn_template->>'category_id')::uuid AND c.ledger_id = t.ledger_id),
                            txn_template = txn_template - 'category_id', last_seq = :seq, updated_at = :now
                        WHERE id = :id
                        """).param("reason", target == null ? "ledger_deleted" : "ledger_revoked")
                        .param("name", name).param("seq", seq).param("now", Timestamp.from(now)).param("id", item.id()).update();
                continue;
            }
            changedAccounts.add(item.account());
            if (item.kind().equals("user")) {
                long seq = locked.incrementUserSeq(item.user(), now);
                changedAccounts.add(item.destination());
                transfers += db.sql("""
                        UPDATE transactions SET ledger_id = NULL, detached_ledger_name = :name,
                            last_seq = :seq, updated_at = :now WHERE id = :id
                        """).param("name", name).param("seq", seq).param("now", Timestamp.from(now)).param("id", item.id()).update();
                continue;
            }
            // Ledger-scope transaction: check whether Form 5 cross-user transfer or Form 1 expense/income/refund
            String txType = db.sql("SELECT type FROM transactions WHERE id = :id").param("id", item.id()).query(String.class).single();
            if ("transfer".equals(txType)) {
                // Archive sender side as Form 4 expense ('跨用户转出') and receiver side as Form 4 income ('跨用户转入')
                changedAccounts.add(item.destination());
                UUID fromOwner = item.account() == null ? null : db.sql("SELECT user_id FROM accounts WHERE id = :aid").param("aid", item.account()).query(UUID.class).optional().orElse(null);
                UUID toOwner = item.destination() == null ? null : db.sql("SELECT user_id FROM accounts WHERE id = :aid").param("aid", item.destination()).query(UUID.class).optional().orElse(null);
                if (fromOwner != null && (target == null || target.equals(fromOwner))) {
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
                if (toOwner != null && (target == null || target.equals(toOwner))) {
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
                // Only freeze ledger transfer when deleting ledger or either participant departs (remaining member still has Form 4 copy if deleted)
                if (target != null && fromOwner != null && !target.equals(fromOwner)) {
                    // Sender stayed; give sender their Form 4 copy too before detaching ledger copy so sender balance stays intact!
                    if (!locked.hasLockedUser(fromOwner)) {
                        throw new LockSetChangedException("Missing sender lock for cross-user transfer detach");
                    }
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
                if (target != null && toOwner != null && !target.equals(toOwner)) {
                    if (!locked.hasLockedUser(toOwner)) {
                        throw new LockSetChangedException("Missing receiver lock for cross-user transfer detach");
                    }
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
            UUID accOwner = item.account() == null ? item.user()
                    : db.sql("SELECT user_id FROM accounts WHERE id = :aid").param("aid", item.account()).query(UUID.class).optional().orElse(item.user());
            if (!locked.hasLockedUser(accOwner)) {
                throw new LockSetChangedException("Missing account owner lock for ledger archive");
            }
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
