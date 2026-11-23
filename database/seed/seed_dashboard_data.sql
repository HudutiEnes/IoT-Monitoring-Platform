-- seed_dashboard_data.sql
-- Realistic mock data for building Grafana dashboards.
-- Creates 5 training sessions (over the last 2 weeks, 40-50 min each) with:
--   * attempts (every ~15 s), makes (FG% fades during a session, improves across sessions)
--   * jumps (every ~9 s, height fades during a session)
--   * hoop distance readings (5 Hz, dips when a ball passes)
--   * waist + wrist IMU readings (5 Hz, spikes at jumps / shots)
--
-- Re-runnable: it first deletes its own earlier rows (sessions whose notes start with 'SEED').
-- Run:
--   docker compose exec -T timescaledb psql -v ON_ERROR_STOP=1 -U iot_user -d iot_platform < seed_dashboard_data.sql

BEGIN;

SELECT setseed(0.42);

-- 0) remove earlier seed runs -------------------------------------------------
DELETE FROM imu_readings      WHERE session_id IN (SELECT id FROM training_sessions WHERE notes LIKE 'SEED%');
DELETE FROM distance_readings WHERE session_id IN (SELECT id FROM training_sessions WHERE notes LIKE 'SEED%');
DELETE FROM basketball_events WHERE session_id IN (SELECT id FROM training_sessions WHERE notes LIKE 'SEED%');
DELETE FROM training_sessions WHERE notes LIKE 'SEED%';

-- 1) allow the event types the dashboard uses ---------------------------------
ALTER TABLE basketball_events DROP CONSTRAINT IF EXISTS basketball_events_event_type_check;
ALTER TABLE basketball_events
  ADD CONSTRAINT basketball_events_event_type_check
  CHECK (event_type IN ('make', 'attempt', 'jump'));

-- 2) devices ------------------------------------------------------------------
INSERT INTO devices (device_id, node_type)
VALUES ('hoop-node-01', 'hoop'), ('body-node-01', 'body')
ON CONFLICT (device_id) DO NOTHING;

-- 3) sessions -----------------------------------------------------------------
CREATE TEMP TABLE seed_sessions AS
SELECT x.id, x.started_at,
       x.started_at + x.dur_min * interval '1 minute' AS ended_at,
       (x.dur_min * 60)::float8 AS dur_s,
       x.fg_start::float8 AS fg_start, x.fg_end::float8 AS fg_end,
       x.jump_start::float8 AS jump_start, x.jump_end::float8 AS jump_end,
       x.notes
FROM (
  SELECT v.id::uuid AS id,
         date_trunc('day', now()) - v.days_ago * interval '1 day' + interval '18 hours' AS started_at,
         v.dur_min, v.fg_start, v.fg_end, v.jump_start, v.jump_end, v.notes
  FROM (VALUES
    ('aaaaaaaa-0000-4000-8000-000000000001', 13, 40, 0.45, 0.34, 46.0, 39.0, 'SEED session 1 - early baseline'),
    ('aaaaaaaa-0000-4000-8000-000000000002', 10, 45, 0.48, 0.38, 48.0, 40.0, 'SEED session 2'),
    ('aaaaaaaa-0000-4000-8000-000000000003',  7, 50, 0.52, 0.41, 49.0, 43.0, 'SEED session 3'),
    ('aaaaaaaa-0000-4000-8000-000000000004',  4, 45, 0.55, 0.49, 50.0, 46.0, 'SEED session 4'),
    ('aaaaaaaa-0000-4000-8000-000000000005',  1, 50, 0.58, 0.52, 52.0, 48.0, 'SEED session 5 - best session')
  ) AS v(id, days_ago, dur_min, fg_start, fg_end, jump_start, jump_end, notes)
) x;

INSERT INTO training_sessions (id, started_at, ended_at, notes)
SELECT id, started_at, ended_at, notes FROM seed_sessions;

-- 4) attempts, makes, jumps (staged in temp tables) ---------------------------
CREATE TEMP TABLE seed_attempts AS
SELECT s.id AS session_id,
       g AS n,
       s.started_at + g * interval '15 seconds' + random() * interval '4 seconds' AS t,
       (g * 15.0 / s.dur_s)::float8 AS f,
       random() AS r,
       s.fg_start, s.fg_end
FROM seed_sessions s,
     LATERAL generate_series(0, floor(s.dur_s / 15)::int - 1) AS g;

CREATE TEMP TABLE seed_makes AS
SELECT session_id, n, t + interval '1.5 seconds' AS t
FROM seed_attempts
WHERE r < fg_start + (fg_end - fg_start) * f;

CREATE TEMP TABLE seed_jumps AS
SELECT s.id AS session_id,
       g AS n,
       s.started_at + g * interval '9 seconds' + random() * interval '3 seconds' AS t,
       round((s.jump_start + (s.jump_end - s.jump_start) * (g * 9.0 / s.dur_s)
              + (random() * 5 - 2.5))::numeric, 1) AS height_cm
