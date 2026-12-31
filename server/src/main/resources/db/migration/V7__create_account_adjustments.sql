-- Ticket 17: target-balance reconciliation adjustments (§5.5, personal scope).
-- Immutable records: only create / soft-delete; soft-delete bumps account_balance_version.
CREATE TABLE account_adjustments (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    account_id UUID NOT NULL REFERENCES accounts(id),
    delta_cent BIGINT NOT NULL CHECK (delta_cent <> 0),
    target_balance_cent BIGINT NOT NULL CHECK (target_balance_cent BETWEEN -99999999999 AND 99999999999),
    effective_date DATE NOT NULL,
    reason VARCHAR(200),
    baseline_account_version BIGINT NOT NULL CHECK (baseline_account_version >= 1),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    last_seq BIGINT NOT NULL CHECK (last_seq >= 1)
);

CREATE INDEX idx_account_adjustments_account_seq ON account_adjustments (account_id, last_seq);
CREATE INDEX idx_account_adjustments_user_seq ON account_adjustments (user_id, last_seq);