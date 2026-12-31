-- Cashew (钱小满) v1.0 — V15 Selective Partial Indexes for Retention Cleanup (PostgreSQL 16)
-- Supports periodic cleanup predicates:
--   refresh_tokens: expires_at < cutoff OR (revoked_at IS NOT NULL AND revoked_at < cutoff)
--   sync_rounds:    expires_at < cutoff OR (invalidated_at IS NOT NULL AND invalidated_at < cutoff)

CREATE INDEX idx_refresh_tokens_revoked_at
    ON refresh_tokens (revoked_at)
    WHERE revoked_at IS NOT NULL;

CREATE INDEX idx_sync_rounds_invalidated_at
    ON sync_rounds (invalidated_at)
    WHERE invalidated_at IS NOT NULL;
