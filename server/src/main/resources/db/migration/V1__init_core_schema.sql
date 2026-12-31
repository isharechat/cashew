-- Cashew (钱小满) v1.0 — V1 Core Schema (PostgreSQL 16)
-- Covers: app_meta, users, user_seq_counters, refresh_tokens, registration_invite_codes,
--         ledgers, ledger_seq_counters, ledger_members, categories.

CREATE TABLE app_meta (
    singleton_id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (singleton_id = 1),
    instance_id UUID NOT NULL,
    sync_epoch BIGINT NOT NULL DEFAULT 1 CHECK (sync_epoch >= 1),
    auth_epoch BIGINT NOT NULL DEFAULT 1 CHECK (auth_epoch >= 1),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO app_meta (singleton_id, instance_id, sync_epoch, auth_epoch)
VALUES (1, gen_random_uuid(), 1, 1);

CREATE TABLE users (
    id UUID PRIMARY KEY,
    email VARCHAR(254) NOT NULL CHECK (email = lower(btrim(email)) AND length(email) > 0),
    password_hash TEXT NOT NULL CHECK (length(password_hash) > 0),
    nickname VARCHAR(64) NOT NULL CHECK (nickname = btrim(nickname) AND length(nickname) > 0),
    is_admin BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_users_lower_email ON users (lower(email));

CREATE TABLE user_seq_counters (
    user_id UUID PRIMARY KEY REFERENCES users(id),
    current_seq BIGINT NOT NULL DEFAULT 0 CHECK (current_seq >= 0),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE refresh_tokens (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id),
    token_hash CHAR(64) NOT NULL UNIQUE,
    auth_epoch BIGINT NOT NULL CHECK (auth_epoch >= 1),
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_refresh_tokens_user_active ON refresh_tokens (user_id) WHERE revoked_at IS NULL;

CREATE TABLE registration_invite_codes (
    id UUID PRIMARY KEY,
    code VARCHAR(64) NOT NULL UNIQUE CHECK (code = btrim(code) AND length(code) > 0),
    note VARCHAR(120),
    created_by UUID NOT NULL REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    revoked_at TIMESTAMPTZ,
    used_count INTEGER NOT NULL DEFAULT 0 CHECK (used_count >= 0)
);

CREATE INDEX idx_registration_invite_codes_created_at ON registration_invite_codes (created_at DESC, id DESC);

CREATE TABLE ledgers (
    id UUID PRIMARY KEY,
    name VARCHAR(64) NOT NULL CHECK (name = btrim(name) AND length(name) > 0),
    ledger_type VARCHAR(32) NOT NULL CHECK (ledger_type IN ('daily', 'travel', 'side_hustle', 'family', 'custom')),
    cover_key VARCHAR(64) NOT NULL CHECK (cover_key = btrim(cover_key) AND length(cover_key) > 0),
    is_initial BOOLEAN NOT NULL DEFAULT FALSE,
    ledger_version BIGINT NOT NULL DEFAULT 1 CHECK (ledger_version >= 1),
    content_epoch BIGINT NOT NULL DEFAULT 1 CHECK (content_epoch >= 1),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE ledger_seq_counters (
    ledger_id UUID PRIMARY KEY REFERENCES ledgers(id),
    current_seq BIGINT NOT NULL DEFAULT 0 CHECK (current_seq >= 0),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE ledger_members (
    id UUID PRIMARY KEY,
    ledger_id UUID NOT NULL REFERENCES ledgers(id),
    user_id UUID NOT NULL REFERENCES users(id),
    role VARCHAR(16) NOT NULL CHECK (role IN ('owner', 'member')),
    status VARCHAR(16) NOT NULL CHECK (status IN ('active', 'removed', 'left')),
    membership_epoch BIGINT NOT NULL DEFAULT 1 CHECK (membership_epoch >= 1),
    hidden_at TIMESTAMPTZ,
    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_ledger_members_epoch UNIQUE (ledger_id, user_id, membership_epoch)
);

CREATE UNIQUE INDEX uq_ledger_members_active ON ledger_members (ledger_id, user_id) WHERE status = 'active';
CREATE INDEX idx_ledger_members_user_active ON ledger_members (user_id) WHERE status = 'active';

CREATE TABLE categories (
    id UUID PRIMARY KEY,
    ledger_id UUID NOT NULL REFERENCES ledgers(id),
    kind VARCHAR(16) NOT NULL CHECK (kind IN ('expense', 'income')),
    parent_id UUID REFERENCES categories(id),
    name VARCHAR(64) NOT NULL CHECK (name = btrim(name) AND length(name) > 0),
    icon VARCHAR(64) NOT NULL CHECK (icon = btrim(icon) AND length(icon) > 0),
    sort INTEGER NOT NULL DEFAULT 0,
    archived_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    last_seq BIGINT NOT NULL CHECK (last_seq >= 1),
    CONSTRAINT chk_categories_no_self_parent CHECK (parent_id IS NULL OR parent_id <> id)
);

CREATE UNIQUE INDEX uq_categories_active_name
    ON categories (ledger_id, kind, parent_id, name)
    NULLS NOT DISTINCT
    WHERE deleted_at IS NULL;

CREATE INDEX idx_categories_ledger_seq ON categories (ledger_id, last_seq);
CREATE INDEX idx_categories_parent ON categories (parent_id) WHERE parent_id IS NOT NULL;
