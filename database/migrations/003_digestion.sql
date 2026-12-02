-- 003_digestion.sql
-- Support for the digestion layer. Additive: existing tables, data and dashboards are untouched.
-- Apply by hand on existing databases (local and VM):
--   docker compose exec -T timescaledb psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
--     < database/migrations/003_digestion.sql

BEGIN;

-- 1) derived event types written by the digestion worker
ALTER TABLE basketball_events DROP CONSTRAINT IF EXISTS basketball_events_event_type_check;
ALTER TABLE basketball_events
    ADD CONSTRAINT basketball_events_event_type_check
    CHECK (event_type IN ('make', 'attempt', 'jump'));

-- 2) the worker reads raw rows by insertion order (reading_id watermark)
CREATE INDEX IF NOT EXISTS idx_raw_reading_id ON raw_sensor_readings (reading_id);

-- 3) worker progress (committed together with the derived rows)
CREATE TABLE IF NOT EXISTS digest_state (
    name            TEXT PRIMARY KEY,
    last_reading_id BIGINT NOT NULL DEFAULT 0,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 4) one row per device per minute: movement load, steps, peak acceleration
--    load = load_sum / load_n. Stored as sums so partial minutes can be merged safely.
CREATE TABLE IF NOT EXISTS metrics_minute (
    device_id  TEXT NOT NULL REFERENCES devices(device_id),
    minute     TIMESTAMPTZ NOT NULL,
    session_id UUID REFERENCES training_sessions(id) ON DELETE SET NULL,
    load_sum   DOUBLE PRECISION NOT NULL DEFAULT 0,
    load_n     INTEGER NOT NULL DEFAULT 0,
    steps      INTEGER NOT NULL DEFAULT 0,
    peak_g     DOUBLE PRECISION NOT NULL DEFAULT 0,
    PRIMARY KEY (device_id, minute)
);
CREATE INDEX IF NOT EXISTS idx_metrics_session ON metrics_minute (session_id, minute);

COMMIT;
