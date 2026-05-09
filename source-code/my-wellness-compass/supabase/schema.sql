-- ============================================================
-- My Wellness Compass – complete schema
-- Apply to project mbaclsymrauogqnljfiu via the SQL editor.
-- Safe to run multiple times (uses IF NOT EXISTS / DROP IF EXISTS).
-- ============================================================

-- ── Helper: updated_at trigger function ──────────────────────
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;

-- ── 1. profiles ──────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.profiles (
  id                             UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id                        UUID        NOT NULL UNIQUE,
  display_name                   TEXT,
  bedtime                        TIME        DEFAULT '22:30:00',
  logoff_time                    TEXT        NOT NULL DEFAULT '18:00:00',
  water_reminder_interval_minutes INTEGER    DEFAULT 60,
  daily_water_goal               INTEGER     DEFAULT 8,
  salon_interval_days            INTEGER     DEFAULT 25,
  height_cm                      NUMERIC,
  weight_kg                      NUMERIC,
  age                            INTEGER,
  activity_level                 TEXT        DEFAULT 'sedentary',
  office_days                    JSONB       NOT NULL DEFAULT '[]'::jsonb,
  city                           TEXT        DEFAULT 'Bengaluru',
  latitude                       NUMERIC,
  longitude                      NUMERIC,
  hidden_reminder_cards          JSONB       NOT NULL DEFAULT '["salon"]'::jsonb,
  created_at                     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                     TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo profile access" ON public.profiles;
CREATE POLICY "Demo profile access" ON public.profiles FOR ALL USING (true) WITH CHECK (true);

DROP TRIGGER IF EXISTS update_profiles_updated_at ON public.profiles;
CREATE TRIGGER update_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- Seed the demo user so the app works out of the box
INSERT INTO public.profiles (user_id, display_name, city)
VALUES ('00000000-0000-0000-0000-000000000001', 'there', 'Bengaluru')
ON CONFLICT (user_id) DO NOTHING;

-- ── 2. daily_logs ─────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.daily_logs (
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

ALTER TABLE public.daily_logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo daily_logs access" ON public.daily_logs;
CREATE POLICY "Demo daily_logs access" ON public.daily_logs FOR ALL USING (true) WITH CHECK (true);

DROP TRIGGER IF EXISTS update_daily_logs_updated_at ON public.daily_logs;
CREATE TRIGGER update_daily_logs_updated_at
  BEFORE UPDATE ON public.daily_logs
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── 3. meals ──────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.meals (
  id          UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id     UUID        NOT NULL,
  log_date    DATE        NOT NULL DEFAULT CURRENT_DATE,
  meal_type   TEXT        NOT NULL CHECK (meal_type IN ('breakfast', 'lunch', 'dinner', 'snack')),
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

ALTER TABLE public.meals ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo meals access" ON public.meals;
CREATE POLICY "Demo meals access" ON public.meals FOR ALL USING (true) WITH CHECK (true);

CREATE INDEX IF NOT EXISTS idx_meals_user_date ON public.meals(user_id, log_date DESC);

-- ── 4. cycle_entries ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.cycle_entries (
  id           UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id      UUID        NOT NULL,
  start_date   DATE        NOT NULL,
  end_date     DATE,
  cycle_length INTEGER,
  notes        TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.cycle_entries ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo cycle access" ON public.cycle_entries;
CREATE POLICY "Demo cycle access" ON public.cycle_entries FOR ALL USING (true) WITH CHECK (true);

DROP TRIGGER IF EXISTS update_cycle_entries_updated_at ON public.cycle_entries;
CREATE TRIGGER update_cycle_entries_updated_at
  BEFORE UPDATE ON public.cycle_entries
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE INDEX IF NOT EXISTS idx_cycle_entries_user_date ON public.cycle_entries(user_id, start_date DESC);

-- ── 5. seed_logs ──────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.seed_logs (
  id              UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id         UUID        NOT NULL,
  log_date        DATE        NOT NULL DEFAULT CURRENT_DATE,
  seeds_consumed  JSONB       NOT NULL DEFAULT '[]',
  phase           TEXT        CHECK (phase IN ('follicular', 'luteal')),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, log_date)
);

ALTER TABLE public.seed_logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo seeds access" ON public.seed_logs;
CREATE POLICY "Demo seeds access" ON public.seed_logs FOR ALL USING (true) WITH CHECK (true);

-- ── 6. salon_visits ───────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.salon_visits (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  visited_at DATE        NOT NULL DEFAULT CURRENT_DATE,
  notes      TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.salon_visits ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo salon access" ON public.salon_visits;
CREATE POLICY "Demo salon access" ON public.salon_visits FOR ALL USING (true) WITH CHECK (true);

-- ── 7. energy_logs ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.energy_logs (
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

ALTER TABLE public.energy_logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo energy access" ON public.energy_logs;
CREATE POLICY "Demo energy access" ON public.energy_logs FOR ALL USING (true) WITH CHECK (true);

DROP TRIGGER IF EXISTS update_energy_logs_updated_at ON public.energy_logs;
CREATE TRIGGER update_energy_logs_updated_at
  BEFORE UPDATE ON public.energy_logs
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE INDEX IF NOT EXISTS idx_energy_logs_user_date ON public.energy_logs(user_id, log_date DESC);

-- ── 8. weekly_updates ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.weekly_updates (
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

ALTER TABLE public.weekly_updates ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo weekly_updates access" ON public.weekly_updates;
CREATE POLICY "Demo weekly_updates access" ON public.weekly_updates FOR ALL USING (true) WITH CHECK (true);

DROP TRIGGER IF EXISTS update_weekly_updates_updated_at ON public.weekly_updates;
CREATE TRIGGER update_weekly_updates_updated_at
  BEFORE UPDATE ON public.weekly_updates
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── 9. reflections ────────────────────────────────────────────
-- kind includes 'daily' (used by DailyReflectionCard)
CREATE TABLE IF NOT EXISTS public.reflections (
  id           UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id      UUID        NOT NULL,
  kind         TEXT        NOT NULL CHECK (kind IN ('daily', 'monthly', 'quarterly')),
  period_start DATE        NOT NULL,
  answers      JSONB       NOT NULL DEFAULT '{}'::jsonb,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, kind, period_start)
);

ALTER TABLE public.reflections ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo reflections access" ON public.reflections;
CREATE POLICY "Demo reflections access" ON public.reflections FOR ALL USING (true) WITH CHECK (true);

DROP TRIGGER IF EXISTS update_reflections_updated_at ON public.reflections;
CREATE TRIGGER update_reflections_updated_at
  BEFORE UPDATE ON public.reflections
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── 10. coach_conversations ───────────────────────────────────
CREATE TABLE IF NOT EXISTS public.coach_conversations (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  title      TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.coach_conversations ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo coach conversations access" ON public.coach_conversations;
CREATE POLICY "Demo coach conversations access" ON public.coach_conversations FOR ALL USING (true) WITH CHECK (true);

DROP TRIGGER IF EXISTS update_coach_conversations_updated_at ON public.coach_conversations;
CREATE TRIGGER update_coach_conversations_updated_at
  BEFORE UPDATE ON public.coach_conversations
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE INDEX IF NOT EXISTS idx_coach_conv_user ON public.coach_conversations(user_id, updated_at DESC);

-- ── 11. coach_messages ────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.coach_messages (
  id              UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID        NOT NULL REFERENCES public.coach_conversations(id) ON DELETE CASCADE,
  user_id         UUID        NOT NULL,
  role            TEXT        NOT NULL CHECK (role IN ('user', 'assistant', 'system')),
  content         TEXT        NOT NULL,
  proposals       JSONB,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.coach_messages ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo coach messages access" ON public.coach_messages;
CREATE POLICY "Demo coach messages access" ON public.coach_messages FOR ALL USING (true) WITH CHECK (true);

CREATE INDEX IF NOT EXISTS idx_coach_messages_conv ON public.coach_messages(conversation_id, created_at);

-- ── 12. overstim_events ───────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.overstim_events (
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
  inferred_tags    JSONB       DEFAULT '[]'::jsonb,
  context_snapshot JSONB,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.overstim_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo overstim events access" ON public.overstim_events;
CREATE POLICY "Demo overstim events access" ON public.overstim_events FOR ALL USING (true) WITH CHECK (true);

CREATE INDEX IF NOT EXISTS idx_overstim_events_user_date ON public.overstim_events(user_id, event_date DESC);

-- ── 13. high_energy_events ────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.high_energy_events (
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

ALTER TABLE public.high_energy_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo high energy events access" ON public.high_energy_events;
CREATE POLICY "Demo high energy events access" ON public.high_energy_events FOR ALL USING (true) WITH CHECK (true);

CREATE INDEX IF NOT EXISTS idx_high_energy_user_date ON public.high_energy_events(user_id, event_date DESC);

-- ── 14. user_customizations ───────────────────────────────────
CREATE TABLE IF NOT EXISTS public.user_customizations (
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

ALTER TABLE public.user_customizations ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo customizations access" ON public.user_customizations;
CREATE POLICY "Demo customizations access" ON public.user_customizations FOR ALL USING (true) WITH CHECK (true);

-- ── 15. todo_day_states ───────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.todo_day_states (
  id         UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    UUID        NOT NULL,
  state_date DATE        NOT NULL,
  day_state  JSONB       NOT NULL DEFAULT '{}',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, state_date)
);

ALTER TABLE public.todo_day_states ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo todo day states access" ON public.todo_day_states;
CREATE POLICY "Demo todo day states access" ON public.todo_day_states FOR ALL USING (true) WITH CHECK (true);

-- ── 16. target_states ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.target_states (
  id          UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id     UUID        NOT NULL,
  cadence     TEXT        NOT NULL,
  period_key  TEXT        NOT NULL,
  completions JSONB       NOT NULL DEFAULT '{}',
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, cadence, period_key)
);

ALTER TABLE public.target_states ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Demo target states access" ON public.target_states;
CREATE POLICY "Demo target states access" ON public.target_states FOR ALL USING (true) WITH CHECK (true);
