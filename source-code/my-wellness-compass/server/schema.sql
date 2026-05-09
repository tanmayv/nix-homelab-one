-- Local Postgres schema for My Wellness Compass
-- Stripped of Supabase-specific RLS / policies.
-- Run once: psql -U postgres -d wellness -f server/schema.sql

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- updated_at trigger
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

-- 1. profiles
CREATE TABLE IF NOT EXISTS profiles (
  id                             UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id                        UUID        NOT NULL UNIQUE,
  display_name                   TEXT,
  bedtime                        TIME        DEFAULT '22:30:00',
  wake_time                      TIME        DEFAULT '07:00:00',
  logoff_time                    TEXT        NOT NULL DEFAULT '18:00:00',
  water_reminder_interval_minutes INTEGER    DEFAULT 60,
  daily_water_goal               INTEGER     DEFAULT 8,
  salon_interval_days            INTEGER     DEFAULT 25,
  height_cm                      NUMERIC,
  weight_kg                      NUMERIC,
  age                            INTEGER,
  activity_level                 TEXT        DEFAULT 'sedentary',
  office_days                    JSONB       NOT NULL DEFAULT '[]',
  city                           TEXT        DEFAULT 'Bengaluru',
  latitude                       NUMERIC,
  longitude                      NUMERIC,
  hidden_reminder_cards          JSONB       NOT NULL DEFAULT '["salon"]',
  created_at                     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                     TIMESTAMPTZ NOT NULL DEFAULT now()
);
DROP TRIGGER IF EXISTS update_profiles_updated_at ON profiles;
CREATE TRIGGER update_profiles_updated_at
  BEFORE UPDATE ON profiles FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

INSERT INTO profiles (user_id, display_name, city)
VALUES ('00000000-0000-0000-0000-000000000001', 'there', 'Bengaluru')
ON CONFLICT (user_id) DO NOTHING;

-- 2. daily_logs
CREATE TABLE IF NOT EXISTS daily_logs (
  id                  UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id             UUID        NOT NULL,
  log_date            DATE        NOT NULL DEFAULT CURRENT_DATE,
  mindfulness_minutes INTEGER     DEFAULT 0,
  water_glasses       INTEGER     DEFAULT 0,
  notes               TEXT,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, log_date)
);
DROP TRIGGER IF EXISTS update_daily_logs_updated_at ON daily_logs;
CREATE TRIGGER update_daily_logs_updated_at
  BEFORE UPDATE ON daily_logs FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- 3. meals
CREATE TABLE IF NOT EXISTS meals (
  id          UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id     UUID        NOT NULL,
  log_date    DATE        NOT NULL DEFAULT CURRENT_DATE,
  meal_type   TEXT        NOT NULL CHECK (meal_type IN ('breakfast','lunch','dinner','snack')),
  description TEXT,
  image_url   TEXT,
  calories    INTEGER,
  protein_g   NUMERIC(6,1),
  carbs_g     NUMERIC(6,1),
  fat_g       NUMERIC(6,1),
  fiber_g     NUMERIC(6,1),
  sugar_g     NUMERIC(6,1),
  food_items  JSONB,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_meals_user_date ON meals(user_id, log_date DESC);

-- 4. cycle_entries
CREATE TABLE IF NOT EXISTS cycle_entries (
  id           UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id      UUID        NOT NULL,
  start_date   DATE        NOT NULL,
  end_date     DATE,
  cycle_length INTEGER,
  notes        TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
DROP TRIGGER IF EXISTS update_cycle_entries_updated_at ON cycle_entries;
CREATE TRIGGER update_cycle_entries_updated_at
  BEFORE UPDATE ON cycle_entries FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE INDEX IF NOT EXISTS idx_cycle_entries_user_date ON cycle_entries(user_id, start_date DESC);

-- 5. seed_logs
CREATE TABLE IF NOT EXISTS seed_logs (
  id             UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id        UUID        NOT NULL,
  log_date       DATE        NOT NULL DEFAULT CURRENT_DATE,
  seeds_consumed JSONB       NOT NULL DEFAULT '[]',
  phase          TEXT        CHECK (phase IN ('follicular','luteal')),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, log_date)
);

-- 6. salon_visits
CREATE TABLE IF NOT EXISTS salon_visits (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  visited_at DATE        NOT NULL DEFAULT CURRENT_DATE,
  notes      TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 7. energy_logs
CREATE TABLE IF NOT EXISTS energy_logs (
  id             UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id        UUID        NOT NULL,
  log_date       DATE        NOT NULL DEFAULT CURRENT_DATE,
  cycle_day      INTEGER,
  cycle_week     INTEGER,
  morning_energy INTEGER,
  evening_energy INTEGER,
  note           TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, log_date)
);
DROP TRIGGER IF EXISTS update_energy_logs_updated_at ON energy_logs;
CREATE TRIGGER update_energy_logs_updated_at
  BEFORE UPDATE ON energy_logs FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE INDEX IF NOT EXISTS idx_energy_logs_user_date ON energy_logs(user_id, log_date DESC);

-- 8. weekly_updates
CREATE TABLE IF NOT EXISTS weekly_updates (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  week_start DATE        NOT NULL,
  produced   TEXT,
  blockers   TEXT,
  next_week  TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, week_start)
);
DROP TRIGGER IF EXISTS update_weekly_updates_updated_at ON weekly_updates;
CREATE TRIGGER update_weekly_updates_updated_at
  BEFORE UPDATE ON weekly_updates FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- 9. reflections
