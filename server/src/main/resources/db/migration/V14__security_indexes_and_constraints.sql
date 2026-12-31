-- Cashew (金小满) v1.0 — V14 Security, Referential Integrity, Indexes & Check Constraints (PostgreSQL 16)
-- 1. Add users.token_version for immediate access/refresh revocation on password change.
-- 2. Add missing foreign keys on transactions(saving_plan_id) and transactions(recurring_task_id).
-- 3. Add missing high-frequency / lock-held query indexes and drop redundant idx_ledger_accounts_ledger.
-- 4. Tighten accounts (group/sub_type pairing, statement_day/due_day_rule pairing) & categories icon checks.

ALTER TABLE users
    ADD COLUMN token_version BIGINT NOT NULL DEFAULT 1 CHECK (token_version >= 1);

ALTER TABLE sync_rounds
    ADD COLUMN bound_accounts_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN materialized_since_seqs_json JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE transactions
    ADD CONSTRAINT fk_transactions_saving_plan
        FOREIGN KEY (saving_plan_id) REFERENCES saving_plans(id),
    ADD CONSTRAINT fk_transactions_recurring_task
        FOREIGN KEY (recurring_task_id) REFERENCES recurring_tasks(id);

ALTER TABLE accounts
    ADD CONSTRAINT chk_accounts_group_sub_type_pair CHECK (
        (account_group = 'fund' AND sub_type IN ('cash', 'wechat', 'alipay', 'bank_card'))
        OR (account_group = 'credit' AND sub_type IN (
            'credit_card', 'huabei', 'jiebei', 'jd_baitiao',
            'meituan_yuefu', 'douyin_yuefu', 'wechat_fenfu'
        ))
    ),
    ADD CONSTRAINT chk_accounts_statement_due_pair CHECK (
        (statement_day IS NULL) = (due_day_rule_type IS NULL)
    );

ALTER TABLE categories DROP CONSTRAINT IF EXISTS chk_categories_icon_len;
ALTER TABLE categories
    ADD CONSTRAINT chk_categories_icon_len CHECK (
        (
            icon ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$'
            AND length(icon) <= 65536
        )
        OR (
            icon NOT LIKE 'data:image/%'
            AND length(icon) <= 64
        )
    );

-- Drop redundant index duplicated by PRIMARY KEY (ledger_id, account_id)
DROP INDEX IF EXISTS idx_ledger_accounts_ledger;

-- High-frequency & lock-held lookup indexes
CREATE INDEX idx_transactions_original_tx_active
    ON transactions (original_transaction_id)
    WHERE scope = 'ledger' AND type = 'refund' AND deleted_at IS NULL;

CREATE INDEX idx_transactions_category
    ON transactions (category_id)
    WHERE category_id IS NOT NULL;

CREATE INDEX idx_transactions_saving_plan
    ON transactions (saving_plan_id)
    WHERE saving_plan_id IS NOT NULL;

CREATE INDEX idx_transactions_user_ledger
    ON transactions (ledger_id, owner_user_id)
    WHERE scope = 'user' AND ledger_id IS NOT NULL;

CREATE INDEX idx_transactions_account_all
    ON transactions (account_id)
    WHERE account_id IS NOT NULL;

CREATE INDEX idx_transactions_to_account_all
    ON transactions (to_account_id)
    WHERE to_account_id IS NOT NULL;

CREATE INDEX idx_saving_plans_account_all
    ON saving_plans (account_id)
    WHERE account_id IS NOT NULL;

CREATE INDEX idx_recurring_tasks_due
    ON recurring_tasks (next_run_at, id)
    WHERE deleted_at IS NULL AND enabled = TRUE AND next_run_at IS NOT NULL;

CREATE INDEX idx_sync_rounds_expires_at
    ON sync_rounds (expires_at);

CREATE INDEX idx_refresh_tokens_expires_revoked
    ON refresh_tokens (expires_at, revoked_at);
