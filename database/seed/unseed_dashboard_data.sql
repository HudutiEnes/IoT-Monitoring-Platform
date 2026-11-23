-- unseed_dashboard_data.sql
-- Removes everything created by seed_dashboard_data.sql.
-- Run:
--   docker compose exec -T timescaledb psql -v ON_ERROR_STOP=1 -U iot_user -d iot_platform < unseed_dashboard_data.sql

BEGIN;
DELETE FROM imu_readings      WHERE session_id IN (SELECT id FROM training_sessions WHERE notes LIKE 'SEED%');
DELETE FROM distance_readings WHERE session_id IN (SELECT id FROM training_sessions WHERE notes LIKE 'SEED%');
DELETE FROM basketball_events WHERE session_id IN (SELECT id FROM training_sessions WHERE notes LIKE 'SEED%');
DELETE FROM training_sessions WHERE notes LIKE 'SEED%';
COMMIT;
