-- Cashew (金小满) Backup-Restore Epoch Rotation Script (docs/design.md §6.6 & §14)
--
-- MUST be executed immediately after restoring PostgreSQL from an older backup
-- and BEFORE accepting client traffic:
--   1. Advances app_meta.sync_epoch (forces all clients to isolate drafts, clear local tables, and rebuild snapshots)
--   2. Advances app_meta.auth_epoch (immediately invalidates all unexpired access tokens)
--   3. Revokes all active refresh_tokens
--   4. Invalidates all open sync_rounds
--
-- Epoch advances are derived from both the restored counter + 1 and the current
-- UTC timestamp in microseconds. Restoring the same backup twice would otherwise
-- yield the same counter-derived epoch, letting a client that already saw the
-- first restore treat the second restore as the same epoch (SyncHandshakeService
-- checks clientSyncEpoch != meta.syncEpoch()). Using the microsecond timestamp
-- (BIGINT-safe until year 294247, and within the client uint64 string contract)
-- guarantees repeated restores performed later produce strictly new epochs.
--
-- Example:
--   docker compose exec -T postgres psql -U "${POSTGRES_USER:-cashew}" -d "${POSTGRES_DB:-cashew}" -v ON_ERROR_STOP=1 < scripts/rotate-epochs-after-restore.sql

BEGIN;

UPDATE app_meta
SET sync_epoch = GREATEST(
        sync_epoch + 1,
        floor(extract(epoch from clock_timestamp()) * 1000000)::bigint
    ),
    auth_epoch = GREATEST(
        auth_epoch + 1,
        floor(extract(epoch from clock_timestamp()) * 1000000)::bigint
    ),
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
