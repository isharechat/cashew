-- Cashew (钱小满) v1.0 — V4 Dual-Domain Sync Idempotency & Bounded Consistent Snapshots (PostgreSQL 16)
-- Covers:
--   1. sync_user_idempotency: (user_id, sync_epoch, mutation_id) -> payload_hash + receipt_json
--   2. sync_ledger_idempotency: (user_id, ledger_id, membership_epoch, sync_epoch, mutation_id) -> payload_hash + receipt_json
--   3. sync_rounds: single PG REPEATABLE READ consistent-view round freezing user_seq, ledgers, account_balance_versions
--   4. sync_round_items: frozen materialized delta items captured in the exact same REPEATABLE READ transaction
--   5. sync_snapshots: bounded snapshot pagination tickets bound to sync_round_id with expires_at

CREATE TABLE sync_user_idempotency (
    user_id UUID NOT NULL REFERENCES users(id),
    sync_epoch BIGINT NOT NULL CHECK (sync_epoch >= 1),
    mutation_id UUID NOT NULL,
    payload_hash CHAR(64) NOT NULL,
    receipt_json JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, sync_epoch, mutation_id)
);

CREATE TABLE sync_ledger_idempotency (
    user_id UUID NOT NULL REFERENCES users(id),
    ledger_id UUID NOT NULL REFERENCES ledgers(id),
    membership_epoch BIGINT NOT NULL CHECK (membership_epoch >= 1),
    sync_epoch BIGINT NOT NULL CHECK (sync_epoch >= 1),
    mutation_id UUID NOT NULL,
    payload_hash CHAR(64) NOT NULL,
    receipt_json JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, ledger_id, membership_epoch, sync_epoch, mutation_id)
);

CREATE TABLE sync_rounds (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    instance_id UUID NOT NULL,
    sync_epoch BIGINT NOT NULL CHECK (sync_epoch >= 1),
    user_high_watermark BIGINT NOT NULL CHECK (user_high_watermark >= 0),
    ledgers_json JSONB NOT NULL,
    account_balance_versions_json JSONB NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    invalidated_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_sync_rounds_user_expires ON sync_rounds (user_id, expires_at);

CREATE TABLE sync_round_items (
    sync_round_id UUID NOT NULL REFERENCES sync_rounds(id) ON DELETE CASCADE,
    scope VARCHAR(16) NOT NULL CHECK (scope IN ('user', 'ledger')),
    ledger_id UUID,
    item_order INTEGER NOT NULL CHECK (item_order >= 0),
    entity_type VARCHAR(32) NOT NULL,
    seq BIGINT NOT NULL CHECK (seq >= 0),
    deleted BOOLEAN NOT NULL DEFAULT FALSE,
    record_json JSONB NOT NULL,
    PRIMARY KEY (sync_round_id, scope, item_order)
);

CREATE INDEX idx_sync_round_items_user_seq
    ON sync_round_items (sync_round_id, seq, item_order)
    WHERE scope = 'user';

CREATE INDEX idx_sync_round_items_ledger_seq
    ON sync_round_items (sync_round_id, ledger_id, seq, item_order)
    WHERE scope = 'ledger';

CREATE TABLE sync_snapshots (
    id UUID PRIMARY KEY,
    sync_round_id UUID NOT NULL REFERENCES sync_rounds(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id),
    scope VARCHAR(16) NOT NULL CHECK (scope IN ('user', 'ledger')),
    ledger_id UUID,
    sync_epoch BIGINT NOT NULL CHECK (sync_epoch >= 1),
    membership_epoch BIGINT,
    content_epoch BIGINT,
    ledger_version BIGINT,
    since_seq BIGINT NOT NULL CHECK (since_seq >= 0),
    high_watermark BIGINT NOT NULL CHECK (high_watermark >= 0),
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_sync_snapshots_round ON sync_snapshots (sync_round_id, scope, ledger_id);
