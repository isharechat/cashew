-- Cashew (钱小满) v1.0 — V9 Recurring occurrence log (Ticket 21, docs/design.md §5.6/§9)
-- Decoupled permanent occurrence registry: (recurring_task_id, planned_occurrence) is
-- unique forever, independent of the transaction UUID — a soft-deleted transaction,
-- a ledger-migrated replacement UUID, or a crash mid-generation can never produce a
-- duplicate occurrence, and migration never collides with the unique key.

CREATE TABLE recurring_occurrence_log (
    recurring_task_id UUID NOT NULL REFERENCES recurring_tasks(id),
    planned_occurrence DATE NOT NULL,
    current_transaction_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (recurring_task_id, planned_occurrence)
);

CREATE INDEX idx_recurring_occurrence_log_txn
    ON recurring_occurrence_log (current_transaction_id);

COMMENT ON TABLE recurring_occurrence_log IS
    'Ticket 21: permanent per-occurrence registry decoupled from transaction UUIDs (§5.6/§9).';