-- Keep dev's V1-V9 checksums and existing data intact when integrating the
-- prototype branch. The merged scheduler reserves an occurrence before it
-- creates the transaction, then fills current_transaction_id in the same tx.
ALTER TABLE recurring_occurrence_log
    ALTER COLUMN current_transaction_id DROP NOT NULL;

ALTER TABLE transactions DROP CONSTRAINT IF EXISTS transactions_source_check;
UPDATE transactions SET source = 'csv' WHERE source = 'csv_import';
ALTER TABLE transactions
    ADD CONSTRAINT transactions_source_check CHECK (source IN ('manual', 'recurring', 'csv'));

CREATE INDEX IF NOT EXISTS idx_saving_plans_account
    ON saving_plans (account_id)
    WHERE deleted_at IS NULL AND account_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_account_adjustments_account_date
    ON account_adjustments (account_id, effective_date)
    WHERE deleted_at IS NULL;
