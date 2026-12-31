CREATE UNIQUE INDEX uq_active_owner ON ledger_members (ledger_id)
    WHERE status = 'active' AND role = 'owner';

CREATE TABLE recurring_tasks (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    name VARCHAR(64) NOT NULL CHECK (length(btrim(name)) > 0),
    ledger_id UUID REFERENCES ledgers(id),
    detached_ledger_name VARCHAR(64),
    detached_category_name VARCHAR(64),
    txn_template JSONB NOT NULL,
    rule JSONB NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE,
    enabled BOOLEAN NOT NULL,
    next_run_at DATE,
    last_generated_occurrence DATE,
    paused_reason VARCHAR(32),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    last_seq BIGINT NOT NULL CHECK (last_seq > 0),
    CHECK (paused_reason NOT IN ('ledger_deleted', 'ledger_revoked') OR
           (NOT enabled AND ledger_id IS NULL AND txn_template->>'category_id' IS NULL
            AND detached_ledger_name IS NOT NULL AND next_run_at IS NULL))
);
CREATE INDEX idx_recurring_tasks_ledger ON recurring_tasks(ledger_id, user_id);
CREATE INDEX idx_recurring_tasks_user_seq ON recurring_tasks(user_id, last_seq);
