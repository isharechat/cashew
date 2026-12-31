-- Cashew (金小满) Backup-Restore Epoch Rotation Script (docs/design.md §6.6 & §14)
--
-- MUST be executed immediately after restoring PostgreSQL from an older backup
-- and BEFORE accepting client traffic:
--   1. Advances app_meta.sync_epoch (forces all clients to isolate drafts, clear local tables, and rebuild snapshots)
--   2. Advances app_meta.auth_epoch (immediately invalidates all unexpired access tokens)
--   3. Revokes all active refresh_tokens
--   4. Invalidates all open sync_rounds
--
-- Pass the largest previously issued epoch from outside the backup. A clock
-- alone cannot prevent reuse after clock rollback or a restore on a new host.
--
-- Example:
--   docker compose exec -T postgres psql -U "${POSTGRES_USER:-cashew}" -d "${POSTGRES_DB:-cashew}" -v ON_ERROR_STOP=1 -v previous_epoch="$PREVIOUS_EPOCH" < scripts/rotate-epochs-after-restore.sql

BEGIN;

CREATE TEMP TABLE restore_floor (epoch bigint NOT NULL CHECK (epoch > 0)) ON COMMIT DROP;
INSERT INTO restore_floor VALUES (:'previous_epoch'::bigint);

WITH allocation AS MATERIALIZED (
    SELECT GREATEST(sync_epoch + 1, auth_epoch + 1, epoch + 1,
                    floor(extract(epoch from clock_timestamp()) * 1000000)::bigint) AS next_epoch
    FROM app_meta CROSS JOIN restore_floor WHERE singleton_id = 1
)
UPDATE app_meta
SET sync_epoch = (SELECT next_epoch FROM allocation),
    auth_epoch = (SELECT next_epoch FROM allocation),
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
