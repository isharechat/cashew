-- Cashew (金小满) Backup-Restore Epoch Rotation Script (docs/design.md §6.6 & §14)
--
-- MUST be executed immediately after restoring PostgreSQL from an older backup
-- and BEFORE accepting client traffic:
--   1. Increments app_meta.sync_epoch (forces all clients to isolate drafts, clear local tables, and rebuild snapshots)
--   2. Increments app_meta.auth_epoch (immediately invalidates all unexpired access tokens)
--   3. Revokes all active refresh_tokens
--   4. Invalidates all open sync_rounds
--
-- Example:
--   docker compose exec -T postgres psql -U "${POSTGRES_USER:-cashew}" -d "${POSTGRES_DB:-cashew}" -v ON_ERROR_STOP=1 < scripts/rotate-epochs-after-restore.sql

BEGIN;

UPDATE app_meta
SET sync_epoch = sync_epoch + 1,
    auth_epoch = auth_epoch + 1,
    updated_at = NOW()
WHERE singleton_id = 1;

UPDATE refresh_tokens
SET revoked_at = NOW()
WHERE revoked_at IS NULL;

UPDATE sync_rounds
SET invalidated_at = NOW()
WHERE invalidated_at IS NULL;

COMMIT;

SELECT instance_id, sync_epoch, auth_epoch, updated_at FROM app_meta WHERE singleton_id = 1;
