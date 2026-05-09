CREATE TABLE public.high_energy_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  event_date date NOT NULL DEFAULT CURRENT_DATE,
  triggered_at timestamptz NOT NULL DEFAULT now(),
  source text NOT NULL,
  intent text,
  cycle_day integer,
  cycle_week integer,
  cycle_phase text,
  is_office_day boolean,
  is_weekend boolean,
  morning_energy integer,
  context_snapshot jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.high_energy_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Demo high energy events access"
  ON public.high_energy_events
  FOR ALL
  USING (true)
  WITH CHECK (true);

CREATE INDEX high_energy_events_user_date_idx ON public.high_energy_events(user_id, event_date DESC);