FROM seed_sessions s,
     LATERAL generate_series(0, floor(s.dur_s / 9)::int - 1) AS g;

CREATE INDEX ON seed_attempts (session_id, t);
CREATE INDEX ON seed_makes (session_id, t);
CREATE INDEX ON seed_jumps (session_id, t);

INSERT INTO basketball_events (event_id, time, session_id, device_id, event_type, metadata)
SELECT 'seed-att-' || session_id::text || '-' || n::text, t, session_id,
       'body-node-01', 'attempt',
       jsonb_build_object('source', 'seed', 'attempt_number', n + 1)
FROM seed_attempts;

INSERT INTO basketball_events (event_id, time, session_id, device_id, event_type, metadata)
SELECT 'seed-make-' || session_id::text || '-' || n::text, t, session_id,
       'hoop-node-01', 'make',
       jsonb_build_object('source', 'seed', 'attempt_number', n + 1)
FROM seed_makes;

INSERT INTO basketball_events (event_id, time, session_id, device_id, event_type, metadata)
SELECT 'seed-jump-' || session_id::text || '-' || n::text, t, session_id,
       'body-node-01', 'jump',
       jsonb_build_object('source', 'seed', 'height_cm', height_cm)
FROM seed_jumps;

-- 5) hoop distance readings: baseline 5 Hz, dips when a ball passes ------------
INSERT INTO distance_readings (time, session_id, device_id, distance_mm)
SELECT s.started_at + g * interval '0.2 seconds', s.id, 'hoop-node-01',
       (1800 + random() * 60 - 30)::int
FROM seed_sessions s,
     LATERAL generate_series(0, floor(s.dur_s * 5)::int) AS g
WHERE NOT EXISTS (
  SELECT 1 FROM seed_makes m
  WHERE m.session_id = s.id
    AND m.t BETWEEN s.started_at + g * interval '0.2 seconds' - interval '0.3 seconds'
                AND s.started_at + g * interval '0.2 seconds' + interval '0.3 seconds'
);

INSERT INTO distance_readings (time, session_id, device_id, distance_mm)
SELECT m.t + k * interval '0.1 seconds', m.session_id, 'hoop-node-01',
       (250 + abs(k) * 150 + random() * 40)::int
FROM seed_makes m, generate_series(-2, 2) AS k;

-- 6) IMU readings: waist spikes at jumps, wrist spikes at shots ----------------
WITH grid AS (
  SELECT s.id AS session_id, s.started_at + g * interval '0.2 seconds' AS t
  FROM seed_sessions s,
       LATERAL generate_series(0, floor(s.dur_s * 5)::int) AS g
)
INSERT INTO imu_readings (time, session_id, device_id, position,
                          accel_x, accel_y, accel_z, gyro_x, gyro_y, gyro_z)
SELECT gr.t, gr.session_id, 'body-node-01', p.pos,
       (random() - 0.5) * 1.6,
       (random() - 0.5) * 1.6,
       9.81 + (random() - 0.5) * 1.2
         + CASE
             WHEN p.pos = 'waist' AND EXISTS (
                    SELECT 1 FROM seed_jumps j
                    WHERE j.session_id = gr.session_id
                      AND j.t BETWEEN gr.t - interval '0.2 seconds' AND gr.t + interval '0.2 seconds')
               THEN 6 + random() * 6
             WHEN p.pos = 'wrist' AND EXISTS (
                    SELECT 1 FROM seed_attempts a
                    WHERE a.session_id = gr.session_id
                      AND a.t BETWEEN gr.t - interval '0.3 seconds' AND gr.t + interval '0.3 seconds')
               THEN 4 + random() * 8
             ELSE 0
           END,
       (random() - 0.5) * 40,
       (random() - 0.5) * 40,
       (random() - 0.5) * 40
FROM grid gr
CROSS JOIN (VALUES ('waist'), ('wrist')) AS p(pos);

COMMIT;

-- 7) sanity check: one row per seeded session -----------------------------------
SELECT s.notes,
       count(*) FILTER (WHERE e.event_type = 'attempt') AS attempts,
       count(*) FILTER (WHERE e.event_type = 'make')    AS makes,
       count(*) FILTER (WHERE e.event_type = 'jump')    AS jumps,
       round(100.0 * count(*) FILTER (WHERE e.event_type = 'make')
             / NULLIF(count(*) FILTER (WHERE e.event_type = 'attempt'), 0), 1) AS fg_pct
FROM training_sessions s
LEFT JOIN basketball_events e ON e.session_id = s.id
WHERE s.notes LIKE 'SEED%'
GROUP BY s.id, s.notes, s.started_at
ORDER BY s.started_at;
