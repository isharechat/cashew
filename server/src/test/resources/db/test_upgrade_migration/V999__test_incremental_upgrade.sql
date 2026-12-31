-- Test-only V999 migration used strictly to verify Flyway incremental upgrade on real PG 16.
CREATE TABLE flyway_upgrade_probe (
    id SMALLINT PRIMARY KEY DEFAULT 1,
    applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO flyway_upgrade_probe (id) VALUES (1);
