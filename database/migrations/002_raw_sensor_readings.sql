-- 002_raw_sensor_readings.sql
-- Generic raw ingestion table: the complete original MQTT JSON payload per message.
-- Additive only: no existing table, data or Grafana query is touched.
-- Docker's /docker-entrypoint-initdb.d only runs on an EMPTY volume, so apply this by hand on
-- existing databases (local and VM):
--   docker compose exec -T timescaledb psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
--     < database/migrations/002_raw_sensor_readings.sql

BEGIN;

CREATE TABLE IF NOT EXISTS raw_sensor_readings (
    time        TIMESTAMPTZ NOT NULL,
    reading_id  BIGINT GENERATED ALWAYS AS IDENTITY,
    session_id  UUID REFERENCES training_sessions(id) ON DELETE SET NULL,
    device_id   TEXT NOT NULL REFERENCES devices(device_id),
    sensor_type TEXT NOT NULL,
    position    TEXT,
    payload     JSONB NOT NULL,
    PRIMARY KEY (time, reading_id)
);

SELECT create_hypertable('raw_sensor_readings', by_range('time'), if_not_exists => TRUE);

CREATE INDEX IF NOT EXISTS idx_raw_device_time  ON raw_sensor_readings (device_id, time DESC);
CREATE INDEX IF NOT EXISTS idx_raw_session_time ON raw_sensor_readings (session_id, time DESC);

COMMIT;

-- Optional, later (raw JSON grows fast at 5-100 Hz). Check the syntax for your TimescaleDB version:
-- ALTER TABLE raw_sensor_readings SET (
--     timescaledb.compress,
--     timescaledb.compress_segmentby = 'device_id, sensor_type',
--     timescaledb.compress_orderby   = 'time DESC'
-- );
-- SELECT add_compression_policy('raw_sensor_readings', INTERVAL '1 day');
