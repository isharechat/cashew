-- Cashew (钱小满) v1.0 — V3 Transactions (PostgreSQL 16)
-- Models all 4 transaction forms (docs/contracts/dual-domain-constraints.md §2 & §3):
--   Form 1: Normal ledger transaction (scope='ledger', author_detached=false)
--   Form 2: Exited member frozen history (scope='ledger', author_detached=true)
--   Form 3: Personal dual-account transfer (scope='user', type='transfer')
--   Form 4: Personal archive copy (scope='user', type in ('expense','income','refund'), origin_* & detached_* populated)

CREATE TABLE transactions (
    id UUID PRIMARY KEY,
    scope VARCHAR(16) NOT NULL CHECK (scope IN ('ledger', 'user')),
    owner_user_id UUID NOT NULL REFERENCES users(id),
    ledger_id UUID REFERENCES ledgers(id),
    author_detached BOOLEAN NOT NULL DEFAULT FALSE,
    type VARCHAR(16) NOT NULL CHECK (type IN ('expense', 'income', 'refund', 'transfer')),
    amount_cent BIGINT NOT NULL CHECK (amount_cent BETWEEN 1 AND 99999999999),
    account_id UUID REFERENCES accounts(id),
    to_account_id UUID REFERENCES accounts(id),
    category_id UUID REFERENCES categories(id),
    original_transaction_id UUID REFERENCES transactions(id),
    recurring_task_id UUID,
    planned_occurrence DATE,
    saving_plan_id UUID,
    origin_ledger_id UUID REFERENCES ledgers(id),
    origin_transaction_id UUID,
    detached_ledger_name VARCHAR(64),
    detached_category_name VARCHAR(64),
    detached_at TIMESTAMPTZ,
    note VARCHAR(500),
    source VARCHAR(16) NOT NULL DEFAULT 'manual' CHECK (source IN ('manual', 'recurring', 'csv_import')),
    import_source_id VARCHAR(128),
    biz_date DATE NOT NULL,
    biz_time CHAR(5) CHECK (biz_time IS NULL OR biz_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
    created_by UUID NOT NULL REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    last_seq BIGINT NOT NULL CHECK (last_seq >= 1),

    CONSTRAINT chk_transactions_no_self_original CHECK (
        original_transaction_id IS NULL OR original_transaction_id <> id
    ),

    CONSTRAINT chk_transactions_four_forms CHECK (
        -- Form 1: Normal ledger transaction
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
        -- Form 2: Exited member frozen history
        (
            scope = 'ledger'
            AND author_detached = TRUE
            AND ledger_id IS NOT NULL
            AND type IN ('expense', 'income', 'refund')
            AND account_id IS NULL
            AND to_account_id IS NULL
            AND saving_plan_id IS NULL
            AND (
                (type IN ('expense', 'income') AND category_id IS NOT NULL AND original_transaction_id IS NULL)
                OR (type = 'refund' AND category_id IS NULL AND original_transaction_id IS NOT NULL)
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
    )
);

-- Deduplication unique constraints (§3 of dual-domain-constraints.md)
CREATE UNIQUE INDEX uq_transactions_personal_archive
    ON transactions (owner_user_id, origin_ledger_id, origin_transaction_id)
    WHERE scope = 'user' AND origin_transaction_id IS NOT NULL;

CREATE UNIQUE INDEX uq_transactions_ledger_import_source
    ON transactions (ledger_id, import_source_id)
    WHERE scope = 'ledger' AND import_source_id IS NOT NULL;

CREATE UNIQUE INDEX uq_transactions_user_import_source
    ON transactions (owner_user_id, import_source_id)
    WHERE scope = 'user' AND import_source_id IS NOT NULL;

-- Sync & query performance indexes
CREATE INDEX idx_transactions_ledger_seq
    ON transactions (ledger_id, last_seq)
    WHERE scope = 'ledger';

CREATE INDEX idx_transactions_user_seq
    ON transactions (owner_user_id, last_seq)
    WHERE scope = 'user';

CREATE INDEX idx_transactions_ledger_biz_sort
    ON transactions (ledger_id, biz_date DESC, biz_time DESC NULLS LAST, created_at DESC, id DESC)
    WHERE scope = 'ledger' AND deleted_at IS NULL;

CREATE INDEX idx_transactions_account_active
    ON transactions (account_id, biz_date)
    WHERE deleted_at IS NULL AND account_id IS NOT NULL;

CREATE INDEX idx_transactions_to_account_active
    ON transactions (to_account_id, biz_date)
    WHERE deleted_at IS NULL AND to_account_id IS NOT NULL;