CREATE TABLE IF NOT EXISTS reflections (
  id           UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id      UUID        NOT NULL,
  kind         TEXT        NOT NULL CHECK (kind IN ('daily','monthly','quarterly')),
  period_start DATE        NOT NULL,
  answers      JSONB       NOT NULL DEFAULT '{}',
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, kind, period_start)
);
DROP TRIGGER IF EXISTS update_reflections_updated_at ON reflections;
CREATE TRIGGER update_reflections_updated_at
  BEFORE UPDATE ON reflections FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- 10. coach_conversations (kept for schema completeness, feature disabled)
CREATE TABLE IF NOT EXISTS coach_conversations (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  title      TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 11. coach_messages
CREATE TABLE IF NOT EXISTS coach_messages (
  id              UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID        NOT NULL REFERENCES coach_conversations(id) ON DELETE CASCADE,
  user_id         UUID        NOT NULL,
  role            TEXT        NOT NULL CHECK (role IN ('user','assistant','system')),
  content         TEXT        NOT NULL,
  proposals       JSONB,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 12. overstim_events
CREATE TABLE IF NOT EXISTS overstim_events (
  id               UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id          UUID        NOT NULL,
  event_date       DATE        NOT NULL DEFAULT CURRENT_DATE,
  triggered_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  source           TEXT        NOT NULL,
  cycle_week       INTEGER,
  cycle_day        INTEGER,
  cycle_phase      TEXT,
  is_office_day    BOOLEAN,
  is_weekend       BOOLEAN,
  morning_energy   INTEGER,
  inferred_reason  TEXT,
  inferred_tags    JSONB       DEFAULT '[]',
  context_snapshot JSONB,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_overstim_events_user_date ON overstim_events(user_id, event_date DESC);

-- 13. high_energy_events
CREATE TABLE IF NOT EXISTS high_energy_events (
  id               UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id          UUID        NOT NULL,
  event_date       DATE        NOT NULL DEFAULT CURRENT_DATE,
  triggered_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  source           TEXT        NOT NULL,
  intent           TEXT,
  cycle_day        INTEGER,
  cycle_week       INTEGER,
  cycle_phase      TEXT,
  is_office_day    BOOLEAN,
  is_weekend       BOOLEAN,
  morning_energy   INTEGER,
  context_snapshot JSONB,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_high_energy_user_date ON high_energy_events(user_id, event_date DESC);

-- 14. user_customizations
CREATE TABLE IF NOT EXISTS user_customizations (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  domain     TEXT        NOT NULL,
  item_id    TEXT        NOT NULL,
  hidden     BOOLEAN     NOT NULL DEFAULT false,
  label      TEXT,
  detail     TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, domain, item_id)
);

-- 15. todo_day_states
CREATE TABLE IF NOT EXISTS todo_day_states (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  state_date DATE        NOT NULL,
  day_state  JSONB       NOT NULL DEFAULT '{}',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, state_date)
);

-- 16. target_states
CREATE TABLE IF NOT EXISTS target_states (
  id          UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id     UUID        NOT NULL,
  cadence     TEXT        NOT NULL,
  period_key  TEXT        NOT NULL,
  completions JSONB       NOT NULL DEFAULT '{}',
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, cadence, period_key)
);
