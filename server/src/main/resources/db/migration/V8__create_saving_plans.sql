-- Ticket 20: personal-domain saving plans (docs/design.md §5.7 & §10).
-- Name uniqueness: trimmed, per-user, occupied by archived plans too, released after soft-delete.
-- §10.1 allows only income (ledger form ① / personal form ④) and transfer (form ③) to carry
-- saving_plan_id; refunds and expense are forbidden (V3 already constrains forms ①②④).
CREATE TABLE saving_plans (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    name VARCHAR(64) NOT NULL CHECK (name = btrim(name) AND length(name) > 0),
    icon VARCHAR(64) NOT NULL CHECK (icon = btrim(icon) AND length(icon) > 0),
    target_amount_cent BIGINT NOT NULL CHECK (target_amount_cent BETWEEN 1 AND 99999999999),
    account_id UUID REFERENCES accounts(id),
    start_date DATE NOT NULL,
    end_date DATE,
    status VARCHAR(16) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'archived')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    last_seq BIGINT NOT NULL CHECK (last_seq >= 1),
    CONSTRAINT chk_saving_plans_date_range CHECK (end_date IS NULL OR end_date >= start_date)
);

-- Archived plans still occupy the name; soft-deleted rows release it.
CREATE UNIQUE INDEX uq_saving_plans_user_name
    ON saving_plans (user_id, name)
    WHERE deleted_at IS NULL;

CREATE INDEX idx_saving_plans_user_seq ON saving_plans (user_id, last_seq);

-- §5.4 note: V3's chk_transactions_four_forms already permits saving_plan_id on form ③
-- (transfer: column unconstrained there) and restricts forms ①②④ to income-only,
-- so no constraint change is needed for ticket 20.