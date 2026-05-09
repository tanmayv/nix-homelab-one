-- Daily energy logs (morning predicted + evening actual + cycle day)
CREATE TABLE public.energy_logs (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID NOT NULL,
  log_date DATE NOT NULL DEFAULT CURRENT_DATE,
  cycle_day INTEGER,
  cycle_week INTEGER,
  morning_energy INTEGER,
  evening_energy INTEGER,
  note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, log_date)
);

ALTER TABLE public.energy_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Demo energy access"
ON public.energy_logs
FOR ALL
USING (true)
WITH CHECK (true);

CREATE TRIGGER update_energy_logs_updated_at
BEFORE UPDATE ON public.energy_logs
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE INDEX idx_energy_logs_user_date ON public.energy_logs(user_id, log_date DESC);

-- Weekly manager updates (Friday 3-line check-in)
CREATE TABLE public.weekly_updates (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID NOT NULL,
  week_start DATE NOT NULL,
  produced TEXT,
  blockers TEXT,
  next_week TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, week_start)
);

ALTER TABLE public.weekly_updates ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Demo weekly_updates access"
ON public.weekly_updates
FOR ALL
USING (true)
WITH CHECK (true);

CREATE TRIGGER update_weekly_updates_updated_at
BEFORE UPDATE ON public.weekly_updates
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- Monthly + quarterly reflections (engagement / role check-ins)
CREATE TABLE public.reflections (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('monthly', 'quarterly')),
  period_start DATE NOT NULL,
  answers JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, kind, period_start)
);

ALTER TABLE public.reflections ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Demo reflections access"
ON public.reflections
FOR ALL
USING (true)
WITH CHECK (true);

CREATE TRIGGER update_reflections_updated_at
BEFORE UPDATE ON public.reflections
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();