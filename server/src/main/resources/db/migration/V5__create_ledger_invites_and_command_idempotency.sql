-- Cashew (钱小满) v1.0 — V5 Ledger Invite Codes & Online Command Idempotency (PostgreSQL 16)
-- Covers:
--   1. ledger_invite_codes: completely isolated from registration_invite_codes (§7.1)
--   2. online_command_idempotency: (user_id, command_id) -> payload_hash + response_summary (§6.5)

CREATE TABLE ledger_invite_codes (
    id UUID PRIMARY KEY,
    ledger_id UUID NOT NULL REFERENCES ledgers(id),
    code VARCHAR(64) NOT NULL UNIQUE CHECK (code = btrim(code) AND length(code) > 0),
    created_by UUID NOT NULL REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    revoked_at TIMESTAMPTZ,
    used_count INTEGER NOT NULL DEFAULT 0 CHECK (used_count >= 0)
);

CREATE INDEX idx_ledger_invite_codes_ledger_created
    ON ledger_invite_codes (ledger_id, created_at DESC, id DESC);

CREATE TABLE online_command_idempotency (
    user_id UUID NOT NULL REFERENCES users(id),
    command_id UUID NOT NULL,
    payload_hash CHAR(64) NOT NULL,
    response_summary JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, command_id)
);

CREATE INDEX idx_online_command_idempotency_created_at
    ON online_command_idempotency (created_at DESC);
