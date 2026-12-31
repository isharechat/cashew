-- Cashew (金小满) v1.0 — V13 Ledger Bound Accounts & Cross-User Inflows (PostgreSQL 16)
-- 1. ledger_accounts (M:N): accounts explicitly bound to a ledger.
--    - Auto-binds existing active accounts to each user's solo personal ledgers (1 active member).
--    - Multi-member shared ledgers are never auto-bound to preserve privacy.
-- 2. Extends chk_transactions_four_forms to allow Form 5: ledger-scoped cross-user transfer
--    (scope='ledger', type='transfer', account_id != to_account_id) and its frozen detached form.

CREATE TABLE ledger_accounts (
    ledger_id UUID NOT NULL REFERENCES ledgers(id),
    account_id UUID NOT NULL REFERENCES accounts(id),
    bound_by_user_id UUID NOT NULL REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (ledger_id, account_id)
);

CREATE INDEX idx_ledger_accounts_ledger ON ledger_accounts(ledger_id);
CREATE INDEX idx_ledger_accounts_account ON ledger_accounts(account_id);

-- Auto-bind existing active accounts to existing solo personal ledgers (strictly 1 active member).
INSERT INTO ledger_accounts (ledger_id, account_id, bound_by_user_id, created_at)
SELECT l.id, a.id, lm.user_id, now()
FROM ledgers l
JOIN ledger_members lm
  ON lm.ledger_id = l.id
 AND lm.status = 'active'
JOIN accounts a
  ON a.user_id = lm.user_id
 AND a.deleted_at IS NULL
 AND a.archived_at IS NULL
WHERE l.deleted_at IS NULL
  AND (
      SELECT COUNT(*)
      FROM ledger_members lm2
      WHERE lm2.ledger_id = l.id
        AND lm2.status = 'active'
  ) = 1
ON CONFLICT DO NOTHING;

ALTER TABLE transactions DROP CONSTRAINT IF EXISTS chk_transactions_four_forms;

ALTER TABLE transactions
    ADD CONSTRAINT chk_transactions_four_forms CHECK (
        -- Form 1: Normal ledger transaction (expense / income / refund)
        (
            scope = 'ledger'
            AND author_detached = FALSE
            AND ledger_id IS NOT NULL
            AND type IN ('expense', 'income', 'refund')
            AND account_id IS NOT NULL
            AND to_account_id IS NULL
            AND (
                (type IN ('expense', 'income') AND category_id IS NOT NULL AND original_transaction_id IS NULL)
                OR (type = 'refund' AND category_id IS NULL AND original_transaction_id IS NOT NULL)
            )
            AND (saving_plan_id IS NULL OR type = 'income')
            AND origin_ledger_id IS NULL
            AND origin_transaction_id IS NULL
            AND detached_ledger_name IS NULL
            AND detached_category_name IS NULL
            AND detached_at IS NULL
        )
        OR
        -- Form 5: Ledger-scoped cross-user transfer (sender own bound account -> same-ledger member bound account)
        (
            scope = 'ledger'
            AND author_detached = FALSE
            AND ledger_id IS NOT NULL
            AND type = 'transfer'
            AND account_id IS NOT NULL
            AND to_account_id IS NOT NULL
            AND account_id <> to_account_id
            AND category_id IS NULL
            AND original_transaction_id IS NULL
            AND saving_plan_id IS NULL
            AND origin_ledger_id IS NULL
            AND origin_transaction_id IS NULL
            AND detached_ledger_name IS NULL
            AND detached_category_name IS NULL
            AND detached_at IS NULL
        )
        OR
        -- Form 2: Exited member frozen history (expense / income / refund / cross-user transfer)
        (
            scope = 'ledger'
            AND author_detached = TRUE
            AND ledger_id IS NOT NULL
            AND type IN ('expense', 'income', 'refund', 'transfer')
            AND account_id IS NULL
            AND to_account_id IS NULL
            AND saving_plan_id IS NULL
            AND (
                (type IN ('expense', 'income') AND category_id IS NOT NULL AND original_transaction_id IS NULL)
                OR (type = 'refund' AND category_id IS NULL AND original_transaction_id IS NOT NULL)
                OR (type = 'transfer' AND category_id IS NULL AND original_transaction_id IS NULL)
            )
            AND origin_ledger_id IS NULL
            AND origin_transaction_id IS NULL
            AND detached_ledger_name IS NULL
            AND detached_category_name IS NULL
            AND detached_at IS NULL
        )
        OR
        -- Form 3: Personal dual-account transfer
        (
            scope = 'user'
            AND author_detached = FALSE
            AND type = 'transfer'
            AND account_id IS NOT NULL
            AND to_account_id IS NOT NULL
            AND account_id <> to_account_id
            AND category_id IS NULL
            AND original_transaction_id IS NULL
            AND origin_ledger_id IS NULL
            AND origin_transaction_id IS NULL
            AND detached_category_name IS NULL
            AND (ledger_id IS NULL OR detached_ledger_name IS NULL)
        )
        OR
        -- Form 4: Personal archive copy (exited/deleted ledger transfer-to-personal)
        (
            scope = 'user'
            AND author_detached = FALSE
            AND ledger_id IS NULL
            AND type IN ('expense', 'income', 'refund')
            AND account_id IS NOT NULL
            AND to_account_id IS NULL
            AND category_id IS NULL
            AND original_transaction_id IS NULL
            AND (saving_plan_id IS NULL OR type = 'income')
            AND origin_ledger_id IS NOT NULL
            AND origin_transaction_id IS NOT NULL
            AND detached_ledger_name IS NOT NULL
            AND detached_category_name IS NOT NULL
            AND detached_at IS NOT NULL
        )
    );
